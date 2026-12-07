--!strict
-- Tapping a figure in the 3D arena to target it (U22). Owner: U. Pure math, so it is tested outside Roblox:
-- BattleClient turns a tap into a camera ray and passes the aim points of everyone the selected card may target.
-- The tap picks the target whose aim point is closest to the ray, if it is within Radius studs of it.

export type Vec = { x: number, y: number, z: number }

local TapTargeting = {}

TapTargeting.Radius = 4.5 -- studs around a figure's chest that count as tapping it

-- Distance from point p to the ray (origin, direction); points behind the camera count as far away.
function TapTargeting.distanceToRay(origin: Vec, direction: Vec, p: Vec): number
	local length = math.sqrt(direction.x ^ 2 + direction.y ^ 2 + direction.z ^ 2)
	if length == 0 then
		return math.huge
	end
	local dx, dy, dz = direction.x / length, direction.y / length, direction.z / length
	local vx, vy, vz = p.x - origin.x, p.y - origin.y, p.z - origin.z
	local along = vx * dx + vy * dy + vz * dz
	if along <= 0 then
		return math.huge
	end
	local cx, cy, cz = vx - dx * along, vy - dy * along, vz - dz * along
	return math.sqrt(cx * cx + cy * cy + cz * cz)
end

-- The id whose point is nearest the ray and within the radius, or nil.
function TapTargeting.pick(origin: Vec, direction: Vec, points: { [string]: Vec }, radius: number?): string?
	local best, bestDistance = nil, radius or TapTargeting.Radius
	for id, p in points do
		local d = TapTargeting.distanceToRay(origin, direction, p)
		if d <= bestDistance then
			best, bestDistance = id, d
		end
	end
	return best
end

return table.freeze(TapTargeting)
