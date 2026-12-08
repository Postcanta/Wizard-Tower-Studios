--[[
	HitboxHistory (server): lag compensation for hit checks.

	Every Heartbeat it records the CFrame and size of each hit-zone part of every
	tracked body (player characters and range targets): the server hitboxes in
	model.Hitboxes when present (see Stances), otherwise the body parts themselves. It keeps about a
	second of history.

	A shooter sees other bodies where the server had them about one round trip plus
	the replication interpolation delay ago. So a reported hit is tested against the
	part's recorded boxes over that window (HitboxHistory.window) instead of only
	where the part is right now. Because whole part CFrames are stored, it works
	for any pose the server knows about: crouch now, prone and lean in Phase B, as
	long as the hitbox parts are named after hit zones.

	HitboxHistory.window(shooter) -> seconds to look back
	HitboxHistory.check(model, part, hitPos, window) -> ok?, distanceOutside, age
		ok is nil when the body is not tracked (caller decides the fallback).
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local RS = game:GetService("ReplicatedStorage")

local Config = require(RS:WaitForChild("Gunplay").Config)
local Stances = require(RS.Gunplay.Stances)

local HitboxHistory = {}

local SLOTS = 90 -- ring size: ~1.5 s at 60 Hz
local INTERP = 0.15 -- Roblox replication interpolation delay (not exposed; estimate)
local MARGIN = 0.1 -- frame timing, remote queueing
local MIN_WINDOW = 0.2
local MAX_WINDOW = 0.6 -- cap: very high ping players get no more rewind than this
local TOLERANCE = 1.0 -- studs outside the recorded box still accepted

HitboxHistory.MaxWindow = MAX_WINDOW
HitboxHistory.Tolerance = TOLERANCE

-- [Model] = { Parts = {BasePart}, Index = {[BasePart] = i}, Times = {number},
--             Frames = {{CFrame}}, Sizes = {{Vector3}}, Head = 0 }
local tracked = {}

local function rebuild(model: Model)
	local h = tracked[model]
	if not h then
		return
	end
	local parts, index = {}, {}
	local source = model:FindFirstChild(Stances.FolderName) or model
	for _, c in ipairs(source:GetChildren()) do
		if c:IsA("BasePart") and Config.HitZones[c.Name] then
			table.insert(parts, c)
			index[c] = #parts
		end
	end
	h.Parts = parts
	h.Index = index
	-- part order changed, so old frames no longer line up
	h.Times = table.create(SLOTS, -math.huge)
	h.Frames = {}
	h.Sizes = {}
	h.Head = 0
end

function HitboxHistory.track(model: Model)
	if tracked[model] then
		return
	end
	tracked[model] = { Parts = {}, Index = {}, Times = {}, Frames = {}, Sizes = {}, Head = 0, Conns = {} }
	rebuild(model)
	local h = tracked[model]
	local function changed(c)
		if (c:IsA("BasePart") and Config.HitZones[c.Name]) or c.Name == Stances.FolderName then
			task.defer(rebuild, model) -- once per batch of parts (a whole hitbox folder arrives at once)
		end
	end
	table.insert(h.Conns, model.DescendantAdded:Connect(changed))
	table.insert(h.Conns, model.DescendantRemoving:Connect(changed))
	table.insert(h.Conns, model.AncestryChanged:Connect(function()
		if not model:IsDescendantOf(workspace) then
			HitboxHistory.untrack(model)
		end
	end))
end

function HitboxHistory.untrack(model: Model)
	local h = tracked[model]
	if not h then
		return
	end
	for _, c in ipairs(h.Conns) do
		c:Disconnect()
	end
	tracked[model] = nil
end

local function record()
	local now = os.clock()
	for _, h in pairs(tracked) do
		local n = #h.Parts
		if n > 0 then
			h.Head = h.Head % SLOTS + 1
			local f, s = h.Frames[h.Head], h.Sizes[h.Head]
			if not f then
				f, s = table.create(n), table.create(n)
				h.Frames[h.Head], h.Sizes[h.Head] = f, s
			end
			for i = 1, n do
				local p = h.Parts[i]
				f[i] = p.CFrame
				s[i] = p.Size
			end
			h.Times[h.Head] = now
		end
	end
end

function HitboxHistory.window(shooter: Player): number
	local ok, rtt = pcall(function()
		return shooter:GetNetworkPing() -- round trip, seconds
	end)
	if not ok or typeof(rtt) ~= "number" or rtt ~= rtt then
		rtt = MAX_WINDOW
	end
	return math.clamp(rtt + INTERP + MARGIN, MIN_WINDOW, MAX_WINDOW)
end

-- distance from a point to an oriented box (0 when inside)
local function outside(cf: CFrame, size: Vector3, pos: Vector3): number
	local p = cf:PointToObjectSpace(pos)
	local dx = math.max(math.abs(p.X) - size.X * 0.5, 0)
	local dy = math.max(math.abs(p.Y) - size.Y * 0.5, 0)
	local dz = math.max(math.abs(p.Z) - size.Z * 0.5, 0)
	return math.sqrt(dx * dx + dy * dy + dz * dz)
end

function HitboxHistory.check(model: Model, part: BasePart, hitPos: Vector3, window: number): (boolean?, number, number)
	local h = tracked[model]
	local i = h and h.Index[part]
	if not i then
		return nil, math.huge, 0
	end
	local now = os.clock()
	local size = part.Size
	local best, bestAge = outside(part.CFrame, size, hitPos), 0
	for k = 1, SLOTS do
		local age = now - (h.Times[k] or -math.huge)
		if age <= window then
			local f = h.Frames[k]
			local cf = f and f[i]
			if cf then
				local d = outside(cf, h.Sizes[k][i] or size, hitPos)
				if d < best then
					best, bestAge = d, age
				end
			end
		end
	end
	return best <= TOLERANCE, best, bestAge
end

local started = false
function HitboxHistory.init()
	if started then
		return
	end
	started = true
	local function watchPlayer(p: Player)
		p.CharacterAdded:Connect(HitboxHistory.track)
		if p.Character then
			HitboxHistory.track(p.Character)
		end
	end
	Players.PlayerAdded:Connect(watchPlayer)
	for _, p in ipairs(Players:GetPlayers()) do
		watchPlayer(p)
	end
	-- range targets
	task.spawn(function()
		local folder = workspace:WaitForChild("Gunplay"):WaitForChild("Targets")
		local function add(m)
			if m:IsA("Model") and m:FindFirstChildOfClass("Humanoid") then
				HitboxHistory.track(m)
			end
		end
		for _, m in ipairs(folder:GetChildren()) do
			add(m)
		end
		folder.ChildAdded:Connect(add)
	end)
	RunService.Heartbeat:Connect(record)
end

return HitboxHistory
