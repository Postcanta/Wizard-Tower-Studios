--!strict
-- The battle camera (P8e). Owner: A. The one place that moves the camera in a battle (ArenaView no longer does).
-- CameraPlan decides the shots on EffectPlan's clock and solves each pose from the arena; this reads the arena (slot
-- markers, figures, the looks playing now), blends between shots, swings round anything in the way, adds the looks'
-- shake and puts the result on Workspace.CurrentCamera every frame. It only films: it never waits for anything, never
-- sends anything, and a battle plays the same whatever it does. Leaving a battle (won, lost, left, disconnected, a
-- rematch) or an error gives the camera back as it was: its type, subject and field of view.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local ArenaLayout = require("@game/ReplicatedStorage/Shared/Art/ArenaLayout")
local ArenaView = require("./ArenaView")
local CameraFraming = require("@game/ReplicatedStorage/Shared/Art/CameraFraming")
local CameraPlan = require("@game/ReplicatedStorage/Shared/Art/CameraPlan")
local CombatTypes = require("@game/ReplicatedStorage/Shared/CombatTypes")
local EffectPlan = require("@game/ReplicatedStorage/Shared/Art/EffectPlan")
local VfxKit = require("./VfxKit")

type Pose = CameraFraming.Pose
type Vec = CameraFraming.Vec
type Shot = CameraPlan.Shot
type Rect = CameraFraming.Rect

-- A shot on the clock BattleClient uses (Workspace:GetServerTimeNow()).
type Timed = { key: number, start: number, shot: Shot, battleId: string }

export type Director = {
	battleId: string?,
	mode: CameraPlan.Mode,
	saved: { cameraType: Enum.CameraType, subject: Instance?, fov: number }?,
	queue: { Timed },
	last: Timed?, -- the round's last shot, held through gaps until the round has played
	playbackEnd: number,
	entry: { Timed },
	moment: Timed?,
	outcome: Timed?,
	round: number?, -- the round the planning view last showed (boss moments when it changes)
	before: CombatTypes.BattleSnapshot?,
	key: number, -- the shot on now (0: the overview)
	pose: Pose?, -- what the camera shows (before shake)
	blendFrom: Pose?,
	blendStart: number,
	blendTime: number,
	blendEase: "Out" | "InOut",
	looks: { [string]: CameraFraming.Sphere }, -- live bounds of the shot's look, grown as it builds
	runeOnly: { [string]: boolean }, -- looks whose bounds so far are only their rune's (replaced once the spell shows)
	looksAt: number,
	swing: { key: number, offset: number, checked: number }?, -- the way round an obstacle for this shot
	nudge: Vec?, -- the overview's lean toward a target being picked
	nextKey: number,
	errors: number,
	school: string?,
	lastNow: number,
	gaveUp: string?, -- a battle the camera stopped filming after errors (the player keeps their own camera)
	seen: CombatTypes.BattleSnapshot?, -- P10j: the snapshot shown last frame (a rematch shows Finished, then Planning)
	fellBack: string?, -- why the shot on now shows the overview instead (diagnostics: "crowded", "blocked by <part>")
}

-- What BattleClient knows each frame.
export type Frame = {
	now: number,
	shown: CombatTypes.BattleSnapshot?, -- the snapshot as the screen shows it
	playing: boolean, -- a round is playing
	selecting: boolean, -- a card is picked (planning)
	targets: { [string]: boolean }?, -- who it can go on
	hover: string?, -- the fighter under the pointer or held
	layout: any?, -- HudLayout.Layout (pixels in the HUD root)
	root: GuiObject?, -- the HUD root, to place the layout on screen
	reduce: boolean, -- the player's reduce motion setting
}

local BattleCamera = {}

BattleCamera.Smoothing = 14 -- per second: how quickly a shot's pose catches up as its subjects move
BattleCamera.NudgeShare = 0.12 -- target picking: how far the overview's aim leans toward the target
BattleCamera.LookSample = 0.08 -- seconds between reads of a look's bounds
BattleCamera.MaxLookRadius = 30
BattleCamera.EdgeClear = 3 -- studs inside the floor's edge a cinematic camera keeps
BattleCamera.NearClear = 5 -- studs round the camera kept clear of solid parts (pillars, walls)
BattleCamera.NearRays = 12 -- level rays that look for them
BattleCamera.SwingSteps = table.freeze({ 0, 28, -28, 55, -55 }) -- degrees round an obstacle, nearest first
BattleCamera.SwingRecheck = 0.3
BattleCamera.MinClear = 4 -- studs: a camera closer than this to its subject after pulling in front of a wall gives up

function BattleCamera.new(): Director
	return {
		battleId = nil,
		mode = CameraPlan.DefaultMode,
		saved = nil,
		queue = {},
		last = nil,
		playbackEnd = 0,
		entry = {},
		moment = nil,
		outcome = nil,
		round = nil,
		before = nil,
		key = 0,
		pose = nil,
		blendFrom = nil,
		blendStart = 0,
		blendTime = 0,
		blendEase = "InOut",
		looks = {},
		looksAt = 0,
		runeOnly = {},
		swing = nil,
		nudge = nil,
		nextKey = 1,
		errors = 0,
		school = nil,
		lastNow = 0,
		seen = nil,
		gaveUp = nil,
		fellBack = nil,
	}
end

local function vec(p: Vector3): Vec
	return CameraFraming.vec(p.X, p.Y, p.Z)
end

local function v3(p: Vec): Vector3
	return Vector3.new(p.x, p.y, p.z)
end

function BattleCamera.reduceMotion(): boolean
	local ok, reduced = pcall(function()
		return (GuiService :: any).ReducedMotionEnabled
	end)
	return ok and reduced == true
end

function BattleCamera.setMode(d: Director, mode: string?)
	if mode == "Full" or mode == "Minimal" or mode == "Off" then
		d.mode = mode
	end
end

local function timed(d: Director, start: number, shot: Shot, battleId: string): Timed
	local item = { key = d.nextKey, start = start, shot = shot, battleId = battleId }
	d.nextKey += 1
	return item
end

-- The arena as CameraPlan reads it, from the slot markers and whoever stands on them. nil before it is built.
local function sceneOf(view: ArenaView.ArenaView, shown: CombatTypes.BattleSnapshot?): CameraPlan.Scene?
	local center = ArenaView.center(view)
	if not center then
		return nil
	end
	local slots: { CameraPlan.Figure } = {}
	local players, enemies = Vector3.zero, Vector3.zero
	local nP, nE = 0, 0
	for _, slot in ArenaLayout.Slots do
		local ground = ArenaView.slotGround(slot.team, slot.slot, view)
		if ground then
			local lift = ArenaView.AimHeight[slot.team] or 3
			table.insert(slots, {
				team = slot.team,
				ground = vec(ground),
				aim = vec(ground + Vector3.new(0, lift, 0)),
			})
			if slot.team == "Players" then
				players += ground
				nP += 1
			else
				enemies += ground
				nE += 1
			end
		end
	end
	-- The action line: from the players' daises to the enemies', whichever way this arena faces.
	local forward = Vector3.new(0, 0, 1)
	if nP > 0 and nE > 0 then
		local line = enemies / nE - players / nP
		local flat = Vector3.new(line.X, 0, line.Z)
		if flat.Magnitude > 1 then
			forward = flat.Unit
		end
	else
		local look = center.CFrame.LookVector
		forward = Vector3.new(look.X, 0, look.Z).Unit
	end
	local stage = Vector3.new(0, 1, 0):Cross(forward)
	local axes: CameraFraming.Axes = {
		center = vec(center.Position),
		forward = vec(forward),
		stage = vec(stage),
		floor = center.Position.Y,
		reach = ArenaLayout.FloorRadius - BattleCamera.EdgeClear,
	}
	local figures: { [string]: CameraPlan.Figure } = {}
	if shown then
		for _, p in shown.participants do
			local ground = ArenaView.groundPoint(view, p.id)
			local aim = ArenaView.aimPoint(view, p.id)
			if ground and aim then
				local figure: CameraPlan.Figure = { team = p.team, ground = vec(ground), aim = vec(aim) }
				-- Live size where there's a figure (a boss towers over a Thornling).
				local model = if p.team == "Enemies" then ArenaView.enemyModel(view, p.id) else nil
				if model and model.Parent then
					local size = model:GetExtentsSize()
					if size.Magnitude > 0.5 and size.Y < 60 then
						figure.height = size.Y
						figure.width = math.max(size.X, size.Z)
					end
				end
				figures[p.id] = figure
			end
		end
	end
	return { axes = axes, figures = figures, slots = slots }
end

-- The HUD's open battle view (or the planning view's area) in screen pixels.
local function viewport(camera: Camera, frame: Frame, planning: boolean): CameraFraming.Viewport
	local size = camera.ViewportSize
	local w, h = math.max(size.X, 1), math.max(size.Y, 1)
	local layout = frame.layout
	local root = frame.root
	if not (layout and root) then
		return { width = w, height = h, safe = { x = 0, y = h * 0.12, w = w, h = h * 0.5 } }
	end
	local origin = root.AbsolutePosition + GuiService:GetGuiInset()
	local rect: Rect = if planning then CameraPlan.planningSafe(layout, root.AbsoluteSize.Y) else layout.battleView
	return {
		width = w,
		height = h,
		safe = { x = rect.x + origin.X, y = rect.y + origin.Y, w = rect.w, h = rect.h },
	}
end

-- Live bounds of a signature look now playing (its holders are named look .. beat in the effects folder).
local BEATS = { "Rune", "Projectile", "Strike", "Impact", "Status", "Heal", "Shield" }
local function lookBounds(
	view: ArenaView.ArenaView,
	look: string,
	center: Vector3,
	wide: boolean
): (CameraFraming.Sphere?, Vector3?, boolean)
	local folder = ArenaView.effectsFolder(view)
	if not folder then
		return nil, nil, false
	end
	local lo, hi = Vector3.one * math.huge, -Vector3.one * math.huge
	local found = false
	local flight: Vector3? = nil
	-- The rune frames only until the spell itself shows (a creature's summoning rune spans the arena), and never in a
	-- wide shot (the caster shot showed it; a creature's spreads round its caster).
	local later = wide
	for _, beat in BEATS do
		if beat ~= "Rune" and folder:FindFirstChild(look .. beat) then
			later = true
		end
	end
	for _, beat in BEATS do
		local holder = folder:FindFirstChild(look .. beat)
		if holder and not (later and beat == "Rune") then
			local blo, bhi = Vector3.one * math.huge, -Vector3.one * math.huge
			for _, d in holder:GetDescendants() do
				if d:IsA("BasePart") and d.Transparency < 0.9 and (d.Position - center).Magnitude < 70 then
					local half = Vector3.one * (math.max(d.Size.X, d.Size.Y, d.Size.Z) / 2)
					blo, bhi = blo:Min(d.Position - half), bhi:Max(d.Position + half)
					found = true
				end
			end
			if blo.X < math.huge then
				lo, hi = lo:Min(blo), hi:Max(bhi)
				if beat == "Projectile" then
					flight = (blo + bhi) / 2
				end
			end
		end
	end
	if not found then
		return nil, flight, false
	end
	local mid = (lo + hi) / 2
	local radius = math.min((hi - lo).Magnitude / 2, BattleCamera.MaxLookRadius)
	return { center = vec(mid), radius = radius }, flight, not later
end

-- Parts the camera looks past: the battle's own figures and effects, and anything see-through (the arena's invisible
-- boundary, the gate hidden during battles).
local function occluded(view: ArenaView.ArenaView, from: Vector3, to: Vector3): RaycastResult?
	local skip: { Instance } = {}
	local folder = ArenaView.effectsFolder(view)
	if folder then
		table.insert(skip, folder)
	end
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(skip, player.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.IgnoreWater = true
	for _ = 1, 8 do
		params.FilterDescendantsInstances = skip
		local hit = Workspace:Raycast(from, to - from, params)
		if not hit then
			return nil
		end
		local part = hit.Instance
		if part:IsA("BasePart") and (part.Transparency >= 0.95 or part.LocalTransparencyModifier >= 0.95) then
			table.insert(skip, part)
		else
			return hit
		end
	end
	return nil
end

-- Something solid right beside the camera (seen in Studio: a pillar at the floor's edge filled half a creature shot):
-- short level rays round it, so the floor and a dais beside a low camera don't count (nor, as for any obstacle,
-- see-through parts and the battle's own figures and effects). Rays, not part bounds: a ring's bounds (the floor's rim)
-- cover the whole arena.
local function crowded(view: ArenaView.ArenaView, eye: Vector3): BasePart?
	for i = 1, BattleCamera.NearRays do
		local turn = (i - 1) / BattleCamera.NearRays * 2 * math.pi
		local reach = Vector3.new(math.cos(turn), 0, math.sin(turn)) * BattleCamera.NearClear
		local hit = occluded(view, eye, eye + reach)
		if hit and hit.Instance:IsA("BasePart") then
			return hit.Instance :: BasePart
		end
	end
	return nil
end

local function solve(
	d: Director,
	timedShot: Timed?,
	scene: CameraPlan.Scene,
	frame: Frame,
	camera: Camera,
	view: ArenaView.ArenaView,
	planning: Pose
): Pose
	if not timedShot then
		return planning
	end
	local shot = timedShot.shot
	local duration = math.max(shot.duration, 0.01)
	local progress = math.clamp((frame.now - timedShot.start) / duration, 0, 1)
	local cine = viewport(camera, frame, false)
	-- A look that manifests: frame it as it builds (its bounds only grow while the shot lasts, so the camera never
	-- pumps in and out as pieces come and go).
	if shot.look and frame.now - d.looksAt >= BattleCamera.LookSample then
		d.looksAt = frame.now
		local wide = shot.kind == "Manifest" or shot.kind == "Area" or shot.kind == "Reaction"
		local sphere, flight, runeOnly = lookBounds(view, shot.look, v3(scene.axes.center), wide)
		if sphere then
			local old = d.looks[shot.look]
			if d.runeOnly[shot.look] and not runeOnly then
				old = nil -- the spell itself shows now: its own bounds, not the rune's
			end
			d.runeOnly[shot.look] = runeOnly
			if old then
				local both = { old, sphere }
				local mid = CameraFraming.middle(both) :: Vec
				local r = 0
				for _, s in both do
					r = math.max(r, CameraFraming.distance(s.center, mid) + s.radius)
				end
				sphere = { center = mid, radius = math.min(r, BattleCamera.MaxLookRadius) }
			end
			d.looks[shot.look] = sphere
		end
		scene.cueAt = if flight then vec(flight) else nil
	end
	scene.looks = d.looks
	local options = { mode = d.mode, reduce = frame.reduce, planning = planning, yawOffset = 0 }
	local pose = CameraPlan.pose(shot, scene, cine, progress, options)
	if d.mode ~= "Full" or pose == planning then
		return pose
	end

	-- Something solid between a subject and the camera: swing round it (on the stage side), else come in front of it,
	-- else the overview. The rays start at the subjects, not the aim point: a low shot aims under the floor to put
	-- its subjects in the middle of the battle view (seen in Studio: the floor itself counted as in the way).
	local eyes: { Vector3 } = {}
	for _, id in shot.subjects do
		local f = scene.figures[id]
		if f and #eyes < 4 then
			table.insert(eyes, v3(f.aim))
		end
	end
	if #eyes == 0 then
		table.insert(eyes, v3(pose.lookAt))
	end
	local function blocked(eye: Vector3): (RaycastResult?, Vector3)
		for _, from in eyes do
			local hit = occluded(view, from, eye)
			if hit then
				return hit, from
			end
		end
		return nil, eyes[1]
	end
	local swing = d.swing
	if not swing or swing.key ~= timedShot.key then
		swing = { key = timedShot.key, offset = 0, checked = -math.huge }
		d.swing = swing
	end
	local s = swing :: { key: number, offset: number, checked: number }
	if frame.now - s.checked >= BattleCamera.SwingRecheck then
		s.checked = frame.now
		for _, offset in BattleCamera.SwingSteps do
			options.yawOffset = offset
			local tryPose = if offset == s.offset and offset == 0
				then pose
				else CameraPlan.pose(shot, scene, cine, progress, options)
			if not blocked(v3(tryPose.position)) and not crowded(view, v3(tryPose.position)) then
				s.offset = offset
				return tryPose
			end
		end
		s.offset = 0
	end
	options.yawOffset = s.offset
	pose = if s.offset == 0 then pose else CameraPlan.pose(shot, scene, cine, progress, options)
	local eye = v3(pose.position)
	local beside = crowded(view, eye)
	if beside then
		-- Step in toward the subjects, past what stands beside the camera.
		local toward = v3(pose.lookAt) - eye
		local stepped = eye + toward.Unit * math.min(2 * BattleCamera.NearClear, toward.Magnitude / 2)
		stepped = Vector3.new(stepped.X, math.max(stepped.Y, scene.axes.floor + CameraFraming.MinHeight), stepped.Z)
		if crowded(view, stepped) then
			d.fellBack = `crowded by {beside:GetFullName()}`
			return planning
		end
		pose = table.clone(pose)
		pose.position = vec(stepped)
		eye = stepped
	end
	local hit, from = blocked(eye)
	if hit then
		local inFront = hit.Position + (from - eye).Unit * 0.8
		inFront = Vector3.new(inFront.X, math.max(inFront.Y, scene.axes.floor + CameraFraming.MinHeight), inFront.Z)
		if (inFront - from).Magnitude >= BattleCamera.MinClear and not blocked(inFront) then
			pose = table.clone(pose)
			pose.position = vec(inFront)
		else
			d.fellBack = `blocked by {hit.Instance:GetFullName()}`
			return planning
		end
	end
	d.fellBack = nil
	return pose
end

-- The shot on now, and whether it is a hold (the round still playing between shots).
local function current(d: Director, frame: Frame): Timed?
	local now = frame.now
	if d.outcome then
		return d.outcome
	end
	while d.queue[1] and d.queue[1].start + d.queue[1].shot.duration <= now do
		d.last = table.remove(d.queue, 1)
	end
	local head = d.queue[1]
	if head and head.start <= now then
		return head
	end
	if now < d.playbackEnd and d.last then
		return d.last -- a pass or a pause in the round: hold the last shot rather than bounce back to the overview
	end
	d.last = nil
	if frame.selecting then
		d.entry = {}
		d.moment = nil
	end
	while d.entry[1] and d.entry[1].start + d.entry[1].shot.duration <= now do
		table.remove(d.entry, 1)
	end
	if d.entry[1] and d.entry[1].start <= now then
		return d.entry[1]
	end
	if d.moment and now < d.moment.start + d.moment.shot.duration then
		return d.moment
	end
	d.moment = nil
	return nil
end

local function apply(d: Director, camera: Camera, pose: Pose, reduce: boolean)
	if camera.CameraType ~= Enum.CameraType.Scriptable then
		camera.CameraType = Enum.CameraType.Scriptable
	end
	local at, eye = v3(pose.lookAt), v3(pose.position)
	if (at - eye).Magnitude < 0.05 then
		return
	end
	local cf = CFrame.lookAt(eye, at)
	if pose.roll ~= 0 and not reduce then
		cf *= CFrame.Angles(0, 0, math.rad(pose.roll))
	end
	-- The looks' shake, scaled to the setting and the shot's school, and to how close the camera stands.
	local scale = CameraPlan.shakeScale(d.mode, reduce, d.school) * math.clamp((at - eye).Magnitude / 50, 0.25, 1.2)
	camera.CFrame = cf * VfxKit.shakeOffset(scale)
	camera.FieldOfView = math.clamp(pose.fov, 20, 90)
end

local function poseOfCamera(camera: Camera): Pose
	local cf = camera.CFrame
	return {
		position = vec(cf.Position),
		lookAt = vec(cf.Position + cf.LookVector * 20),
		fov = camera.FieldOfView,
		roll = 0,
	}
end

local function restore(d: Director)
	local camera = Workspace.CurrentCamera
	local saved = d.saved
	if camera then
		local player = Players.LocalPlayer
		local char = player and player.Character
		local humanoid = char and char:FindFirstChildOfClass("Humanoid")
		camera.CameraType = if saved and saved.cameraType ~= Enum.CameraType.Scriptable
			then saved.cameraType
			else Enum.CameraType.Custom
		camera.CameraSubject = humanoid or (if saved then saved.subject else nil)
		camera.FieldOfView = if saved then saved.fov else 70
	end
	d.saved = nil
end

local function enter(d: Director, battleId: string)
	local camera = Workspace.CurrentCamera
	d.battleId = battleId
	d.queue, d.entry, d.moment, d.outcome, d.last = {}, {}, nil, nil, nil
	d.playbackEnd, d.round, d.before, d.key = 0, nil, nil, -1
	d.looks, d.swing, d.nudge, d.errors = {}, nil, nil, 0
	d.seen = nil
	if camera then
		d.saved = { cameraType = camera.CameraType, subject = camera.CameraSubject, fov = camera.FieldOfView }
		d.pose = poseOfCamera(camera) -- the entry blends out of the exploration view
	end
end

local function leave(d: Director)
	d.battleId = nil
	d.seen = nil
	d.queue, d.entry, d.moment, d.outcome, d.last = {}, {}, nil, nil, nil
	d.pose, d.blendFrom, d.swing, d.nudge = nil, nil, nil, nil
	restore(d)
end

-- Call every frame after ArenaView.sync: takes the camera when a battle appears and gives it back when it goes.
function BattleCamera.sync(d: Director, view: ArenaView.ArenaView, snapshot: CombatTypes.BattleSnapshot?)
	if view.battleId ~= d.battleId then
		if d.battleId then
			leave(d)
		end
		if view.battleId and view.battleId ~= d.gaveUp then
			enter(d, view.battleId)
			if snapshot and snapshot.battleId == view.battleId then
				local now = Workspace:GetServerTimeNow()
				for _, shot in CameraPlan.entryShots(snapshot) do
					table.insert(d.entry, timed(d, now + shot.at, shot, view.battleId))
				end
			end
		end
	end
end

-- A round's shots, on the same plan and clock as its effects: `startAt` is when SpellEffects.play starts them.
function BattleCamera.play(d: Director, batch: CombatTypes.PresentationBatch, startAt: number, reduce: boolean)
	if batch.battleId ~= d.battleId then
		return
	end
	local cues, finish = EffectPlan.plan(batch.events, { reduceMotion = reduce })
	for _, shot in CameraPlan.plan(batch.events, cues, finish) do
		table.insert(d.queue, timed(d, startAt + shot.at, shot, batch.battleId))
	end
	table.sort(d.queue, function(a, b)
		return a.start < b.start
	end)
	d.playbackEnd = math.max(d.playbackEnd, startAt + finish)
	d.entry = {} -- a round playing ends the opening
end

-- P10j: a rematch (the same battle again): drop the last fight's shots, the outcome above all, and open again.
local function newFight(d: Director, shown: CombatTypes.BattleSnapshot, now: number)
	d.queue, d.entry, d.moment, d.outcome, d.last = {}, {}, nil, nil, nil
	d.playbackEnd, d.round, d.before = 0, nil, nil
	for _, shot in CameraPlan.entryShots(shown) do
		table.insert(d.entry, timed(d, now + shot.at, shot, d.battleId :: string))
	end
end

local function frameStep(d: Director, view: ArenaView.ArenaView, frame: Frame, camera: Camera)
	local shown = frame.shown
	if shown and shown.battleId == d.battleId then
		if CameraPlan.isRematch(d.seen, shown) then
			newFight(d, shown, frame.now)
		end
		d.seen = shown
	end
	local scene = sceneOf(view, shown)
	if not scene then
		return
	end
	local now = frame.now
	-- The overview, leaning a little toward a target being picked (never in Off or with reduce motion).
	local planning = CameraPlan.planningPose(scene, viewport(camera, frame, true))
	local lean: Vec? = nil
	if frame.selecting and d.mode ~= "Off" and not frame.reduce then
		local list: { CameraFraming.Sphere } = {}
		if frame.hover and scene.figures[frame.hover] and frame.targets and frame.targets[frame.hover] then
			table.insert(list, CameraPlan.sphereOf(scene.figures[frame.hover]))
		elseif frame.targets then
			for id in frame.targets do
				if scene.figures[id] then
					table.insert(list, CameraPlan.sphereOf(scene.figures[id]))
				end
			end
		end
		local mid = CameraFraming.middle(list)
		if mid then
			lean = CameraFraming.mul(CameraFraming.sub(mid, planning.lookAt), BattleCamera.NudgeShare)
		end
	end
	local zero = CameraFraming.vec(0, 0, 0)
	d.nudge = CameraFraming.lerp(d.nudge or zero, lean or zero, math.clamp((now - d.lastNow) * 6, 0, 1))
	local nudge = d.nudge :: Vec
	planning = {
		position = planning.position,
		lookAt = CameraFraming.add(planning.lookAt, nudge),
		fov = planning.fov - (if lean then 1.5 else 0),
		roll = 0,
	}

	-- Boss moments as a new planning round starts; the outcome once the battle is over and shown.
	if shown and shown.phase == "Planning" and not frame.playing and shown.round ~= d.round then
		if d.round ~= nil and d.before then
			local moment = CameraPlan.bossMoment(d.before, shown)
			if moment then
				d.moment = timed(d, now, moment, d.battleId :: string)
			end
		end
		d.round = shown.round
		d.before = shown
	elseif shown and shown.phase == "Planning" then
		d.before = shown
	end
	if shown and shown.phase == "Finished" and not frame.playing and not d.outcome then
		local outcome = CameraPlan.outcomeShot(shown)
		if outcome then
			d.outcome = timed(d, now, outcome, d.battleId :: string)
		end
	end

	local active = current(d, frame)
	local key = if active then active.key else 0
	if key ~= d.key then
		-- A new shot: cut, or blend from wherever the camera is.
		d.blendFrom = d.pose or poseOfCamera(camera)
		d.blendStart = now
		d.blendTime = if d.key == -1
			then 0.7 -- out of the exploration view
			else CameraPlan.blendSeconds(if active then active.shot else nil, d.mode, frame.reduce)
		d.blendEase = if active then CameraPlan.motionOf(active.shot.school).ease else "InOut"
		d.key = key
		d.looks = {}
		d.runeOnly = {}
		d.school = if active then active.shot.school else nil
	end
	local target = solve(d, active, scene, frame, camera, view, planning)
	local dt = math.clamp(now - d.lastNow, 0, 0.1)
	d.lastNow = now
	local pose = target
	if d.blendFrom and now < d.blendStart + d.blendTime then
		local t = (now - d.blendStart) / math.max(d.blendTime, 0.01)
		pose = CameraFraming.blend(d.blendFrom :: Pose, target, CameraPlan.eased(t, d.blendEase))
	elseif d.pose and now > d.blendStart + d.blendTime + 0.02 then
		-- Settled: follow the subjects smoothly as they move (a cut lands exactly on its first frame).
		pose = CameraFraming.blend(d.pose :: Pose, target, 1 - math.exp(-BattleCamera.Smoothing * dt))
	end
	d.pose = pose
	apply(d, camera, pose, frame.reduce)
end

-- Call every frame (BattleClient's RenderStepped).
function BattleCamera.step(d: Director, view: ArenaView.ArenaView, frame: Frame)
	if not d.battleId then
		return
	end
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local ok, problem = pcall(frameStep, d, view, frame, camera)
	if not ok then
		d.errors += 1
		if d.errors <= 3 then
			warn(`BattleCamera: {problem}`)
		end
		if d.errors >= 30 then
			-- Something keeps failing: stop filming and give the player their camera back for this battle.
			d.queue, d.entry, d.moment, d.outcome = {}, {}, nil, nil
			restore(d)
			d.gaveUp = d.battleId
			d.battleId = nil
		end
	end
end

function BattleCamera.destroy(d: Director)
	if d.battleId then
		leave(d)
	end
end

return BattleCamera
