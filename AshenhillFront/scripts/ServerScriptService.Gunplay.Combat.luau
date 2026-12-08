--[[
	Combat (server): validates shots and hits.

	Fire: client sends (shotId, origin, direction, weaponId). The server checks weapon,
	  fire rate, ammo and that the origin is at the shooter's head (or mounted gun), spends
	  the round and records the shot. ShotRelay tells other clients, each only as
	  much as they need (full effects nearby, a distant report, or nothing).
	Hit:  client sends (shotId, part, position) when its simulated bullet strikes a body.
	  The point must lie on that part as the server recorded it during the time the
	  shooter could have been seeing (HitboxHistory: one round trip plus interpolation,
	  capped). The server then re-flies the same bullet (same Ballistics, same fixed step) through the
	  world, rejects it if walls stop it first or the path misses the point, then applies
	  damage from the caliber, range falloff, penetration loss and hit zone.
]]

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")

local Gunplay = RS:WaitForChild("Gunplay")
local Config = require(Gunplay.Config)
local Weapons = require(Gunplay.Weapons)
local Ballistics = require(Gunplay.Ballistics)
local Stances = require(Gunplay.Stances)
local Remotes = Gunplay.Remotes

local HitboxHistory = require(script.Parent.HitboxHistory)
local ShotRelay = require(script.Parent.ShotRelay)
local Stance = require(script.Parent.Stance)

local Combat = {}
Combat.Loadout = nil
Combat.Medical = nil
Combat.Emplacements = nil

local MAX_SHOTS_KEPT = 128
local PATH_TOLERANCE = 2.5

local function finiteVector(v): boolean
	return typeof(v) == "Vector3" and v.X == v.X and v.Y == v.Y and v.Z == v.Z
		and math.abs(v.X) < 1e6 and math.abs(v.Y) < 1e6 and math.abs(v.Z) < 1e6
end

-- The body a reported part belongs to. Bodies with server hitboxes only count
-- hits on those boxes; a visible limb of such a body is refused.
local function humanoidModelOf(part: Instance): (Model?, Humanoid?)
	local owner = Stances.hitboxOwner(part)
	if owner then
		return owner, owner:FindFirstChildOfClass("Humanoid")
	end
	local model = part.Parent
	if model and model:IsA("Model") and not model:FindFirstChild(Stances.FolderName) then
		local hum = model:FindFirstChildOfClass("Humanoid")
		if hum then
			return model, hum
		end
	end
	return nil, nil
end

-- World-only raycast params for re-simulation: ignore every humanoid model and gun visuals.
local function worldParams(extraIgnore: { Instance }?)
	local ignore = {}
	for _, p in ipairs(Players:GetPlayers()) do
		if p.Character then
			table.insert(ignore, p.Character)
		end
	end
	local gp = workspace:FindFirstChild("Gunplay")
	if gp then
		local targets = gp:FindFirstChild("Targets")
		if targets then
			table.insert(ignore, targets)
		end
	end
	if extraIgnore then
		for _, inst in ipairs(extraIgnore) do
			table.insert(ignore, inst)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.IgnoreWater = true
	return params
end

local function classifyWorld(inst: Instance)
	-- server path ignores bodies (they are excluded); pass through non-colliding decoration
	if inst:IsA("BasePart") and not inst.CanCollide and inst.Transparency >= 0.9 then
		return "ignore"
	end
	return nil
end

-- Re-fly the bullet. Returns ok, distance travelled at closest approach, damage multiplier.
function Combat.verifyPath(shot, hitPos: Vector3, extraIgnore)
	local params = worldParams(extraIgnore)
	local s = Ballistics.new(shot.Origin, shot.Dir, shot.Caliber)
	local step = Config.BulletStep
	local best, bestDist, bestMult = math.huge, 0, 1
	local bestAtEnd = false
	local blocked = false
	local maxTime = math.min(Config.MaxBulletLife, (os.clock() - shot.Time) + 0.75)
	while s.Time < maxTime do
		local p0, d0, m0 = s.Pos, s.Dist, s.DmgMult
		local alive = Ballistics.step(s, step, params, classifyWorld, nil)
		local p1 = s.Pos
		local cp, t = Ballistics.closestOnSegment(p0, p1, hitPos)
		local dd = (cp - hitPos).Magnitude
		if dd < best then
			best = dd
			bestDist = d0 + (p1 - p0).Magnitude * t
			bestMult = m0
			bestAtEnd = t > 0.999
		end
		if not alive then
			blocked = s.Time < Config.MaxBulletLife and s.Dist < Config.MaxBulletDistance
			break
		end
		if best < PATH_TOLERANCE and dd > best + 30 then
			break -- already passed the point
		end
	end
	if best > PATH_TOLERANCE then
		return false, 0, 1
	end
	if blocked and bestAtEnd and best > 1.5 then
		return false, 0, 1 -- a wall stopped the bullet short of the claimed hit
	end
	return true, bestDist, bestMult
end

local function onFire(player: Player, shotId, origin, dir, weaponId)
	if typeof(shotId) ~= "number" or shotId ~= shotId or not finiteVector(origin) or not finiteVector(dir) then
		return
	end
	if typeof(weaponId) ~= "string" or dir.Magnitude < 0.5 then
		return
	end
	shotId = math.floor(shotId)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local head = char and char:FindFirstChild("Head")
	if not hum or hum.Health <= 0 or not head or char:GetAttribute("Downed") then
		return
	end
	local Loadout = Combat.Loadout
	local st = Loadout.get(player)
	local now = os.clock()
	local ws, w
	if st.Mounted then
		ws = Combat.Emplacements.weaponState(st.Mounted)
		if not ws then
			return
		end
		w = Weapons.get(ws.Id)
		if weaponId ~= ws.Id then
			return
		end
		local eye = Combat.Emplacements.eyePosition(st.Mounted)
		if (origin - eye).Magnitude > 8 then
			return
		end
	else
		ws = st.Weapons[st.Equipped]
		if ws and ws.GL and ws.GL.Id == weaponId then
			ws = ws.GL -- the under-barrel launcher keeps its own shells
		elseif not ws or ws.Id ~= weaponId then
			return Loadout.sync(player)
		end
		w = Weapons.get(weaponId)
		local slack = 6 + head.AssemblyLinearVelocity.Magnitude * 0.3
		if (origin - head.Position).Magnitude > slack then
			return
		end
	end
	if now < st.BusyUntil - 0.25 then
		return Loadout.sync(player)
	end
	if Stance.busy(char) then
		return Loadout.sync(player) -- going prone / getting up: can't shoot yet
	end
	if now - ws.LastShot < w.Interval * 0.7 then
		return
	end
	if ws.Loaded <= 0 then
		return Loadout.sync(player)
	end
	ws.Loaded -= 1
	ws.LastShot = now
	if st.Mounted then
		st.Mounted:SetAttribute("Loaded", ws.Loaded)
	end

	if w.Pellets then
		-- one shell: pellet i has shot id shotId + i - 1, directions seeded by shotId
		local dirs = Ballistics.pellets(dir.Unit, w.Pellets, math.rad(w.PelletSpread), shotId)
		for i, d in ipairs(dirs) do
			local id = shotId + i - 1
			st.Shots[id % MAX_SHOTS_KEPT] = {
				Id = id, Origin = origin, Dir = d, Time = now, Caliber = w.Caliber, Weapon = weaponId, Used = false,
			}
		end
	else
		st.Shots[shotId % MAX_SHOTS_KEPT] = {
			Id = shotId,
			Origin = origin,
			Dir = dir.Unit,
			Time = now,
			Caliber = w.Caliber,
			Weapon = weaponId,
			Used = false,
		}
	end
	ShotRelay.shot(player, weaponId, origin, dir.Unit, shotId) -- only to players who'd see or hear it
end

local function onHit(player: Player, shotId, part, hitPos)
	if typeof(shotId) ~= "number" or typeof(part) ~= "Instance" or not finiteVector(hitPos) then
		return
	end
	if not part:IsA("BasePart") then
		return
	end
	local st = Combat.Loadout.get(player)
	local shot = st.Shots[math.floor(shotId) % MAX_SHOTS_KEPT]
	if not shot or shot.Id ~= math.floor(shotId) or shot.Used then
		return
	end
	if os.clock() - shot.Time > Config.MaxBulletLife + 1.5 then
		return
	end
	local model, hum = humanoidModelOf(part)
	if not model or not hum or hum.Health <= 0 or model == player.Character then
		return
	end
	local zoneMult = Config.HitZones[part.Name]
	if not zoneMult then
		return
	end
	-- the reported point must be on the part where the server had it when the shooter saw it
	local window = HitboxHistory.window(player)
	local onPart, off, age = HitboxHistory.check(model, part, hitPos, window)
	if onPart == nil then
		-- untracked body (no history): fall back to a loose check against where it is now
		local speed = part.AssemblyLinearVelocity.Magnitude
		local moving = model:GetAttribute("MoveSpeed") or 0
		local slack = part.Size.Magnitude * 0.5 + 3 + (speed + moving) * 0.45
		onPart = (hitPos - part.Position).Magnitude <= slack
	end
	if Config.DebugHits then
		print(string.format("[Gunplay] hit %s %s.%s: %s  off=%.2f studs  age=%.0f ms  window=%.0f ms",
			player.Name, model.Name, part.Name, onPart and "on part" or "REJECT", off, age * 1000, window * 1000))
	end
	if not onPart then
		return
	end
	local targetPlayer = Players:GetPlayerFromCharacter(model)
	if targetPlayer and not Config.FriendlyFire and targetPlayer.Team == player.Team then
		return
	end
	local extra = nil
	if st.Mounted then
		extra = { st.Mounted }
	end
	local ok, dist, mult = Combat.verifyPath(shot, hitPos, extra)
	if not ok then
		if Config.DebugHits then
			print("[Gunplay] hit REJECT: bullet path doesn't reach the point (wall or miss)")
		end
		return
	end
	shot.Used = true
	local cal = Ballistics.Calibers[shot.Caliber]
	local damage = Ballistics.damageAt(cal, dist) * zoneMult * mult
	Combat.Medical.applyDamage(model, hum, damage, {
		Attacker = player,
		Zone = part.Name,
		Dir = shot.Dir,
		Weapon = shot.Weapon,
		Distance = dist,
	})
end

function Combat.init()
	HitboxHistory.init()
	ShotRelay.init()
	Remotes.Fire.OnServerEvent:Connect(onFire)
	Remotes.Hit.OnServerEvent:Connect(onHit)
end

return Combat
