--[[
	ShotNet (shared): who is told about a shot, and how much.

	For each other player with a living character (listener at the head):
	  FULL    Remotes.ShotFx: the client flies the bullet (tracer, impacts, near-miss
	          suppression and whiz), shows the muzzle flash and plays the shot.
	          Sent when the listener is within FULL_RANGE of the muzzle, or the
	          bullet's path passes within PASS_RADIUS of them, or it is a tracer
	          round within TRACER_RANGE (tracers are seen from far away).
	  REPORT  Remotes.ShotReport: only the distant report (delayed sound) and a far
	          muzzle flash. Batched: one packet per listener per server frame.
	          Sent within the weapon's audible range.
	  nothing beyond that (a suppressed gun is quiet past SUPPRESSED_AUDIBLE).
	Both remotes are unreliable: a lost effect is harmless.
]]

local Config = require(script.Parent.Config)
local Ballistics = require(script.Parent.Ballistics)

local ShotNet = {}

ShotNet.FULL_RANGE = 300 -- studs (~84 m): flash, crack and tracer all clearly seen and heard
ShotNet.PASS_RADIUS = 40 -- studs: bullets passing this close are simulated (suppression, whiz)
ShotNet.TRACER_RANGE = 1500 -- studs (~420 m)
ShotNet.AUDIBLE = 4000 -- studs: unsuppressed report (matches ThirdPerson's distant sound)
ShotNet.SUPPRESSED_AUDIBLE = 160
ShotNet.FLASH_RANGE = 1500 -- client: draw a far muzzle flash for reports closer than this
ShotNet.MAX_REPORTS_PER_PACKET = 24 -- keeps a batch well under the unreliable size limit

function ShotNet.isTracer(w, shotId: number): boolean
	return (w.Class == "LMG" or w.Class == "HMG") and (shotId % 4 == 0)
end

function ShotNet.audibleRange(w): number
	return w.Suppressed and ShotNet.SUPPRESSED_AUDIBLE or ShotNet.AUDIBLE
end

-- Does the bullet pass within `radius` of `pos`? Follows the drag-free arc
-- (gravity only) in 25 steps out to the bullet's range, which is close enough
-- here: the radius is generous and grows a little with distance.
function ShotNet.passesNear(origin: Vector3, dir: Vector3, caliber: string, pos: Vector3, radius: number?): boolean
	local cal = Ballistics.Calibers[caliber]
	local speed = cal and cal.Speed or 2000
	local r = radius or ShotNet.PASS_RADIUS
	local v = dir.Unit * speed
	local g = Vector3.new(0, -Config.BulletGravity, 0)
	local tMax = math.min(Config.MaxBulletLife, Config.MaxBulletDistance / speed)
	-- quick reject: farther than the bullet can fly
	if (pos - origin).Magnitude > Config.MaxBulletDistance + r then
		return false
	end
	local steps = 25
	local prev = origin
	for i = 1, steps do
		local t = tMax * i / steps
		local p = origin + v * t + g * (0.5 * t * t)
		local cp = Ballistics.closestOnSegment(prev, p, pos)
		local slack = r + 0.03 * (cp - origin).Magnitude
		if (cp - pos).Magnitude <= slack then
			return true
		end
		prev = p
	end
	return false
end

-- "full", "report" or nil for one listener
function ShotNet.tier(w, shotId: number, origin: Vector3, dir: Vector3, listener: Vector3): string?
	local d = (listener - origin).Magnitude
	if d <= ShotNet.FULL_RANGE then
		return "full"
	end
	if ShotNet.isTracer(w, shotId) and d <= ShotNet.TRACER_RANGE then
		return "full"
	end
	if ShotNet.passesNear(origin, dir, w.Caliber, listener) then
		return "full"
	end
	if d <= ShotNet.audibleRange(w) then
		return "report"
	end
	return nil
end

return ShotNet
