--[[
	Squads (server): create / join / leave squads per faction, squad leaders,
	and per-squad role limits. Clients get the whole roster through Remotes.SquadState.
	Player attributes: Faction, Squad (number, 0 = unassigned), Role (kit id), SquadLeader (bool)
]]

local Players = game:GetService("Players")
local TextService = game:GetService("TextService")
local RS = game:GetService("ReplicatedStorage")

local Gunplay = RS:WaitForChild("Gunplay")
local Kits = require(Gunplay.Kits)
local Config = require(Gunplay.Config)
local Remotes = Gunplay.Remotes

local MAX_MEMBERS = 9
local MAX_SQUADS = 9

local Squads = {}
Squads.Loadout = nil

local list = { A = {}, B = {} } -- [faction] = { [id] = squad }
local memberOf = {} -- [Player] = squad

local function freeId(faction: string): number?
	for i = 1, MAX_SQUADS do
		if not list[faction][i] then
			return i
		end
	end
	return nil
end

function Squads.of(player: Player)
	return memberOf[player]
end

function Squads.roleCount(squad, roleId: string, except: Player?): number
	local n = 0
	for _, m in ipairs(squad.Members) do
		if m ~= except and m:GetAttribute("Role") == roleId then
			n += 1
		end
	end
	return n
end

-- Can this player take this kit right now? Returns ok, reason.
function Squads.canTake(player: Player, kit): (boolean, string?)
	if Config.rolesUnlocked() then
		return true, nil
	end
	local squad = memberOf[player]
	if kit.RequiresSquad and not squad then
		return false, "Join a squad to take this role"
	end
	if kit.LeaderOnly and (not squad or squad.Leader ~= player) then
		return false, "Only the squad leader can take this role"
	end
	if kit.Limit and squad and Squads.roleCount(squad, kit.Id, player) >= kit.Limit then
		return false, "Role is full in your squad"
	end
	return true, nil
end

local function setAttrs(player: Player)
	local squad = memberOf[player]
	player:SetAttribute("Squad", squad and squad.Id or 0)
	player:SetAttribute("SquadLeader", squad ~= nil and squad.Leader == player)
end

-- Drop roles this player may no longer hold (e.g. after leaving a squad or losing lead).
local function revalidateRole(player: Player)
	local st = Squads.Loadout.get(player)
	if st.Kit and st.Faction then
		local ok = Squads.canTake(player, st.Kit)
		if not ok then
			Squads.Loadout.setKit(player, Kits.find(st.Faction, "Rifleman"))
		end
	end
end

function Squads.snapshot()
	local out = {}
	for faction, squads in pairs(list) do
		local arr = {}
		for id = 1, MAX_SQUADS do
			local sq = squads[id]
			if sq then
				local members = {}
				for _, m in ipairs(sq.Members) do
					local char = m.Character
					local hum = char and char:FindFirstChildOfClass("Humanoid")
					table.insert(members, {
						Name = m.DisplayName,
						UserId = m.UserId,
						Role = m:GetAttribute("Role") or "Rifleman",
						Leader = sq.Leader == m,
						Alive = hum ~= nil and hum.Health > 0,
					})
				end
				table.insert(arr, {
					Id = id,
					Name = sq.Name,
					LeaderName = sq.Leader and sq.Leader.DisplayName or "",
					Members = members,
					Max = MAX_MEMBERS,
				})
			end
		end
		out[faction] = arr
	end
	-- unassigned players per faction
	local unassigned = { A = {}, B = {} }
	for _, p in ipairs(Players:GetPlayers()) do
		local f = p:GetAttribute("Faction")
		if f and unassigned[f] and not memberOf[p] then
			table.insert(unassigned[f], { Name = p.DisplayName, UserId = p.UserId, Role = p:GetAttribute("Role") or "Rifleman" })
		end
	end
	out.Unassigned = unassigned
	return out
end

local pending = false
function Squads.broadcast()
	if pending then
		return
	end
	pending = true
	task.defer(function()
		pending = false
		Remotes.SquadState:FireAllClients(Squads.snapshot())
	end)
end

function Squads.leave(player: Player)
	local squad = memberOf[player]
	if not squad then
		return
	end
	memberOf[player] = nil
	local idx = table.find(squad.Members, player)
	if idx then
		table.remove(squad.Members, idx)
	end
	if #squad.Members == 0 then
		list[squad.Faction][squad.Id] = nil
	elseif squad.Leader == player then
		squad.Leader = squad.Members[1]
		setAttrs(squad.Leader)
		Remotes.Notify:FireClient(squad.Leader, "You are now the squad leader of " .. squad.Name)
	end
	setAttrs(player)
	if player.Parent then
		revalidateRole(player)
	end
	Squads.broadcast()
end

function Squads.join(player: Player, id: number)
	local faction = player:GetAttribute("Faction")
	if not faction or not list[faction] then
		return
	end
	local squad = list[faction][id]
	if not squad or squad == memberOf[player] then
		return
	end
	if #squad.Members >= MAX_MEMBERS then
		Remotes.Notify:FireClient(player, "That squad is full")
		return
	end
	Squads.leave(player)
	table.insert(squad.Members, player)
	memberOf[player] = squad
	setAttrs(player)
	revalidateRole(player)
	Squads.broadcast()
end

function Squads.create(player: Player, rawName: string)
	local faction = player:GetAttribute("Faction")
	if not faction or not list[faction] then
		return
	end
	local id = freeId(faction)
	if not id then
		Remotes.Notify:FireClient(player, "No free squad slots")
		return
	end
	local name = (typeof(rawName) == "string" and rawName or ""):gsub("[%c]", ""):sub(1, 20)
	name = name:match("^%s*(.-)%s*$") or ""
	if name == "" then
		name = "Squad " .. id
	else
		local ok, filtered = pcall(function()
			return TextService:FilterStringAsync(name, player.UserId):GetNonChatStringForBroadcastAsync()
		 end)
		name = ok and filtered or ("Squad " .. id)
	end
	if list[faction][id] then -- filtering yielded; slot may be taken
		id = freeId(faction)
		if not id then
			return
		end
	end
	Squads.leave(player)
	local squad = { Id = id, Name = name, Faction = faction, Leader = player, Members = { player } }
	list[faction][id] = squad
	memberOf[player] = squad
	setAttrs(player)
	Squads.broadcast()
end

function Squads.init()
	Remotes.SquadCreate.OnServerEvent:Connect(Squads.create)
	Remotes.SquadJoin.OnServerEvent:Connect(function(player, id)
		if typeof(id) == "number" then
			Squads.join(player, math.floor(id))
		end
	end)
	Remotes.SquadLeave.OnServerEvent:Connect(Squads.leave)
end

return Squads
