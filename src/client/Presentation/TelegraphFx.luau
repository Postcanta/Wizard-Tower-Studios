--!strict
-- A batch 7: enemy telegraphs in the arena. Owner: A.
-- While players plan, every enemy's chosen action (TelegraphArt.markers) shows on its target's dais in the spell's
-- school color, shaped by its intent: a reticle that locks on for an attack, a rune triangle for a hex, a ward
-- hexagon for a shield or other help, a ring of plus marks for healing, and for a charged attack a dashed ring with
-- one pip per round still to wait, turning into a pulsing double reticle with a warning column the round it lands.
-- A thin aim line runs from the enemy to each target, a spark travelling along it. Several markers on one target
-- nest outward. When planning ends (or the plan changes) markers fade away; reduce motion keeps them still.

local ArenaBlueprint = require("@game/ReplicatedStorage/Shared/Art/ArenaBlueprint")
local ArenaView = require("./ArenaView")
local CombatTypes = require("@game/ReplicatedStorage/Shared/CombatTypes")
local Palette = require("@game/ReplicatedStorage/Shared/Art/Palette")
local RunService = game:GetService("RunService")
local TelegraphArt = require("@game/ReplicatedStorage/Shared/Art/TelegraphArt")
local VfxKit = require("./VfxKit")

type BattleSnapshot = CombatTypes.BattleSnapshot
type Marker = TelegraphArt.Marker

local TelegraphFx = {}

TelegraphFx.FormSeconds = 0.35
TelegraphFx.FadeSeconds = 0.3
TelegraphFx.MaxMarks = 12 -- markers shown at once (charges landing this round first); the HUD lists every plan.
-- P10a: their parts are outside VfxKit's budget (this cap keeps them in check), so spell effects keep all of theirs.
TelegraphFx.Lift = 0.08 -- above the dais top

local UP = Vector3.yAxis
local RING_UNIT = VfxKit.MeshSizes.Ring.X / 2
local WHITE = Color3.new(1, 1, 1)

type Piece = { part: BasePart, offset: CFrame, size: Vector3, clear: number, spin: number }

type Mark = {
	key: string,
	marker: Marker,
	model: Model,
	pieces: { Piece },
	ground: Vector3,
	from: Vector3?,
	radius: number,
	color: Color3,
	glow: Color3,
	born: number,
	ending: number?, -- when it started fading
	phase: number,
	spark: BasePart?,
	beam: Beam?,
	pips: { Piece },
}

type Fx = {
	battleId: string?,
	folder: Instance?,
	marks: { [string]: Mark },
	snapshot: BattleSnapshot?,
	reduce: boolean,
}

local states: { [any]: Fx } = setmetatable({}, { __mode = "k" }) :: any

local function color(name: string, fallback: Color3): Color3
	local ok, value = pcall(Palette.color, name)
	return if ok then value else fallback
end

local function part(m: Mark, tint: Color3, size: Vector3, offset: CFrame, clear: number, shape: Enum.PartType?): Piece
	local p = VfxKit.part(m.model, tint, size, CFrame.new(m.ground) * offset, shape, true)
	p.Transparency = 1
	local piece = { part = p, offset = offset, size = size, clear = clear, spin = 1 }
	table.insert(m.pieces, piece)
	return piece
end

local function ringPiece(m: Mark, radius: number, tint: Color3, clear: number): Piece
	local scale = radius / RING_UNIT
	local p = VfxKit.mesh(m.model, "Ring", scale, tint, CFrame.new(m.ground), true)
	p.Transparency = 1
	local piece = { part = p, offset = CFrame.identity, size = p.Size, clear = clear, spin = 1 }
	table.insert(m.pieces, piece)
	return piece
end

-- A flat bar on the ground from `a` to `b` (offsets from the marker's centre, y ignored).
local function bar(m: Mark, a: Vector3, b: Vector3, width: number, tint: Color3, clear: number): Piece
	local mid = (a + b) / 2
	local length = (b - a).Magnitude
	local offset = CFrame.lookAt(mid, mid + (b - a)) -- a bar's length runs along its look (-Z)
	return part(m, tint, Vector3.new(width, 0.05, length), offset, clear)
end

local function around(radius: number, angle: number): Vector3
	return Vector3.new(math.cos(angle), 0, math.sin(angle)) * radius
end

-- Shapes, by intent ---------------------------------------------------------------------------------------------------

local function reticle(m: Mark, r: number, tint: Color3, clear: number)
	ringPiece(m, r, tint, clear)
	for i = 0, 3 do
		local angle = i * math.pi / 2
		bar(m, around(r * 1.22, angle), around(r * 0.62, angle), 0.16, tint, clear)
	end
end

local BUILD: { [string]: (Mark) -> () } = {
	Attack = function(m)
		reticle(m, m.radius, m.color, 0.2)
	end,
	Hex = function(m)
		local r = m.radius
		ringPiece(m, r, m.color, 0.3)
		for i = 0, 2 do
			local a0, a1 = i * 2.094 - math.pi / 2, (i + 1) * 2.094 - math.pi / 2
			bar(m, around(r * 0.98, a0), around(r * 0.98, a1), 0.14, m.glow, 0.25)
		end
	end,
	Ward = function(m)
		local r = m.radius
		for i = 0, 5 do
			local a0, a1 = i * math.pi / 3, (i + 1) * math.pi / 3
			bar(m, around(r, a0), around(r, a1), 0.18, m.color, 0.25)
		end
		ringPiece(m, r * 0.75, m.glow, 0.55)
	end,
	Heal = function(m)
		local r = m.radius
		ringPiece(m, r, m.color, 0.3)
		for i = 0, 3 do
			local at = around(r, i * math.pi / 2 + math.pi / 4)
			local side = around(0.28, i * math.pi / 2 + math.pi / 4)
			local across = Vector3.new(-side.Z, 0, side.X)
			bar(m, at - side, at + side, 0.14, m.glow, 0.15)
			bar(m, at - across, at + across, 0.14, m.glow, 0.15)
		end
	end,
	Charge = function(m)
		local r = m.radius
		if m.marker.urgent then
			-- Landing this round: a double reticle in its school and warning red, and a column of light.
			local danger = color("HealthLow", m.color)
			reticle(m, r, m.color, 0.1)
			ringPiece(m, r * 0.78, danger, 0.2).spin = -1.6
			local column = part(m, danger, Vector3.new(0.3, 7, 0.3), CFrame.new(0, 3.5, 0), 0.75)
			column.spin = 0
		else
			-- Still winding up: a dashed ring, one pip per round to wait, at the front.
			for i = 0, 7 do
				local a0 = i * math.pi / 4
				bar(m, around(r, a0), around(r, a0 + math.pi / 7), 0.16, m.color, 0.3)
			end
			local rounds = math.clamp(m.marker.rounds or 1, 1, 4)
			for i = 1, rounds do
				local x = (i - (rounds + 1) / 2) * 0.45
				local pip =
					part(m, m.glow, Vector3.one * 0.26, CFrame.new(x, 0.15, -r * 1.25), 0.05, Enum.PartType.Ball)
				pip.spin = 0
				table.insert(m.pips, pip)
			end
		end
	end,
}

-- One marker -----------------------------------------------------------------------------------------------------

local function radiusFor(marker: Marker, height: number): number
	local u = math.max(height / 3, 0.6)
	local base = math.min(ArenaBlueprint.DaisRadius * 0.7, 2.2) * math.min(u, 1.6)
	return base * (1 + 0.28 * (marker.stack - 1))
end

local function makeMark(fx: Fx, view: any, marker: Marker): Mark?
	local folder = fx.folder
	local ground, height = ArenaView.groundPoint(view, marker.targetId)
	if not (folder and ground) then
		return nil
	end
	local model = Instance.new("Model")
	model.Name = `Telegraph{marker.intent}`
	model.Parent = folder
	local main = color(marker.school, WHITE)
	local m: Mark = {
		key = marker.key,
		marker = marker,
		model = model,
		pieces = {},
		ground = ground + UP * TelegraphFx.Lift,
		from = nil,
		radius = radiusFor(marker, height),
		color = main,
		glow = color(marker.school .. "Glow", main),
		born = os.clock(),
		ending = nil,
		phase = (marker.stack - 1) * 0.5,
		spark = nil,
		beam = nil,
		pips = {},
	}
	local ok, problem = pcall((BUILD[marker.intent] or BUILD.Attack) :: any, m)
	if not ok then
		warn(`TelegraphFx {marker.intent}: {problem}`)
	end
	-- The aim line from the enemy (none when it aims at itself).
	if marker.casterId ~= marker.targetId then
		local start = ArenaView.groundPoint(view, marker.casterId)
		if start then
			local from = start + UP * 0.3
			m.from = from
			local a = VfxKit.part(model, m.color, Vector3.one * 0.1, CFrame.new(from), nil, true)
			local b = VfxKit.part(model, m.color, Vector3.one * 0.1, CFrame.new(m.ground + UP * 0.22), nil, true)
			a.Transparency, b.Transparency = 1, 1
			local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
			a0.Parent, a1.Parent = a, b
			local beam = Instance.new("Beam")
			beam.Attachment0, beam.Attachment1 = a0, a1
			beam.FaceCamera = true
			beam.Width0, beam.Width1 = 0.1, 0.2
			beam.Segments = 1
			beam.LightEmission = 1
			beam.Color = ColorSequence.new(m.color, m.glow)
			beam.Transparency = NumberSequence.new(1)
			beam.Parent = a
			m.beam = beam
			local spark = VfxKit.part(model, m.glow, Vector3.one * 0.32, CFrame.new(from), Enum.PartType.Ball, true)
			spark.Transparency = 1
			m.spark = spark
		end
	end
	return m
end

local function draw(fx: Fx, m: Mark, now: number)
	local formed = math.clamp((now - m.born) / TelegraphFx.FormSeconds, 0, 1)
	local alpha = 1 - (1 - formed) ^ 3
	local scale = 0.6 + 0.4 * alpha
	if m.ending then
		local gone = math.clamp((now - m.ending) / TelegraphFx.FadeSeconds, 0, 1)
		alpha *= 1 - gone
		scale *= 1 + 0.15 * gone
	end
	local reduce = fx.reduce
	local t = now + m.phase
	local urgent = m.marker.urgent
	local spin = if reduce then 0 else t * (if urgent then 1.1 else 0.35)
	local beat = if reduce then 0.5 else 0.5 + 0.5 * math.sin(t * (if urgent then 7 else 2.5))
	local pulse = if urgent then 1 + 0.06 * beat else 1
	local center = CFrame.new(m.ground)
	for _, piece in m.pieces do
		local turn = CFrame.Angles(0, spin * piece.spin, 0)
		local offset = piece.offset
		if piece.spin ~= 0 then
			offset = turn * CFrame.new(offset.Position * scale * pulse) * offset.Rotation
		end
		piece.part.CFrame = center * offset
		piece.part.Size = piece.size * (if piece.spin ~= 0 then scale * pulse else 1)
		local flicker = if urgent then 0.25 * (1 - beat) else 0
		piece.part.Transparency = 1 - (1 - math.min(1, piece.clear + flicker)) * alpha
	end
	for i, pip in m.pips do
		-- Pips breathe in turn, counting the rounds down.
		local glow = if reduce then 1 else 0.6 + 0.4 * math.max(0, math.sin(t * 3 - i * 0.6))
		pip.part.Transparency = 1 - (1 - pip.clear) * alpha * glow
	end
	local beam = m.beam
	if beam then
		-- Faint at the enemy, firmer at the target (a charge landing this round throbs).
		local near = if urgent then 0.3 + 0.25 * beat else 0.5
		beam.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1 - 0.1 * alpha),
			NumberSequenceKeypoint.new(1, 1 - (1 - near) * alpha),
		})
	end
	local spark = m.spark
	if spark and m.from then
		if reduce then
			spark.Transparency = 1
		else
			local period = if urgent then 0.9 else 1.8
			local x = ((t / period) % 1)
			spark.CFrame = CFrame.new(m.from:Lerp(m.ground + UP * 0.22, x))
			spark.Transparency = 1 - 0.85 * alpha * math.sin(x * math.pi)
		end
	end
end

-- The loop -----------------------------------------------------------------------------------------------------------

local loop: RBXScriptConnection? = nil

local function frame()
	local now = os.clock()
	local any = false
	for _, fx in states do
		for key, m in fx.marks do
			if m.ending and now - m.ending > TelegraphFx.FadeSeconds then
				m.model:Destroy()
				fx.marks[key] = nil
			else
				local ok, problem = pcall(draw, fx, m, now)
				if not ok then
					warn(`TelegraphFx draw: {problem}`)
					m.model:Destroy()
					fx.marks[key] = nil
				else
					any = true
				end
			end
		end
	end
	if not any and loop then
		loop:Disconnect()
		loop = nil
	end
end

local function startLoop()
	if not loop then
		loop = RunService.Heartbeat:Connect(frame) -- as StatusFx: once a frame
	end
end

local function stateOf(view: any): Fx?
	local folder = ArenaView.effectsFolder(view)
	local fx = states[view]
	if not fx or fx.battleId ~= view.battleId or fx.folder ~= folder then
		if fx then
			for _, m in fx.marks do
				m.model:Destroy()
			end
		end
		fx = { battleId = view.battleId, folder = folder, marks = {}, snapshot = nil, reduce = false }
		states[view] = fx
	end
	return fx
end

-- Shows the shown snapshot's telegraphs (every frame; it only rebuilds when the snapshot changes).
function TelegraphFx.sync(view: any, snapshot: BattleSnapshot?, reduce: boolean?)
	local fx = stateOf(view)
	if not fx then
		return
	end
	fx.reduce = reduce == true
	if snapshot == fx.snapshot then
		return
	end
	fx.snapshot = snapshot
	local want: { [string]: Marker } = {}
	if snapshot and snapshot.battleId == view.battleId then
		local shown = 0
		for _, marker in TelegraphArt.markers(snapshot) do
			if marker.stack <= TelegraphArt.MaxPerTarget and shown < TelegraphFx.MaxMarks then
				want[marker.key] = marker
				shown += 1
			end
		end
	end
	local now = os.clock()
	for key, m in fx.marks do
		local w = want[key]
		local same = w and w.stack == m.marker.stack and w.rounds == m.marker.rounds and w.urgent == m.marker.urgent
		if not same and not m.ending then
			m.ending = now
		end
		if same and not m.ending then
			want[key] = nil -- already shown
		end
	end
	for key, marker in want do
		if fx.marks[key] and fx.marks[key].ending then
			fx.marks[key].model:Destroy() -- replaced at once (its stack or count changed)
		end
		local m = makeMark(fx, view, marker)
		if m then
			fx.marks[key] = m
		end
	end
	startLoop()
end

-- For tests in Studio: markers shown and parts used.
function TelegraphFx.debug(view: any): (number, number)
	local fx = states[view]
	local count, parts = 0, 0
	if fx then
		for _, m in fx.marks do
			if not m.ending then
				count += 1
			end
			parts += #m.model:GetChildren()
		end
	end
	return count, parts
end

return TelegraphFx
