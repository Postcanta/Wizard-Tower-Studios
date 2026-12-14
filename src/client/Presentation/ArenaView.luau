--!strict
-- Puts a battle into the 3D arena on this client (A10). Owner: A.
-- While the player is in a battle: stands their character on its dais, places the enemy figure on the enemy
-- dais, and keeps status looks (shield, burn, freeze, charm, weakness) on whoever has them. P8e: the camera is
-- BattleCamera's (it reads the arena from here: slot markers, figures, the effects folder).
-- Everything here is local presentation. The server decides the battle; nothing here is sent back.
-- P12: battles are fought in any of the world's dueling circles (DuelCircles): the snapshot's circleId says which.
-- A spectator view (a battle this player only watches) shows its enemies and effects but never moves this player's
-- character, camera or controls. A player who walked in waits on the seal they hold until they are in.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local ArenaBlueprint = require("@game/ReplicatedStorage/Shared/Art/ArenaBlueprint")
local ArenaLayout = require("@game/ReplicatedStorage/Shared/Art/ArenaLayout")
local AssetRegistry = require("@game/ReplicatedStorage/Shared/Art/AssetRegistry")
local BattleRules = require("@game/ReplicatedStorage/Shared/Spells/BattleRules")
local CombatTypes = require("@game/ReplicatedStorage/Shared/CombatTypes")
local DuelCircles = require("@game/ReplicatedStorage/Shared/Art/DuelCircles")

type BattleSnapshot = CombatTypes.BattleSnapshot
type ParticipantPublic = CombatTypes.ParticipantPublic

export type ArenaView = {
	folder: Folder?, -- local-only parts for this battle (enemy figures, auras, effects)
	battleId: string?,
	enemies: { [string]: Model },
	snapshot: BattleSnapshot?,
	-- Before the battle: movement settings, and where the character stood (put back after the battle, so a fight
	-- started from the Sentinel Stone in the wood returns the player to the wood; A20).
	saved: { walkSpeed: number, jumpHeight: number, jumpPower: number, pivot: CFrame }?,
	touchControls: boolean?, -- GuiService.TouchControlsEnabled before the battle, put back on leave
	myId: string?, -- this player's participant id in the battle
	placed: Model?, -- P10d: the character last stood on its dais (a respawned one is placed again)
	tryAt: number, -- P10d: when placing may next be tried (it waits for the character and the slot marker)
	circleId: string?, -- P12: the circle of the battle shown (nil: the Battle Gate's)
	spectator: boolean, -- P12: only watching: nothing here touches this player's character or controls
	joinSlot: number?, -- P12: the seal this player holds while waiting to join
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

function ArenaView.new(spectator: boolean?): ArenaView
	return {
		spectator = spectator == true,
		circleId = nil,
		joinSlot = nil,
		folder = nil,
		battleId = nil,
		enemies = {},
		snapshot = nil,
		saved = nil,
		touchControls = nil,
		myId = nil,
		placed = nil,
		tryAt = 0,
	}
end

-- P12: each circle's markers (Center and a Slot_ part per seal). The Battle Gate's are the arena's Studio parts; the
-- others are laid by this client from DuelCircles (invisible, anchored, not hit by anything), once.
local circleRoots: { [string]: Instance } = {}
function ArenaView.circleRoot(circleId: string?): Instance?
	local id = circleId or "Arena"
	if id == "Arena" then
		local built = Workspace:FindFirstChild("Arena")
		if built then
			return built
		end
	end
	local root = circleRoots[id]
	if root and root.Parent then
		return root
	end
	local circle = DuelCircles.ById[id]
	if not circle then
		return nil
	end
	local folder = Instance.new("Folder")
	folder.Name = `ArcaneCircle_{id}`
	local turn = CFrame.Angles(0, math.rad(circle.yaw), 0)
	local function markerPart(name: string, offset: DuelCircles.Vec)
		local w = DuelCircles.toWorld(circle, offset)
		local part = Instance.new("Part")
		part.Name = name
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.Transparency = 1
		part.Size = Vector3.new(1, 0.2, 1)
		part.CFrame = CFrame.new(w.x, w.y, w.z) * turn
		part.Parent = folder
	end
	markerPart("Center", { x = 0, y = 0, z = 0 })
	for _, seal in ArenaLayout.Seals do
		markerPart(ArenaBlueprint.slotMarkerName(seal.team, seal.slot), seal.position)
	end
	folder.Parent = Workspace
	circleRoots[id] = folder
	return folder
end

local function arenaOf(circleId: string?): Instance?
	return ArenaView.circleRoot(circleId)
end

local function markerIn(circleId: string?, team: string, slot: number): BasePart?
	local root = arenaOf(circleId)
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

-- P8e: the top of a dais by its slot (filled or not), and the arena's Center marker, for the battle camera.
function ArenaView.slotGround(team: string, slot: number, view: ArenaView?): Vector3?
	local m = markerIn(view and view.circleId, team, slot)
	return if m then m.Position else nil
end

function ArenaView.center(view: ArenaView?): BasePart?
	local root = arenaOf(view and view.circleId)
	local center = root and root:FindFirstChild("Center", true)
	return if center and center:IsA("BasePart") then center else nil
end

-- Where effects aimed at this participant should go, or nil if the arena isn't built.
function ArenaView.aimPoint(view: ArenaView, id: string): Vector3?
	local p = participant(view.snapshot, id)
	local m = p and markerIn(view.circleId, p.team, p.slot)
	if not (p and m) then
		return nil
	end
	return m.Position + Vector3.new(0, ArenaView.AimHeight[p.team] or 3, 0)
end

-- The top of a participant's dais and how high its aim point is above it (A31: status looks sit on the dais).
function ArenaView.groundPoint(view: ArenaView, id: string): (Vector3?, number)
	local p = participant(view.snapshot, id)
	local m = p and markerIn(view.circleId, p.team, p.slot)
	if not (p and m) then
		return nil, 3
	end
	return m.Position, ArenaView.AimHeight[p.team] or 3
end

-- Where a participant casts from (A29): at their aim point, facing the arena's center (across to the other side).
function ArenaView.castFrame(view: ArenaView, id: string): CFrame?
	local p = participant(view.snapshot, id)
	local m = p and markerIn(view.circleId, p.team, p.slot)
	if not (p and m) then
		return nil
	end
	local at = m.Position + Vector3.new(0, ArenaView.AimHeight[p.team] or 3, 0)
	local root = arenaOf(view.circleId)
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
	local m = p and p.team == "Players" and markerIn(view.circleId, p.team, p.slot)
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
	local root = Workspace:FindFirstChild("Arena") -- the Battle Gate stands by the arena's circle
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
			local m = markerIn(view.circleId, p.team, p.slot)
			-- Each enemy kind has its own figure (G24); the Sentinel's stands in for any that hasn't been built yet.
			local kind = BattleRules.Enemies[p.enemyKind or BattleRules.Enemy.Id]
			local template = (kind and ArenaView.findAsset(kind.Model)) or ArenaView.findAsset("HollowSentinel")
			if m and template and template:IsA("Model") then
				local model = template:Clone()
				model:PivotTo(m.CFrame)
				-- P10e (external playtest: the Sentinel and Thornlings had their backs to the players): a figure
				-- faces where its Body looks; turn it round if that points away from the players' side.
				local body = model:FindFirstChild("Body", true)
				if body and body:IsA("BasePart") and body.CFrame.LookVector:Dot(m.CFrame.LookVector) < 0 then
					model:PivotTo(m.CFrame * CFrame.Angles(0, math.pi, 0))
				end
				model.Parent = view.folder
				view.enemies[p.id] = model
			end
		end
	end
end

-- Stand the player on their dais, facing the enemy, and hold them there. P10d (found in the external playtest: a
-- player who reset mid-battle stood back at the academy, and one boss fight never moved its player at all): placing
-- waits for a living character and the slot marker, and a respawned character is placed again (ArenaView.keepPlaced).
-- P12: how long a walk-in (or a start from a nearby stone) glides onto its seal.
ArenaView.GlideSeconds = 0.6
ArenaView.GlideFrom = 60 -- farther than this, the character is put there at once

local function place(view: ArenaView): boolean
	if view.spectator then
		return false
	end
	local snapshot = view.snapshot
	local me = view.myId and snapshot and participant(snapshot, view.myId)
	local slot = if me then me.slot else view.joinSlot
	local m = slot and markerIn(view.circleId, "Players", slot)
	local char, humanoid, root = character()
	if not (m and char and humanoid and root and humanoid.Health > 0) then
		return false
	end
	local at = m.Position + Vector3.new(0, humanoid.HipHeight + root.Size.Y / 2, 0)
	local circleRoot = arenaOf(view.circleId)
	local center = circleRoot and circleRoot:FindFirstChild("Center", true)
	local facing = if center and center:IsA("BasePart") then center.Position else at - m.CFrame.LookVector
	if not view.saved then -- the first character's: where it goes back to, and its movement
		view.saved = {
			walkSpeed = humanoid.WalkSpeed,
			jumpHeight = humanoid.JumpHeight,
			jumpPower = humanoid.JumpPower,
			pivot = char:GetPivot(),
		}
	end
	local goal = CFrame.lookAt(at, Vector3.new(facing.X, at.Y, facing.Z))
	local from = char:GetPivot()
	local distance = (from.Position - goal.Position).Magnitude
	local glide = distance > 3 and distance < ArenaView.GlideFrom and view.placed ~= char
	-- Marked placed before the glide starts: the glide runs while this character is the placed one (set after it,
	-- the glide stopped at once and the character stayed where it was).
	view.placed = char
	humanoid.WalkSpeed = 0
	humanoid.JumpHeight = 0
	humanoid.JumpPower = 0
	if glide then
		-- P12: glide onto the seal rather than appear on it.
		task.spawn(function()
			local started = os.clock()
			while char.Parent and view.placed == char do
				local k = math.min(1, (os.clock() - started) / ArenaView.GlideSeconds)
				char:PivotTo(from:Lerp(goal, k * k * (3 - 2 * k)))
				if k >= 1 then
					break
				end
				task.wait()
			end
		end)
	else
		char:PivotTo(goal)
	end
	return true
end

local function enter(view: ArenaView, snapshot: BattleSnapshot, myId: string?)
	local folder = Instance.new("Folder")
	folder.Name = "ArcaneBattleLocal"
	folder.Parent = Workspace
	view.folder = folder
	view.battleId = snapshot.battleId
	view.circleId = snapshot.circleId
	if view.spectator then -- P12: watching only: the enemies and effects, nothing of this player's
		folder.Name = "ArcaneBattleWatched"
		spawnEnemies(view, snapshot)
		return
	end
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

	view.myId = myId
	place(view)
	-- Phones: hide the thumbstick and jump button while the player is held on the dais (found in the ALL11 phone
	-- test: the thumbstick stayed on screen beside the hand and did nothing).
	view.touchControls = GuiService.TouchControlsEnabled
	GuiService.TouchControlsEnabled = false
end

local function leave(view: ArenaView)
	if view.folder then
		view.folder:Destroy()
	end
	view.folder = nil
	view.battleId = nil
	view.enemies = {}
	view.joinSlot = nil
	if view.spectator then
		view.circleId = nil
		return
	end
	setHidden(false)
	local char, humanoid = character()
	if humanoid and view.saved then
		if char and humanoid.Health > 0 then
			-- P12: back where they stood, unless that was inside the circle (they walked in): then just outside it.
			local pivot = view.saved.pivot
			local circle = DuelCircles.ById[view.circleId or "Arena"]
			if circle then
				local p = pivot.Position
				local out = DuelCircles.returnPoint(circle, { x = p.X, y = p.Y, z = p.Z })
				pivot = pivot.Rotation + Vector3.new(out.x, out.y, out.z)
			end
			char:PivotTo(pivot)
		end
		humanoid.WalkSpeed = view.saved.walkSpeed
		humanoid.JumpHeight = view.saved.jumpHeight
		humanoid.JumpPower = view.saved.jumpPower
	end
	view.saved = nil
	view.placed = nil
	view.myId = nil
	view.circleId = nil
	if view.touchControls ~= nil then
		GuiService.TouchControlsEnabled = view.touchControls
	end
	view.touchControls = nil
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
	view.myId = myId or view.myId
	-- P12: waiting to join: hold the seal (stand on it) until the hand says which participant this player is.
	local holding = nil
	if not view.myId and not view.spectator then
		for _, join in current.joining or {} do
			if join.userId == Players.LocalPlayer.UserId then
				holding = join.slot
			end
		end
	end
	if not view.battleId and (myId or holding or view.spectator) then
		view.joinSlot = holding
		enter(view, current, myId)
	end
end

-- P10d: call every frame. During a battle, a character not yet on its dais (still loading, respawned, or the
-- marker not streamed in yet) is placed as soon as it can be; tries are spaced out.
ArenaView.RetrySeconds = 0.25
function ArenaView.keepPlaced(view: ArenaView, t: number)
	if not view.battleId then
		return
	end
	local char = Players.LocalPlayer.Character
	if char and view.placed == char then
		return
	end
	if t < view.tryAt then
		return
	end
	view.tryAt = t + ArenaView.RetrySeconds
	place(view)
end

-- Call every frame with the snapshot as the screen shows it (U23: BattleState.shownSnapshot), so a summon appears
-- when it lands. The statuses on everyone are drawn by StatusFx (A batch 6) from the same snapshot.
function ArenaView.showStatuses(view: ArenaView, shown: BattleSnapshot?)
	if view.battleId and view.folder and shown and shown.battleId == view.battleId then
		spawnEnemies(view, shown) -- P9: summons
	end
end

function ArenaView.destroy(view: ArenaView)
	if view.battleId then
		leave(view)
	end
end

return ArenaView
