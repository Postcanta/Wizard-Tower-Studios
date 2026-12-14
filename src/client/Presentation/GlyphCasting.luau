--!strict
-- Casting a spell: the caster draws their school's glyph in the air with their wand (P10f; replaces the A29
-- RuneCasting). Owner: A. Local presentation only: it never changes the battle; if anything is missing it skips.
--
-- One timeline (Glyphs.phases) drives everything. A player's arm is moved by an IKControl whose end is the wand's
-- tip, along the glyph's route (Glyphs.route), so the tip really traces the glyph; the glowing line is laid down
-- behind the tip and always ends at it. Their torso, hips, off arm and head move too (joint Transforms set each
-- frame in PreSimulation, after the avatar's own animation; an IKControl turns the head to watch the tip), in their
-- school's manner. Enemies have no arms: their tip floats along the same route. The glyph hangs in the arena in
-- front of the caster (Glyphs.Place), facing out, drawn with Beams; everything is cleaned up with the cast.
local RunService = game:GetService("RunService")

local ArenaView = require("./ArenaView")
local EffectPlan = require("@game/ReplicatedStorage/Shared/Art/EffectPlan")
local Fizzle = require("@game/ReplicatedStorage/Shared/Art/Fizzle")
local FizzleFx = require("./FizzleFx")
local Glyphs = require("@game/ReplicatedStorage/Shared/Art/Glyphs")
local Palette = require("@game/ReplicatedStorage/Shared/Art/Palette")
local VfxKit = require("./VfxKit")

type Cue = EffectPlan.Cue

local GlyphCasting = {}

GlyphCasting.TimeScale = 1 -- previews only (slow motion in Studio); battles always play at 1
GlyphCasting.Step = 3 -- sampled glyph points per line segment (Glyphs.Spacing apart): about 0.15 studs, smooth
GlyphCasting.WandLength = 1.6 -- studs from the grip to the tip of the wand made for casters who have none
GlyphCasting.CoreWidth = 0.09 -- studs: the line's white-hot middle at tier 1
GlyphCasting.GlowWidths = { 0.22, 0.46 } -- the softer glow round it (two layers; one on small screens)
-- How bright it all is (seen in Studio: the arena's bloom turned a brighter line into a white blob over the face).
GlyphCasting.Look = {
	core = 0.25, -- how far the core is lerped from the school's color toward white-hot
	brightness = 1, -- the line's Beam.Brightness (flaring at completion)
	fades = { 0.45, 0.78 }, -- the glow layers' transparency
	emission = { core = 0.7, glow = 0.35 }, -- Beam.LightEmission: lower keeps the school's color under the bloom
	light = 0.8, -- the tip's PointLight
	range = 6,
	bead = 0.2, -- the tip's bead (studs at tier 1)
	particles = 0.6, -- times the school's particle rate
}

-- Each school's manner. `amp`: how big the body moves; `sway`/`jitter`: extra motion while tracing; `raise`: where
-- the wand is lifted to before the first stroke (studs right, up, forward of the aim point); `trace`: the
-- particles the tip leaves; `ribbon`: a trail behind the tip.
export type Manner = {
	amp: number,
	sway: number,
	jitter: number,
	raise: Vector3,
	hot: Color3, -- the line's core
	accent: Color3, -- a second color for sparks
	trace: VfxKit.BurstOptions,
	rate: number,
	ribbon: boolean,
}

local T = VfxKit.Textures
-- stylua: ignore
GlyphCasting.Manners = {
	Ember = { amp = 1.25, sway = 0, jitter = 0, raise = Vector3.new(1.5, 2.4, 0.3), ribbon = true, rate = 55,
		hot = Color3.fromRGB(255, 244, 214), accent = Color3.fromRGB(255, 72, 28),
		trace = { count = 0, speed = NumberRange.new(0.5, 2), size = 0.3, life = 0.45, texture = T.Fire,
			accel = Vector3.new(0, 5, 0), spread = 40, fade = Color3.fromRGB(200, 30, 10) } },
	Glacier = { amp = 0.6, sway = 0, jitter = 0, raise = Vector3.new(0.6, 2.6, 1.1), ribbon = false, rate = 35,
		hot = Color3.fromRGB(236, 250, 255), accent = Color3.fromRGB(200, 240, 255),
		trace = { count = 0, speed = NumberRange.new(0.2, 0.8), size = 0.18, life = 0.6, texture = T.Spark,
			accel = Vector3.new(0, -1.5, 0), drag = 2, spin = 90, fade = Color3.fromRGB(150, 200, 255) } },
	Tempest = { amp = 1, sway = 0, jitter = 0.035, raise = Vector3.new(1.6, 2.7, 0.1), ribbon = false, rate = 60,
		hot = Color3.fromRGB(250, 244, 255), accent = Color3.fromRGB(255, 240, 120),
		trace = { count = 0, speed = NumberRange.new(2, 5), size = 0.16, life = 0.18, texture = T.Spark,
			spread = 180, fade = Color3.fromRGB(150, 90, 255) } },
	Verdant = { amp = 0.85, sway = 0.06, jitter = 0, raise = Vector3.new(0.8, 1.2, 1.4), ribbon = false, rate = 30,
		hot = Color3.fromRGB(240, 255, 214), accent = Color3.fromRGB(255, 214, 110),
		trace = { count = 0, speed = NumberRange.new(0.2, 0.7), size = 0.2, life = 0.9, texture = T.Spark,
			accel = Vector3.new(0, 0.8, 0), drag = 1, spin = 40, fade = Color3.fromRGB(255, 220, 120) } },
	Zephyr = { amp = 0.9, sway = 0.08, jitter = 0, raise = Vector3.new(1.2, 2.2, 0.9), ribbon = true, rate = 25,
		hot = Color3.fromRGB(236, 255, 252), accent = Color3.fromRGB(210, 250, 255),
		trace = { count = 0, speed = NumberRange.new(0.5, 1.5), size = 0.14, life = 0.4, texture = T.Spark,
			drag = 3, fade = Color3.fromRGB(160, 240, 230) } },
} :: { [string]: Manner }
local DEFAULT_MANNER = GlyphCasting.Manners.Ember

-- Body poses at the cast's beats (radians and studs), before a school's `amp`. Waist and hips: yaw (+ turns to the
-- caster's left), pitch (+ leans back); off (left) arm: out from the body, forward, elbow bend.
-- P13: neck: + tips the head back (only a fizzle moves it).
type Pose = {
	yaw: number,
	pitch: number,
	hipYaw: number,
	dip: number,
	out: number,
	fwd: number,
	elbow: number,
	neck: number,
}
local REST: Pose = { yaw = 0, pitch = 0, hipYaw = 0, dip = 0, out = 0, fwd = 0, elbow = 0, neck = 0 }
-- stylua: ignore
local POSES: { [string]: Pose } = {
	coil = { yaw = -0.24, pitch = 0.06, hipYaw = -0.1, dip = -0.1, out = 0.35, fwd = 0.15, elbow = 0.5, neck = 0 },
	trace = { yaw = 0, pitch = -0.04, hipYaw = 0, dip = -0.06, out = 0.3, fwd = 0.3, elbow = 0.6, neck = 0 },
	complete = { yaw = 0.02, pitch = 0.05, hipYaw = 0, dip = 0, out = 0.42, fwd = 0.25, elbow = 0.55, neck = 0 },
	release = { yaw = 0.22, pitch = -0.16, hipYaw = 0.12, dip = -0.12, out = 0.5, fwd = -0.25, elbow = 0.3, neck = 0 },
	-- P13 (Fizzle): hesitating as the glyph sputters; flinching back from the pop, head back, the free hand up in
	-- front of the face; then slumping, head down, before the idle stance.
	falter = { yaw = 0.06, pitch = 0.05, hipYaw = 0, dip = -0.04, out = 0.22, fwd = 0.15, elbow = 0.45, neck = 0.06 },
	flinch = { yaw = -0.2, pitch = 0.22, hipYaw = -0.06, dip = -0.1, out = 0.5, fwd = 1.15, elbow = 1.5, neck = 0.32 },
	slump = { yaw = 0.04, pitch = -0.14, hipYaw = 0, dip = -0.14, out = 0.08, fwd = 0.05, elbow = 0.15, neck = -0.22 },
}

local function smooth(k: number): number
	k = math.clamp(k, 0, 1)
	return k * k * (3 - 2 * k)
end

local function mix(a: Pose, b: Pose, k: number): Pose
	local e = smooth(k)
	local out = {} :: any
	for key, value in a :: any do
		out[key] = value + ((b :: any)[key] - value) * e
	end
	return out
end

-- A joint by name that animations drive (Motor6D or the newer AnimationConstraint); both take a Transform.
local function joint(character: Model, name: string): Instance?
	local found = character:FindFirstChild(name, true)
	if found and (found:IsA("Motor6D") or found:IsA("AnimationConstraint")) then
		return found
	end
	return nil
end

-- The caster's wand tip: an attachment named WandTip on the right hand (from a wand the character carries), or a
-- plain birch wand made for this battle (kept in the battle's folder, so it goes when the battle does).
function GlyphCasting.wandTip(character: Model, folder: Instance): Attachment?
	local hand = character:FindFirstChild("RightHand")
	if not (hand and hand:IsA("BasePart")) then
		return nil
	end
	local existing = hand:FindFirstChild("WandTip")
	if existing and existing:IsA("Attachment") then
		return existing
	end
	local grip = hand:FindFirstChild("RightGripAttachment")
	local gripFrame = if grip and grip:IsA("Attachment") then grip.CFrame else CFrame.new(0, -hand.Size.Y / 2, 0)
	-- Out of the fist along the hand's -Z, the way a held tool points (forward when the arm hangs down).
	local along = CFrame.new(gripFrame.Position)
	local length = GlyphCasting.WandLength
	local wand = Instance.new("Part")
	wand.Name = `Wand_{character.Name}`
	wand.Shape = Enum.PartType.Cylinder
	wand.Size = Vector3.new(length, 0.09, 0.09)
	wand.Color = Color3.fromRGB(196, 168, 128)
	wand.Material = Enum.Material.Wood
	wand.Massless, wand.CanCollide, wand.CanQuery, wand.CanTouch, wand.CastShadow = true, false, false, false, false
	wand.Anchored = false
	local weld = Instance.new("Weld")
	weld.Part0 = hand
	weld.Part1 = wand
	-- The cylinder's axis is its X: turn it to lie along the wand, its middle half a wand out from the grip.
	weld.C0 = along * CFrame.new(0, 0, -length / 2) * CFrame.Angles(0, math.pi / 2, 0)
	weld.Parent = wand
	wand.CFrame = hand.CFrame * weld.C0
	wand.Parent = folder
	local tip = Instance.new("Attachment")
	tip.Name = "WandTip"
	tip.CFrame = along * CFrame.new(0, 0, -length)
	tip.Parent = hand
	wand.Destroying:Once(function()
		tip:Destroy()
	end)
	return tip
end

-- The caster's arm, from the rig's own attachments (the same in any pose, so it holds for any avatar's proportions):
-- the shoulder, the upper and lower arm's length, and the wand tip seen from the wrist (in the hand's frame).
export type Arm = { shoulder: Attachment, length: number, grip: Vector3, reach: number }
GlyphCasting.Reach = 1 -- the share of the arm and wand's full reach the glyph may use
-- Where the glyph hangs from the wand shoulder, in shares of that reach: forward, up, and in toward the body's middle.
-- (Seen in Studio from the stage-side caster shot: on the shoulder line the glyph's edge crossed the face.)
-- P10g: the user asked twice for a bigger glyph: the whole of a longer reach (the wand leans out along the arm for
-- the far corners) makes room for one about half again the first cut's size. Seen in Studio: hung closer, or with a
-- longer wand, the tip lost the line in the low inner corner; with the torso in the IK chain it lost it everywhere.
GlyphCasting.Hold = { forward = 0.4, up = 0.12, inward = -0.12 }
function GlyphCasting.armOf(character: Model, tip: Attachment): Arm?
	local function at(part: string, name: string): Attachment?
		local p = character:FindFirstChild(part)
		local a = p and p:FindFirstChild(name)
		return if a and a:IsA("Attachment") then a else nil
	end
	local shoulder = at("RightUpperArm", "RightShoulderRigAttachment")
	local elbowUp, elbowLow =
		at("RightUpperArm", "RightElbowRigAttachment"), at("RightLowerArm", "RightElbowRigAttachment")
	local wristLow, wristHand =
		at("RightLowerArm", "RightWristRigAttachment"), at("RightHand", "RightWristRigAttachment")
	if not (shoulder and elbowUp and elbowLow and wristLow and wristHand) then
		return nil
	end
	local length = (shoulder.Position - elbowUp.Position).Magnitude + (elbowLow.Position - wristLow.Position).Magnitude
	local grip = tip.Position - wristHand.Position
	return { shoulder = shoulder, length = length, grip = grip, reach = length + grip.Magnitude }
end

-- How the wand tip is held at `goal` (P10f, seen in Studio: an IK on the tip's position alone left it 2 studs off;
-- on its whole frame it lands within 0.01): the forearm reaches from the shoulder toward the point and the wand sticks
-- up out of the fist, leaning toward the glyph, as a held wand does; raised overhead it leans back over the shoulder.
-- Further out it leans further, along the arm, so the wrist stays within reach.
local LEANS = { 0.45, 0.8, 1.3, 2.2, 4 }
function GlyphCasting.aim(arm: Arm, goal: Vector3, forward: Vector3): CFrame
	local shoulder = arm.shoulder.WorldPosition
	local forearm = (goal - shoulder).Unit
	local side = Vector3.yAxis - forearm * forearm.Y
	if side.Magnitude < 0.2 then
		side = -forward - forearm * forearm:Dot(-forward)
	end
	side = side.Unit
	local frame = CFrame.new(goal)
	for _, lean in LEANS do
		local wand = (side * 0.8 + forearm * lean).Unit
		local y = (-forearm - wand * (-forearm):Dot(wand)).Unit -- the hand's +Y points back to the wrist
		local z = -wand
		frame = CFrame.fromMatrix(goal, y:Cross(z), y, z)
		local wrist = goal - frame:VectorToWorldSpace(arm.grip)
		if (wrist - shoulder).Magnitude <= arm.length * 0.97 then
			break
		end
	end
	return frame
end

-- One piece of the line. `curve0`/`curve1`: how far it bows along its end attachments' axes (the stroke's tangent),
-- so neighbouring pieces meet edge to edge (seen in Studio: straight overlapping pieces showed as a dashed comb).
local function line(
	holder: BasePart,
	a0: Attachment,
	a1: Attachment,
	color: Color3,
	width: number,
	fade: number,
	emission: number,
	curve0: number?,
	curve1: number?
)
	local beam = Instance.new("Beam")
	beam.Attachment0 = a0
	beam.Attachment1 = a1
	beam.Color = ColorSequence.new(color)
	beam.Width0, beam.Width1 = width, width
	beam.FaceCamera = true
	beam.LightEmission = emission
	beam.LightInfluence = 0
	beam.Brightness = GlyphCasting.Look.brightness
	beam.Transparency = NumberSequence.new(fade)
	beam.CurveSize0, beam.CurveSize1 = curve0 or 0, curve1 or 0
	beam.Segments = if curve0 or curve1 then 4 else 1
	beam.Enabled = false
	beam.Parent = holder
	return beam
end

export type CastSpec = {
	character: Model?, -- an R15 rig to animate; without one the tip floats
	frame: CFrame, -- the caster's aim point, facing the way they face
	school: string,
	team: string,
	tier: number,
	drawSeconds: number, -- when the spell goes off; 0: reduce motion (the glyph shows whole, nothing moves)
	duration: number, -- the whole cast, release and recovery included
	folder: Instance,
	fizzle: boolean?, -- P13: the cast fails (Fizzle): the glyph starts, sputters and falls in; nothing is released
}

-- Casts: builds the glyph and plays the whole sequence. Returns the holder part (already in `folder`).
function GlyphCasting.cast(spec: CastSpec): BasePart
	local g = Glyphs.of(spec.school)
	local manner = GlyphCasting.Manners[spec.school] or DEFAULT_MANNER
	local phases = Glyphs.phases(spec.school, spec.tier)
	local reduce = spec.drawSeconds <= 0
	local color = Palette.color(spec.school)
	local place = Glyphs.Place[spec.team] or Glyphs.Place.Players
	local scale = Glyphs.Scale[math.clamp(spec.tier, 1, 4)]
	local half = place.size * scale
	local small = VfxKit.small()

	-- The caster's body (players with an R15 rig; not with reduce motion) and their wand.
	local character = spec.character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local upper = character and character:FindFirstChild("RightUpperArm")
	local wandTip = if character
			and humanoid
			and upper
			and not reduce
		then GlyphCasting.wandTip(character, spec.folder)
		else nil
	local arm = if character and wandTip then GlyphCasting.armOf(character, wandTip) else nil
	local shoulder = arm and arm.shoulder.WorldPosition
	local reach = if arm then arm.reach else 0

	-- The glyph's frame: in front of the caster, facing out (it reads from the front: x to the viewer's right). On a
	-- rig whose arm and wand can't reach all of it, the whole layout shrinks toward the shoulder until they can.
	local center = (spec.frame * CFrame.new(place.right, place.up, -place.forward)).Position
	local R = GlyphCasting.Reach * reach
	if shoulder and R > 0 then
		-- A caster with an arm draws at arm's length in front of their wand shoulder, as big as the arm and wand can
		-- trace (seen in Studio: hung from the aim point and shrunk to fit, it was small and sat on the face). The
		-- farthest corner, out and up, just within reach: 2h^2 + 2h(a+b) + a^2+b^2+c^2 - R^2 = 0.
		local hold = GlyphCasting.Hold
		local a, b, c = math.abs(hold.inward) * R, hold.up * R, hold.forward * R
		center = shoulder
			+ spec.frame.LookVector * c
			+ spec.frame.UpVector * b
			- spec.frame.RightVector * (hold.inward * R)
		local q = (a + b) ^ 2 - 2 * (a * a + b * b + c * c - R * R)
		local most = if q > 0 then (-(a + b) + math.sqrt(q)) / 2 else half
		-- Stronger spells draw bigger, up to the most the arm can trace.
		half = most * (scale / Glyphs.Scale[4]) ^ 0.25
	end
	local glyphFrame = CFrame.lookAt(center, center - spec.frame.LookVector)
	local function local3(p: Glyphs.Point, depth: number?): Vector3
		return Vector3.new(p.x * half, p.y * half, depth or 0)
	end

	local holder = Instance.new("Part")
	holder.Name = "Glyph"
	holder.Anchored, holder.CanCollide, holder.CanQuery, holder.CanTouch = true, false, false, false
	holder.Transparency = 1
	holder.Size = Vector3.one * 0.2
	holder.CFrame = glyphFrame

	-- The line: one attachment per segment end, a white-hot core and its glow per segment, shown as drawn.
	local L = GlyphCasting.Look
	local core = color:Lerp(manner.hot, L.core)
	local widths = if small then { GlyphCasting.GlowWidths[1] } else GlyphCasting.GlowWidths
	type Segment = { at: number, beams: { Beam } }
	local strokes: { { segments: { Segment }, points: { Attachment } } } = {}
	local allBeams: { Beam } = {}
	for s, stroke in g.strokes do
		local points: { Attachment } = {}
		local segments: { Segment } = {}
		local step = GlyphCasting.Step
		local n = #stroke.points
		local index = 1
		local corner: { [Attachment]: boolean } = {}
		while true do
			-- Each point faces along the stroke (its axis is the tangent); a sharp turn is a corner, met straight.
			local here = local3(stroke.points[index])
			local before = local3(stroke.points[math.max(index - step, 1)])
			local after = local3(stroke.points[math.min(index + step, n)])
			local a = Instance.new("Attachment")
			a.Name = `S{s}_{index}`
			local tangent = after - before
			a.CFrame = if tangent.Magnitude > 1e-6
				then CFrame.fromMatrix(here, tangent.Unit, Vector3.zAxis)
				else CFrame.new(here)
			local into, out = here - before, after - here
			corner[a] = into.Magnitude > 1e-6
				and out.Magnitude > 1e-6
				and into.Unit:Dot(out.Unit) < math.cos(math.rad(40))
			a.Parent = holder
			table.insert(points, a)
			if #points > 1 then
				local a0 = points[#points - 1]
				local bow = (a.Position - a0.Position).Magnitude / 3
				local c0 = if corner[a0] then 0 else bow
				local c1 = if corner[a] then 0 else bow
				local beams = {
					line(holder, a0, a, core, GlyphCasting.CoreWidth * scale, 0, L.emission.core, c0, c1),
				}
				for k, w in widths do
					table.insert(beams, line(holder, a0, a, color, w * scale, L.fades[k], L.emission.glow, c0, c1))
				end
				for _, b in beams do
					table.insert(allBeams, b)
				end
				table.insert(segments, { at = stroke.lengths[index], beams = beams })
			end
			if index >= #stroke.points then
				break
			end
			index = math.min(index + step, #stroke.points)
		end
		strokes[s] = { segments = segments, points = points }
	end
	-- The piece still being drawn: from the last finished point to the tip.
	local tipAttachment = Instance.new("Attachment")
	tipAttachment.Name = "Tip"
	tipAttachment.Parent = holder
	local growing =
		{ line(holder, strokes[1].points[1], tipAttachment, core, GlyphCasting.CoreWidth * scale, 0, L.emission.core) }
	for k, w in widths do
		table.insert(
			growing,
			line(holder, strokes[1].points[1], tipAttachment, color, w * scale, L.fades[k], L.emission.glow)
		)
	end

	-- The drawing head: a bright bead at the tip, its light and the school's particles.
	local head = VfxKit.part(holder, manner.hot, Vector3.one * L.bead * scale, glyphFrame, Enum.PartType.Ball, true)
	head.Name = "Head"
	head.Transparency = 1
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = L.range
	light.Brightness = 0
	light.Shadows = false
	light.Parent = head
	local trail = VfxKit.particles(head, color:Lerp(manner.accent, 0.4), manner.trace)
	trail.Rate = manner.rate * L.particles * (if small then 0.5 else 1)
	local ribbon = if manner.ribbon and not reduce
		then VfxKit.trail(head, color, 0.35 * scale, 0.3, manner.accent)
		else nil
	if ribbon then
		ribbon.Enabled = false
	end

	local armIk: IKControl? = nil
	local lookIk: IKControl? = nil
	local target = Instance.new("Attachment")
	target.Name = "WandTarget"
	target.Parent = holder
	local joints: { [string]: Instance } = {}
	local rest: Vector3? = nil
	if character and humanoid and upper and wandTip then
		rest = wandTip.WorldPosition
		target.WorldCFrame = wandTip.WorldCFrame
		local ik = Instance.new("IKControl")
		ik.Name = "GlyphArm"
		ik.Type = Enum.IKControlType.Transform
		ik.ChainRoot = upper
		ik.EndEffector = wandTip
		ik.Target = target
		ik.SmoothTime = 0
		ik.Weight = 0
		ik.Priority = 10
		ik.Parent = humanoid
		armIk = ik
		local headPart = character:FindFirstChild("Head")
		local chest = character:FindFirstChild("UpperTorso")
		if headPart and chest then
			local look = Instance.new("IKControl")
			look.Name = "GlyphLook"
			look.Type = Enum.IKControlType.LookAt
			look.ChainRoot = chest :: Instance
			look.EndEffector = headPart :: Instance
			look.Target = head
			look.SmoothTime = 0.08
			look.Weight = 0
			look.Priority = 9
			look.Parent = humanoid
			lookIk = look
		end
		for _, name in
			if spec.fizzle
				then { "Waist", "Root", "LeftShoulder", "LeftElbow", "Neck" }
				else { "Waist", "Root", "LeftShoulder", "LeftElbow" }
		do
			local found = joint(character :: Model, name)
			if found then
				joints[name] = found
			end
		end
	end

	-- The timeline.
	local route = Glyphs.route(g, phases.trace)
	local a, tr, c, r = phases.anticipation, phases.trace, phases.completion, phases.release
	local releaseAt = a + tr + c
	local recoverAt = releaseAt + r
	local endAt = recoverAt + phases.recovery
	local first = g.strokes[1].points[1]
	local lastStroke = g.strokes[#g.strokes]
	local last = lastStroke.points[#lastStroke.points]
	local raise = (spec.frame * CFrame.new(manner.raise.X, manner.raise.Y, -manner.raise.Z)).Position
	if shoulder and (raise - shoulder).Magnitude > R then
		raise = shoulder + (raise - shoulder).Unit * R
	end
	local thrust = glyphFrame * CFrame.new(0, 0, place.forward * 0.3) -- through the glyph, toward the target
	local rng = Random.new()
	local pose: Pose = REST
	local tipX = 0
	local completed = false
	local released = false
	local drawnUpTo: { number } = {} -- per stroke: distance shown
	local correction = Vector3.zero -- the IK target's offset that puts the tip where it should be
	local lastGoal: Vector3? = nil

	local function showStroke(s: number, distance: number)
		local stroke = strokes[s]
		for _, segment in stroke.segments do
			local on = segment.at <= distance + 1e-6
			for _, b in segment.beams do
				b.Enabled = on
			end
		end
		drawnUpTo[s] = distance
	end
	-- The last finished point of stroke `s` at `distance` (where the growing piece starts).
	local function lastPoint(s: number, distance: number): Attachment
		local stroke = strokes[s]
		local found = stroke.points[1]
		for i, segment in stroke.segments do
			if segment.at <= distance + 1e-6 then
				found = stroke.points[i + 1]
			end
		end
		return found
	end
	local function setGrowing(from: Attachment?, on: boolean)
		for _, b in growing do
			if from then
				b.Attachment0 = from
			end
			b.Enabled = on
		end
	end
	local function poseAt(t: number): Pose
		if t < a then
			return mix(REST, POSES.coil, t / a)
		elseif t < a + tr * 0.25 then
			return mix(POSES.coil, POSES.trace, (t - a) / (tr * 0.25))
		elseif t < releaseAt then
			return mix(POSES.trace, POSES.complete, (t - a - tr * 0.25) / (tr * 0.75 + c))
		elseif t < recoverAt then
			return mix(POSES.complete, POSES.release, (t - releaseAt) / r)
		end
		return mix(POSES.release, REST, (t - recoverAt) / phases.recovery)
	end

	-- School beats at completion and release.
	local function burst(at: Vector3, count: number, o: VfxKit.BurstOptions, tint: Color3)
		local opts = table.clone(o)
		opts.count = if small then math.ceil(count / 2) else count
		VfxKit.burst(holder, CFrame.new(at), tint, opts)
	end
	local function along(n: number): { Vector3 }
		-- n points spread along the glyph's strokes (world space).
		local out = {}
		local total = Glyphs.length(g)
		for i = 1, n do
			local goal = total * (i - 0.5) / n
			for _, stroke in g.strokes do
				if goal <= stroke.length then
					table.insert(out, glyphFrame * local3(Glyphs.pointAt(stroke, goal)))
					break
				end
				goal -= stroke.length
			end
		end
		return out
	end
	local function onComplete()
		local o = table.clone(manner.trace)
		o.speed = NumberRange.new(0.6, 1.6)
		for _, at in along(if small then 3 else 5) do
			burst(at, 2, o, manner.accent:Lerp(color, 0.4))
		end
		if spec.school == "Tempest" and not reduce then
			local points = along(6)
			for i = 2, #points do
				VfxKit.bolt(holder, points[i - 1], points[i], color, {
					width = 0.06,
					jag = 0.15,
					forks = 0,
					seconds = 0.18,
					reduce = false,
					rng = rng,
				})
			end
		end
	end
	local function onRelease()
		local at = glyphFrame.Position
		VfxKit.flash(holder, at, manner.hot:Lerp(color, 0.5), half * 0.7, 0.3, true)
		if reduce then
			return
		end
		local o = table.clone(manner.trace)
		o.speed = NumberRange.new(4, 9)
		o.spread = 180
		o.life = o.life * 0.8
		burst(at, 12, o, color:Lerp(manner.accent, 0.5))
		local out = CFrame.lookAt(at, at + glyphFrame.LookVector) * CFrame.Angles(math.pi / 2, 0, 0)
		if spec.school == "Glacier" or spec.school == "Zephyr" or spec.school == "Verdant" then
			VfxKit.ring(holder, out, color:Lerp(manner.hot, 0.3), half * 0.4, half * 2.2, 0.4)
		end
		if spec.school == "Tempest" then
			for _ = 1, 3 do
				local to = at - glyphFrame.LookVector * 3 + Vector3.new(rng:NextNumber(-1, 1), rng:NextNumber(-1, 1), 0)
				VfxKit.bolt(holder, at, to, color, {
					width = 0.08,
					jag = 0.4,
					forks = 1,
					seconds = 0.2,
					reduce = false,
					rng = rng,
				})
			end
		end
	end

	-- Body transforms: on top of the avatar's own animation each step. If the animation didn't set a joint again
	-- since last step (a joint no track drives), the offset goes on the pose it had before, so it never piles up.
	local lastSet: { [Instance]: CFrame } = {}
	local lastBase: { [Instance]: CFrame } = {}
	local function offset(j: Instance?, cf: CFrame)
		if not j then
			return
		end
		local current: CFrame = (j :: any).Transform
		local base = if lastSet[j] and current == lastSet[j] then lastBase[j] else current
		local set = cf * base;
		(j :: any).Transform = set
		lastSet[j], lastBase[j] = set, base
	end
	local function applyPose(p: Pose)
		-- A fizzle's flinch reads in every school, however restrained its manner (Glacier's is 0.6).
		local A = if spec.fizzle then math.max(manner.amp, 0.9) else manner.amp
		offset(joints.Waist, CFrame.Angles(p.pitch * A, p.yaw * A, 0))
		offset(joints.Root, CFrame.new(0, p.dip * A, 0) * CFrame.Angles(0, p.hipYaw * A, 0))
		offset(joints.LeftShoulder, CFrame.Angles(-p.fwd * A, 0, -p.out * A))
		offset(joints.LeftElbow, CFrame.Angles(p.elbow * A, 0, 0))
		if joints.Neck then
			offset(joints.Neck, CFrame.Angles(p.neck * A, 0, 0))
		end
	end
	local animating = next(joints) ~= nil
	local poseConnection = if animating
		then RunService.PreSimulation:Connect(function()
			applyPose(pose)
		end)
		else nil

	local start = os.clock()
	local previous = 0
	local connection: RBXScriptConnection
	local function finish()
		if connection then
			connection:Disconnect()
		end
		if poseConnection then
			poseConnection:Disconnect()
			poseConnection = nil
			for j, set in lastSet do
				if (j :: any).Transform == set then
					(j :: any).Transform = lastBase[j]
				end
			end
		end
		if armIk then
			armIk:Destroy()
			armIk = nil
		end
		if lookIk then
			lookIk:Destroy()
			lookIk = nil
		end
	end

	-- P13: a fizzling cast (Fizzle). The same raise and glyph, cut short: it flickers, sputters and falls in on
	-- itself; at the pop the wand recoils, the caster flinches back with the free hand up, then lowers the wand.
	local F = Fizzle.Phases
	local fTraceEnd = F.anticipation + F.trace
	local fFalterEnd = fTraceEnd + F.falter
	local fPop = Fizzle.PopAt
	local fFlinchEnd = fPop + F.flinch
	local fRouteSeconds = Fizzle.TraceShare * phases.trace -- the share of the glyph's own route it gets through
	local fizzleLook = Fizzle.look(spec.school)
	local popped, sounded = false, false
	local sputterAt = 0
	-- The pop's sound, burst, smoke and text outlive the cast (SpellEffects removes its holder when the cue ends), so
	-- they go in a group of their own in the battle's effects folder, cleaned up when they are done.
	local fx: Model? = nil
	local function fxGroup(): Model
		if not fx then
			fx = VfxKit.group(spec.folder, Fizzle.Seconds + Fizzle.TextSeconds + 1)
		end
		return fx :: Model
	end
	local holdGoal: Vector3? = nil
	local kick: Vector3? = nil
	local origin: { [Attachment]: Vector3 } = {}
	for _, stroke in strokes do
		for _, point in stroke.points do
			origin[point] = point.Position
		end
	end
	local function wobble(size: number): Vector3
		return Vector3.new(rng:NextNumber(-1, 1), rng:NextNumber(-1, 1), rng:NextNumber(-1, 1)) * size
	end
	local function flicker(amount: number)
		-- The line stutters: it dims and comes back at random, and the light with it.
		local fade = NumberSequence.new(math.clamp(rng:NextNumber(0, amount), 0, 0.95))
		for _, b in allBeams do
			b.Transparency = fade
		end
		light.Brightness = L.light * (1 - rng:NextNumber(0, amount))
	end
	local function fizzlePartial(share: number)
		local left = Glyphs.length(g) * share
		for s, stroke in g.strokes do
			showStroke(s, math.clamp(left, 0, stroke.length))
			left -= stroke.length
		end
	end
	local function pop(tip: Vector3)
		popped = true
		for _, b in allBeams do
			b.Enabled = false
		end
		setGrowing(nil, false)
		head.Transparency = 1
		trail.Enabled = false
		if ribbon then
			ribbon.Enabled = false
		end
		light.Brightness = 0
		local enemy = spec.team == "Enemies"
		FizzleFx.pop(fxGroup(), spec.school, tip, {
			reduce = reduce,
			scale = if enemy then 1.3 else 1,
			glyph = glyphFrame.Position,
			facing = spec.frame,
			textAt = spec.frame.Position + Vector3.new(0, Fizzle.TextHeight + (if enemy then 1.5 else 0), 0),
		})
	end
	local function fizzlePose(t: number): Pose
		if t < F.anticipation then
			return mix(REST, POSES.coil, t / F.anticipation)
		elseif t < fTraceEnd then
			return mix(POSES.coil, POSES.trace, (t - F.anticipation) / (F.trace * 0.5))
		elseif t < fPop then
			return mix(POSES.trace, POSES.falter, (t - fTraceEnd) / F.falter)
		elseif t < fFlinchEnd then
			return mix(POSES.falter, POSES.flinch, (t - fPop) / (F.flinch * 0.6))
		end
		local k = (t - fFlinchEnd) / F.recovery
		if k < 0.45 then
			return mix(POSES.flinch, POSES.slump, k / 0.45)
		end
		return mix(POSES.slump, REST, (k - 0.45) / 0.55)
	end
	local function fizzleStep(t: number)
		if reduce then
			if not popped then
				local fade = NumberSequence.new(math.clamp(0.3 + 0.4 * t / Fizzle.ReducedPopAt, 0, 0.9))
				for _, b in allBeams do
					b.Transparency = fade
				end
				if t >= Fizzle.ReducedPopAt then
					pop(glyphFrame.Position)
				end
			end
			if t >= spec.duration then
				finish()
			end
			return
		end
		if not sounded and t >= fPop - Fizzle.SoundLead then
			sounded = true
			FizzleFx.sound(fxGroup(), spec.school, glyphFrame.Position)
		end
		local goal: Vector3
		if t < F.anticipation then
			local k = t / F.anticipation
			local from = rest or (glyphFrame * local3(first))
			goal = if k < 0.6
				then from:Lerp(raise, smooth(k / 0.6))
				else raise:Lerp(glyphFrame * local3(first), smooth((k - 0.6) / 0.4))
			light.Brightness = L.light * 0.8 * k
			head.Transparency = 1 - 0.8 * k
			trail.Enabled = true
		elseif t < fTraceEnd then
			-- The glyph starts as usual (a little hurried); from FlickerFrom on the line flickers and the tip wavers.
			local k = (t - F.anticipation) / F.trace
			local tip = Glyphs.tipAt(g, route, k * fRouteSeconds)
			local depth = if tip.lifting then 0.35 * math.sin(math.pi * tip.lift) else 0
			goal = glyphFrame * local3(tip.point, depth)
			local behind = Glyphs.tipAt(g, route, math.max(previous - F.anticipation, 0) / F.trace * fRouteSeconds)
			for s = 1, #strokes do
				local distance = if s < behind.stroke
					then g.strokes[s].length
					elseif s == behind.stroke then behind.drawn
					else 0
				if drawnUpTo[s] ~= distance then
					showStroke(s, distance)
				end
			end
			setGrowing(lastPoint(behind.stroke, behind.drawn), not tip.lifting)
			head.Transparency = 0
			light.Brightness = L.light
			if ribbon then
				ribbon.Enabled = not tip.lifting
			end
			if k > Fizzle.FlickerFrom then
				local unstable = (k - Fizzle.FlickerFrom) / (1 - Fizzle.FlickerFrom)
				flicker(0.5 * unstable)
				goal += wobble(0.04 * unstable)
			end
			holdGoal = goal
		elseif t < fPop then
			-- It sputters: the wand jitters and spits sparks, drawn a little back toward the body (the hesitation);
			-- then every point of the glyph falls in to its middle, brightening as it goes.
			setGrowing(nil, false)
			if ribbon then
				ribbon.Enabled = false
			end
			local base = holdGoal or glyphFrame.Position
			local back = if shoulder
				then (shoulder - base) * 0.12 * smooth((t - fTraceEnd) / F.falter)
				else Vector3.zero
			goal = base + back + wobble(0.07)
			if t - sputterAt > 0.07 then
				sputterAt = t
				VfxKit.burst(holder, CFrame.new(if wandTip then wandTip.WorldPosition else goal), color, {
					count = if small then 1 else 2,
					speed = NumberRange.new(1, 3),
					size = 0.14,
					life = 0.3,
					accel = Vector3.new(0, -fizzleLook.fall, 0),
					fade = Color3.fromHex(fizzleLook.smoke),
				})
			end
			if t < fFalterEnd then
				flicker(0.85)
			else
				local k = smooth((t - fFalterEnd) / F.collapse)
				for point, p in origin do
					point.Position = p * (1 - k)
				end
				local fade = NumberSequence.new(0.1 * (1 - k))
				for _, b in allBeams do
					b.Transparency = fade
					b.Brightness = L.brightness * (1 + 1.2 * k)
				end
				light.Brightness = L.light * (1 + k)
			end
		else
			local from = holdGoal or glyphFrame.Position
			if not popped then
				local tip = if wandTip then wandTip.WorldPosition else from
				pop(tip)
				kick = tip - spec.frame.LookVector * 0.9 + Vector3.new(0, 0.6, 0) -- the wand jumps back and up
			end
			local recoil = kick or from
			if t < fFlinchEnd then
				goal = from:Lerp(recoil, 1 - (1 - (t - fPop) / F.flinch) ^ 3)
			else
				-- The wand drops in disappointment, below the shoulder, as the arm lets go.
				local lowered = if shoulder
					then shoulder + spec.frame.LookVector * 0.45 * R - Vector3.new(0, 0.55 * R, 0)
					else recoil - Vector3.new(0, 1, 0)
				goal = recoil:Lerp(lowered, smooth((t - fFlinchEnd) / F.recovery))
			end
			if t >= Fizzle.Seconds then
				finish()
				return
			end
		end
		local weight = if t < F.anticipation
			then smooth(t / (F.anticipation * 0.6))
			elseif t < fFlinchEnd then 1
			else 1 - smooth((t - fFlinchEnd) / F.recovery)
		if armIk then
			target.WorldCFrame = if arm then GlyphCasting.aim(arm, goal, spec.frame.LookVector) else CFrame.new(goal)
			armIk.Weight = weight
		end
		if lookIk then
			-- The head watches the glyph until the pop, then is free to flinch back (the Neck pose).
			lookIk.Weight = if t < fPop then 0.65 * weight else 0.65 * (1 - smooth((t - fPop) / 0.08))
		end
		if not popped then
			local at = if wandTip then wandTip.WorldPosition else goal
			head.CFrame = CFrame.new(at)
			tipAttachment.WorldPosition = at
		end
		if animating then
			pose = fizzlePose(t)
		end
		previous = t
	end

	if reduce and spec.fizzle then
		-- Reduce motion: the half-drawn glyph at once; it dims, then puffs out (fizzleStep).
		fizzlePartial(Fizzle.TraceShare)
		head.Transparency = 1
	elseif reduce then
		-- Reduce motion: the whole glyph at once, a soft glow, then it fades.
		for s, stroke in g.strokes do
			showStroke(s, stroke.length)
		end
		head.Transparency = 1
	end

	connection = RunService.RenderStepped:Connect(function()
		local t = (os.clock() - start) * GlyphCasting.TimeScale
		if not holder.Parent then
			finish()
			return
		end
		if spec.fizzle then
			fizzleStep(t)
			return
		end
		if reduce then
			local k = math.clamp(t / math.max(spec.duration, 0.1), 0, 1)
			local fade = NumberSequence.new(0.3 + 0.7 * k)
			for _, b in allBeams do
				b.Transparency = fade
			end
			if k >= 1 then
				finish()
			end
			return
		end

		-- Where the wand should be now, and where the line has reached (a frame behind: where the tip truly is).
		local goal: Vector3
		local penDown = false
		if t < a then
			local k = t / a
			local from = rest or (glyphFrame * local3(first))
			goal = if k < 0.6
				then from:Lerp(raise, smooth(k / 0.6))
				else raise:Lerp(glyphFrame * local3(first), smooth((k - 0.6) / 0.4))
			light.Brightness = L.light * 0.8 * k
			head.Transparency = 1 - 0.8 * k
			trail.Enabled = true
		elseif t < a + tr then
			local tip = Glyphs.tipAt(g, route, t - a)
			local depth = if tip.lifting then 0.35 * math.sin(math.pi * tip.lift) else 0
			goal = glyphFrame * local3(tip.point, depth)
			tipX = tip.point.x
			-- The line reaches where the tip was a frame ago (the arm follows its target a frame late).
			local behind = Glyphs.tipAt(g, route, math.max(previous - a, 0))
			for s = 1, #strokes do
				local distance = if s < behind.stroke
					then g.strokes[s].length
					elseif s == behind.stroke then behind.drawn
					else 0
				if drawnUpTo[s] ~= distance then
					showStroke(s, distance)
				end
			end
			penDown = not tip.lifting
			setGrowing(lastPoint(behind.stroke, behind.drawn), penDown)
			head.Transparency = 0
			light.Brightness = L.light
			if ribbon then
				ribbon.Enabled = penDown
			end
		elseif t < releaseAt then
			if not completed then
				completed = true
				for s, stroke in g.strokes do
					showStroke(s, stroke.length)
				end
				setGrowing(nil, false)
				trail.Enabled = false
				onComplete()
			end
			local k = (t - a - tr) / c
			goal = (glyphFrame * local3(last)):Lerp(glyphFrame.Position, 0.25 * smooth(k))
			-- The finished glyph flares brighter.
			local w = 1 + 0.5 * math.sin(math.pi * k)
			for _, b in allBeams do
				b.Brightness = L.brightness * w
			end
			light.Brightness = L.light * (1.2 + 0.8 * math.sin(math.pi * k))
		else
			if not released then
				released = true
				onRelease()
				if ribbon then
					ribbon.Enabled = false
				end
			end
			local k = math.clamp((t - releaseAt) / (endAt - releaseAt), 0, 1)
			local burstK = math.clamp((t - releaseAt) / r, 0, 1)
			goal = if t < recoverAt
				then (glyphFrame * local3(last)):Lerp(thrust.Position, burstK * burstK)
				else thrust.Position
			-- The glyph bursts: it swells and fades out fast.
			local fade = NumberSequence.new(math.clamp(burstK * 1.2, 0, 1))
			for _, b in allBeams do
				b.Transparency = fade
			end
			holder.CFrame = glyphFrame * CFrame.new(0, 0, 0.6 * burstK) -- pushed out toward the target
			head.Transparency = math.clamp(k * 2, 0, 1)
			light.Brightness = L.light * 1.2 * (1 - k)
			if t >= endAt then
				finish()
				return
			end
		end

		-- The arm and head follow; weights ease in over the lift and out over the recovery.
		local weight = if t < a
			then smooth(t / (a * 0.6))
			elseif t < recoverAt then 1
			else 1 - smooth((t - recoverAt) / phases.recovery)
		if armIk then
			-- What the solver and the body's sway leave between tip and target is fed back (seen in Studio: ~0.1 stud
			-- off on its own, more as the torso turns), so the tip stays on the line.
			if lastGoal and wandTip and t >= a then
				local err = lastGoal - wandTip.WorldPosition
				if err.Magnitude < 1 then
					correction += err * 0.6
					if correction.Magnitude > 0.8 then
						correction = correction.Unit * 0.8
					end
				end
			end
			local aimed = goal + correction
			target.WorldCFrame = if arm then GlyphCasting.aim(arm, aimed, spec.frame.LookVector) else CFrame.new(aimed)
			lastGoal = goal
			armIk.Weight = weight
		end
		if lookIk then
			lookIk.Weight = 0.65 * weight
		end
		-- The bead sits on the real wand tip when there is one (the arm got as close as it could).
		local at = if wandTip then wandTip.WorldPosition else goal
		head.CFrame = CFrame.new(at)
		tipAttachment.WorldPosition = at
		-- The body: the school's pose for this beat, turning after the wand while tracing.
		if animating then
			local p = poseAt(t)
			if t >= a and t < a + tr then
				local follow = 0.12 * tipX
				local sway = manner.sway * math.sin(t * 9)
				local jitter = manner.jitter * rng:NextNumber(-1, 1)
				p = table.clone(p) :: any
				p.yaw += follow + jitter
				p.pitch += sway * 0.5 + jitter * 0.5
				p.hipYaw += sway
			end
			pose = p
		end
		previous = t
	end)
	holder.Destroying:Once(finish)
	holder.Parent = spec.folder
	return holder
end

-- Draws the cast for one Rune cue in a battle. Returns the holder part, or nil if it can't be drawn.
function GlyphCasting.draw(view: ArenaView.ArenaView, cue: Cue, folder: Folder): BasePart?
	local from = cue.fromId and ArenaView.castFrame(view, cue.fromId)
	if not (cue.rune and from) then
		return nil
	end
	local team = "Players"
	for _, p in if view.snapshot then view.snapshot.participants else {} do
		if p.id == cue.fromId then
			team = p.team
		end
	end
	local character = if team == "Players" then ArenaView.characterAt(view, cue.fromId :: string) else nil
	return GlyphCasting.cast({
		character = character,
		frame = from,
		school = cue.rune,
		team = team,
		tier = cue.tier or 1,
		drawSeconds = cue.drawSeconds or 0,
		duration = cue.duration,
		folder = folder,
		fizzle = cue.fizzle,
	})
end

return GlyphCasting
