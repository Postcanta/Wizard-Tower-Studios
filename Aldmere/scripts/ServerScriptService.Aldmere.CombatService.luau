-- Server-authoritative combat for players and NPCs alike: melee, ranged, kicks, shields and armor.
-- States: Idle, Ready (winding up / drawing / aiming), Swing (melee swing or ranged release), Recover, Block,
--         Kick, Reload (crossbow), Recoil (got blocked), Stun (got parried), Stagger (got hit or kicked), Dead.
-- State is mirrored to character attributes (CState, CDir, CStateT, CWeapon, CShield, CSlot) so every client can
-- animate every combatant locally. The HUD also reads CAmmo (-1 for melee), CLoaded, CShieldHP/CShieldMax and CArmor.
-- Horses are registered too (RegisterMount, isMount = true) so they can be hit, shot and killed; MountService seats
-- riders and links them (rider.mountC <-> horse.riderC). A mounted rider aims where they look (c.aimLook), and can
-- couch a lance (state Couch). Hooks MountService sets: OnRear(horse), OnMountDied(horse).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Aldmere")
local Config = require(Shared.Config)
local Data = require(Shared.Weapons)
local Visuals = require(Shared.WeaponVisuals)
local Projectiles = require(script.Parent.Projectiles)
local Fx: RemoteEvent = Shared.Remotes.CombatFx

local CombatService = {}

local combatants: { [Model]: any } = {}

local function now(): number
	return workspace:GetServerTimeNow()
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function isRanged(c): boolean
	return c.weapon ~= nil and c.weapon.ranged ~= nil
end

local SPEED_MULT = {
	Ready = Config.ReadySpeedMult,
	Swing = Config.ReadySpeedMult,
	Block = Config.BlockSpeedMult,
	Recoil = Config.StunSpeedMult,
	Stun = Config.StunSpeedMult,
	Stagger = Config.StunSpeedMult,
	Kick = Config.KickSpeedMult,
	Reload = Config.ReloadSpeedMult,
}

-- Which way a combatant faces for its attacks: a mounted rider aims where they look, everyone else where the body faces.
local function facing(c): Vector3
	local f = c.aimLook or flat(c.root.CFrame.LookVector)
	return if f.Magnitude > 1e-3 then f.Unit else Vector3.new(0, 0, -1)
end

local function setState(c, state: string, dir: string?): number
	c.state = state
	if dir then
		c.dir = dir
	end
	c.t = now()
	c.token += 1
	local m = c.model
	m:SetAttribute("CState", state)
	m:SetAttribute("CDir", c.dir)
	m:SetAttribute("CStateT", c.t)
	if state ~= "Dead" and not c.isMount then
		local mult = SPEED_MULT[state] or 1
		if (state == "Ready" or state == "Swing") and isRanged(c) then
			mult = Config.AimSpeedMult
		end
		c.humanoid.WalkSpeed = c.baseSpeed * c.armorSpeed * mult
	end
	return c.token
end

-- Runs fn after delay, but only if nothing changed the combatant's state in between.
local function after(c, delay: number, token: number, fn: () -> ())
	task.delay(delay, function()
		if c.token == token and combatants[c.model] == c then
			fn()
		end
	end)
end

local function toIdleAfter(c, delay: number)
	after(c, delay, c.token, function()
		setState(c, "Idle")
	end)
end

local function allows(weapon, dir: string): boolean
	return table.find(weapon.dirs, dir) ~= nil
end

-- Gear ---------------------------------------------------------------------

-- These rest offsets match the Blender rig (blender/rig.py): the weapon sticks forward out of the right fist
-- with its edge in line with the forearm, and the shield is strapped to the outside of the left forearm.
-- The weapon hangs on a Motor6D so animation tracks can turn the wrist; every current clip keeps this square
-- grip. The shield is a plain weld. Bows sit in the LEFT fist on a weld (limbs up when the arm points at the target).
local GEAR_REST = {
	WeaponGrip = { arm = "Right Arm", c0 = CFrame.new(0, -0.95, 0) * CFrame.Angles(-math.pi / 2, 0, 0) * CFrame.Angles(0, math.pi / 2, 0) },
	ShieldGrip = { arm = "Left Arm", c0 = CFrame.new(-0.35, -0.45, 0) * CFrame.Angles(0, math.pi / 2, 0) },
	BowGrip = { arm = "Left Arm", c0 = CFrame.new(0, -0.95, 0) * CFrame.Angles(-math.pi / 2, 0, 0) },
}

local function attach(c, model: Model, name: string, weldName: string)
	local rest = GEAR_REST[weldName]
	local arm = c.model:FindFirstChild(rest.arm) :: BasePart
	model.Name = name
	model:PivotTo(arm.CFrame * rest.c0)
	local weld = Instance.new(if weldName == "WeaponGrip" then "Motor6D" else "Weld")
	weld.Name = weldName
	weld.Part0 = arm
	weld.Part1 = model.PrimaryPart
	weld.C0 = rest.c0
	weld.Parent = model.PrimaryPart
	model.Parent = c.model
end

-- Thrown weapons leave the hand: the held model hides from the release until the next one is drawn.
local function setWeaponShown(c, shown: boolean)
	local m = c.model:FindFirstChild("EquippedWeapon")
	if not m then
		return
	end
	for _, p in m:GetDescendants() do
		if p:IsA("BasePart") and p.Name ~= "Grip" then
			p.Transparency = if shown then 0 else 1
		elseif p:IsA("Beam") then
			p.Enabled = shown
		end
	end
end

local function showBolt(c, loaded: boolean)
	local m = c.model:FindFirstChild("EquippedWeapon")
	local bolt = m and m:FindFirstChild("Bolt") :: BasePart?
	if bolt then
		bolt.Transparency = if loaded then 0 else 1
	end
end

local function syncAmmo(c)
	local ranged = isRanged(c)
	c.model:SetAttribute("CAmmo", if ranged then c.ammo[c.slot] else -1)
	c.model:SetAttribute("CLoaded", ranged and c.loaded[c.slot] == true)
end

local function syncShield(c)
	c.model:SetAttribute("CShieldHP", if c.shield then math.ceil(c.shieldHp[c.slot] or 0) else 0)
	c.model:SetAttribute("CShieldMax", if c.shield then c.shield.hp else 0)
end

function CombatService.Equip(c, slot: number)
	local entry = c.loadout[slot]
	if not entry or c.state == "Dead" then
		return
	end
	if c.state ~= "Idle" and c.state ~= "Block" and c.weapon ~= nil then
		return
	end
	local weapon = Data.Weapons[entry.weapon]
	if not weapon then
		warn("[Combat] unknown weapon", entry.weapon)
		return
	end
	c.slot = slot
	c.weapon = weapon
	local shieldId = if weapon.style == "1H" and not c.shieldBroken[slot] then entry.shield else nil
	c.shield = shieldId and Data.Shields[shieldId] or nil
	for _, n in { "EquippedWeapon", "EquippedShield" } do
		local old = c.model:FindFirstChild(n)
		if old then
			old:Destroy()
		end
	end
	attach(c, Visuals.BuildWeapon(weapon), "EquippedWeapon", if weapon.style == "Bow" then "BowGrip" else "WeaponGrip")
	if c.shield then
		local shield = Visuals.BuildShield(c.shield)
		for _, p in shield:GetDescendants() do
			if p:IsA("BasePart") and p.Name ~= "Grip" then
				p.CanQuery = true -- arrows and javelins stop on the shield
			end
		end
		attach(c, shield, "EquippedShield", "ShieldGrip")
		if c.shieldHp[slot] == nil then
			c.shieldHp[slot] = c.shield.hp
		end
	end
	local r = weapon.ranged
	if r then
		if c.ammo[slot] == nil then
			c.ammo[slot] = r.ammo
		end
		if c.loaded[slot] == nil then
			c.loaded[slot] = true
		end
		showBolt(c, c.loaded[slot])
		if weapon.style == "Throw" then
			setWeaponShown(c, c.ammo[slot] > 0)
		end
	end
	c.model:SetAttribute("CWeapon", weapon.id)
	c.model:SetAttribute("CShield", c.shield and c.shield.id or "")
	c.model:SetAttribute("CSlot", slot)
	local ids = {}
	for _, e in c.loadout do
		table.insert(ids, e.weapon)
	end
	c.model:SetAttribute("CLoadout", table.concat(ids, ",")) -- for the touch weapon-slot buttons
	syncAmmo(c)
	syncShield(c)
	setState(c, "Idle")
	if weapon.style == "Crossbow" and not c.loaded[slot] and c.ammo[slot] > 0 then
		CombatService.Reload(c)
	end
end

-- After the last throw, switch to the first melee weapon in the loadout.
local function switchToMelee(c)
	for i, entry in c.loadout do
		local w = Data.Weapons[entry.weapon]
		if w and not w.ranged then
			CombatService.Equip(c, i)
			return
		end
	end
end

-- Actions ------------------------------------------------------------------

local function canStart(c): boolean
	local s = c.state
	return s == "Idle" or s == "Block" or (s == "Recover" and now() - c.t > Config.RecoverTime * 0.4)
end

function CombatService.Ready(c, dir: string)
	if not c.weapon then
		return
	end
	if isRanged(c) then
		if not canStart(c) or c.ammo[c.slot] <= 0 then
			return
		end
		if c.weapon.style == "Crossbow" and not c.loaded[c.slot] then
			CombatService.Reload(c)
			return
		end
		if c.weapon.style == "Throw" then
			setWeaponShown(c, true) -- the next one comes out of the bundle
		end
		setState(c, "Ready", "Aim")
		c.readyAt = c.t
		return
	end
	if not table.find(Config.Directions, dir) then
		return
	end
	if not allows(c.weapon, dir) then
		dir = c.weapon.dirs[1]
	end
	if canStart(c) then
		setState(c, "Ready", dir)
		c.readyAt = c.t
	end
end

function CombatService.Release(c, aim: Vector3?)
	if c.state ~= "Ready" then
		return
	end
	if isRanged(c) then
		CombatService.Shoot(c, aim)
		return
	end
	-- melee: remember the crosshair point for the hit checks (players only; the AI passes nothing)
	if aim and aim.X == aim.X and aim.Y == aim.Y and aim.Z == aim.Z and math.abs(aim.X) < 1e6 and math.abs(aim.Y) < 1e6 and math.abs(aim.Z) < 1e6 then
		c.meleeAim = aim
	else
		c.meleeAim = nil
	end
	local token = c.token
	local function go()
		local held = now() - c.readyAt
		local charge = math.clamp((held - Config.MinWindup) / (Config.FullChargeTime - Config.MinWindup), 0, 1)
		c.charge = Config.ChargeMinMult + (1 - Config.ChargeMinMult) * charge
		CombatService.StartSwing(c)
	end
	local held = now() - c.readyAt
	if held < Config.MinWindup then
		after(c, Config.MinWindup - held, token, go)
	else
		go()
	end
end

-- Lower a drawn bow / aimed crossbow / raised javelin without shooting (RMB while aiming).
function CombatService.Cancel(c)
	if c.state == "Ready" and isRanged(c) then
		setState(c, "Idle")
	end
end

function CombatService.StartSwing(c)
	local token = setState(c, "Swing")
	c.hitDone = false
	local swingTime = c.weapon.swingTime
	for _, f in Config.HitChecks do
		after(c, swingTime * f, token, function()
			if not c.hitDone then
				CombatService.CheckHit(c)
			end
		end)
	end
	after(c, swingTime, token, function()
		setState(c, "Recover")
		toIdleAfter(c, Config.RecoverTime)
	end)
	Fx:FireAllClients("Whoosh", c.root.Position, c.dir == "Thrust")
end

function CombatService.Block(c, dir: string)
	if not c.weapon or not table.find(Config.Directions, dir) then
		return
	end
	if isRanged(c) then
		CombatService.Cancel(c) -- no blocking with a bow; RMB lowers it instead
		return
	end
	local s = c.state
	if s == "Block" then
		if c.dir ~= dir then
			c.dir = dir
			c.blockStart = now()
			c.model:SetAttribute("CDir", dir)
		end
		return
	end
	if s == "Idle" or s == "Ready" or s == "Recover" then
		c.blockStart = now()
		setState(c, "Block", dir)
	end
end

function CombatService.Unblock(c)
	if c.state == "Block" then
		setState(c, "Idle")
	end
end

function CombatService.Interrupt(c, state: string, duration: number)
	if c.state == "Dead" then
		return
	end
	setState(c, state)
	toIdleAfter(c, duration)
end

-- Targets -------------------------------------------------------------------

-- Nearest living combatant in front of c within reach and inside the half-arc (look: override the facing, e.g. a
-- couched lance points along the horse). A rider never hits its own horse. Between a rider and their horse, overheads
-- and mounted attackers favour the rider, other blows from the ground favour the horse.
local function nearestInArc(c, reach: number, halfArc: number, look: Vector3?)
	local origin = c.root.Position
	local aim = look or facing(c)
	local preferRider = c.mountC ~= nil or c.dir == "Overhead"
	local best, bestDist = nil, math.huge
	for _, d in combatants do
		if d ~= c and d ~= c.mountC and d.state ~= "Dead" and d.humanoid.Health > 0 then
			local offset = d.root.Position - origin
			local f = flat(offset)
			local dist = f.Magnitude
			if dist > 0.01 and dist <= reach and math.abs(offset.Y) < 5 then
				local angle = math.acos(math.clamp(aim:Dot(f.Unit), -1, 1))
				local score = dist
				if d.isMount and d.riderC then
					score += if preferRider then 0.8 else -0.8
				end
				-- friendly fire stays on, but a blow meant for an enemy lands on them unless an ally is clearly in the way
				local dTeam = d.team or (d.riderC and d.riderC.team)
				if c.team and dTeam == c.team then
					score += 3
				end
				-- Config.FriendlyFire is always on: allies are valid targets too.
				if angle <= halfArc and score < bestDist then
					best, bestDist = d, score
				end
			end
		end
	end
	return best
end

-- Players aim melee with the crosshair: `point` is the world point under it at release. The arc is centred on that
-- direction (at most MELEE_AIM_MAX off the body's facing) and the target is whoever sits closest to the crosshair,
-- not whoever is nearest. Someone the crosshair is directly on wins outright.
local MELEE_AIM_MAX = math.rad(75)
local MELEE_ON_TARGET = 2.6 -- studs from the crosshair point to a body's centre that counts as "on them"
local function aimedInArc(c, reach: number, halfArc: number, point: Vector3)
	local origin = c.root.Position
	local face = facing(c)
	local aim = flat(point - origin)
	if aim.Magnitude < 0.5 then
		aim = face
	else
		aim = aim.Unit
		local off = math.acos(math.clamp(face:Dot(aim), -1, 1))
		if off > MELEE_AIM_MAX then
			-- turn the facing toward the aim, but only as far as the limit
			local side = if face:Cross(aim).Y >= 0 then 1 else -1
			aim = (CFrame.Angles(0, side * MELEE_AIM_MAX, 0) * face).Unit
		end
	end
	local best, bestScore = nil, math.huge
	for _, d in combatants do
		if d ~= c and d ~= c.mountC and d.state ~= "Dead" and d.humanoid.Health > 0 then
			local offset = d.root.Position - origin
			local f = flat(offset)
			local dist = f.Magnitude
			if dist > 0.01 and dist <= reach and math.abs(offset.Y) < 5 then
				local angle = math.acos(math.clamp(aim:Dot(f.Unit), -1, 1))
				-- width of the body seen from here widens the arc a little for someone close
				local slack = math.atan2(Config.BodyRadius, dist)
				if angle <= halfArc + slack then
					local score = angle
					if (d.root.Position - point).Magnitude <= MELEE_ON_TARGET then
						score -= 10
					end
					local dTeam = d.team or (d.riderC and d.riderC.team)
					if c.team and dTeam == c.team then
						score += 0.35 -- an ally needs to be clearly closer to the crosshair to take the blow
					end
					if score < bestScore then
						best, bestScore = d, score
					end
				end
			end
		end
	end
	return best
end

local function contactPoint(a, d): Vector3
	local toAttacker = flat(a.root.Position - d.root.Position)
	if toAttacker.Magnitude < 0.01 then
		toAttacker = flat(d.root.CFrame.LookVector)
	end
	return d.root.Position + toAttacker.Unit * 1.1 + Vector3.new(0, 0.8, 0)
end

-- Damage -----------------------------------------------------------------------

local ZONE_OF_PART = {
	Head = "head",
	Torso = "body",
	HumanoidRootPart = "body",
	["Left Arm"] = "arms",
	["Right Arm"] = "arms",
	["Left Leg"] = "legs",
	["Right Leg"] = "legs",
	-- horses
	Body = "body",
	Neck = "body",
	Tail = "body",
	LegFL = "legs",
	LegFR = "legs",
	LegHL = "legs",
	LegHR = "legs",
}

-- raw damage -> after the zone multiplier and the armor covering that zone (arms are covered by body armor)
local function mitigate(d, raw: number, damageType: string, zone: string): number
	local armor = d.armorVals[if zone == "arms" then "body" else zone] or 0
	local dmg = raw * (Config.ZoneMult[zone] or 1) * 100 / (100 + armor * (Config.ArmorFactor[damageType] or 1))
	return math.max(1, math.floor(dmg + 0.5))
end

local function applyHit(a, d, raw: number, damageType: string, zone: string, contact: Vector3)
	local damage = mitigate(d, raw, damageType, zone)
	d.lastAttacker = a
	d.humanoid:TakeDamage(damage)
	Fx:FireAllClients("Hit", contact, damage, damageType)
	if d.humanoid.Health > 0 then
		local s = d.state
		if s == "Idle" or s == "Ready" or s == "Block" or s == "Recover" or s == "Reload" then
			CombatService.Interrupt(d, "Stagger", Config.StaggerTime)
		end
	end
end

-- Takes `amount` off the defender's current shield; at 0 it splinters and is gone for the rest of the fight.
local function damageShield(d, amount: number, pos: Vector3)
	local slot = d.slot
	d.shieldHp[slot] = math.max(0, (d.shieldHp[slot] or 0) - amount)
	if d.shieldHp[slot] <= 0 and d.shield then
		d.shieldBroken[slot] = true
		d.shield = nil
		local m = d.model:FindFirstChild("EquippedShield")
		if m then
			m:Destroy()
		end
		d.model:SetAttribute("CShield", "")
		Fx:FireAllClients("ShieldBreak", pos)
		if d.state == "Block" then
			CombatService.Interrupt(d, "Stagger", Config.StaggerTime)
		end
	end
	syncShield(d)
end

-- Melee ------------------------------------------------------------------------

function CombatService.CheckHit(c)
	local reach, arc = c.weapon.reach + Config.BodyRadius, Config.HalfArc[c.dir]
	local best
	if c.meleeAim then
		best = aimedInArc(c, reach, arc, c.meleeAim)
	else
		best = nearestInArc(c, reach, arc)
	end
	if best then
		c.hitDone = true
		CombatService.Resolve(c, best)
	end
end

function CombatService.Resolve(a, d)
	local toAttacker = flat(a.root.Position - d.root.Position)
	if toAttacker.Magnitude < 0.01 then
		toAttacker = flat(d.root.CFrame.LookVector)
	end
	toAttacker = toAttacker.Unit
	local facingDot = facing(d):Dot(toAttacker)
	local contact = contactPoint(a, d)
	local base = a.dir == "Thrust" and a.weapon.thrustDamage or a.weapon.swingDamage
	local charge = a.charge or 1

	-- A spear or pike thrust into the front of a moving horse (or its rider) stops the charge: the horse rears.
	if a.dir == "Thrust" and a.weapon.class == "Spear" then
		local horse = if d.isMount then d else d.mountC
		if horse and horse.state ~= "Dead" then
			local hv = flat(horse.root.AssemblyLinearVelocity)
			local toA = flat(a.root.Position - horse.root.Position)
			if hv.Magnitude >= Config.Horse.RearMinSpeed and toA.Magnitude > 0.01 and hv.Unit:Dot(toA.Unit) > 0.5 and CombatService.OnRear then
				CombatService.OnRear(horse)
			end
		end
	end

	if d.state == "Block" and facingDot >= Config.BlockFacingDot then
		if d.shield then
			Fx:FireAllClients("Shield", contact)
			damageShield(d, base * charge * (Config.ShieldDamageMult[a.weapon.class] or 1), contact)
			CombatService.Interrupt(a, "Recoil", Config.RecoilTime)
			return
		elseif d.dir == Config.BlockFor[a.dir] then
			if now() - d.blockStart <= Config.ParryWindow then
				Fx:FireAllClients("Parry", contact)
				CombatService.Interrupt(a, "Stun", Config.ParryStunTime)
			else
				Fx:FireAllClients("Block", contact)
				CombatService.Interrupt(a, "Recoil", Config.RecoilTime)
			end
			return
		end
	end

	-- Closing speed adds damage (this is what makes cavalry charges and running hits hurt).
	local closing = (a.root.AssemblyLinearVelocity - d.root.AssemblyLinearVelocity):Dot(-toAttacker)
	local speedBonus = 1 + math.max(0, closing) / 40
	local damageType = a.dir == "Thrust" and "Pierce" or a.weapon.swingType
	applyHit(a, d, base * charge * speedBonus, damageType, Config.MeleeZone[a.dir] or "body", contact)
end

-- Kick ---------------------------------------------------------------------------

-- A short front kick: knocks the target off balance even through a block or a wind-up.
function CombatService.Kick(c)
	local s = c.state
	local ok = s == "Idle" or s == "Block" or s == "Recover" or (s == "Ready" and not isRanged(c))
	if not c.weapon or c.mountC or not ok or now() - c.lastKick < Config.Kick.cooldown then
		return
	end
	c.lastKick = now()
	local token = setState(c, "Kick")
	after(c, Config.Kick.hitAt, token, function()
		local d = nearestInArc(c, Config.Kick.reach + Config.BodyRadius, Config.Kick.halfArc)
		if d then
			local contact = contactPoint(c, d) - Vector3.new(0, 1.2, 0)
			d.lastAttacker = c
			d.humanoid:TakeDamage(Config.Kick.damage)
			Fx:FireAllClients("Kick", contact)
			if d.humanoid.Health > 0 then
				CombatService.Interrupt(d, "Stagger", Config.Kick.stagger)
			end
		end
	end)
	toIdleAfter(c, Config.Kick.time)
end

-- Ranged -------------------------------------------------------------------------

function CombatService.Reload(c)
	local w = c.weapon
	if not w or w.style ~= "Crossbow" or c.loaded[c.slot] or c.ammo[c.slot] <= 0 then
		return
	end
	if c.state ~= "Idle" and c.state ~= "Recover" and c.state ~= "Swing" then
		return
	end
	local slot = c.slot
	local token = setState(c, "Reload", "Aim")
	after(c, w.ranged.reloadTime, token, function()
		c.loaded[slot] = true
		showBolt(c, true)
		syncAmmo(c)
		setState(c, "Idle")
	end)
end

-- What a projectile from `a` does to whatever it struck; returns what it sticks into.
function CombatService.ProjectileHit(a, w, power: number, part: BasePart, pos: Vector3, vel: Vector3, id: number?): Instance?
	local node: Instance? = part
	while node and not combatants[node :: any] do
		node = node.Parent
	end
	local d = node and combatants[node :: any]
	if not d or d.state == "Dead" or d.humanoid.Health <= 0 then
		-- the world, a target butt, or a body; only what lands in the world can be picked up again
		local owner = part:FindFirstAncestorWhichIsA("Model")
		if id and not d and not (owner and owner:FindFirstChildOfClass("Humanoid")) then
			CombatService.AddPickup(w, pos, id)
		end
		return part
	end
	local r = w.ranged
	local raw = r.damage * math.clamp(vel.Magnitude / r.speed, 0.4, 1.1)
	local shield = d.model:FindFirstChild("EquippedShield")
	if shield and part:IsDescendantOf(shield) then
		Fx:FireAllClients("Shield", pos)
		damageShield(d, raw * (Config.ShieldDamageMult[w.class] or 1), pos)
		return if part.Parent then part else nil
	end
	local zone = part:GetAttribute("Zone") or ZONE_OF_PART[part.Name] or "body" -- horses tag their parts
	-- Arm poses only exist on the clients, so on the server a raised shield still hangs at the side. A shield held
	-- up (Block) toward where the shot came from takes it, unless it went in low at the legs.
	if d.shield and d.state == "Block" and zone ~= "legs" then
		local from = flat(-vel)
		if from.Magnitude > 1e-3 and flat(d.root.CFrame.LookVector).Unit:Dot(from.Unit) >= Config.BlockFacingDot then
			Fx:FireAllClients("Shield", pos)
			local board = shield and shield:FindFirstChild("Board")
			damageShield(d, raw * (Config.ShieldDamageMult[w.class] or 1), pos)
			return if board and board.Parent then board else nil
		end
	end
	if zone == "head" then
		raw *= Config.ProjectileHeadMult
	end
	applyHit(a, d, raw, r.damageType, zone, pos)
	return part
end

local function launch(c, w, aim: Vector3?, spread: number, power: number, slot: number)
	local r = w.ranged
	if c.ammo[slot] <= 0 then
		return
	end
	c.ammo[slot] -= 1
	if w.style == "Crossbow" then
		c.loaded[slot] = false
		showBolt(c, false)
	elseif w.style == "Throw" then
		setWeaponShown(c, false) -- it's in the air now
	end
	syncAmmo(c)

	local look = facing(c)
	local head = c.model:FindFirstChild("Head") :: BasePart?
	local origin = (if head then head.Position else c.root.Position + Vector3.new(0, 1.5, 0)) + look * 1.2 - Vector3.new(0, 0.25, 0)
	if w.style == "Throw" then
		origin += c.root.CFrame.RightVector * 0.8 + Vector3.new(0, 0.6, 0)
	end
	local dir = look
	if aim then
		local d = aim - origin
		if d.Magnitude > 1 then
			local u = d.Unit
			local f = flat(u)
			-- trust the client's aim only roughly where the character faces
			if math.abs(u.Y) > 0.97 or (f.Magnitude > 1e-3 and f.Unit:Dot(look) > math.cos(math.rad(75))) then
				dir = u
			end
		end
	end
	local cone = CFrame.lookAt(Vector3.zero, dir) * CFrame.Angles(0, 0, math.random() * 2 * math.pi)
		* CFrame.Angles(math.rad(spread) * math.sqrt(math.random()), 0, 0)
	dir = cone.LookVector
	Projectiles.Launch({ c.model, c.mountC and c.mountC.model or nil }, origin, dir * r.speed * power, r.gravity, w.id, function(part, pos, vel, id)
		return CombatService.ProjectileHit(c, w, power, part, pos, vel, id)
	end)
	Fx:FireAllClients("Loose", origin, w.style)
end

-- Release a drawn bow / aimed crossbow / raised throwing weapon toward `aim` (a world point; nil = straight ahead).
function CombatService.Shoot(c, aim: Vector3?)
	local w = c.weapon
	local r = w.ranged
	local held = now() - c.readyAt
	local v = c.root.AssemblyLinearVelocity
	local spread, draw = Config.Spread(r, w.style, held, Vector3.new(v.X, 0, v.Z).Magnitude)
	if w.style == "Crossbow" then
		if held < r.drawTime then -- not shouldered yet: shoot as soon as it is
			local token = c.token
			after(c, r.drawTime - held, token, function()
				CombatService.Shoot(c, aim)
			end)
			return
		end
	elseif draw < Config.MinDraw then
		setState(c, "Idle") -- let go too early: nothing leaves the hand
		return
	end
	local power = if w.style == "Crossbow" then 1 else 0.55 + 0.45 * draw
	local slot = c.slot
	local token = setState(c, "Swing", "Aim")
	after(c, r.releaseDelay, token, function()
		launch(c, w, aim, spread, power, slot)
	end)
	after(c, w.swingTime, token, function()
		if w.style == "Crossbow" and c.ammo[slot] > 0 then
			CombatService.Reload(c)
			return
		end
		setState(c, "Recover")
		after(c, Config.RecoverTime, c.token, function()
			setState(c, "Idle")
			if w.style == "Throw" then
				if c.ammo[slot] > 0 then
					setWeaponShown(c, true) -- draw the next one
				else
					switchToMelee(c)
				end
			end
		end)
	end)
end

-- Pickups ------------------------------------------------------------------------

local pickupFolder = workspace:FindFirstChild("Pickups") or Instance.new("Folder")
pickupFolder.Name = "Pickups"
pickupFolder.Parent = workspace

-- An arrow, bolt or thrown weapon stuck in the world can be picked up again (G / gamepad LB / tap): one more round
-- for the first loadout slot that shoots the same ammo and isn't full. Clients drop their stuck visual on "PickedUp".
function CombatService.AddPickup(w, pos: Vector3, id: number)
	local anchor = Instance.new("Part")
	anchor.Name = w.id
	anchor.Size = Vector3.new(0.4, 0.4, 0.4)
	anchor.Transparency = 1
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Position = pos
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Pick up"
	prompt.ObjectText = w.name
	prompt.KeyboardKeyCode = Enum.KeyCode.G
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonL1
	prompt.HoldDuration = 0.25
	prompt.MaxActivationDistance = Config.PickupRange
	prompt.RequiresLineOfSight = false
	prompt.Parent = anchor
	anchor.Parent = pickupFolder
	prompt.Triggered:Connect(function(player)
		local c = CombatService.Get(player.Character)
		if not c or c.state == "Dead" or not anchor.Parent then
			return
		end
		for i, entry in c.loadout do
			local lw = Data.Weapons[entry.weapon]
			local r = lw and lw.ranged
			if r and (lw.id == w.id or r.ammoName == w.ranged.ammoName) then
				local have = if c.ammo[i] == nil then r.ammo else c.ammo[i]
				if have < r.ammo then
					c.ammo[i] = have + 1
					if i == c.slot then
						syncAmmo(c)
						if lw.style == "Throw" and c.state == "Idle" then
							setWeaponShown(c, true)
						end
					end
					anchor:Destroy()
					Fx:FireAllClients("PickedUp", id)
					return
				end
			end
		end
	end)
	task.delay(Config.StuckLifetime, function()
		if anchor.Parent then
			anchor:Destroy()
		end
	end)
end

-- Trampling -----------------------------------------------------------------------

-- A horse at speed runs into d (a = its rider, nil for a loose horse): blunt damage from the speed, knocked off their
-- feet, shoved along. A player is shoved by their own client (it owns their character).
function CombatService.Trample(d, a, speed: number, dir: Vector3)
	local contact = d.root.Position - dir * 0.8 + Vector3.new(0, 0.5, 0)
	applyHit(a, d, speed * Config.Horse.TrampleDamagePerSpeed, "Blunt", "body", contact)
	if d.humanoid.Health > 0 then
		CombatService.Interrupt(d, "Stagger", Config.Horse.TrampleStagger)
	end
	local shove = dir * speed * 0.6 + Vector3.new(0, 18, 0)
	if d.player then
		Fx:FireClient(d.player, "Knock", shove)
	else
		d.root.AssemblyLinearVelocity = shove
	end
end

-- Couched lance -------------------------------------------------------------------

-- Toggle a couched lance: mounted, a lance in hand and the horse going fast enough. While couched the lance points
-- along the horse; the first thing in front within reach takes couchDamage x (1 + closing speed / CouchSpeedDiv).
function CombatService.Couch(c)
	if c.state == "Couch" then
		setState(c, "Idle")
		return
	end
	local w = c.weapon
	local horse = c.mountC
	if not (horse and w and w.couchDamage and c.state == "Idle") then
		return
	end
	if now() - (c.lastCouch or -math.huge) < Config.Horse.CouchCooldown then
		return
	end
	if flat(horse.root.AssemblyLinearVelocity).Magnitude < Config.Horse.CouchMinSpeed then
		return
	end
	setState(c, "Couch", "Thrust")
end

local function couchHit(a, d, hv: Vector3)
	local to = flat(d.root.Position - a.root.Position)
	to = if to.Magnitude > 1e-3 then to.Unit else facing(a)
	local closing = math.max(0, (hv - d.root.AssemblyLinearVelocity):Dot(to))
	local raw = a.weapon.couchDamage * (1 + closing / Config.Horse.CouchSpeedDiv)
	local contact = contactPoint(a, d)
	a.lastCouch = now()
	if d.shield and d.state == "Block" and facing(d):Dot(-to) >= Config.BlockFacingDot then
		Fx:FireAllClients("Shield", contact)
		damageShield(d, raw, contact)
	else
		applyHit(a, d, raw, "Pierce", "body", contact)
	end
	setState(a, "Recover")
	toIdleAfter(a, Config.RecoverTime)
end

-- What a couched lance meets: the nearest living combatant in a strip `halfWidth` either side of the horse's line,
-- from the rider out to `reach`. A strip, not an angle: two riders passing 3 studs apart are 20-40 degrees off each
-- other's heading by the time they are in reach, so an arc test let head-on jousts miss for ever.
local function nearestInLane(c, reach: number, halfWidth: number, look: Vector3)
	local origin = c.root.Position
	local best, bestScore = nil, math.huge
	for _, d in combatants do
		if d ~= c and d ~= c.mountC and d.state ~= "Dead" and d.humanoid.Health > 0 then
			local offset = d.root.Position - origin
			local f = flat(offset)
			local ahead = f:Dot(look)
			if ahead >= 0 and ahead <= reach and math.abs(offset.Y) < 5 and (f - look * ahead).Magnitude <= halfWidth then
				local score = ahead
				if d.isMount and d.riderC then
					score += 0.8 -- the rider before the horse
				end
				local dTeam = d.team or (d.riderC and d.riderC.team)
				if c.team and dTeam == c.team then
					score += 3 -- friendly fire stays on, but an enemy in the lane is taken first
				end
				if score < bestScore then
					best, bestScore = d, score
				end
			end
		end
	end
	return best
end

local couchClock = 0
RunService.Heartbeat:Connect(function(dt)
	couchClock += dt
	if couchClock < 0.05 then
		return
	end
	couchClock = 0
	for _, c in combatants do
		if c.state == "Couch" then
			local horse = c.mountC
			if not horse or horse.state == "Dead" or not c.weapon or not c.weapon.couchDamage then
				setState(c, "Idle")
				continue
			end
			local hv = horse.root.AssemblyLinearVelocity
			if flat(hv).Magnitude < Config.Horse.CouchMinSpeed * 0.75 then
				setState(c, "Idle") -- too slow: the lance comes up
				continue
			end
			local d = nearestInLane(c, c.weapon.reach + Config.BodyRadius + 1, Config.Horse.CouchLaneHalfWidth, flat(horse.root.CFrame.LookVector).Unit)
			if d then
				couchHit(c, d, hv)
			end
		end
	end
end)

-- Death ------------------------------------------------------------------------

local function ragdoll(model: Model)
	for _, j in model:GetDescendants() do
		if j:IsA("Motor6D") and j.Part0 and j.Part1 and j.Name ~= "RootJoint" and j.Name ~= "WeaponGrip" then
			local a0 = Instance.new("Attachment")
			a0.CFrame = j.C0
			a0.Parent = j.Part0
			local a1 = Instance.new("Attachment")
			a1.CFrame = j.C1
			a1.Parent = j.Part1
			local socket = Instance.new("BallSocketConstraint")
			socket.Attachment0 = a0
			socket.Attachment1 = a1
			socket.LimitsEnabled = true
			socket.UpperAngle = 70
			socket.Parent = j.Part0
			j.Enabled = false
			j.Part1.CanCollide = true
		end
	end
end

function CombatService.OnDied(c)
	setState(c, "Dead")
	-- who did it (kill feed, battle stats): the last combatant to hurt this one
	local k = c.lastAttacker
	if k then
		c.model:SetAttribute("KilledBy", k.model.Name)
		c.model:SetAttribute("KilledByTeam", k.team or "")
	end
	if c.isMount then
		-- horses fall over on the clients (HorseClient); MountService throws the rider and respawns the horse
		if CombatService.OnMountDied then
			CombatService.OnMountDied(c)
		end
		return
	end
	ragdoll(c.model)
end

-- A horse: no weapons; its barding armors the head and body fully and the legs by half.
function CombatService.RegisterMount(model: Model, opts: { armor: number })
	local humanoid = model:WaitForChild("Humanoid") :: Humanoid
	local root = model:WaitForChild("HumanoidRootPart") :: BasePart
	local c = {
		model = model,
		humanoid = humanoid,
		root = root,
		isMount = true,
		loadout = {},
		baseSpeed = 0,
		armorVals = { head = opts.armor, body = opts.armor, legs = opts.armor * 0.5 },
		armorSpeed = 1,
		state = "Idle",
		dir = "Right",
		t = now(),
		token = 0,
		slot = 1,
		blockStart = 0,
		readyAt = 0,
		charge = 1,
		lastKick = -math.huge,
		ammo = {},
		loaded = {},
		shieldHp = {},
		shieldBroken = {},
	}
	combatants[model] = c
	humanoid.BreakJointsOnDeath = false
	model:SetAttribute("CState", "Idle")
	model:SetAttribute("CStateT", c.t)
	humanoid.Died:Connect(function()
		CombatService.OnDied(c)
	end)
	model.AncestryChanged:Connect(function(_, parent)
		if not parent and combatants[model] == c then
			combatants[model] = nil
		end
	end)
	return c
end

-- Registry ---------------------------------------------------------------------

-- opts.armor: an armor set ({ head = id, body = id, legs = id }, see Weapons.ArmorSets)
function CombatService.Register(model: Model, opts: { player: Player?, loadout: { any }, walkSpeed: number?, armor: { [string]: string }? })
	local humanoid = model:WaitForChild("Humanoid") :: Humanoid
	local root = model:WaitForChild("HumanoidRootPart") :: BasePart
	model:WaitForChild("Torso")
	local c = {
		model = model,
		humanoid = humanoid,
		root = root,
		player = opts.player,
		loadout = opts.loadout,
		baseSpeed = opts.walkSpeed or Config.WalkSpeed,
		armorVals = { head = 0, body = 0, legs = 0 },
		armorSpeed = 1,
		state = "Idle",
		dir = "Right",
		t = now(),
		token = 0,
		slot = 1,
		blockStart = 0,
		readyAt = 0,
		charge = 1,
		lastKick = -math.huge,
		ammo = {},
		loaded = {},
		shieldHp = {},
		shieldBroken = {},
	}
	local weight = 0
	for slot, id in opts.armor or {} do
		local piece = Data.Armor[id]
		if piece then
			c.armorVals[slot] = piece.armor
			weight += piece.weight
			Visuals.AttachArmor(model, piece)
		end
	end
	c.armorSpeed = 1 - weight * Config.ArmorSpeedPerWeight
	model:SetAttribute("CArmor", ("%d/%d/%d"):format(c.armorVals.head, c.armorVals.body, c.armorVals.legs))
	for _, entry in opts.loadout do
		local w = Data.Weapons[entry.weapon]
		if w and (w.style == "Bow" or w.style == "Crossbow") then
			Visuals.AttachQuiver(model, w.style == "Crossbow")
		end
	end
	combatants[model] = c
	humanoid.BreakJointsOnDeath = false
	model:SetAttribute("Combatant", true)
	model:AddTag("Combatant")
	humanoid.Died:Connect(function()
		CombatService.OnDied(c)
	end)
	model.AncestryChanged:Connect(function(_, parent)
		if not parent and combatants[model] == c then
			combatants[model] = nil
		end
	end)
	CombatService.Equip(c, 1)
	return c
end

function CombatService.Get(model: Model?)
	return model and combatants[model] or nil
end

function CombatService.All()
	return combatants
end

return CombatService
