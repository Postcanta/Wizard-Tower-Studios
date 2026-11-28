--!strict
-- Server-side flight for arrows, bolts and thrown weapons. Each shot steps a ballistic arc every Heartbeat and
-- raycasts the segment it covered (the shooter is ignored). Clients draw the same arc from the "Shot" message
-- (origin, velocity, gravity, launch time), so nothing physical replicates; "ShotEnd" tells them where it stopped
-- and what it stuck into.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Aldmere")
local Config = require(Shared.Config)
local Fx: RemoteEvent = Shared.Remotes.CombatFx

-- onHit gets the part that was hit and returns what the projectile sticks into (nil: it vanishes)
type OnHit = (part: BasePart, pos: Vector3, vel: Vector3, id: number) -> Instance?

type Shot = {
	id: number,
	ignore: { Instance },
	pos: Vector3,
	vel: Vector3,
	gravity: number,
	born: number,
	onHit: OnHit,
}

local Projectiles = {}

local active: { Shot } = {}
local nextId = 0
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude
params.IgnoreWater = true

-- ignore: the shooter, and the horse they ride (its collision box always takes raycasts)
function Projectiles.Launch(ignore: { Instance }, origin: Vector3, velocity: Vector3, gravity: number, weaponId: string, onHit: OnHit)
	nextId += 1
	local shot: Shot = {
		id = nextId,
		ignore = ignore,
		pos = origin,
		vel = velocity,
		gravity = gravity,
		born = workspace:GetServerTimeNow(),
		onHit = onHit,
	}
	table.insert(active, shot)
	Fx:FireAllClients("Shot", shot.id, origin, velocity, gravity, weaponId, shot.born)
end

RunService.Heartbeat:Connect(function(dt)
	local now = workspace:GetServerTimeNow()
	for i = #active, 1, -1 do
		local s = active[i]
		local g = Vector3.new(0, -s.gravity, 0)
		local step = s.vel * dt + g * (0.5 * dt * dt)
		params.FilterDescendantsInstances = s.ignore
		local hit = workspace:Raycast(s.pos, step, params)
		if hit then
			table.remove(active, i)
			local vel = s.vel + g * (dt * (hit.Position - s.pos).Magnitude / math.max(step.Magnitude, 1e-3))
			local ok, stuck = pcall(s.onHit, hit.Instance :: BasePart, hit.Position, vel, s.id)
			if not ok then
				warn("[Projectiles] hit handler failed:", stuck)
				stuck = nil
			end
			Fx:FireAllClients("ShotEnd", s.id, hit.Position, vel, stuck)
		else
			s.pos += step
			s.vel += g * dt
			if now - s.born > Config.ProjectileLife or s.pos.Y < -100 then
				table.remove(active, i)
				Fx:FireAllClients("ShotEnd", s.id, nil)
			end
		end
	end
end)

return Projectiles
