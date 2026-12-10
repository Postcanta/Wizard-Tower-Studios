--!strict
-- Battle camera geometry (P8e). Owner: A. Pure math on plain {x, y, z} tables, so tests run it outside Roblox;
-- BattleCamera turns the poses into CFrames. Every pose is solved from what it frames (participants' spheres, a
-- look's live bounds), the arena's axes and the screen's shape: no camera position is fixed to one arena.
--
-- Axes: `forward` points (flat) from the players' side to the enemies'; `stage` (flat, at right angles to it) is the
-- side of the battle every cinematic camera stays on. Keeping to one side keeps screen direction: players always act
-- toward the screen's left and enemies toward its right, however the shots cut (tests check this).

export type Vec = { x: number, y: number, z: number }
export type Sphere = { center: Vec, radius: number }
export type Rect = { x: number, y: number, w: number, h: number }
-- `safe`: the part of the screen subjects may use (the HUD's open battle view), in pixels.
export type Viewport = { width: number, height: number, safe: Rect }
-- `reach`: how far from the centre (across the floor) a cinematic camera may stand: past it are the grass, hills and
-- buildings round the arena (seen in Studio: a creature shot backed 70 studs out into the grass).
export type Axes = { center: Vec, forward: Vec, stage: Vec, floor: number, reach: number? }
export type Pose = { position: Vec, lookAt: Vec, fov: number, roll: number }

-- How a shot looks at its subjects. `yaw`: degrees round from `facing` toward the stage side (0 = in front of the
-- anchor, looking back at it; 90 = from the stage side; 180 = from behind). `pitch`: degrees the camera looks down
-- (negative: up, a low angle). `margin`: share of the safe area left empty round the subjects.
export type Angle = {
	yaw: number,
	pitch: number,
	fov: number,
	margin: number,
	minDistance: number,
	maxDistance: number,
}

local CameraFraming = {}

CameraFraming.MinHeight = 1.2 -- studs above the floor the camera always keeps
CameraFraming.MaxFov = 80 -- the widest lens a camera held in by the reach may use
CameraFraming.Up = table.freeze({ x = 0, y = 1, z = 0 })

local function v(x: number, y: number, z: number): Vec
	return { x = x, y = y, z = z }
end
CameraFraming.vec = v

local function add(a: Vec, b: Vec): Vec
	return v(a.x + b.x, a.y + b.y, a.z + b.z)
end
local function sub(a: Vec, b: Vec): Vec
	return v(a.x - b.x, a.y - b.y, a.z - b.z)
end
local function mul(a: Vec, k: number): Vec
	return v(a.x * k, a.y * k, a.z * k)
end
local function dot(a: Vec, b: Vec): number
	return a.x * b.x + a.y * b.y + a.z * b.z
end
local function cross(a: Vec, b: Vec): Vec
	return v(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
end
local function length(a: Vec): number
	return math.sqrt(dot(a, a))
end
local function unit(a: Vec, fallback: Vec?): Vec
	local l = length(a)
	if l < 1e-6 then
		return fallback or v(0, 0, 1)
	end
	return mul(a, 1 / l)
end
local function flat(a: Vec): Vec
	return v(a.x, 0, a.z)
end

CameraFraming.add, CameraFraming.sub, CameraFraming.mul = add, sub, mul
CameraFraming.dot, CameraFraming.cross, CameraFraming.length, CameraFraming.unit = dot, cross, length, unit
CameraFraming.flat = flat

function CameraFraming.lerp(a: Vec, b: Vec, t: number): Vec
	return v(a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t, a.z + (b.z - a.z) * t)
end

function CameraFraming.distance(a: Vec, b: Vec): number
	return length(sub(a, b))
end

-- The middle of some spheres' bounding box (nil for none).
function CameraFraming.middle(spheres: { Sphere }): Vec?
	if #spheres == 0 then
		return nil
	end
	local lo = v(math.huge, math.huge, math.huge)
	local hi = v(-math.huge, -math.huge, -math.huge)
	for _, s in spheres do
		local c, r = s.center, s.radius
		lo = v(math.min(lo.x, c.x - r), math.min(lo.y, c.y - r), math.min(lo.z, c.z - r))
		hi = v(math.max(hi.x, c.x + r), math.max(hi.y, c.y + r), math.max(hi.z, c.z + r))
	end
	return mul(add(lo, hi), 0.5)
end

-- Turns a flat `facing` round toward the stage side by `yaw` degrees: the direction from the anchor to the camera.
-- Whatever the facing, the result never leans away from the stage side (yaw 0..180).
function CameraFraming.around(axes: Axes, facing: Vec, yaw: number): Vec
	local f = unit(flat(facing), axes.forward)
	local side = sub(axes.stage, mul(f, dot(axes.stage, f)))
	if length(side) < 1e-3 then
		-- Facing along the stage line itself: turn toward whichever way keeps the players' side behind.
		side = mul(axes.forward, if dot(f, axes.stage) > 0 then -1 else 1)
	end
	side = unit(side)
	local a = math.rad(yaw)
	return unit(add(mul(f, math.cos(a)), mul(side, math.sin(a))))
end

-- The camera's look direction for an angle: back along `out` (anchor to camera, flat), tipped down by `pitch`.
function CameraFraming.lookDirection(out: Vec, pitch: number): Vec
	local p = math.rad(pitch)
	local back = unit(flat(mul(out, -1)))
	return unit(add(mul(back, math.cos(p)), v(0, -math.sin(p), 0)))
end

-- The camera's right and up for a look direction (no roll).
function CameraFraming.basis(look: Vec): (Vec, Vec)
	local right = unit(cross(look, CameraFraming.Up), v(1, 0, 0))
	return right, cross(right, look)
end

-- Where a point lands on screen, in pixels (nil when behind the camera). Roblox's FieldOfView is vertical.
function CameraFraming.project(pose: Pose, point: Vec, width: number, height: number): (number?, number?)
	local look = unit(sub(pose.lookAt, pose.position))
	local right, up = CameraFraming.basis(look)
	local d = sub(point, pose.position)
	local depth = dot(d, look)
	if depth <= 0.05 then
		return nil, nil
	end
	local tanV = math.tan(math.rad(pose.fov / 2))
	local tanH = tanV * width / height
	local x = dot(d, right) / (depth * tanH)
	local y = dot(d, up) / (depth * tanV)
	return width / 2 + x * width / 2, height / 2 - y * height / 2
end

-- Solves a pose that looks along `look` and fits every sphere inside the viewport's safe area (less the margin), the
-- spheres' middle at the safe area's middle. The distance is held to the angle's range, and the camera to the floor.
function CameraFraming.fit(look: Vec, spheres: { Sphere }, view: Viewport, angle: Angle, axes: Axes): Pose
	local right, up = CameraFraming.basis(look)
	local tanV = math.tan(math.rad(angle.fov / 2))
	local tanH = tanV * view.width / view.height
	-- The safe area in screen units (-1..1, y up).
	local safe = view.safe
	local x0 = safe.x / view.width * 2 - 1
	local x1 = (safe.x + safe.w) / view.width * 2 - 1
	local y0 = 1 - (safe.y + safe.h) / view.height * 2
	local y1 = 1 - safe.y / view.height * 2
	local cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
	local hx = math.max((x1 - x0) / 2 * (1 - angle.margin), 0.05)
	local hy = math.max((y1 - y0) / 2 * (1 - angle.margin), 0.05)

	local mid = CameraFraming.middle(spheres) or axes.center
	local distance = angle.minDistance
	-- A few rounds: the first finds the distance, the next re-centre on what it sees from there (a near
	-- sphere looks bigger than a far one, so the middle on screen isn't the middle in the world).
	for _ = 1, 3 do
		local need = angle.minDistance
		for _, s in spheres do
			local o = sub(s.center, mid)
			local along = dot(o, look)
			need = math.max(
				need,
				(math.abs(dot(o, right)) + s.radius) / (hx * tanH) - along,
				(math.abs(dot(o, up)) + s.radius) / (hy * tanV) - along
			)
		end
		distance = math.clamp(need, angle.minDistance, angle.maxDistance)
		-- Where the spheres' edges land on screen from here; shift the middle onto the centre of that span.
		local lo, hi, bottom, top = math.huge, -math.huge, math.huge, -math.huge
		for _, s in spheres do
			local o = sub(s.center, mid)
			local depth = math.max(distance + dot(o, look), 0.5)
			local sx, sy = dot(o, right) / (depth * tanH), dot(o, up) / (depth * tanV)
			local rx, ry = s.radius / (depth * tanH), s.radius / (depth * tanV)
			lo, hi = math.min(lo, sx - rx), math.max(hi, sx + rx)
			bottom, top = math.min(bottom, sy - ry), math.max(top, sy + ry)
		end
		if lo > hi then
			break
		end
		local shiftX, shiftY = (lo + hi) / 2, (bottom + top) / 2
		if math.abs(shiftX) < 1e-3 and math.abs(shiftY) < 1e-3 then
			break
		end
		mid = add(mid, add(mul(right, shiftX * distance * tanH), mul(up, shiftY * distance * tanV)))
	end

	local position = sub(mid, mul(look, distance))
	if position.y < axes.floor + CameraFraming.MinHeight then
		position = v(position.x, axes.floor + CameraFraming.MinHeight, position.z)
	end
	-- Aim so the middle lands on the safe area's centre rather than the screen's.
	local lookAt = sub(mid, add(mul(right, cx * distance * tanH), mul(up, cy * distance * tanV)))
	return { position = position, lookAt = lookAt, fov = angle.fov, roll = 0 }
end

-- A camera past the axes' reach comes in along its line of sight to the edge and widens its lens so what it frames
-- stays about the same size (distance × tan(fov/2) kept), up to MaxFov; past that it frames tighter (the second
-- result says so; the third is the lens it would have needed). Without a reach, or inside it, the pose comes back.
function CameraFraming.keepIn(pose: Pose, axes: Axes): (Pose, boolean, number)
	local reach = axes.reach
	if not reach then
		return pose, false, pose.fov
	end
	local m = flat(sub(pose.position, axes.center))
	if length(m) <= reach then
		return pose, false, pose.fov
	end
	local ray = sub(pose.lookAt, pose.position)
	local span = length(ray)
	local f = if span > 1e-3 then flat(mul(ray, 1 / span)) else v(0, 0, 0)
	local a, b, c = dot(f, f), 2 * dot(m, f), dot(m, m) - reach * reach
	local disc = b * b - 4 * a * c
	local step = if a > 1e-6 and disc >= 0 then (-b - math.sqrt(disc)) / (2 * a) else -1
	if step <= 0 or step >= span - 1 then
		-- Looking away from the floor (or the edge is past the aim): come in onto the edge over the floor's centre.
		local p = mul(unit(m), reach)
		local at = add(axes.center, p)
		return { position = v(at.x, pose.position.y, at.z), lookAt = pose.lookAt, fov = pose.fov, roll = pose.roll },
			true,
			math.huge
	end
	local need = 2 * math.deg(math.atan(math.tan(math.rad(pose.fov / 2)) * span / (span - step)))
	local position = add(pose.position, mul(ray, step / span))
	if position.y < axes.floor + CameraFraming.MinHeight then
		position = v(position.x, axes.floor + CameraFraming.MinHeight, position.z)
	end
	local fov = math.min(need, CameraFraming.MaxFov)
	return { position = position, lookAt = pose.lookAt, fov = fov, roll = pose.roll }, need > CameraFraming.MaxFov, need
end

-- A shot's pose: the anchor's `facing` turned by the angle's yaw gives the side the camera stands on; it looks back
-- at the subjects with the angle's pitch and fits them.
function CameraFraming.shot(axes: Axes, facing: Vec, angle: Angle, spheres: { Sphere }, view: Viewport): Pose
	local out = CameraFraming.around(axes, facing, angle.yaw)
	return CameraFraming.fit(CameraFraming.lookDirection(out, angle.pitch), spheres, view, angle, axes)
end

-- Which side of the battle a camera stands on: > 0 the stage side, < 0 the other (the action line runs from the
-- players' middle to the enemies').
function CameraFraming.side(axes: Axes, position: Vec): number
	return dot(flat(sub(position, axes.center)), axes.stage)
end

-- Blends two poses (positions and aims straight; field of view and roll too).
function CameraFraming.blend(a: Pose, b: Pose, t: number): Pose
	return {
		position = CameraFraming.lerp(a.position, b.position, t),
		lookAt = CameraFraming.lerp(a.lookAt, b.lookAt, t),
		fov = a.fov + (b.fov - a.fov) * t,
		roll = a.roll + (b.roll - a.roll) * t,
	}
end

return table.freeze(CameraFraming)
