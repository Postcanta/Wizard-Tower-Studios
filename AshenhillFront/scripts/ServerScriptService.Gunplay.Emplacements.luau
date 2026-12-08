--[[
	Emplacements (server): mounted MG-26 / MG-38 positions in workspace.Gunplay.Emplacements.

	Model layout:
	  <Emplacement> (Model)  attrs WeaponId, Occupant (UserId, 0 = free), AimYaw, AimPitch (radians), Loaded
	    Mount (Part)          anchored tripod head; Attachment "Pivot" = traverse/elevation point
	    Gun (Model)           rigged weapon model (anchored); posed by every client from the aim attributes
	    Stand (Part)          where the gunner stands; holds the ProximityPrompt
	  attribute GunOffset (CFrame) = Pivot -> Gun.Handle at zero aim
]]

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")

local Gunplay = RS:WaitForChild("Gunplay")
local Weapons = require(Gunplay.Weapons)
local Remotes = Gunplay.Remotes

local Emplacements = {}
Emplacements.Loadout = nil

local states = {} -- [Model] = weapon state

function Emplacements.weaponState(emp: Model)
	return states[emp]
end

function Emplacements.gunCFrame(emp: Model, yaw: number?, pitch: number?)
	local pivot = emp.Mount.Pivot.WorldCFrame
	local offset = emp:GetAttribute("GunOffset") or CFrame.new()
	return pivot * CFrame.Angles(0, yaw or emp:GetAttribute("AimYaw") or 0, 0)
		* CFrame.Angles(pitch or emp:GetAttribute("AimPitch") or 0, 0, 0) * offset
end

function Emplacements.eyePosition(emp: Model): Vector3
	local eye = emp.Gun.Handle:FindFirstChild("ADS_Eye")
	return Emplacements.gunCFrame(emp) * (eye and eye.Position or Vector3.zero)
end

function Emplacements.clampAim(emp: Model, yaw: number, pitch: number): (number, number)
	local w = Weapons.get(emp:GetAttribute("WeaponId"))
	local half = math.rad((w.Traverse or 60) / 2)
	local el = w.Elevation or { -15, 20 }
	return math.clamp(yaw, -half, half), math.clamp(pitch, math.rad(el[1]), math.rad(el[2]))
end

function Emplacements.leave(player: Player)
	local st = Emplacements.Loadout.get(player)
	local emp = st.Mounted
	if not emp then
		return
	end
	st.Mounted = nil
	emp:SetAttribute("Occupant", 0)
	local prompt = emp.Stand:FindFirstChildOfClass("ProximityPrompt")
	if prompt then
		prompt.Enabled = true
	end
	local char = player.Character
	if char then
		char:SetAttribute("Mounted", nil)
		local ws = st.Weapons[st.Equipped]
		char:SetAttribute("Weapon", ws and ws.Id or "")
	end
	Emplacements.Loadout.sync(player)
end

function Emplacements.mount(player: Player, emp: Model)
	local st = Emplacements.Loadout.get(player)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not hum or hum.Health <= 0 or not root or char:GetAttribute("Downed") or st.Mounted then
		return
	end
	if (emp:GetAttribute("Occupant") or 0) ~= 0 then
		return
	end
	if (root.Position - emp.Stand.Position).Magnitude > 10 then
		return
	end
	st.Mounted = emp
	emp:SetAttribute("Occupant", player.UserId)
	emp.Stand:FindFirstChildOfClass("ProximityPrompt").Enabled = false
	char:SetAttribute("Mounted", emp.Name)
	char:SetAttribute("Weapon", "")
	Remotes.Notify:FireClient(player, "Manning " .. Weapons.get(emp:GetAttribute("WeaponId")).Name)
end

function Emplacements.reload(player: Player)
	local st = Emplacements.Loadout.get(player)
	local emp = st.Mounted
	if not emp then
		return
	end
	local ws = states[emp]
	local w = Weapons.get(ws.Id)
	local now = os.clock()
	if now < st.BusyUntil - 0.1 or ws.Loaded >= w.MagSize then
		return
	end
	ws.Loaded = w.MagSize
	emp:SetAttribute("Loaded", ws.Loaded)
	st.BusyUntil = now + w.Reload.Empty * 0.8
end

function Emplacements.aim(player: Player, yaw: number, pitch: number)
	local st = Emplacements.Loadout.get(player)
	local emp = st.Mounted
	if not emp then
		return
	end
	yaw, pitch = Emplacements.clampAim(emp, yaw, pitch)
	emp:SetAttribute("AimYaw", math.floor(yaw * 500 + 0.5) / 500)
	emp:SetAttribute("AimPitch", math.floor(pitch * 500 + 0.5) / 500)
end

function Emplacements.init()
	local folder = workspace:WaitForChild("Gunplay"):WaitForChild("Emplacements")
	local function add(emp)
		if not emp:IsA("Model") or not emp:GetAttribute("WeaponId") then
			return
		end
		local id = emp:GetAttribute("WeaponId")
		local w = Weapons.get(id)
		states[emp] = { Id = id, Loaded = w.MagSize, LastShot = 0, Mags = {}, Rounds = 0, Infinite = true }
		emp:SetAttribute("Occupant", 0)
		emp:SetAttribute("AimYaw", 0)
		emp:SetAttribute("AimPitch", 0)
		emp:SetAttribute("Loaded", w.MagSize)
		local prompt = emp.Stand:FindFirstChildOfClass("ProximityPrompt")
		if prompt then
			-- same buttons as the client's Interact action (Controls)
			prompt.KeyboardKeyCode = Enum.KeyCode.F
			prompt.GamepadKeyCode = Enum.KeyCode.ButtonR1
			prompt.Triggered:Connect(function(player)
				Emplacements.mount(player, emp)
			end)
		end
	end
	for _, emp in ipairs(folder:GetChildren()) do
		add(emp)
	end
	folder.ChildAdded:Connect(add)

	Remotes.MountLeave.OnServerEvent:Connect(Emplacements.leave)
end

return Emplacements
