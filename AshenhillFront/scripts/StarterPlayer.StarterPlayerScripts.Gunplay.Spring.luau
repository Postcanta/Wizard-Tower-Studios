--[[
	Spring: damped spring on a Vector3 (semi-implicit Euler, sub-stepped for stability).
]]

local Spring = {}
Spring.__index = Spring

function Spring.new(freq: number, damping: number)
	return setmetatable({ p = Vector3.zero, v = Vector3.zero, t = Vector3.zero, f = freq, z = damping }, Spring)
end

function Spring:impulse(v: Vector3)
	self.v += v
end

function Spring:step(dt: number)
	dt = math.min(dt, 0.1)
	local n = math.max(1, math.ceil(dt / (1 / 120)))
	local h = dt / n
	local w = self.f * 2 * math.pi
	for _ = 1, n do
		local a = (self.t - self.p) * (w * w) - self.v * (2 * self.z * w)
		self.v += a * h
		self.p += self.v * h
	end
	return self.p
end

function Spring:reset()
	self.p = Vector3.zero
	self.v = Vector3.zero
	self.t = Vector3.zero
end

return Spring
