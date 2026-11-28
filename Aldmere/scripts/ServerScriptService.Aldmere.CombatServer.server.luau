-- Registers player characters with CombatService and validates their combat input.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Aldmere")
local Data = require(Shared.Weapons)
local CombatService = require(script.Parent.CombatService)
local MountService = require(script.Parent.MountService)
require(script.Parent.BattleService) -- test battles: War Banners, armies, orders (stage 2)
local Remote: RemoteEvent = Shared.Remotes.Combat

local function onCharacter(player: Player, character: Model)
	-- Until the campaign/loadout systems exist, everyone gets the test kit.
	CombatService.Register(character, { player = player, loadout = Data.Loadouts.Test, armor = Data.ArmorSets.Test })
end

local function onPlayer(player: Player)
	player.CharacterAdded:Connect(function(character)
		onCharacter(player, character)
	end)
	if player.Character then
		onCharacter(player, player.Character)
	end
end

Players.PlayerAdded:Connect(onPlayer)
for _, p in Players:GetPlayers() do
	task.spawn(onPlayer, p)
end

-- Simple per-player rate limit so a spammed remote can't flood the state machine.
local lastAction: { [Player]: number } = {}
Players.PlayerRemoving:Connect(function(p)
	lastAction[p] = nil
end)

-- Studio-only test hook: lets tooling drive any combatant, e.g.
-- ServerStorage.CombatDebug:Invoke("Axeman", "Ready", "Overhead")
if game:GetService("RunService"):IsStudio() then
	local hook = Instance.new("BindableFunction")
	hook.Name = "CombatDebug"
	hook.OnInvoke = function(name: string, verb: string, arg: any)
		for model, c in CombatService.All() do
			if model.Name == name then
				if verb == "Loadout" then
					c.loadout = Data.Loadouts[arg]
					CombatService.Equip(c, 1)
				elseif verb == "Place" then
					c.root.CFrame = arg
				elseif verb == "State" then
					return c.state, c.dir, c.humanoid.Health
				elseif verb == "Mount" then
					return MountService.Mount(c, arg, true) -- arg: horse name
				elseif verb == "Dismount" or verb == "Drive" or verb == "Aim" then
					(MountService :: any)[verb](c, arg)
				elseif verb == "Rear" then
					MountService.Rear(arg)
				elseif (CombatService :: any)[verb] then
					(CombatService :: any)[verb](c, arg)
				end
				return true
			end
		end
		return false
	end
	hook.Parent = game:GetService("ServerStorage")
end

Remote.OnServerEvent:Connect(function(player, action, arg)
	if typeof(action) ~= "string" then
		return
	end
	-- Releases and unblocks are never dropped, or a player could get stuck winding up or blocking. Aim (the mounted
	-- rider's look, 10x a second) neither counts nor gets dropped, so it can't swallow a click.
	if action ~= "Release" and action ~= "Unblock" and action ~= "Aim" then
		local t = os.clock()
		if lastAction[player] and t - lastAction[player] < 0.03 then
			return
		end
		lastAction[player] = t
	end
	local c = CombatService.Get(player.Character)
	if not c then
		return
	end
	if action == "Ready" and typeof(arg) == "string" then
		CombatService.Ready(c, arg)
	elseif action == "Release" then
		-- ranged: arg is the world point under the crosshair (the server checks it against the facing)
		CombatService.Release(c, if typeof(arg) == "Vector3" then arg else nil)
	elseif action == "Kick" then
		CombatService.Kick(c)
	elseif action == "Couch" then
		CombatService.Couch(c)
	elseif action == "Dismount" then
		MountService.Dismount(c)
	elseif action == "Aim" and typeof(arg) == "Vector3" then
		MountService.Aim(c, arg)
	elseif action == "Cancel" then
		CombatService.Cancel(c)
	elseif action == "Reload" then
		CombatService.Reload(c)
	elseif action == "Block" and typeof(arg) == "string" then
		CombatService.Block(c, arg)
	elseif action == "Unblock" then
		CombatService.Unblock(c)
	elseif action == "Equip" and typeof(arg) == "number" then
		CombatService.Equip(c, math.floor(arg))
	end
end)
