--!strict
-- Plays the clips authored in Blender (Aldmere-Reference/blender; format notes in export.py).
-- Each clip stores the exact Blender keyframe poses; between keys we ease with clamped cubic (Hermite)
-- curves, the same shape as Blender's auto-clamped bezier interpolation.
--
-- A pose is an array of 8 CFrames:
--   1 RootJoint (HRP -> Torso)  2 RightHip (Torso -> leg)  3 LeftHip   -- full offsets
--   4 Neck  5 RightShoulder  6 LeftShoulder  7 Grip  8 ShieldGrip     -- rotations about fixed pivots
-- Walk clips hold 3: Torso, RightLeg, LeftLeg, all relative to the HumanoidRootPart.
local Anims = script.Parent:WaitForChild("Anims")

local AnimPlayer = {}

export type Pose = { CFrame }
export type Clip = {
	name: string,
	layout: string,
	fps: number,
	keys: { number },
	first: number,
	last: number,
	loop: boolean,
	wind: number?,
	impact: number?,
	joints: number,
	vals: { { number } }, -- per key: 7 numbers per joint (x, y, z, qx, qy, qz, qw)
	tans: { { number } }, -- per key: slope of each number, per frame
}

-- Fixed pivots (pivot in Part0, pivot in Part1) for the rotation-only joints 4..8. Must match export.py.
local PIVOTS = {
	[4] = { Vector3.new(0, 1, 0), Vector3.new(0, -0.5, 0) },
	[5] = { Vector3.new(1.25, 0.5, 0), Vector3.new(-0.25, 0.5, 0) },
	[6] = { Vector3.new(-1.25, 0.5, 0), Vector3.new(0.25, 0.5, 0) },
	[7] = { Vector3.new(0, -0.95, 0), Vector3.zero },
	[8] = { Vector3.new(-0.35, -0.45, 0), Vector3.zero },
}

local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local lookup: { [number]: number } = {}
for i = 1, #B64 do
	lookup[string.byte(B64, i)] = i - 1
end

local function decode(s: string): buffer
	local clean = s:gsub("=", "")
	local outLen = math.floor(#clean * 3 / 4)
	local b = buffer.create(outLen)
	local o = 0
	for i = 1, #clean, 4 do
		local a, c, d, e = string.byte(clean, i, i + 3)
		local n = bit32.lshift(lookup[a], 18) + bit32.lshift(c and lookup[c] or 0, 12)
			+ bit32.lshift(d and lookup[d] or 0, 6) + (e and lookup[e] or 0)
		for k = 0, 2 do
			if o < outLen then
				buffer.writeu8(b, o, bit32.band(bit32.rshift(n, 16 - k * 8), 255))
				o += 1
			end
		end
	end
	return b
end

local function build(name: string, raw: any): Clip
	local b = decode(raw.data)
	local cursor = 0
	local function i16(scale: number): number
		local v = buffer.readi16(b, cursor)
		cursor += 2
		return v / scale
	end
	local walk = raw.layout == "Walk"
	local joints = walk and 3 or 8
	local keys: { number } = raw.keys
	local vals: { { number } } = {}
	for k = 1, #keys do
		local v = table.create(joints * 7, 0)
		for j = 1, joints do
			local o = (j - 1) * 7
			if walk or j <= 3 then
				v[o + 1], v[o + 2], v[o + 3] = i16(1000), i16(1000), i16(1000)
			end
			v[o + 4], v[o + 5], v[o + 6], v[o + 7] = i16(32767), i16(32767), i16(32767), i16(32767)
			-- keep each quaternion in the same hemisphere as the previous key so curves take the short way
			local prev = vals[k - 1]
			if prev then
				local dot = v[o + 4] * prev[o + 4] + v[o + 5] * prev[o + 5] + v[o + 6] * prev[o + 6] + v[o + 7] * prev[o + 7]
				if dot < 0 then
					for q = 4, 7 do
						v[o + q] = -v[o + q]
					end
				end
			end
		end
		vals[k] = v
	end
	-- clamped tangents: zero at the ends of one-shot clips and wherever a value turns around
	local n = #keys
	local span = keys[n] - keys[1]
	local tans: { { number } } = {}
	for k = 1, n do
		local t = table.create(joints * 7, 0)
		local kp, kn = k - 1, k + 1
		local tp, tn = keys[kp] or 0, keys[kn] or 0
		if raw.loop then
			if k == 1 then
				kp, tp = n - 1, keys[n - 1] - span
			end
			if k == n then
				kn, tn = 2, keys[2] + span
			end
		end
		if vals[kp] and vals[kn] and n > 2 then
			for c = 1, joints * 7 do
				local a, m, z = vals[kp][c], vals[k][c], vals[kn][c]
				if (m - a) * (z - m) > 0 then
					t[c] = (z - a) / (tn - tp)
				end
			end
		end
		tans[k] = t
	end
	return {
		name = name,
		layout = raw.layout,
		fps = raw.fps,
		keys = keys,
		first = keys[1],
		last = keys[n],
		loop = raw.loop,
		wind = raw.wind,
		impact = raw.impact,
		joints = joints,
		vals = vals,
		tans = tans,
	}
end

local clips: { [string]: Clip } = {}
for _, m in Anims:GetChildren() do
	if m:IsA("ModuleScript") then
		for name, raw in require(m) :: any do
			clips[name] = build(name, raw)
		end
	end
end

function AnimPlayer.Get(name: string): Clip?
	return clips[name]
end

function AnimPlayer.Lerp(a: Pose, b: Pose, t: number): Pose
	local out = table.create(#a)
	for i = 1, #a do
		out[i] = a[i]:Lerp(b[i], t)
	end
	return out
end

-- Pose at a Blender frame number (fractional). Loops wrap; one-shots clamp.
function AnimPlayer.Sample(clip: Clip, frame: number): Pose
	local keys = clip.keys
	local n = #keys
	local span = clip.last - clip.first
	local f = frame - clip.first
	if clip.loop and span > 0 then
		f %= span
	else
		f = math.clamp(f, 0, span)
	end
	f += clip.first
	local k = 1
	while k < n - 1 and keys[k + 1] <= f do
		k += 1
	end
	local pose: Pose = table.create(clip.joints)
	local v0, v1, m0, m1 = clip.vals[k], clip.vals[math.min(k + 1, n)], clip.tans[k], clip.tans[math.min(k + 1, n)]
	local dt = (keys[math.min(k + 1, n)] - keys[k])
	local s = dt > 0 and math.clamp((f - keys[k]) / dt, 0, 1) or 0
	local s2, s3 = s * s, s * s * s
	local h00, h10, h01, h11 = 2 * s3 - 3 * s2 + 1, s3 - 2 * s2 + s, -2 * s3 + 3 * s2, s3 - s2
	local function c(i: number): number
		return h00 * v0[i] + h10 * dt * m0[i] + h01 * v1[i] + h11 * dt * m1[i]
	end
	for j = 1, clip.joints do
		local o = (j - 1) * 7
		local qx, qy, qz, qw = c(o + 4), c(o + 5), c(o + 6), c(o + 7)
		local len = math.sqrt(qx * qx + qy * qy + qz * qz + qw * qw)
		if len < 1e-6 then
			qx, qy, qz, qw, len = 0, 0, 0, 1, 1
		end
		pose[j] = CFrame.new(c(o + 1), c(o + 2), c(o + 3), qx / len, qy / len, qz / len, qw / len)
	end
	return pose
end

-- Motor C0 for joint i of a pose (C1 is identity for every animated joint).
function AnimPlayer.C0(pose: Pose, i: number): CFrame
	local piv = PIVOTS[i]
	if not piv then
		return pose[i]
	end
	return CFrame.new(piv[1]) * pose[i] * CFrame.new(-piv[2])
end

return AnimPlayer
