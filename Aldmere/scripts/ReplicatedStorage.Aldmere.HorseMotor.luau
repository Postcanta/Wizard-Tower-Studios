--!strict
-- Horse movement, shared by the rider's client (a player-ridden horse's physics belong to its rider) and the server
-- (riderless horses and NPC riders). Momentum: speed builds at the breed's accel and bleeds off at its decel (gently
-- when coasting); turning is tight at a walk and wide at a gallop. The horse's Humanoid does the walking; the heading
-- is set directly every step (AutoRotate is off), so backing up doesn't spin the horse round.
local Config = require(script.Parent.Config)
local Data = require(script.Parent.Weapons)

local HorseMotor = {}

export type State = { speed: number, heading: number, maxSpeed: number, def: any }

function HorseMotor.New(model: Model): State
	local def = Data.Horses[model:GetAttribute("Horse") or ""] or Data.Horses.Rouncey
	local barding = Data.Barding[model:GetAttribute("Barding") or "None"] or Data.Barding.None
	local look = (model.PrimaryPart :: BasePart).CFrame.LookVector
	return {
		speed = 0,
		heading = math.atan2(-look.X, -look.Z),
		def = def,
		maxSpeed = def.speed * (1 - barding.weight * Config.Horse.BardingSpeedPerWeight),
	}
end

-- throttle and steer in -1..1 (steer > 0 turns right). braking: rearing or dead, stop hard and ignore the rider.
function HorseMotor.Step(s: State, throttle: number, steer: number, dt: number, braking: boolean)
	local def = s.def
	if braking then
		local d = def.decel * 3 * dt
		s.speed = if s.speed > 0 then math.max(0, s.speed - d) else math.min(0, s.speed + d)
		return
	end
	if throttle > 0.05 then
		local target = s.maxSpeed * throttle
		if s.speed < target then
			s.speed = math.min(target, s.speed + def.accel * dt)
		else
			s.speed = math.max(target, s.speed - def.decel * Config.Horse.CoastDecel * dt)
		end
	elseif throttle < -0.05 then
		if s.speed > 0 then
			s.speed = math.max(0, s.speed - def.decel * dt) -- rein in
		else
			s.speed = math.max(-Config.Horse.ReverseSpeed, s.speed - def.accel * 0.5 * dt) -- back up
		end
	else
		local d = def.decel * Config.Horse.CoastDecel * dt
		s.speed = if s.speed > 0 then math.max(0, s.speed - d) else math.min(0, s.speed + d)
	end
	local frac = math.clamp(math.abs(s.speed) / s.maxSpeed, 0, 1)
	local rate = math.rad(def.turnSlow + (def.turnFast - def.turnSlow) * frac)
	s.heading -= steer * rate * dt * (if s.speed < -0.5 then -1 else 1)
end

function HorseMotor.Apply(model: Model, s: State)
	local root = model.PrimaryPart :: BasePart
	local hum = model:FindFirstChildOfClass("Humanoid")
	if not hum then
		return
	end
	local rot = CFrame.Angles(0, s.heading, 0)
	root.CFrame = CFrame.new(root.Position) * rot
	hum.WalkSpeed = math.abs(s.speed)
	if math.abs(s.speed) > 0.05 then
		hum:Move(rot.LookVector * (if s.speed < 0 then -1 else 1), false)
	else
		hum:Move(Vector3.zero, false)
	end
end

return HorseMotor
