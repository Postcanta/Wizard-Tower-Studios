--!strict
-- Puts a battle into the 3D arena on this client (A10). Owner: A.
-- While the player is in a battle: stands their character on its dais, places the enemy figure on the enemy
-- dais, points the camera from ArenaLayout.Camera, and keeps status looks (shield, burn, freeze, charm, weakness) on whoever has them.
-- Everything here is local presentation. The server decides the battle; nothing here is sent back.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local ArenaBlueprint = require("@game/ReplicatedStorage/Shared/Art/ArenaBlueprint")
local ArenaLayout = require("@game/ReplicatedStorage/Shared/Art/ArenaLayout")
local AssetRegistry = require("@game/ReplicatedStorage/Shared/Art/AssetRegistry")
local BattleRules = require("@game/ReplicatedStorage/Shared/Spells/BattleRules")
local CombatTypes = require("@game/ReplicatedStorage/Shared/CombatTypes")
local EffectPlan = require("@game/ReplicatedStorage/Shared/Art/EffectPlan")
local StatusVisuals = require("./StatusVisuals")

type BattleSnapshot = CombatTypes.BattleSnapshot
type ParticipantPublic = CombatTypes.ParticipantPublic

export type ArenaView = {
	folder: Folder?, -- local-only parts for this battle (enemy figures, auras, effects)
	battleId: string?,
	enemies: { [string]: Model },
	auras: { [string]: Instance }, -- "<participantId>:<StatusKind>"
	snapshot: BattleSnapshot?,
	-- Before the battle: movement settings, and where the character stood (put back after the battle, so a fight
	-- started from the Sentinel Stone in the wood returns the player to the wood; A20).
	saved: { walkSpeed: number, jumpHeight: number, jumpPower: number, pivot: CFrame }?,
	touchControls: boolean?, -- GuiService.TouchControlsEnabled before the battle, put back on leave
}

local ArenaView = {}

-- Height above a slot marker that effects aim at (roughly chest height).
ArenaView.AimHeight = { Players = 3, Enemies = 4 }

-- Finds a Studio-owned asset from its AssetRegistry path, e.g. "ReplicatedStorage/Assets/Vfx/Burn". When it isn't in
-- the place, follows the entry's fallback (A22: a generated enemy figure falls back to its block placeholder).
function ArenaView.findAsset(key: string): Instance?
	local seen: { [string]: boolean } = {}
	local entry = AssetRegistry.get(key)
	while entry and not seen[entry.key] do
		seen[entry.key] = true
		if entry.path then
			local node: Instance? = game
			for name in string.gmatch(entry.path, "[^/]+") do
				node = if node then node:FindFirstChild(name) else nil
			end
			if node then
				return node
			end
		end
		entry = if entry.fallback then AssetRegistry.get(entry.fallback) else nil
	end
	return nil
end

function ArenaView.new(): ArenaView
	return { folder = nil, battleId = nil, enemies = {}, auras = {}, snapshot = nil, saved = nil, touchControls = nil }
end

local function arena(): Instance?
	return Workspace:FindFirstChild("Arena")
end

local function marker(team: string, slot: number): BasePart?
	local root = arena()
	local found = root and root:FindFirstChild(ArenaBlueprint.slotMarkerName(team, slot), true)
	return if found and found:IsA("BasePart") then found else nil
end

local function participant(snapshot: BattleSnapshot?, id: string): ParticipantPublic?
	if snapshot then
		for _, p in snapshot.participants do
			if p.id == id then
				return p
			end
		end
	end
	return nil
end

-- Where effects aimed at this participant should go, or nil if the arena isn't built.
function ArenaView.aimPoint(view: ArenaView, id: string): Vector3?
	local p = participant(view.snapshot, id)
	local m = p and marker(p.team, p.slot)
	if not (p and m) then
		return nil
	end
	return m.Position + Vector3.new(0, ArenaView.AimHeight[p.team] or 3, 0)
end

-- The top of a participant's dais and how high its aim point is above it (A31: status looks sit on the dais).
function ArenaView.groundPoint(view: ArenaView, id: string): (Vector3?, number)
	local p = participant(view.snapshot, id)
	local m = p and marker(p.team, p.slot)
	if not (p and m) then
		return nil, 3
	end
	return m.Position, ArenaView.AimHeight[p.team] or 3
end

-- Where a participant casts from (A29): at their aim point, facing the arena's center (across to the other side).
function ArenaView.castFrame(view: ArenaView, id: string): CFrame?
	local p = participant(view.snapshot, id)
	local m = p and marker(p.team, p.slot)
	if not (p and m) then
		return nil
	end
	local at = m.Position + Vector3.new(0, ArenaView.AimHeight[p.team] or 3, 0)
	local root = arena()
	local center = root and root:FindFirstChild("Center", true)
	local toward = if center and center:IsA("BasePart") then center.Position else at + m.CFrame.LookVector
	local flat = Vector3.new(toward.X, at.Y, toward.Z)
	if (flat - at).Magnitude < 0.1 then
		flat = at + m.CFrame.LookVector
	end
	return CFrame.lookAt(at, flat)
end

-- The player character standing on a participant's dais, if any (A29: the caster's arm follows the rune). The
-- battle snapshot doesn't say which player is which participant, so this looks for whoever stands on the slot.
function ArenaView.characterAt(view: ArenaView, id: string): Model?
	local p = participant(view.snapshot, id)
	local m = p and p.team == "Players" and marker(p.team, p.slot)
	if not m then
		return nil
	end
	for _, player in Players:GetPlayers() do
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			local offset = root.Position - m.Position
			if Vector3.new(offset.X, 0, offset.Z).Magnitude < 2.5 then
				return char
			end
		end
	end
	return nil
end

function ArenaView.enemyModel(view: ArenaView, id: string): Model?
	return view.enemies[id]
end

function ArenaView.effectsFolder(view: ArenaView): Folder?
	return view.folder
end

local function character(): (Model?, Humanoid?, BasePart?)
	local char = Players.LocalPlayer.Character
	local humanoid = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart")
	return char, humanoid, if root and root:IsA("BasePart") then root else nil
end

-- Arena parts hidden on this screen during a battle (found in the first playtest: on wide screens the Battle Gate
-- showed at the edge of the battle view). Only this player's view changes; the prompt is turned off locally too.
ArenaView.HiddenInBattle = { "BattleGate", "BattleGateCrystal" }

local function setHidden(hidden: boolean)
	local root = arena()
	if not root then
		return
	end
	for _, name in ArenaView.HiddenInBattle do
		local part = root:FindFirstChild(name, true)
		if part and part:IsA("BasePart") then
			part.LocalTransparencyModifier = if hidden then 1 else 0
			for _, d in part:GetDescendants() do
				if d:IsA("ProximityPrompt") or d:IsA("Light") then
					d.Enabled = not hidden
				end
			end
		end
	end
end

-- Enemy figures on their daises (local copies of the Studio placeholder), for any enemy that has none yet (P9: also
-- an enemy a boss summons mid-battle, once the screen reaches the round it appeared in).
local function spawnEnemies(view: ArenaView, snapshot: BattleSnapshot)
	for _, p in snapshot.participants do
		if p.team == "Enemies" and not view.enemies[p.id] and view.folder then
			local m = marker(p.team, p.slot)
			-- Each enemy kind has its own figure (G24); the Sentinel's stands in for any that hasn't been built yet.
			local kind = BattleRules.Enemies[p.enemyKind or BattleRules.Enemy.Id]
			local template = (kind and ArenaView.findAsset(kind.Model)) or ArenaView.findAsset("HollowSentinel")
			if m and template and template:IsA("Model") then
				local model = template:Clone()
				model:PivotTo(m.CFrame)
				model.Parent = view.folder
				view.enemies[p.id] = model
			end
		end
	end
end

local function enter(view: ArenaView, snapshot: BattleSnapshot, myId: string?)
	local folder = Instance.new("Folder")
	folder.Name = "ArcaneBattleLocal"
	folder.Parent = Workspace
	view.folder = folder
	view.battleId = snapshot.battleId
	setHidden(true)

	-- Arena ambience (A21): a quiet loop for the battle, once a real sound has been chosen (AssetRegistry). It sits in
	-- the battle's local folder, so it stops when the battle closes.
	local ambience = AssetRegistry.contentId("ArenaAmbience")
	if ambience then
		local sound = Instance.new("Sound")
		sound.Name = "Ambience"
		sound.SoundId = ambience
		sound.Looped = true
		sound.Volume = AssetRegistry.volume("ArenaAmbience")
		sound.Parent = folder
		sound:Play()
	end

	spawnEnemies(view, snapshot)

	-- Stand the player on their dais, facing the enemy, and hold them there.
	local me = myId and participant(snapshot, myId)
	local m = me and marker(me.team, me.slot)
	local char, humanoid, root = character()
	if m and char and humanoid and root then
		local at = m.Position + Vector3.new(0, humanoid.HipHeight + root.Size.Y / 2, 0)
		local center = arena() and (arena() :: Instance):FindFirstChild("Center", true)
		local facing = if center and center:IsA("BasePart") then center.Position else at - m.CFrame.LookVector
		view.saved = {
			walkSpeed = humanoid.WalkSpeed,
			jumpHeight = humanoid.JumpHeight,
			jumpPower = humanoid.JumpPower,
			pivot = char:GetPivot(),
		}
		char:PivotTo(CFrame.lookAt(at, Vector3.new(facing.X, at.Y, facing.Z)))
		humanoid.WalkSpeed = 0
		humanoid.JumpHeight = 0
		humanoid.JumpPower = 0
	end
	-- Phones: hide the thumbstick and jump button while the player is held on the dais (found in the ALL11 phone
	-- test: the thumbstick stayed on screen beside the hand and did nothing).
	view.touchControls = GuiService.TouchControlsEnabled
	GuiService.TouchControlsEnabled = false

	-- Battle camera, relative to the arena's Center.
	local center = arena() and (arena() :: Instance):FindFirstChild("Center", true)
	local camera = Workspace.CurrentCamera
	if center and center:IsA("BasePart") and camera then
		local c = ArenaLayout.Camera
		local from = center.CFrame:PointToWorldSpace(Vector3.new(c.position.x, c.position.y, c.position.z))
		local to = center.CFrame:PointToWorldSpace(Vector3.new(c.lookAt.x, c.lookAt.y, c.lookAt.z))
		camera.CameraType = Enum.CameraType.Scriptable
		camera.CFrame = CFrame.lookAt(from, to)
		camera.FieldOfView = c.fieldOfView
	end
end

local function leave(view: ArenaView)
	if view.folder then
		view.folder:Destroy()
	end
	view.folder = nil
	view.battleId = nil
	view.enemies = {}
	view.auras = {}
	setHidden(false)
	local char, humanoid = character()
	if humanoid and view.saved then
		if char and humanoid.Health > 0 then
			char:PivotTo(view.saved.pivot)
		end
		humanoid.WalkSpeed = view.saved.walkSpeed
		humanoid.JumpHeight = view.saved.jumpHeight
		humanoid.JumpPower = view.saved.jumpPower
	end
	view.saved = nil
	if view.touchControls ~= nil then
		GuiService.TouchControlsEnabled = view.touchControls
	end
	view.touchControls = nil
	local camera = Workspace.CurrentCamera
	if camera then
		camera.CameraType = Enum.CameraType.Custom
		camera.FieldOfView = 70
	end
end

-- Shield bubbles, burn flames and the G29 status looks (A31), lasting as long as the status does.
local function syncAuras(view: ArenaView, snapshot: BattleSnapshot)
	local wanted: { [string]: { id: string, key: string } } = {}
	for _, p in snapshot.participants do
		if p.health > 0 then
			for _, status in p.statuses do
				local key = EffectPlan.auraKey(status)
				if key then
					wanted[`{p.id}:{status.kind}`] = { id = p.id, key = key }
				end
			end
		end
	end
	for name, aura in view.auras do
		if not wanted[name] then
			aura:Destroy()
			view.auras[name] = nil
		end
	end
	for name, want in wanted do
		if view.auras[name] or not view.folder then
			continue
		end
		local aura: Instance? = nil
		if string.sub(want.key, 1, 3) == "Vfx" then
			local template = ArenaView.findAsset(want.key)
			local at = ArenaView.aimPoint(view, want.id)
			if template and template:IsA("BasePart") and at then
				local part = template:Clone()
				part.CFrame = CFrame.new(at)
				for _, d in part:GetDescendants() do
					if d:IsA("ParticleEmitter") then
						d.Enabled = true
					end
				end
				aura = part
			end
		else
			local ground, height = ArenaView.groundPoint(view, want.id)
			aura = if ground then StatusVisuals.aura(want.key, ground, height) else nil
		end
		if aura then
			aura.Parent = view.folder
			view.auras[name] = aura
		end
	end
end

-- Call with every snapshot (and when the hand arrives). `closed` = the battle was cleaned up.
function ArenaView.sync(view: ArenaView, snapshot: BattleSnapshot?, myId: string?, closed: boolean)
	local active = snapshot ~= nil and not closed and snapshot.phase ~= "Cleanup"
	if not active or (snapshot and view.battleId and snapshot.battleId ~= view.battleId) then
		if view.battleId then
			leave(view)
		end
		view.snapshot = nil
		if not active then
			return
		end
	end
	local current = snapshot :: BattleSnapshot
	view.snapshot = current
	if not view.battleId and myId then
		enter(view, current, myId)
	end
	if view.battleId then
		syncAuras(view, current)
	end
end

-- Call every frame with the snapshot as the screen shows it (U23: BattleState.shownSnapshot), so a shield, burn or
-- freeze appears when its spell lands, not when the round's result arrives.
function ArenaView.showStatuses(view: ArenaView, shown: BattleSnapshot?)
	if view.battleId and view.folder and shown and shown.battleId == view.battleId then
		spawnEnemies(view, shown) -- P9: summons
		syncAuras(view, shown)
	end
end

function ArenaView.destroy(view: ArenaView)
	if view.battleId then
		leave(view)
	end
end

return ArenaView
