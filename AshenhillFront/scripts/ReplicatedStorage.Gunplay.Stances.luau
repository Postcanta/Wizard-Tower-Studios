--[[
	Stances (shared): the stance table and the hitbox layout for each stance.

	The server owns a character's stance (char attribute "Stance") and its hitboxes:
	invisible boxes in char.Hitboxes, one per hit zone (Config.HitZones names), welded
	to the HumanoidRootPart. Bullets register on these boxes only, never on the
	visible limbs, so hits don't depend on animations or on each client's local
	aim-bend. Clients may predict a stance change but the server decides.

	Layout = each body part's rest pose (from the rig's joints, no animation),
	then per-stance overrides. When armed, the arms are in a rifle-ready pose.
	A stance that needs a new body shape (prone, lean: Phase B) adds overrides here.
]]

local Config = require(script.Parent.Config)

local Stances = {}

-- HipDrop: how much lower the HumanoidRootPart rides than standing (studs).
-- Hip: a fixed HipHeight instead (prone). Never 0: a root resting on the
--   ground fights the floor and can fling the character.
-- Pose: whole-body pose applied at the root joint (see applyPose).
-- Transition: seconds you can't shoot when entering or leaving this stance.
-- Camera: Humanoid.CameraOffset (root space) so the eye sits at the head.
Stances.List = {
	Stand = { HipDrop = 0, Enabled = true, Transition = 0, Camera = Vector3.zero },
	Crouch = { HipDrop = Config.Movement.CrouchHipHeightDrop, Enabled = true, Transition = 0, Camera = Vector3.zero },
	Prone = { Hip = 0.3, Enabled = true, Transition = 0.9, Camera = Vector3.new(0, -1.05, -2.15) }, -- eye at the raised head
}

-- HipHeight for a stance, from the body's standing HipHeight
function Stances.hipHeight(stance: string, defaultHip: number): number
	local def = Stances.List[stance]
	if def.Hip then
		return def.Hip
	end
	return math.max(0.3, defaultHip - (def.HipDrop or 0))
end

-- seconds you can't shoot when going from one stance to another
function Stances.transition(from: string, to: string): number
	return math.max(Stances.List[from].Transition, Stances.List[to].Transition)
end

-- Prone body pose, root space: lay the body forward (face down) about the hip
-- joint at (0, -1, 0), then lift it so the torso clears the ground. At prone
-- HipHeight 0.3 the joint is 0.3 above the ground, so a lift of 0.4 puts the
-- torso's centre ~0.7 above it (bottom ~0.2), head forward, legs behind.
local HIP = Vector3.new(0, -1, 0)
Stances.PRONE_POSE = CFrame.new(0, 0.4, 0) * CFrame.new(HIP) * CFrame.Angles(-math.pi / 2, 0, 0) * CFrame.new(-HIP)

-- A prone rifleman props the chest up and lifts the head to look forward:
-- the waist bends back PRONE_WAIST and the neck PRONE_NECK (body-local X axis,
-- positive = backward). Applied to the visible body by ThirdPerson / BodyPose
-- through the Waist and Neck joints, and to the hitboxes in layout().
Stances.PRONE_WAIST = math.rad(15)
Stances.PRONE_NECK = math.rad(75)
local WAIST_PIVOT = Vector3.new(0, -0.6, 0) -- rest space, where the Waist joint sits
local NECK_PIVOT = Vector3.new(0, 1.05, 0) -- rest space, top of the upper torso
local function bendAbout(p: Vector3, angle: number): CFrame
	return CFrame.new(p) * CFrame.Angles(angle, 0, 0) * CFrame.new(-p)
end
local PRONE_WAIST_CF = bendAbout(WAIST_PIVOT, Stances.PRONE_WAIST)
local PRONE_NECK_CF = bendAbout(NECK_PIVOT, Stances.PRONE_NECK)

-- Waist and neck bend (radians about body X) for a body: prone chest-up plus a
-- share of the aim pitch. Used by ThirdPerson (armed) and BodyPose (unarmed).
function Stances.upperBend(stance: string?, pitch: number): (number, number)
	if stance == "Prone" then
		return Stances.PRONE_WAIST + pitch * 0.3, Stances.PRONE_NECK + pitch * 0.45
	end
	return pitch * 0.45, pitch * 0.45
end

-- rest-space CFrame of a body part in the prone pose (chest up, head up)
local UPPER_ZONES = {
	Head = true, UpperTorso = true,
	LeftUpperArm = true, RightUpperArm = true, LeftLowerArm = true, RightLowerArm = true,
	LeftHand = true, RightHand = true,
}
function Stances.pronePart(zone: string, rest: CFrame): CFrame
	local cf = rest
	if zone == "Head" then
		cf = PRONE_NECK_CF * cf
	end
	if UPPER_ZONES[zone] then
		cf = PRONE_WAIST_CF * cf
	end
	return Stances.PRONE_POSE * cf
end

-- Space the lying body needs (root space at prone height): checked before going
-- prone. Bottom kept above the ground so the floor itself doesn't count.
Stances.PRONE_FOOTPRINT = { CFrame = CFrame.new(0, -0.55, -0.6), Size = Vector3.new(1.9, 0.8, 5.2) }

-- Set a body joint's offset from its original one: makeCFrame(base) -> new.
-- The rig's joints are AnimationConstraints (C0 is read-only), so their
-- Attachment0 is moved instead; a Motor6D gets its C0 set. The original offset
-- is remembered in the attribute GunplayBaseCFrame. Returns ok.
-- Server writes replicate to everyone; client writes are local (own-body
-- prediction, or how this client draws someone else's body).
function Stances.poseJoint(joint: Instance?, makeCFrame: (CFrame) -> CFrame): boolean
	if not joint then
		return false
	end
	return (pcall(function()
		local holder: Instance = joint
		local prop = "C0"
		if joint:IsA("AnimationConstraint") then
			holder = (joint :: any).Attachment0
			prop = "CFrame"
		elseif not joint:IsA("Motor6D") then
			error("unknown joint type")
		end
		local base = holder:GetAttribute("GunplayBaseCFrame")
		if typeof(base) ~= "CFrame" then
			base = (holder :: any)[prop]
			holder:SetAttribute("GunplayBaseCFrame", base)
		end
		(holder :: any)[prop] = makeCFrame(base)
	end))
end

-- Pose the visible body for a stance at the root joint (prone lies it down).
function Stances.applyPose(model: Model, stance: string): boolean
	local lower = model:FindFirstChild("LowerTorso")
	local pose = (stance == "Prone") and Stances.PRONE_POSE or CFrame.identity
	return Stances.poseJoint(lower and lower:FindFirstChild("Root"), function(base)
		return pose * base
	end)
end

---------------------------------------------------------------- lean
-- Lean: -1 (full left) .. 1 (full right), standing or crouched only. The upper
-- body (head, torso, arms) tips sideways about the waist; hitboxes follow in
-- LEAN_STEP steps so leaning doesn't flood the network.
Stances.LEAN_ANGLE = math.rad(22)
Stances.LEAN_PIVOT = Vector3.new(0, -0.6, 0) -- waist, root space
Stances.LEAN_STEP = 0.25
local EYE_ABOVE_PIVOT = 2.1 -- the first-person eye (root + 1.5) above the waist
Stances.LEAN_SHIFT = math.sin(Stances.LEAN_ANGLE) * EYE_ABOVE_PIVOT -- head shift at full lean (~0.8)
Stances.HEAD_CLEARANCE = 0.6 -- kept from walls: the head hitbox is ~0.58 half-wide

local UPPER = {
	Head = true, UpperTorso = true,
	LeftUpperArm = true, RightUpperArm = true, LeftLowerArm = true, RightLowerArm = true,
	LeftHand = true, RightHand = true,
}
Stances.UPPER_BODY = UPPER

function Stances.canLean(stance: string?): boolean
	return stance == "Stand" or stance == "Crouch"
end

-- Root-space transform that leans the upper body (positive = right).
function Stances.leanPose(lean: number): CFrame
	local p = Stances.LEAN_PIVOT
	return CFrame.new(p) * CFrame.Angles(0, 0, -lean * Stances.LEAN_ANGLE) * CFrame.new(-p)
end

-- First-person camera for a lean: extra CameraOffset (root space) and roll.
function Stances.leanCamera(lean: number): (Vector3, number)
	local a = lean * Stances.LEAN_ANGLE
	return Vector3.new(math.sin(a) * EYE_ABOVE_PIVOT, (math.cos(a) - 1) * EYE_ABOVE_PIVOT, 0), -a * 0.5
end

-- How far can we lean toward `side` (+1/-1) when the nearest wall that way is
-- `dist` studs from the head? Returns 0..1.
function Stances.leanRoom(dist: number): number
	return math.clamp((dist - Stances.HEAD_CLEARANCE) / Stances.LEAN_SHIFT, 0, 1)
end

Stances.Default = "Stand"
Stances.MinInterval = 0.2 -- seconds between accepted changes
Stances.FolderName = "Hitboxes"

function Stances.valid(name: any): boolean
	return typeof(name) == "string" and Stances.List[name] ~= nil and Stances.List[name].Enabled
end

-- Box along a segment a -> b (root space), length on Z.
local function segment(a: Vector3, b: Vector3, thick: number)
	return { Size = Vector3.new(thick, thick, (b - a).Magnitude + thick * 0.5), CFrame = CFrame.lookAt((a + b) / 2, b) }
end

-- Rifle-ready arms (root space: +X right, +Y up, -Z forward). Matches the
-- third-person hold: right hand at the grip under the cheek, left hand forward on
-- the fore-end.
local R_SHOULDER, R_ELBOW, R_HAND = Vector3.new(1.0, 0.8, 0), Vector3.new(1.1, 0.05, -0.45), Vector3.new(0.45, 0.45, -1.15)
local L_SHOULDER, L_ELBOW, L_HAND = Vector3.new(-1.0, 0.8, 0), Vector3.new(-0.75, 0.15, -0.95), Vector3.new(0.15, 0.5, -1.95)

-- shoulder joint of a body (root space), from its rest upper arm
local function shoulderOf(arm)
	return Vector3.new(arm.CFrame.X * 0.67, arm.CFrame.Y + arm.Size.Y * 0.35, 0)
end

-- Rifle-ready arms for this body: shoulders from its own rest pose (bodies
-- differ in width), elbows and hands at the rifle.
local function armedArms(rest)
	local out = {}
	for _, s in ipairs({ { "Right", R_SHOULDER, R_ELBOW, R_HAND }, { "Left", L_SHOULDER, L_ELBOW, L_HAND } }) do
		local side, refShoulder, elbow, hand = s[1], s[2], s[3], s[4]
		local ua = rest[side .. "UpperArm"]
		local shoulder = ua and shoulderOf(ua) or refShoulder
		elbow += Vector3.new(shoulder.X - refShoulder.X, 0, 0)
		out[side .. "UpperArm"] = segment(shoulder, elbow, 0.9)
		out[side .. "LowerArm"] = segment(elbow, hand, 0.85)
		out[side .. "Hand"] = { Size = Vector3.new(0.8, 0.8, 0.8), CFrame = CFrame.new(hand) }
	end
	return out
end

-- Crouched legs: the root rides `drop` lower but the feet stay on the ground,
-- so each leg folds (knee forward), as BodyPose bends them with IK.
local function crouchLegs(rest, drop: number)
	local out = {}
	for _, side in ipairs({ "Left", "Right" }) do
		local U, Lw, F = rest[side .. "UpperLeg"], rest[side .. "LowerLeg"], rest[side .. "Foot"]
		if U and Lw and F then
			local x = U.CFrame.X
			local hip = Vector3.new(x, U.CFrame.Y + U.Size.Y * 0.4, 0)
			local foot = F.CFrame.Position + Vector3.new(0, drop, 0)
			local ankle = Vector3.new(x, foot.Y + F.Size.Y * 0.5 + 0.05, 0)
			local a, b = U.Size.Y * 0.85, Lw.Size.Y * 0.85
			local D = math.min((ankle - hip).Magnitude, a + b - 0.01)
			local t = (a * a - b * b + D * D) / (2 * D)
			local h = math.sqrt(math.max(a * a - t * t, 0))
			local knee = hip + (ankle - hip).Unit * t + Vector3.new(0, 0, -h)
			out[side .. "UpperLeg"] = segment(hip, knee, U.Size.X)
			out[side .. "LowerLeg"] = segment(knee, ankle, Lw.Size.X)
			out[side .. "Foot"] = { Size = F.Size, CFrame = CFrame.new(foot) }
		end
	end
	return out
end

-- Prone with a rifle: elbows down on the ground, hands up at the rifle in front
-- of the face (where ThirdPerson's hand IK puts them).
local function proneArmedArms(rest)
	local out = {}
	local head = rest.Head and Stances.pronePart("Head", rest.Head.CFrame).Position or Vector3.new(0, 0.37, -2)
	for _, s in ipairs({ { "Right", 1, Vector3.new(0.45, -0.35, -0.4) }, { "Left", -1, Vector3.new(0.1, -0.35, -1.3) } }) do
		local side, sign, handOff = s[1], s[2], s[3]
		local ua = rest[side .. "UpperArm"]
		if ua then
			local shoulder = (Stances.pronePart("UpperTorso", CFrame.new(shoulderOf(ua)))).Position
			local hand = head + handOff
			local elbow = (shoulder + hand) / 2 + Vector3.new(sign * 0.35, -0.35, 0)
			out[side .. "UpperArm"] = segment(shoulder, elbow, 0.9)
			out[side .. "LowerArm"] = segment(elbow, hand, 0.85)
			out[side .. "Hand"] = { Size = Vector3.new(0.8, 0.8, 0.8), CFrame = CFrame.new(hand) }
		end
	end
	return out
end

-- Per-stance overrides of the rest pose: [stance] = { [zone] = { Size, CFrame } }.
local OVERRIDES = {
	Stand = {},
	Crouch = {}, -- legs: crouchLegs, see layout
	Prone = {}, -- whole-body pose instead (PRONE_POSE), see layout
}

--[[
	rest: { [zone] = { Size = Vector3, CFrame = CFrame (root space) } }
	returns the same shape for the given stance / armed state
]]
function Stances.layout(rest, stance: string, armed: boolean, lean: number?)
	local out = {}
	local function put(boxes)
		for zone, box in pairs(boxes) do
			if out[zone] then
				out[zone] = box
			end
		end
	end
	if stance == "Prone" then
		-- the whole body lies down (legs straight back, as BodyPose lays them);
		-- with a rifle the arms come forward to it
		for zone, box in pairs(rest) do
			out[zone] = { Size = box.Size, CFrame = Stances.pronePart(zone, box.CFrame) }
		end
		if armed then
			put(proneArmedArms(rest))
		end
		return out
	end
	for zone, box in pairs(rest) do
		out[zone] = box
	end
	put(OVERRIDES[stance] or {})
	if stance == "Crouch" then
		put(crouchLegs(rest, Stances.List.Crouch.HipDrop))
	end
	if armed then
		put(armedArms(rest))
	end
	if lean and lean ~= 0 and Stances.canLean(stance) then
		local L = Stances.leanPose(lean)
		for zone, box in pairs(out) do
			if UPPER[zone] then
				out[zone] = { Size = box.Size, CFrame = L * box.CFrame }
			end
		end
	end
	return out
end

-- The model a hitbox part belongs to, or nil if `inst` is not a hitbox.
function Stances.hitboxOwner(inst: Instance): Model?
	local folder = inst.Parent
	if folder and folder.Name == Stances.FolderName and folder:IsA("Folder") then
		local model = folder.Parent
		if model and model:IsA("Model") and model:FindFirstChildOfClass("Humanoid") then
			return model
		end
	end
	return nil
end

return Stances
