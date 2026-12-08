--[[
	Gunplay server entry point. Wires the modules together and owns the
	deploy / team / role flow and character lifecycle.
]]

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")

local Gunplay = RS:WaitForChild("Gunplay")
local Config = require(Gunplay.Config)
local Kits = require(Gunplay.Kits)
local Remotes = Gunplay.Remotes

local Loadout = require(script.Parent.Loadout)
local Combat = require(script.Parent.Combat)
local Medical = require(script.Parent.Medical)
local Targets = require(script.Parent.Targets)
local Emplacements = require(script.Parent.Emplacements)
local Squads = require(script.Parent.Squads)
local Stance = require(script.Parent.Stance)
local Aim = require(script.Parent.Aim)
local Spawns = require(script.Parent.Spawns)

-- make sure the world folders exist
local worldFolder = workspace:FindFirstChild("Gunplay") or Instance.new("Folder")
worldFolder.Name = "Gunplay"
worldFolder.Parent = workspace
for _, name in ipairs({ "Targets", "Emplacements", "Spawns" }) do
	if not worldFolder:FindFirstChild(name) then
		local f = Instance.new("Folder")
		f.Name = name
		f.Parent = worldFolder
	end
end

Combat.Loadout = Loadout
Combat.Medical = Medical
Combat.Emplacements = Emplacements
Medical.Loadout = Loadout
Medical.Targets = Targets
Medical.Emplacements = Emplacements
Emplacements.Loadout = Loadout
Squads.Loadout = Loadout
Aim.Loadout = Loadout
Aim.Emplacements = Emplacements
Aim.Stance = Stance

Players.CharacterAutoLoads = false
Loadout.setupTeams()
Combat.init()
Medical.init()
Targets.init()
Emplacements.init()
Squads.init()
Stance.init()
Aim.init()
Spawns.init()

local function notify(player, text)
	Remotes.Notify:FireClient(player, text)
end

---------------------------------------------------------------- uniforms
local baseLook = {}

local function uniform(player: Player, faction: string)
	local base = baseLook[player]
	if not base then
		base = { Face = 0, Hair = "", Head = Color3.fromRGB(234, 184, 146) }
		if player.UserId > 0 then
			local ok, d = pcall(function()
				return Players:GetHumanoidDescriptionFromUserId(player.UserId)
			end)
			if ok and d then
				base = { Face = d.Face, Hair = d.HairAccessory, Head = d.HeadColor }
			end
		end
		baseLook[player] = base
	end
	local fac = Config.Factions[faction]
	-- standard body and scale for everyone so hitboxes are fair
	local desc = Instance.new("HumanoidDescription")
	desc.Face = base.Face
	desc.HairAccessory = base.Hair
	desc.HeadColor = base.Head
	desc.TorsoColor = fac.Torso
	desc.LeftArmColor = fac.Torso
	desc.RightArmColor = fac.Torso
	desc.LeftLegColor = fac.Cuff
	desc.RightLegColor = fac.Cuff
	return desc
end

-- spawns: see the Spawns module (live list: main bases, HABs, rally points)

local function setupCharacter(player: Player, char: Model)
	local st = Loadout.get(player)
	local hum = char:WaitForChild("Humanoid") :: Humanoid
	hum.MaxHealth = Config.Health.Max
	hum.Health = Config.Health.Max
	hum.WalkSpeed = Config.Movement.Walk
	char:SetAttribute("Faction", st.Faction)
	char:SetAttribute("Downed", false)
	local ws = st.Weapons[st.Equipped]
	char:SetAttribute("Weapon", ws and ws.Id or "")
	Stance.setupCharacter(char) -- server-owned stance + hitboxes
	hum.Died:Connect(function()
		st.DiedAt = os.clock()
		if st.Mounted then
			Emplacements.leave(player)
		end
		char:SetAttribute("Weapon", "")
		Squads.broadcast()
	end)
end

local spawning = {}

local function deploy(player: Player, spawnId)
	if spawning[player] then
		return
	end
	if spawnId ~= nil and typeof(spawnId) ~= "string" then
		return
	end
	local st = Loadout.get(player)
	if not st.Faction or not st.Kit then
		return notify(player, "Pick a team and a role first")
	end
	if not Squads.canTake(player, st.Kit) then
		Loadout.setKit(player, Kits.find(st.Faction, "Rifleman"))
	end
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local now = os.clock()
	if hum and hum.Health > 0 then
		if char:GetAttribute("Downed") then
			return notify(player, "You can't redeploy while incapacitated. Give up first.")
		end
		if now - st.LastKitChange < 2 then
			return
		end
	elseif now - st.DiedAt < Config.Health.RespawnDelay then
		return notify(player, string.format("Respawn in %d s", math.ceil(Config.Health.RespawnDelay - (now - st.DiedAt))))
	end
	local spawnAt, why = Spawns.check(player, spawnId)
	if not spawnAt then
		Remotes.SpawnList:FireClient(player, nil) -- nudge the client to ask for a fresh list
		return notify(player, why or "No spawn point for your team")
	end
	spawning[player] = true
	st.LastKitChange = now
	if st.Mounted then
		Emplacements.leave(player)
	end
	Loadout.giveKit(player)
	task.spawn(function()
		local ok, err = pcall(function()
			player:LoadCharacterWithHumanoidDescription(uniform(player, st.Faction))
		end)
		spawning[player] = nil
		if not ok then
			warn("[Gunplay] spawn failed:", err)
			return
		end
		local newChar = player.Character
		if not newChar then
			return
		end
		setupCharacter(player, newChar)
		-- land on the spawn as it is now (it may have moved or gone while loading)
		local still = Spawns.get(spawnAt.Id) or Spawns.check(player, nil)
		if still then
			newChar:PivotTo(Spawns.landing(still))
		end
		Loadout.sync(player)
		Squads.broadcast()
	end)
end

---------------------------------------------------------------- remotes
Remotes.TeamSelect.OnServerEvent:Connect(function(player, faction)
	if typeof(faction) ~= "string" or not Config.Factions[faction] then
		return
	end
	local st = Loadout.get(player)
	if st.Faction == faction then
		return
	end
	-- team balance: no more than 2 players ahead of the other side
	local counts = { A = 0, B = 0 }
	for _, p in ipairs(Players:GetPlayers()) do
		local f = p:GetAttribute("Faction")
		if f and p ~= player then
			counts[f] += 1
		end
	end
	local other = faction == "A" and "B" or "A"
	if counts[faction] + 1 > counts[other] + 2 then
		return notify(player, "That team is full. Teams must stay balanced.")
	end
	Squads.leave(player)
	if st.Mounted then
		Emplacements.leave(player)
	end
	Loadout.setFaction(player, faction)
	if player.Character then
		player.Character:Destroy()
		player.Character = nil
	end
	st.DiedAt = 0
	Loadout.sync(player)
	Squads.broadcast()
end)

Remotes.RoleSelect.OnServerEvent:Connect(function(player, kitId)
	local st = Loadout.get(player)
	if typeof(kitId) ~= "string" or not st.Faction then
		return
	end
	local kit = Kits.find(st.Faction, kitId)
	if not kit then
		return
	end
	local ok, reason = Squads.canTake(player, kit)
	if not ok then
		return notify(player, reason or "Role unavailable")
	end
	Loadout.setKit(player, kit)
	Loadout.sync(player)
	Squads.broadcast()
end)

Remotes.WeaponSelect.OnServerEvent:Connect(Loadout.chooseWeapon)

Remotes.Deploy.OnServerEvent:Connect(deploy)

Remotes.Equip.OnServerEvent:Connect(function(player, slot)
	if typeof(slot) == "number" then
		Loadout.equip(player, math.floor(slot))
	end
end)

Remotes.Reload.OnServerEvent:Connect(function(player, kind)
	local st = Loadout.get(player)
	local char = player.Character
	if not char or char:GetAttribute("Downed") then
		return
	end
	if st.Mounted then
		Emplacements.reload(player)
	elseif kind == "GL" then
		Loadout.reloadLauncher(player)
	else
		Loadout.reload(player)
	end
end)

-- Remotes.Stance is handled by the Stance module (server-owned stance and hitboxes)

-- Remotes.Look (aim) is handled by the Aim module (see AimNet)

---------------------------------------------------------------- players
Players.PlayerAdded:Connect(function(player)
	Loadout.get(player)
	player:SetAttribute("Squad", 0)
	Remotes.SquadState:FireClient(player, Squads.snapshot())
end)
for _, player in ipairs(Players:GetPlayers()) do
	Loadout.get(player)
	player:SetAttribute("Squad", 0)
end

Players.PlayerRemoving:Connect(function(player)
	local st = Loadout.State[player]
	if st and st.Mounted then
		Emplacements.leave(player)
	end
	Squads.leave(player)
	Loadout.State[player] = nil
	baseLook[player] = nil
	spawning[player] = nil
end)
