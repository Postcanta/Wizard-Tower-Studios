--!strict
-- Combat server entry point (T11). Owner: T. Wires BattleHub and Lobby to Roblox: creates the RemoteEvents,
-- listens to players and battle start points, and ticks battles every heartbeat.
--
-- Battle start points are Studio-owned: any ProximityPrompt tagged "ArcaneBattleStart" (CollectionService),
-- placed by A10 in the arena. Players who trigger one within a few seconds of each other battle together.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local BattleHub = require("./Combat/BattleHub")
local BattleRules = require("@game/ReplicatedStorage/Shared/Spells/BattleRules")
local CombatRules = require("./Gameplay/CombatRules")
local CombatTypes = require("@game/ReplicatedStorage/Shared/CombatTypes")
local Lobby = require("./Combat/Lobby")

local START_TAG = "ArcaneBattleStart"

-- RemoteEvents live in ReplicatedStorage.Remotes, made at runtime so Rojo never owns them.
local remotesFolder = ReplicatedStorage:FindFirstChild("Remotes") or Instance.new("Folder")
remotesFolder.Name = "Remotes"
local remotes: { [string]: RemoteEvent } = {}
for _, name in CombatTypes.Remotes do
	local remote = remotesFolder:FindFirstChild(name)
	if not (remote and remote:IsA("RemoteEvent")) then
		remote = Instance.new("RemoteEvent")
		remote.Name = name
		remote.Parent = remotesFolder
	end
	remotes[name] = remote :: RemoteEvent
end
remotesFolder.Parent = ReplicatedStorage

local random = Random.new()
local function clock(): number
	return workspace:GetServerTimeNow()
end

local hub = BattleHub.new({
	net = {
		fire = function(player, remoteName, payload)
			remotes[remoteName]:FireClient(player :: any, payload)
		end,
	},
	clock = clock,
	rng = function(min: number, max: number): number
		return random:NextInteger(min, max)
	end,
	makeRules = CombatRules.new,
	enemy = { id = "E1", displayName = BattleRules.Enemy.DisplayName },
})

local lobby = Lobby.new(function(group)
	local ready = {}
	for _, player in group do
		local instance = player :: any
		if instance.Parent == Players and not BattleHub.isBusy(hub, player) then
			table.insert(ready, player)
		end
	end
	if #ready > 0 then
		local battle, err = BattleHub.startBattle(hub, ready)
		if not battle then
			warn(`[ArcaneAcademy] could not start battle: {err}`)
		end
	end
end)

remotes[CombatTypes.Remotes.Request].OnServerEvent:Connect(function(player: Player, payload: unknown)
	BattleHub.onRequest(hub, player :: any, payload)
end)

local function watchStartPoint(instance: Instance)
	if not instance:IsA("ProximityPrompt") then
		warn(`[ArcaneAcademy] {instance:GetFullName()} is tagged {START_TAG} but is not a ProximityPrompt`)
		return
	end
	instance.Triggered:Connect(function(player: Player)
		local ref = player :: any
		if not BattleHub.isBusy(hub, ref) then
			Lobby.join(lobby, ref, clock())
		end
	end)
end
for _, instance in CollectionService:GetTagged(START_TAG) do
	watchStartPoint(instance)
end
CollectionService:GetInstanceAddedSignal(START_TAG):Connect(watchStartPoint)

Players.PlayerAdded:Connect(function(player: Player)
	BattleHub.onPlayerAdded(hub, player :: any)
end)
Players.PlayerRemoving:Connect(function(player: Player)
	Lobby.leave(lobby, player :: any)
	BattleHub.onPlayerRemoving(hub, player :: any)
end)

RunService.Heartbeat:Connect(function()
	BattleHub.tick(hub)
	Lobby.tick(lobby, clock())
end)

game:BindToClose(function()
	BattleHub.shutdown(hub)
end)

print(`[ArcaneAcademy] combat server ready, protocol v{CombatTypes.ProtocolVersion}`)
