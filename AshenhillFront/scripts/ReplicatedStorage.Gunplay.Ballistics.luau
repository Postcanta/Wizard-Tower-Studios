--[[
	Ballistics: simulated bullets shared by client (live flight + hit detection)
	and server (re-simulation to validate reported hits).

	Bullets fly with real gravity, quadratic drag and material penetration.
	Both sides step with the same fixed Config.BulletStep so paths agree.
]]

local Config = require(script.Parent.Config)

local Ballistics = {}

local STUD = Config.STUD_M

-- Velocity in m/s; Retain = {metres, fraction of velocity left} defines drag.
-- Pen = studs of wood the round can push through. Damage = torso hit at close range.
-- Falloff = {full damage until (m), min damage at (m), min multiplier}
Ballistics.Calibers = {
	["7.7x56"] = { Velocity = 760, Retain = { 500, 0.70 }, Pen = 2.0, Damage = 62, Falloff = { 300, 900, 0.8 } },
	["7.5x55"] = { Velocity = 750, Retain = { 500, 0.70 }, Pen = 1.9, Damage = 60, Falloff = { 300, 900, 0.8 } },
	["7.7x58"] = { Velocity = 770, Retain = { 500, 0.72 }, Pen = 2.1, Damage = 62, Falloff = { 300, 900, 0.8 } },
	["8x33"] = { Velocity = 600, Retain = { 500, 0.62 }, Pen = 1.2, Damage = 50, Falloff = { 150, 500, 0.75 } },
	["9mm"] = { Velocity = 360, Retain = { 100, 0.80 }, Pen = 0.6, Damage = 32, Falloff = { 30, 100, 0.6 } },
	["7.65mm"] = { Velocity = 300, Retain = { 100, 0.82 }, Pen = 0.45, Damage = 28, Falloff = { 25, 80, 0.6 } },
	["7x46"] = { Velocity = 450, Retain = { 100, 0.78 }, Pen = 0.9, Damage = 52, Falloff = { 40, 120, 0.65 } },
	["13x99"] = { Velocity = 880, Retain = { 500, 0.85 }, Pen = 5.0, Damage = 160, Falloff = { 600, 1500, 0.85 } },
	-- IP Lauden: hot bottlenecked pistol / carbine round
	["7.5x20"] = { Velocity = 420, Retain = { 100, 0.80 }, Pen = 0.7, Damage = 30, Falloff = { 35, 110, 0.6 } },
	-- Halden: big-bore rimmed rifle round (R-11 Warden); heavy, slow, drops fast
	["11.4x40R"] = { Velocity = 400, Retain = { 300, 0.70 }, Pen = 1.4, Damage = 72, Falloff = { 120, 450, 0.7 } },
	-- one buckshot pellet of an 8 gauge launcher shell (Weapons: Pellets per shell)
	["8ga Buck"] = { Velocity = 400, Retain = { 40, 0.6 }, Pen = 0.25, Damage = 16, Falloff = { 12, 45, 0.25 } },
}

for name, cal in pairs(Ballistics.Calibers) do
	cal.Name = name
	cal.Speed = cal.Velocity / STUD -- studs/s
	-- v(x) = v0 * exp(-k x)  =>  k = -ln(frac) / x ; per stud
	cal.K = (-math.log(cal.Retain[2]) / cal.Retain[1]) * STUD
	cal.Supersonic = cal.Velocity > 343
end

-- Material resistance: studs of wood-equivalent per stud of thickness.
-- Anything not listed (concrete, brick, rock, terrain, default plastic...) stops bullets.
-- Per-part override: attribute PenResist (number) or Impenetrable (true).
local RESIST = {
	Wood = 1, WoodPlanks = 1, Glass = 0.25, Fabric = 0.2, Leather = 0.4, Cardboard = 0.3,
	Foil = 0.3, Ice = 1.4, CorrodedMetal = 5, Metal = 6, DiamondPlate = 8,
}
Ballistics.Resist = {}
for name, value in pairs(RESIST) do
	local ok, mat = pcall(function()
		return (Enum.Material :: any)[name]
	end)
	if ok and mat then
		Ballistics.Resist[mat] = value
	end
end

function Ballistics.resistance(inst: Instance, material: Enum.Material): number?
	if inst:IsA("Terrain") then
		return nil
	end
	if inst:GetAttribute("Impenetrable") then
		return nil
	end
	local override = inst:GetAttribute("PenResist")
	if typeof(override) == "number" then
		return override
	end
	return Ballistics.Resist[material]
end

function Ballistics.damageAt(cal, distanceStuds: number): number
	local m = distanceStuds * STUD
	local f = cal.Falloff
	if m <= f[1] then
		return cal.Damage
	elseif m >= f[2] then
		return cal.Damage * f[3]
	end
	local a = (m - f[1]) / (f[2] - f[1])
	return cal.Damage * (1 + (f[3] - 1) * a)
end

-- Elevation (radians) so a bullet fired along the sight line meets it again at zeroM metres.
function Ballistics.zeroAngle(cal, zeroM: number): number
	local d = zeroM / STUD
	-- average speed over the distance with exponential drag
	local vEnd = cal.Speed * math.exp(-cal.K * d)
	local t = d / ((cal.Speed + vEnd) * 0.5)
	local drop = 0.5 * Config.BulletGravity * t * t
	return math.atan2(drop, d)
end

function Ballistics.new(origin: Vector3, direction: Vector3, caliber: string)
	local cal = Ballistics.Calibers[caliber]
	assert(cal, "unknown caliber " .. tostring(caliber))
	return {
		Pos = origin,
		Vel = direction.Unit * cal.Speed,
		Cal = cal,
		Time = 0,
		Dist = 0,
		Pen = cal.Pen,
		DmgMult = 1,
		Alive = true,
	}
end

local includeParams = RaycastParams.new()
includeParams.FilterType = Enum.RaycastFilterType.Include

--[[
	Advance one step.
	classify(instance) -> "body" (stop and report), "ignore" (fly through), or nil (world)
	onEvent(kind, result, state, dir, exitPos?) where kind = "body" | "impact" | "penetrate"
	Returns true while the bullet is still flying.
]]
function Ballistics.step(s, dt: number, params: RaycastParams, classify, onEvent): boolean
	local cal = s.Cal
	local v = s.Vel
	local speed = v.Magnitude
	local acc = Vector3.new(0, -Config.BulletGravity, 0) - v * (cal.K * speed)
	local newVel = v + acc * dt
	local disp = (v + newVel) * (0.5 * dt)
	local segLen = disp.Magnitude
	if segLen < 1e-4 then
		s.Alive = false
		return false
	end
	local dir = disp / segLen
	local from = s.Pos
	local remaining = segLen
	local guard = 0

	while remaining > 1e-3 and guard < 12 do
		guard += 1
		local res = workspace:Raycast(from, dir * remaining, params)
		if not res then
			break
		end
		local traveled = (res.Position - from).Magnitude
		s.Dist += traveled
		remaining -= traveled
		local kind = classify and classify(res.Instance) or nil

		if kind == "body" then
			s.Pos = res.Position
			s.Alive = false
			if onEvent then
				onEvent("body", res, s, dir)
			end
			return false
		elseif kind == "ignore" then
			from = res.Position + dir * 0.02
			remaining -= 0.02
			s.Dist += 0.02
		else
			local penetrated = false
			local resist = Ballistics.resistance(res.Instance, res.Material)
			if resist and resist > 0 and s.Pen > 0.02 then
				local maxThick = s.Pen / resist
				includeParams.FilterDescendantsInstances = { res.Instance }
				local probe = res.Position + dir * (maxThick + 0.05)
				local back = workspace:Raycast(probe, -dir * (maxThick + 0.05), includeParams)
				if back then
					local thick = (back.Position - res.Position).Magnitude
					local cost = thick * resist
					if cost <= s.Pen then
						s.Pen -= cost
						local frac = math.clamp(cost / cal.Pen, 0, 1)
						s.DmgMult *= math.max(0.25, 1 - 0.6 * frac)
						newVel *= (1 - 0.45 * frac)
						if onEvent then
							onEvent("penetrate", res, s, dir, back.Position)
						end
						from = back.Position + dir * 0.02
						remaining -= thick + 0.02
						s.Dist += thick + 0.02
						penetrated = true
					end
				end
			end
			if not penetrated then
				s.Pos = res.Position
				s.Alive = false
				if onEvent then
					onEvent("impact", res, s, dir)
				end
				return false
			end
		end
	end

	if remaining > 0 then
		from = from + dir * remaining
		s.Dist += remaining
	end
	s.Pos = from
	s.Vel = newVel
	s.Time += dt
	if s.Time >= Config.MaxBulletLife or s.Dist >= Config.MaxBulletDistance then
		s.Alive = false
		return false
	end
	return true
end

-- Closest point on segment ab to p, plus the fraction along ab.
function Ballistics.closestOnSegment(a: Vector3, b: Vector3, p: Vector3): (Vector3, number)
	local ab = b - a
	local len2 = ab:Dot(ab)
	if len2 < 1e-8 then
		return a, 0
	end
	local t = math.clamp((p - a):Dot(ab) / len2, 0, 1)
	return a + ab * t, t
end

-- Random direction inside a cone (radians) around dir.
function Ballistics.spread(dir: Vector3, radians: number, rng: Random): Vector3
	if radians <= 0 then
		return dir.Unit
	end
	local cf = CFrame.lookAt(Vector3.zero, dir)
	local r = radians * math.sqrt(rng:NextNumber())
	local theta = rng:NextNumber() * math.pi * 2
	return (cf * CFrame.Angles(math.sin(theta) * r, math.cos(theta) * r, 0)).LookVector
end

-- Pellet directions of one shell. Seeded by the shot id so the shooter, the server and
-- every other client get the same pattern from one Fire message.
function Ballistics.pellets(dir: Vector3, count: number, radians: number, seed: number): { Vector3 }
	local rng = Random.new(math.floor(seed))
	local list = {}
	for i = 1, count do
		list[i] = Ballistics.spread(dir, radians, rng)
	end
	return list
end

function Ballistics.moa(moa: number): number
	return math.rad(moa / 60)
end

return Ballistics
