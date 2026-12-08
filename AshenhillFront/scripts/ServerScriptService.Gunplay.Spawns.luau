--[[
	Spawns (server): the live list of places a player can deploy, which can change
	during the match (rally points, HABs).

	Where spawns come from:
	  - parts in workspace.Gunplay.Spawns (the fixed main bases / range pads)
	  - any BasePart tagged "GunplaySpawn" anywhere: it is a spawn while it exists,
	    so a rally point or HAB model just carries a tagged part
	  - Spawns.add(def) / Spawns.remove(id) from code
	Spawn part attributes: Faction ("A"/"B", required), SpawnName, Kind ("Main",
	"HAB", "Rally"; default Main), Squad (rally points: only that squad may use it),
	Blocked (true: listed but can't be used, e.g. enemies nearby in Phase E).

	Each player is sent only the spawns they may see (own faction; rally points
	only for their squad) on Remotes.SpawnList, again whenever that list could have
	changed. Clients ask for it with Remotes.SpawnList:FireServer().
	Deploy asks for a spawn by id; Spawns.check decides.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local RS = game:GetService("ReplicatedStorage")

local Remotes = RS:WaitForChild("Gunplay").Remotes

local Spawns = {}
Spawns.TAG = "GunplaySpawn"

local KIND_ORDER = { Main = 1, HAB = 2, Rally = 3 }

-- [id] = { Id, Faction, Name, Kind, Squad?, Blocked, Part? , CFrame?, Size }
local entries = {}
local byPart = {} -- [BasePart] = id
local partConns = {} -- [BasePart] = { RBXScriptConnection }
local nextId = 0

local dirtyAll = false
local dirty = {} -- [Player] = true

local function markAll()
	dirtyAll = true
end

local function newId(prefix: string): string
	nextId += 1
	return prefix .. nextId
end

---------------------------------------------------------------- registry
function Spawns.add(def): string?
	if typeof(def) ~= "table" or (def.Faction ~= "A" and def.Faction ~= "B") then
		return nil
	end
	local kind = KIND_ORDER[def.Kind] and def.Kind or "Main"
	local id = def.Id or newId(kind:sub(1, 1))
	entries[id] = {
		Id = id,
		Faction = def.Faction,
		Name = def.Name or kind,
		Kind = kind,
		Squad = typeof(def.Squad) == "number" and def.Squad ~= 0 and def.Squad or nil,
		Blocked = def.Blocked == true,
		Part = def.Part,
		CFrame = def.CFrame,
		Size = def.Size or (def.Part and def.Part.Size) or Vector3.new(8, 1, 8),
	}
	markAll()
	return id
end

function Spawns.remove(id: string)
	if entries[id] then
		entries[id] = nil
		markAll()
	end
end

-- change Blocked / Name / Squad on a code-made spawn
function Spawns.update(id: string, fields)
	local e = entries[id]
	if not e then
		return
	end
	for _, k in ipairs({ "Blocked", "Name", "Squad" }) do
		if fields[k] ~= nil then
			e[k] = fields[k]
		end
	end
	markAll()
end

function Spawns.get(id: string)
	return entries[id]
end

local function cframeOf(e): CFrame?
	if e.Part then
		return e.Part.Parent and e.Part.CFrame or nil
	end
	return e.CFrame
end

-- spawn parts: (re)read attributes into the entry
local function syncPart(part: BasePart)
	local id = byPart[part]
	local faction = part:GetAttribute("Faction")
	if faction ~= "A" and faction ~= "B" then
		if id then
			Spawns.remove(id)
			byPart[part] = nil
		end
		return
	end
	local def = {
		Id = id,
		Faction = faction,
		Name = part:GetAttribute("SpawnName") or part.Name,
		Kind = part:GetAttribute("Kind"),
		Squad = part:GetAttribute("Squad"),
		Blocked = part:GetAttribute("Blocked"),
		Part = part,
	}
	byPart[part] = Spawns.add(def)
end

local function addPart(part: Instance)
	if not part:IsA("BasePart") or partConns[part] then
		return
	end
	partConns[part] = {
		part.AttributeChanged:Connect(function()
			syncPart(part)
		end),
	}
	syncPart(part)
end

local function removePart(part: Instance)
	local conns = partConns[part]
	if conns then
		for _, c in ipairs(conns) do
			c:Disconnect()
		end
		partConns[part] = nil
	end
	local id = byPart[part]
	if id then
		byPart[part] = nil
		Spawns.remove(id)
	end
end

---------------------------------------------------------------- per player
local function canSee(player: Player, e): boolean
	if e.Faction ~= player:GetAttribute("Faction") then
		return false
	end
	if e.Squad and e.Squad ~= player:GetAttribute("Squad") then
		return false
	end
	return cframeOf(e) ~= nil
end

local function sorted(list)
	table.sort(list, function(a, b)
		if a.Kind ~= b.Kind then
			return KIND_ORDER[a.Kind] < KIND_ORDER[b.Kind]
		end
		return a.Name < b.Name
	end)
	return list
end

-- the spawns this player may see, in menu order
function Spawns.visibleTo(player: Player)
	local out = {}
	for _, e in pairs(entries) do
		if canSee(player, e) then
			table.insert(out, e)
		end
	end
	return sorted(out)
end

-- Can this player deploy at spawn `id`? nil id = first usable spawn.
-- Returns the entry, or nil and a reason.
function Spawns.check(player: Player, id: string?)
	if id == nil then
		for _, e in ipairs(Spawns.visibleTo(player)) do
			if not e.Blocked then
				return e
			end
		end
		return nil, "No spawn point for your team"
	end
	local e = entries[id]
	if not e or not canSee(player, e) then
		return nil, "That spawn point is gone"
	end
	if e.Blocked then
		return nil, e.Name .. " is blocked by enemies nearby"
	end
	return e
end

-- where a character lands: scattered inside the pad, a little above it
function Spawns.landing(e): CFrame
	local cf = cframeOf(e) or CFrame.new()
	local size = e.Size
	local offset = Vector3.new((math.random() - 0.5) * size.X * 0.8, 3.5, (math.random() - 0.5) * size.Z * 0.8)
	return cf * CFrame.new(offset)
end

local function snapshot(player: Player)
	local list = {}
	for _, e in ipairs(Spawns.visibleTo(player)) do
		table.insert(list, {
			Id = e.Id,
			Name = e.Name,
			Kind = e.Kind,
			Position = cframeOf(e).Position,
			Blocked = e.Blocked,
		})
	end
	return list
end

local lastSent = {} -- [Player] = signature, to skip unchanged lists
local function send(player: Player, force: boolean?)
	local list = snapshot(player)
	local parts = {}
	for _, s in ipairs(list) do
		table.insert(parts, string.format("%s|%s|%s|%.0f,%.0f|%s", s.Id, s.Name, s.Kind, s.Position.X, s.Position.Z, tostring(s.Blocked)))
	end
	local sig = table.concat(parts, ";")
	if not force and lastSent[player] == sig then
		return
	end
	lastSent[player] = sig
	Remotes.SpawnList:FireClient(player, list)
end

local function flush()
	if dirtyAll then
		dirtyAll = false
		table.clear(dirty)
		for _, p in ipairs(Players:GetPlayers()) do
			send(p)
		end
	elseif next(dirty) then
		local list = dirty
		dirty = {}
		for p in pairs(list) do
			if p.Parent then
				send(p)
			end
		end
	end
end

function Spawns.init()
	local folder = workspace:WaitForChild("Gunplay"):WaitForChild("Spawns")
	for _, p in ipairs(folder:GetChildren()) do
		addPart(p)
	end
	folder.ChildAdded:Connect(addPart)
	folder.ChildRemoved:Connect(removePart)
	for _, p in ipairs(CollectionService:GetTagged(Spawns.TAG)) do
		addPart(p)
	end
	CollectionService:GetInstanceAddedSignal(Spawns.TAG):Connect(addPart)
	CollectionService:GetInstanceRemovedSignal(Spawns.TAG):Connect(function(p)
		if p.Parent ~= folder then
			removePart(p)
		end
	end)

	local function watch(p: Player)
		for _, attr in ipairs({ "Faction", "Squad" }) do
			p:GetAttributeChangedSignal(attr):Connect(function()
				dirty[p] = true
			end)
		end
		dirty[p] = true
	end
	Players.PlayerAdded:Connect(watch)
	for _, p in ipairs(Players:GetPlayers()) do
		watch(p)
	end
	Players.PlayerRemoving:Connect(function(p)
		dirty[p] = nil
		lastSent[p] = nil
	end)
	Remotes.SpawnList.OnServerEvent:Connect(function(p)
		send(p, true)
	end)
	RunService.Heartbeat:Connect(flush)
end

return Spawns
