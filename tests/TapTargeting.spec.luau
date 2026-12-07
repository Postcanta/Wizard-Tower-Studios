--!strict
local TapTargeting = require("../src/client/UI/TapTargeting")

local function v(x: number, y: number, z: number): TapTargeting.Vec
	return { x = x, y = y, z = z }
end

return function(T)
	T.test("U22: a tap picks the figure nearest the ray, within reach", function()
		local camera = v(0, 10, -30)
		local points = { E1 = v(0, 4, 14), E2 = v(-9, 4, 12), E3 = v(9, 4, 12) }
		local function toward(p: TapTargeting.Vec): TapTargeting.Vec
			return v(p.x - camera.x, p.y - camera.y, p.z - camera.z)
		end
		T.equal(TapTargeting.pick(camera, toward(points.E2), points), "E2")
		T.equal(TapTargeting.pick(camera, toward(v(8, 5, 12)), points), "E3", "a little off still counts")
		T.equal(TapTargeting.pick(camera, toward(v(30, 4, 12)), points), nil, "empty floor picks nothing")
		T.equal(TapTargeting.pick(camera, v(0, 0, -1), points), nil, "behind the camera")
		T.equal(TapTargeting.pick(camera, toward(points.E1), {}), nil, "no valid targets")
	end)

	T.test("U22: distance to a ray", function()
		T.equal(TapTargeting.distanceToRay(v(0, 0, 0), v(0, 0, 2), v(3, 4, 10)), 5)
		T.equal(TapTargeting.distanceToRay(v(0, 0, 0), v(0, 0, 0), v(1, 1, 1)), math.huge)
	end)
end
