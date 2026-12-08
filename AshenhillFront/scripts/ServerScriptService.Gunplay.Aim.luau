--[[
	Aim (server): receives every player's aim and shares it (see AimNet).

	- Remotes.Look (unreliable): (seq, pitch, lean, yaw?). Updates older than the
	  newest one seen are dropped. Pitch and lean are clamped. While manning a
	  mounted gun, (yaw, pitch) go to Emplacements.aim instead.
	- Remotes.AimState (unreliable): RATE times a second, one packed buffer with
	  every on-foot player's aim goes to all clients (FireAllClients).
	- Lean is only allowed standing or crouched, and is clamped so the head stays
	  out of walls (same rule as the client). Stepped to Stances.LEAN_STEP, it
	  leans the player's hitboxes (Stance.setLean).
	- Aim.get(player) -> pitch, lean for server code.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local RS = game:GetService("ReplicatedStorage")

local Gunplay = RS:WaitForChild("Gunplay")
local AimNet = require(Gunplay.AimNet)
local Stances = require(Gunplay.Stances)
local Remotes = Gunplay.Remotes

local Aim = {}
Aim.Loadout = nil
Aim.Emplacements = nil
Aim.Stance = nil

local wallParams = RaycastParams.new()
wallParams.FilterType = Enum.RaycastFilterType.Exclude
wallParams.IgnoreWater = true

-- the client's lean, limited by walls beside the head (server's view)
local function clampLeanToWalls(char: Model, lean: number): number
	local head = char:FindFirstChild("Head")
	local root = char:FindFirstChild("HumanoidRootPart")
	if not head or not root or lean == 0 then
		return lean
	end
	local ignore = {}
	for _, p in ipairs(Players:GetPlayers()) do
		if p.Character then
			table.insert(ignore, p.Character)
		end
	end
	wallParams.FilterDescendantsInstances = ignore
	local side = math.sign(lean)
	local reach = Stances.LEAN_SHIFT + Stances.HEAD_CLEARANCE
	local hit = workspace:Raycast(head.Position, root.CFrame.RightVector * side * reach, wallParams)
	local room = (hit and hit.Instance.CanCollide) and Stances.leanRoom(hit.Distance) or 1
	-- a little slack: the client's head sits slightly differently from ours
	return side * math.min(math.abs(lean), math.min(1, room + 0.15))
end

local state = {} -- [Player] = { Seq, Pitch, Lean }
local slots = {} -- [slot 1..255] = Player

local function assign(p: Player)
	for s = 1, 255 do
		if not slots[s] then
			slots[s] = p
			p:SetAttribute("AimSlot", s)
			return
		end
	end
	warn("[Gunplay] no free aim slot for", p.Name)
end

local function free(p: Player)
	local s = p:GetAttribute("AimSlot")
	if s and slots[s] == p then
		slots[s] = nil
	end
	state[p] = nil
end

local function finite(x): boolean
	return typeof(x) == "number" and x == x and math.abs(x) < 1e6
end

local function onLook(player: Player, seq, pitch, lean, yaw)
	if not finite(seq) or not finite(pitch) then
		return
	end
	local st = state[player]
	if not st then
		st = { Pitch = 0, Lean = 0 }
		state[player] = st
	end
	seq = math.floor(seq) % 65536
	if not AimNet.newer(seq, st.Seq) then
		return -- arrived after a newer update
	end
	st.Seq = seq
	if not player.Character then
		return
	end
	local lo = Aim.Loadout.get(player)
	if lo.Mounted then
		if finite(yaw) then
			Aim.Emplacements.aim(player, yaw, pitch)
		end
		return
	end
	st.Pitch = AimNet.clampPitch(pitch)
	local char = player.Character
	local l = finite(lean) and AimNet.clampLean(lean) or 0
	if not Stances.canLean(char:GetAttribute("Stance")) or char:GetAttribute("Downed") then
		l = 0
	end
	l = clampLeanToWalls(char, l)
	st.Lean = l
	if Aim.Stance then
		Aim.Stance.setLean(char, math.round(l / Stances.LEAN_STEP) * Stances.LEAN_STEP)
	end
end

function Aim.get(player: Player): (number, number)
	local st = state[player]
	if not st then
		return 0, 0
	end
	return st.Pitch, st.Lean
end

local tick = 0
local acc = 0
local function broadcast(dt: number)
	acc += dt
	if acc < 1 / AimNet.RATE then
		return
	end
	acc = acc % (1 / AimNet.RATE)
	local entries = {}
	for p, st in pairs(state) do
		local char = p.Character
		local slot = p:GetAttribute("AimSlot")
		if char and slot and not char:GetAttribute("Mounted") then
			table.insert(entries, { Slot = slot, Pitch = st.Pitch, Lean = st.Lean })
		end
	end
	if #entries == 0 then
		return
	end
	tick = (tick + 1) % 65536
	Remotes.AimState:FireAllClients(AimNet.encode(tick, entries))
end

function Aim.init()
	Players.PlayerAdded:Connect(assign)
	for _, p in ipairs(Players:GetPlayers()) do
		if not p:GetAttribute("AimSlot") then
			assign(p)
		end
	end
	Players.PlayerRemoving:Connect(free)
	Remotes.Look.OnServerEvent:Connect(onLook)
	RunService.Heartbeat:Connect(broadcast)
end

return Aim
