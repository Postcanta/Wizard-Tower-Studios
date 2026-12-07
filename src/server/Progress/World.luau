--!strict
-- World hooks for quests (T20). Owner: T. Turns Studio-built world objects into ProgressHub events:
--   * NPCs: a ProximityPrompt tagged ProgressTypes.World.NpcTag with a NpcId attribute. Using it is "talking".
--     The prompt's MaxActivationDistance is the proximity check, and the player comes from the Triggered event.
--   * Zones: BaseParts tagged ProgressTypes.World.ZoneTag with a ZoneId attribute. Every ZoneCheckSeconds the
--     server checks which zone box each character's root is inside. Positions are the server's, not the client's
--     word (a client can still walk its own character, as in any Roblox game).
-- The objects themselves are A20's (built in Studio, kept in the place); ids come from QuestConfig.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local ProgressHub = require("./ProgressHub")
local ProgressTypes = require("@game/ReplicatedStorage/Shared/ProgressTypes")
local QuestConfig = require("@game/ReplicatedStorage/Shared/Progression/QuestConfig")

local World = {}

World.ZoneCheckSeconds = 0.5

local WORLD = ProgressTypes.World

local function inside(part: BasePart, point: Vector3): boolean
	local local_ = part.CFrame:PointToObjectSpace(point)
	local half = part.Size / 2
	return math.abs(local_.X) <= half.X and math.abs(local_.Y) <= half.Y and math.abs(local_.Z) <= half.Z
end

local function watchNpc(progress: ProgressHub.Hub, instance: Instance)
	if not instance:IsA("ProximityPrompt") then
		warn(`[ArcaneAcademy] {instance:GetFullName()} is tagged {WORLD.NpcTag} but is not a ProximityPrompt`)
		return
	end
	local npcId = instance:GetAttribute(WORLD.NpcAttribute)
	if type(npcId) ~= "string" or not QuestConfig.npc(npcId) then
		warn(`[ArcaneAcademy] {instance:GetFullName()} has no known {WORLD.NpcAttribute} ({tostring(npcId)})`)
	end
	instance.Triggered:Connect(function(player: Player)
		local id = instance:GetAttribute(WORLD.NpcAttribute)
		if type(id) == "string" then
			ProgressHub.talkTo(progress, player :: any, id)
		end
	end)
end

local function zoneAt(zones: { Instance }, point: Vector3): string?
	for _, zone in zones do
		if zone:IsA("BasePart") then
			local id = zone:GetAttribute(WORLD.ZoneAttribute)
			if type(id) == "string" and inside(zone, point) then
				return id
			end
		end
	end
	return nil
end

function World.start(progress: ProgressHub.Hub)
	for _, instance in CollectionService:GetTagged(WORLD.NpcTag) do
		watchNpc(progress, instance)
	end
	CollectionService:GetInstanceAddedSignal(WORLD.NpcTag):Connect(function(instance)
		watchNpc(progress, instance)
	end)

	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt: number)
		elapsed += dt
		if elapsed < World.ZoneCheckSeconds then
			return
		end
		elapsed = 0
		local zones = CollectionService:GetTagged(WORLD.ZoneTag)
		for _, player in Players:GetPlayers() do
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			local zone = if root and root:IsA("BasePart") then zoneAt(zones, root.Position) else nil
			ProgressHub.setZone(progress, player :: any, zone)
		end
	end)
end

return table.freeze(World)
