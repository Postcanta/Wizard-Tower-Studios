--!strict
-- Combat server entry point (T11). Owner: T. Wires BattleHub and Lobby to Roblox: creates the RemoteEvents,
-- listens to players and battle start points, and ticks battles every heartbeat.
--
-- Battle start points are Studio-owned: any ProximityPrompt tagged "ArcaneBattleStart" (CollectionService),
-- placed by A10 in the arena and A20 in the world. Its prompt's EncounterId attribute picks the fight (G24; none: the
-- Hollow Sentinel). Players who trigger the same start point within a few seconds of each other battle together.
-- P12: a battle is fought in the free dueling circle nearest its start point (DuelCircles), in the open world:
-- players nearby watch it, and anyone who walks into the circle joins it at the next round while a seal is free.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local BattleHub = require("./Combat/BattleHub")
local BattleRules = require("@game/ReplicatedStorage/Shared/Spells/BattleRules")
local CombatRules = require("./Gameplay/CombatRules")
local CombatTypes = require("@game/ReplicatedStorage/Shared/CombatTypes")
local GuideConfig = require("@game/ReplicatedStorage/Shared/Progression/GuideConfig")
local DuelCircles = require("@game/ReplicatedStorage/Shared/Art/DuelCircles")
local Lobby = require("./Combat/Lobby")
local PlayerData = require("./Data/PlayerData")
local ProgressHub = require("./Progress/ProgressHub")
local World = require("./Progress/World")
local ProgressTypes = require("@game/ReplicatedStorage/Shared/ProgressTypes")

local START_TAG = "ArcaneBattleStart"

-- RemoteEvents live in ReplicatedStorage.Remotes, made at runtime so Rojo never owns them.
local remotesFolder = ReplicatedStorage:FindFirstChild("Remotes") or Instance.new("Folder")
remotesFolder.Name = "Remotes"
local remotes: { [string]: RemoteEvent } = {}
local remoteNames = table.clone(CombatTypes.Remotes) :: { [string]: string }
for key, name in ProgressTypes.Remotes do
	remoteNames[`Progress{key}`] = name
end
for _, name in remoteNames do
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

-- Player progress (T20): profiles come from PlayerData (G20); rewards and requests go through ProgressHub.
local progress = ProgressHub.new({
	net = {
		fire = function(player, remoteName, payload)
			remotes[remoteName]:FireClient(player :: any, payload)
		end,
	},
	getProfile = function(player)
		local session = PlayerData.get(player :: any)
		return if session and not session.lost then session.data else nil
	end,
	roll = function(): number
		return random:NextNumber()
	end,
	clock = clock,
	-- P10c: the guide on any save, in Studio only (GuideConfig.PreviewAttribute), for playtests.
	guidePreview = function(): boolean
		return RunService:IsStudio()
			and game:GetService("ServerScriptService"):GetAttribute(GuideConfig.PreviewAttribute) == true
	end,
})
World.start(progress) -- NPC prompts and zones (QuestConfig ids on Studio-built objects)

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
	-- G42: initiative order behind a development flag, in Studio only (BattleRules.Initiative.DevAttribute).
	initiative = function(): boolean?
		if
			RunService:IsStudio()
			and game:GetService("ServerScriptService"):GetAttribute(BattleRules.Initiative.DevAttribute) == true
		then
			return true
		end
		return nil
	end,
	-- P17: the wand behind a development flag, in Studio only (BattleRules.Wand.DevAttribute).
	wand = function(): boolean?
		if
			RunService:IsStudio()
			and game:GetService("ServerScriptService"):GetAttribute(BattleRules.Wand.DevAttribute) == true
		then
			return true
		end
		return nil
	end,
	-- P15: finite decks behind a development flag, in Studio only (BattleRules.FiniteDeck.DevAttribute).
	finiteDeck = function(): boolean?
		if
			RunService:IsStudio()
			and game:GetService("ServerScriptService"):GetAttribute(BattleRules.FiniteDeck.DevAttribute) == true
		then
			return true
		end
		return nil
	end,
	enemy = { id = "E1", displayName = BattleRules.Enemy.DisplayName },
	enemyKind = BattleRules.Enemy.Id,
	loadoutFor = function(player)
		return ProgressHub.loadout(progress, player)
	end,
	onFinished = function(player, won, enemyKind, fightId)
		ProgressHub.battleFinished(progress, player, won, enemyKind, fightId)
	end,
})

-- One lobby per start point (G24; P12: was per encounter, but two start points share the Sentinel's): friends who use
-- it within a few seconds fight together, in the free circle nearest it.
local ENCOUNTER_ATTRIBUTE = "EncounterId" -- ArenaBlueprint.EncounterAttribute; none: BattleRules.DefaultEncounter
local lobbies: { [Instance]: Lobby.Lobby } = {}

local function startAt(where: Vector3, encounterId: string, group: { any })
	local ready = {}
	for _, player in group do
		local instance = player :: any
		if instance.Parent == Players and not BattleHub.isBusy(hub, player) then
			table.insert(ready, player)
		end
	end
	if #ready == 0 then
		return
	end
	-- P10c: a new player's first solo fight here is the guided battle (GuideConfig). P12: nobody walks into that one.
	local solo = #ready == 1 and ProgressHub.needsGuide(progress, ready[1])
	local chosen = GuideConfig.encounterFor(encounterId, #ready, solo)
	for _, circle in DuelCircles.nearest({ x = where.X, y = where.Y, z = where.Z }) do
		if not BattleHub.battleIn(hub, circle.id) then
			local battle, err = BattleHub.startBattle(hub, ready, chosen, {
				circleId = circle.id,
				joinable = chosen == encounterId,
			})
			if not battle then
				warn(`[ArcaneAcademy] could not start battle: {err}`)
			end
			return
		end
	end
	warn("[ArcaneAcademy] every dueling circle is in use; the fight didn't start") -- P12: they can join one instead
end

remotes[CombatTypes.Remotes.Request].OnServerEvent:Connect(function(player: Player, payload: unknown)
	BattleHub.onRequest(hub, player :: any, payload)
end)
remotes[ProgressTypes.Remotes.Request].OnServerEvent:Connect(function(player: Player, payload: unknown)
	ProgressHub.onRequest(progress, player :: any, payload)
end)
PlayerData.onLoaded(function(player)
	ProgressHub.loaded(progress, player :: any) -- sends their view, after any catch-up rewards (G28)
end)

local function watchStartPoint(instance: Instance)
	if not instance:IsA("ProximityPrompt") then
		warn(`[ArcaneAcademy] {instance:GetFullName()} is tagged {START_TAG} but is not a ProximityPrompt`)
		return
	end
	local function encounter(): string
		local id = instance:GetAttribute(ENCOUNTER_ATTRIBUTE)
		return if type(id) == "string" and BattleRules.Encounters[id] then id else BattleRules.DefaultEncounter
	end
	local id = instance:GetAttribute(ENCOUNTER_ATTRIBUTE)
	if id ~= nil and not (type(id) == "string" and BattleRules.Encounters[id]) then
		warn(`[ArcaneAcademy] {instance:GetFullName()} has an unknown {ENCOUNTER_ATTRIBUTE} ({tostring(id)})`)
	end
	local function where(): Vector3
		local parent = instance.Parent
		if parent and parent:IsA("BasePart") then
			return parent.Position
		elseif parent and parent:IsA("Attachment") then
			return parent.WorldPosition
		end
		return Vector3.zero
	end
	local lobby = Lobby.new(function(group)
		startAt(where(), encounter(), group)
	end)
	lobbies[instance] = lobby
	instance.Triggered:Connect(function(player: Player)
		local ref = player :: any
		if not BattleHub.isBusy(hub, ref) then
			for _, other in lobbies do
				if other ~= lobby then
					Lobby.leave(other, ref) -- waiting at one start point at a time
				end
			end
			Lobby.join(lobby, ref, clock())
		end
	end)
	instance.Destroying:Connect(function()
		lobbies[instance] = nil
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
	for _, lobby in lobbies do
		Lobby.leave(lobby, player :: any)
	end
	BattleHub.onPlayerRemoving(hub, player :: any)
	ProgressHub.forget(progress, player :: any)
end)

-- P12: who stands where, five times a second: a player inside a circle with a battle in it joins it (the server
-- decides: seat, capacity, phase, eligibility); players near a battle watch it. Only a living character counts.
local SCAN_SECONDS = 0.2
local scanAt = 0
local function scan()
	for _, player in Players:GetPlayers() do
		local ref = player :: any
		local char = player.Character
		local humanoid = char and char:FindFirstChildOfClass("Humanoid")
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
			local at =
				{ x = root.Position.X, y = root.Position.Y - humanoid.HipHeight - root.Size.Y / 2, z = root.Position.Z }
			local watching, best = nil, math.huge
			for _, circle in DuelCircles.All do
				local battle = BattleHub.battleIn(hub, circle.id)
				if battle then
					if DuelCircles.inside(circle, at) and not BattleHub.isBusy(hub, ref) then
						BattleHub.tryJoin(hub, ref, circle.id)
					end
					local across = DuelCircles.offset(circle, at)
					local current = hub.spectators[player.UserId]
					local radius = if current and current.battle == battle
						then DuelCircles.SpectateLeaveRadius
						else DuelCircles.SpectateRadius
					if across <= radius and across < best then
						watching, best = battle, across
					end
				end
			end
			BattleHub.setSpectating(hub, ref, watching)
		else
			BattleHub.setSpectating(hub, ref, nil)
		end
	end
end

RunService.Heartbeat:Connect(function()
	BattleHub.tick(hub)
	for _, lobby in lobbies do
		Lobby.tick(lobby, clock())
	end
	local t = os.clock()
	if t >= scanAt then
		scanAt = t + SCAN_SECONDS
		scan()
	end
end)

game:BindToClose(function()
	BattleHub.shutdown(hub)
end)

print(`[ArcaneAcademy] combat server ready, protocol v{CombatTypes.ProtocolVersion}`)
