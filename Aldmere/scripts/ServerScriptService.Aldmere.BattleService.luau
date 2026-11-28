-- Test battles (stage 2, first slice): two armies of NPC soldiers in formations, fighting with the same
-- CombatService as the player. Side A is the player's (they command it), side B is run by a simple enemy commander.
--
-- Started from the War Banner in the training yard (Remote "Battle": "Start", army size). The battle's state is
-- mirrored for the HUD in workspace.Battle: attributes Active, Result ("" / "Victory" / "Defeat"), StartA/StartB,
-- CountA/CountB, and a Formations folder (one Folder per formation: Side, Index, Class, Count, Center, Order).
--
-- Orders (player: Remote "Battle" "Order", { formation indices }, order, point):
--   Hold   stay in formation where you are; melee troops fight enemies that come close, archers shoot at will
--   Move   form up at `point`, facing away from where the formation was, then hold
--   Charge break formation and fight the nearest enemies
--   Follow form up behind the player and follow them
--
-- Soldiers think on a staggered Troops.Battle.Tick: pick a target (nearest enemy, no more than MaxOnTarget melee
-- soldiers on one), then fight (melee: close in, swing, block what is coming, kick a turtling shield), shoot (archers
-- and crossbowmen; sidearm up close) or ride (cavalry: steer the horse at the target, couch the lance at a gallop,
-- ride through and come round again; on foot with the sidearm if the horse dies). With nothing to fight they walk to
-- their slot in the formation.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterPlayer = game:GetService("StarterPlayer")

local Shared = ReplicatedStorage:WaitForChild("Aldmere")
local Config = require(Shared.Config)
local Data = require(Shared.Weapons)
local Troops = require(Shared.Troops)
local CombatService = require(script.Parent.CombatService)
local MountService = require(script.Parent.MountService)
local Remote: RemoteEvent = Shared.Remotes:WaitForChild("Battle")

local B = Troops.Battle
local rng = Random.new()

-- Performance (200 soldiers): soldiers pass through each other (no physics crush in a melee; they still collide with
-- players and the world), corpses freeze shortly after falling, and NPC humanoids skip states they never use.
local PhysicsService = game:GetService("PhysicsService")
pcall(function()
	PhysicsService:RegisterCollisionGroup("Soldiers")
end)
PhysicsService:CollisionGroupSetCollidable("Soldiers", "Soldiers", false)

local function toSoldierGroup(model: Instance)
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") then
			p.CollisionGroup = "Soldiers"
		end
	end
end

local function freezeCorpse(model: Model)
	task.delay(1.5, function()
		if not model.Parent then
			return
		end
		for _, p in model:GetDescendants() do
			if p:IsA("BasePart") then
				p.Anchored = true
				p.CanCollide = false
			end
		end
	end)
end

local BattleService = {}

local battle: any = nil

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function alive(c): boolean
	return c ~= nil and c.state ~= "Dead" and c.humanoid.Health > 0 and c.model.Parent ~= nil
end

-- Formations ----------------------------------------------------------------------

local function newFormation(side: string, index: number, center: Vector3, facing: Vector3)
	local folder = Instance.new("Folder")
	folder.Name = side .. index
	folder:SetAttribute("Side", side)
	folder:SetAttribute("Index", index)
	folder:SetAttribute("Class", Troops.FormationNames[index])
	folder:SetAttribute("Order", "Hold")
	folder.Parent = battle.folder.Formations
	folder:SetAttribute("Arrangement", "Line")
	return { side = side, index = index, soldiers = {}, center = center, facing = facing.Unit, order = "Hold", arrangement = "Line", folder = folder }
end

-- Slot i (1-based) of n in formation f, in the formation's own frame (x right, z back, f.center at the origin, facing
-- -z). Returns the offset and the direction that soldier faces (lines face the front; circles and squares outward).
-- Lines, shield walls, loose order and columns put the centre at the middle of the front rank, a wedge at its point,
-- circles and squares in the middle.
local TAU = math.pi * 2
local FORWARD = Vector3.new(0, 0, -1)
local function slotLocal(f, i: number, n: number): (Vector3, Vector3)
	local shape = Troops.Shapes[f.index]
	local arr = f.arrangement or "Line"
	local across, between, perRank = shape.across, shape.between, shape.perRank
	if arr == "ShieldWall" then
		across, between, perRank = math.max(2.3, across * 0.72), math.max(2.6, between * 0.75), math.ceil(perRank * 1.25)
	elseif arr == "Loose" then
		across, between = across * 1.9, between * 1.6
	elseif arr == "Column" then
		perRank = if f.index == 3 then 2 else 3
	end
	n = math.max(n, i)
	if arr == "Circle" then
		-- rings from the outside in, the outer one holding most of the formation
		local r, idx, left = math.max(across * 1.2, n * across / TAU * 0.7), i, n
		while true do
			local last = r - between < across * 0.6
			local here = if last then left else math.min(math.max(1, math.floor(TAU * r / across)), left)
			if idx <= here then
				local a = TAU * (idx - 1) / here
				local out = Vector3.new(math.sin(a), 0, -math.cos(a))
				return out * r, out
			end
			idx -= here
			left -= here
			r -= between
		end
	elseif arr == "Square" then
		-- soldiers are dealt round the four sides in turn, so the sides stay even; an inner rank closes up its
		-- spacing so its corners don't meet the next side's
		local ranks = if n > 40 then 2 else 1
		local perSide = math.max(1, math.ceil(n / (4 * ranks)))
		local half = (perSide - 1) * across / 2 + across
		local k = i - 1
		local rank = math.floor(k / (4 * perSide))
		local inRank = math.min(4 * perSide, n - rank * 4 * perSide)
		local w = k - rank * 4 * perSide
		local side, pos = w % 4, math.floor(w / 4)
		local onSide = math.floor(inRank / 4) + (if side < inRank % 4 then 1 else 0)
		local h = half - rank * between
		local spacing = if onSide > 1 then math.min(across, (2 * h - across) / (onSide - 1)) else across
		local yaw = side * math.pi / 2
		local out = Vector3.new(math.sin(yaw), 0, -math.cos(yaw))
		local along = Vector3.new(math.cos(yaw), 0, math.sin(yaw))
		return out * h + along * ((pos - (onSide - 1) / 2) * spacing), out
	elseif arr == "Wedge" then
		-- row r holds r + 1 soldiers; the last row is centred
		local k, r, start = i, 0, 0
		while k > r + 1 do
			k -= r + 1
			start += r + 1
			r += 1
		end
		local inRow = math.min(r + 1, n - start)
		return Vector3.new((k - 1 - (inRow - 1) / 2) * across, 0, r * between * 0.8), FORWARD
	end
	local cols = math.max(1, math.min(perRank, n))
	local row = math.floor((i - 1) / cols)
	local inRow = math.min(cols, n - row * cols) -- the last rank is centred
	local col = (i - 1) % cols
	return Vector3.new((col - (inRow - 1) / 2) * across, 0, row * between), FORWARD
end

-- World CFrame of slot i of n: at the slot, looking the way that soldier should face.
local function slotCFrame(f, i: number, n: number): CFrame
	local base = CFrame.lookAt(f.center, f.center + f.facing)
	local off, look = slotLocal(f, i, n)
	local p = base:PointToWorldSpace(off)
	return CFrame.lookAt(p, p + base:VectorToWorldSpace(look))
end

-- Mean slot offset (formation frame): where the middle of the formation sits relative to f.center.
local function meanOffset(f, n: number): Vector3
	if n <= 0 then
		return Vector3.zero
	end
	local sum = Vector3.zero
	for i = 1, n do
		sum += (slotLocal(f, i, n))
	end
	return sum / n
end

local function frameOf(f): CFrame
	return CFrame.lookAt(f.center, f.center + f.facing)
end

-- Give the living soldiers consecutive slots again (the ranks close up as soldiers fall).
local function compact(f)
	local n = 0
	for _, s in f.soldiers do
		if alive(s.c) then
			n += 1
			s.slot = n
		end
	end
	f.count = n
	return n
end

local function setOrder(f, order: string, point: Vector3?, focus: any?)
	f.order = order
	-- focus: a Charge aimed at one enemy formation (its soldiers are picked first); any other order drops it
	f.focus = if order == "Charge" then focus else nil
	f.flanking = nil
	if order == "Move" and point then
		local d = flat(point - f.center)
		if d.Magnitude > 3 then
			f.facing = d.Unit
		end
		f.center = Vector3.new(point.X, f.center.Y, point.Z)
	elseif order == "Hold" then
		-- hold where the formation actually stands now
		local sum, n = Vector3.zero, 0
		for _, s in f.soldiers do
			if alive(s.c) then
				sum += s.c.root.Position
				n += 1
			end
		end
		if n > 0 then
			-- the soldiers' average is the formation's middle; f.center is its front (lines) or middle (circles)
			local mid = Vector3.new(sum.X / n, f.center.Y, sum.Z / n)
			f.center = mid - frameOf(f):VectorToWorldSpace(meanOffset(f, n))
		end
	end
	f.folder:SetAttribute("Order", order)
end

-- Change a formation's arrangement in place: its middle stays where it is.
local function setArrangement(f, arr: string)
	if f.arrangement == arr or not Troops.ArrangementIndex[arr] then
		return
	end
	local n = math.max(1, f.count or #f.soldiers)
	local mid = f.center + frameOf(f):VectorToWorldSpace(meanOffset(f, n))
	f.arrangement = arr
	f.center = mid - frameOf(f):VectorToWorldSpace(meanOffset(f, n))
	f.folder:SetAttribute("Arrangement", arr)
end

-- Braced formations hold their places: a shield wall's shield-bearers, and every foot soldier with a melee weapon in a
-- square or circle (bracing against cavalry). They keep shields up and fight only what reaches them.
local HOLDS_PLACE = { Square = true, Circle = true }
local function walled(s): boolean
	local arr = s.formation.arrangement
	if s.c.horse ~= nil or (s.c.weapon and s.c.weapon.ranged) then
		return false
	end
	return HOLDS_PLACE[arr] or (arr == "ShieldWall" and s.c.shield ~= nil)
end

local function raiseShield(c)
	if c.shield and (c.state == "Idle" or c.state == "Recover") then
		CombatService.Block(c, "Thrust")
	end
end

-- Spawning --------------------------------------------------------------------------

local function spawnSoldier(troop, side: string, cf: CFrame)
	local model = StarterPlayer.StarterCharacter:Clone()
	model.Name = troop.name
	local hum = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	hum.DisplayName = troop.name
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	hum.AutoRotate = false
	for _, st in { Enum.HumanoidStateType.Climbing, Enum.HumanoidStateType.Swimming, Enum.HumanoidStateType.FallingDown,
		Enum.HumanoidStateType.GettingUp, Enum.HumanoidStateType.Flying, Enum.HumanoidStateType.StrafingNoPhysics } do
		hum:SetStateEnabled(st, false)
	end
	local colors = model:FindFirstChildOfClass("BodyColors")
	if colors then
		colors.TorsoColor3 = Troops.Sides[side].color
		colors.LeftArmColor3 = Troops.Sides[side].color
		colors.RightArmColor3 = Troops.Sides[side].color
	end
	model:PivotTo(cf)
	model.Parent = battle.folder.Soldiers
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") then
			p:SetNetworkOwner(nil)
		end
	end
	local c = CombatService.Register(model, { loadout = troop.loadout, armor = Data.ArmorSets[troop.armor], walkSpeed = troop.speed or 13 })
	c.team = side
	model:SetAttribute("CTeam", side)
	-- a banner-coloured sash so sides read at a glance even under armour
	local torso = model:FindFirstChild("Torso") :: BasePart
	local sash = Instance.new("Part")
	sash.Name = "Sash"
	sash.Size = Vector3.new(2.2, 0.35, 1.2)
	sash.Color = Troops.Sides[side].color
	sash.Material = Enum.Material.Fabric
	sash.CanCollide, sash.CanQuery, sash.CanTouch, sash.Massless = false, false, false, true
	sash.CFrame = torso.CFrame * CFrame.new(0, 0.55, 0) * CFrame.Angles(0, 0, math.rad(-35))
	local w = Instance.new("WeldConstraint")
	w.Part0 = torso
	w.Part1 = sash
	w.Parent = sash
	sash.Parent = model
	toSoldierGroup(model)
	return c
end

-- Soldier AI ----------------------------------------------------------------------

local function enemiesOf(side: string)
	return if side == "A" then battle.combatB else battle.combatA
end

-- Nearest living enemy within `radius` of position p; melee callers skip enemies that already have MaxOnTarget on them.
local function nearestEnemy(s, p: Vector3, radius: number, crowding: boolean)
	local best, bestD = nil, radius
	for _, e in enemiesOf(s.side) do
		if alive(e) then
			local d = (flat(e.root.Position - p)).Magnitude
			if d < bestD and (not crowding or (battle.onTarget[e] or 0) < B.MaxOnTarget or s.target == e) then
				best, bestD = e, d
			end
		end
	end
	return best, bestD
end

-- Nearest living soldier of enemy formation ef within radius (a focused charge).
local function nearestInFormation(s, ef, p: Vector3, radius: number, crowding: boolean)
	local best, bestD = nil, radius
	for _, es in ef.soldiers do
		local e = es.c
		if alive(e) then
			local d = (flat(e.root.Position - p)).Magnitude
			if d < bestD and (not crowding or (battle.onTarget[e] or 0) < B.MaxOnTarget or s.target == e) then
				best, bestD = e, d
			end
		end
	end
	return best, bestD
end

-- Is an ally of s standing in the way between p and target position q? (within `width` of the line, past the
-- first couple of studs, short of the target)
local function allyInLine(s, p: Vector3, q: Vector3, width: number): boolean
	local seg = flat(q - p)
	local len = seg.Magnitude
	if len < 1 then
		return false
	end
	local dir = seg / len
	for _, a in (if s.side == "A" then battle.combatA else battle.combatB) do
		if a ~= s.c and alive(a) then
			local off = flat(a.root.Position - p)
			local along = off:Dot(dir)
			if along > 2.5 and along < len - 2 and (off - dir * along).Magnitude < width then
				return true
			end
		end
	end
	return false
end

local function face(c, toward: Vector3)
	if c.mountC then
		return
	end
	local d = flat(toward - c.root.Position)
	if d.Magnitude > 0.1 then
		c.root.CFrame = CFrame.lookAt(c.root.Position, c.root.Position + d)
	end
end

-- Turn before walking, never after: writing the root's CFrame (face) cancels a MoveTo given earlier in the same tick.
local function moveTo(c, p: Vector3)
	c.humanoid:MoveTo(p)
end

local function attackAfter(c, dir: string, hold: number)
	CombatService.Ready(c, dir)
	local token = c.token
	task.delay(hold, function()
		if c.token == token then
			CombatService.Release(c)
		end
	end)
end

local function meleeStep(s, t, dist: number, now: number)
	local c = s.c
	face(c, t.root.Position)
	local reach = c.weapon.reach + Config.BodyRadius - 0.6
	local tooClose = math.max(2.6, reach * 0.5)
	local toT = flat(t.root.Position - c.root.Position).Unit
	if walled(s) and s.formation.order ~= "Charge" then
		-- the wall doesn't chase: shields up, strike only at whoever is within reach, slowly, then cover again
		if dist <= reach + 0.5 and now >= (s.nextAttack or 0) and (c.state == "Block" or c.state == "Idle") then
			if c.state == "Block" then
				CombatService.Unblock(c)
			end
			local dirs = c.weapon.dirs
			local hold = rng:NextNumber(0.25, 0.45)
			attackAfter(c, dirs[rng:NextInteger(1, #dirs)], hold)
			-- shield-bearers cover again for a while; spearmen without a shield strike again sooner
			s.nextAttack = now + hold + (if c.shield then rng:NextNumber(1.1, 2.0) else rng:NextNumber(0.4, 0.9))
		else
			raiseShield(c)
		end
		local slot = slotCFrame(s.formation, s.slot, math.max(1, s.formation.count or 1))
		moveTo(c, if flat(slot.Position - c.root.Position).Magnitude > 1.5 then slot.Position else c.root.Position)
		return
	end
	if dist > reach then
		moveTo(c, t.root.Position)
	elseif dist < tooClose then
		moveTo(c, c.root.Position - toT * 2.5)
	else
		moveTo(c, c.root.Position)
	end
	-- defend against a wind-up aimed this way
	local tLook = flat(t.root.CFrame.LookVector)
	local threatened = t.state == "Ready" and not t.weapon.ranged and dist < t.weapon.reach + 4
		and tLook.Magnitude > 0.01 and tLook.Unit:Dot(-toT) > 0.5
	if threatened then
		s.reactAt = s.reactAt or (now + rng:NextNumber(0.2, 0.45))
		if now >= s.reactAt and c.state ~= "Block" and c.state ~= "Swing" and c.state ~= "Ready" then
			local guess = if rng:NextNumber() < 0.55 then Config.BlockFor[t.dir] else Config.Directions[rng:NextInteger(1, 4)]
			CombatService.Block(c, guess or "Left")
			s.blockUntil = now + 0.9
		end
		return
	end
	s.reactAt = nil
	if c.state == "Block" and now > (s.blockUntil or 0) then
		CombatService.Unblock(c)
	end
	if c.state == "Idle" and dist <= reach + 0.5 and now >= (s.nextAttack or 0) then
		if t.state == "Block" and t.shield and rng:NextNumber() < 0.2 then
			CombatService.Kick(c)
			s.nextAttack = now + rng:NextNumber(0.6, 1.0)
		else
			local dirs = c.weapon.dirs
			local hold = rng:NextNumber(0.25, 0.6)
			attackAfter(c, dirs[rng:NextInteger(1, #dirs)], hold)
			s.nextAttack = now + hold + rng:NextNumber(0.5, 1.2)
		end
	end
end

local function rangedStep(s, t, dist: number, now: number)
	local c = s.c
	local r = c.weapon.ranged
	face(c, t.root.Position)
	if c.state == "Idle" and now >= (s.nextShot or 0) then
		if allyInLine(s, c.root.Position, t.root.Position, 2.5) then
			s.nextShot = now + 0.5 -- someone of ours is in the way: wait for a clear shot
			return
		end
		CombatService.Ready(c, "Aim")
		local hold = r.drawTime + rng:NextNumber(0.2, 0.7)
		local token = c.token
		task.delay(hold, function()
			if c.token ~= token or not alive(t) then
				return
			end
			local tof = (t.root.Position - c.root.Position).Magnitude / r.speed
			local aim = t.root.Position + flat(t.root.AssemblyLinearVelocity) * tof * rng:NextNumber(0.5, 1.0)
				+ Vector3.new(0, 0.5 * r.gravity * tof * tof + rng:NextNumber(-0.8, 1.0), 0)
			CombatService.Release(c, aim)
		end)
		s.nextShot = now + hold + rng:NextNumber(0.8, 1.8)
	end
end

-- Mounted: steer at the target, couch the lance when lined up at a gallop, ride through, come round again.
local function cavalryStep(s, t, now: number)
	local c = s.c
	local h = c.horse
	local hroot = h.model.PrimaryPart :: BasePart
	local to = flat(t.root.Position - hroot.Position)
	local dist = to.Magnitude
	local fwd = flat(hroot.CFrame.LookVector).Unit
	local err = if dist > 0.1 then math.atan2(fwd:Cross(to.Unit).Y, fwd:Dot(to.Unit)) else 0 -- + = target on the left
	local steer = math.clamp(-err * 2, -1, 1)
	-- a horse turns tight only when slow: rein in when the target is well off to the side, or two riders chasing each
	-- other at a gallop just circle for ever
	local throttle = if math.abs(err) > 1.2 then 0.4 elseif math.abs(err) > 0.6 then 0.7 else 1
	if s.passUntil and now < s.passUntil then
		steer, throttle = 0, 1 -- riding through after a pass
	elseif dist < 6 then
		s.passUntil = now + 1.4
	end
	MountService.Drive(c, { throttle, steer })
	MountService.Aim(c, to)
	local speed = flat(hroot.AssemblyLinearVelocity).Magnitude
	if c.weapon.couchDamage then
		local laneBlocked = allyInLine(s, hroot.Position, hroot.Position + fwd * 30, 3)
		if c.state == "Idle" and not laneBlocked and speed > Config.Horse.CouchMinSpeed and math.abs(err) < 0.35 and dist < 45 then
			CombatService.Couch(c)
		elseif c.state == "Couch" and laneBlocked then
			CombatService.Couch(c) -- lift the lance: one of ours is in the way
		end
	elseif dist < c.weapon.reach + 3 then
		meleeStep(s, t, dist, now)
	end
end

local function rideToSlot(s, goal: Vector3, facing: Vector3)
	local c = s.c
	local hroot = c.horse.model.PrimaryPart :: BasePart
	local to = flat(goal - hroot.Position)
	local dist = to.Magnitude
	local fwd = flat(hroot.CFrame.LookVector).Unit
	local aimDir = if dist > 3 then to.Unit else facing
	local err = math.atan2(fwd:Cross(aimDir).Y, fwd:Dot(aimDir))
	local throttle = if dist > 3 then math.clamp(dist / 25, 0.25, 1) else 0
	if dist > 3 and math.abs(err) > 1.6 then
		throttle = 0.3 -- turn round before setting off
	end
	MountService.Drive(c, { throttle, math.clamp(-err * 2, -1, 1) * (if dist > 3 or math.abs(err) > 0.2 then 1 else 0) })
	if c.state == "Couch" then
		CombatService.Couch(c)
	end
end

local function soldierTick(s, now: number)
	local c = s.c
	if not alive(c) then
		if not s.dead then
			s.dead = true
			freezeCorpse(c.model)
			if s.target then
				battle.onTarget[s.target] = math.max(0, (battle.onTarget[s.target] or 1) - 1)
				s.target = nil
			end
		end
		return
	end
	local f = s.formation
	local order = f.order
	local troop = s.troop
	local p = c.root.Position
	local ranged = c.weapon and c.weapon.ranged ~= nil
	local mounted = c.horse ~= nil

	-- cavalry that lost its horse fights on foot with the sidearm
	if troop.class == "Cavalry" and not mounted and c.slot ~= 2 and c.state == "Idle" and c.loadout[2] then
		CombatService.Equip(c, 2)
	end

	-- target
	local wall = walled(s) and order ~= "Charge"
	local radius = if order == "Charge" then B.ChargeEngage
		elseif wall then c.weapon.reach + Config.BodyRadius + 0.5 -- the wall only fights what reaches it
		elseif troop.class == "Ranged" then B.BowRange
		elseif mounted then (if f.flanking then 8 else 30) -- holding cavalry counter-charges what comes near; flanking riders don't stop
		else B.EngageHold
	local t, dist
	if ranged and order ~= "Charge" and f.shootAt then
		-- archers told to shoot one formation (the commander's archers at the player's archers) pick from it first
		t, dist = nearestInFormation(s, f.shootAt, p, radius, false)
	end
	if order == "Charge" and f.focus then
		-- a charge aimed at one formation goes for its soldiers first; the nearest enemy only if they are gone
		t, dist = nearestInFormation(s, f.focus, p, radius, not ranged and not mounted)
		if t and dist > 12 then
			-- but don't ride past someone already on top of you
			local close, cd = nearestEnemy(s, p, 5, false)
			if close then
				t, dist = close, cd
			end
		end
	end
	if not t then
		t, dist = nearestEnemy(s, p, radius, not ranged and not mounted)
	end
	if t ~= s.target then
		if s.target then
			battle.onTarget[s.target] = math.max(0, (battle.onTarget[s.target] or 1) - 1)
		end
		if t then
			battle.onTarget[t] = (battle.onTarget[t] or 0) + 1
		end
		s.target = t
	end

	-- a Move order marches first: walk to the slot unless an enemy is right on top of you
	if order == "Move" and not mounted then
		local slot = slotCFrame(f, s.slot, math.max(1, f.count or 1))
		if flat(slot.Position - p).Magnitude > 2.5 and not nearestEnemy(s, p, 4, false) then
			if wall and nearestEnemy(s, p, B.BowRange + 15, false) then
				raiseShield(c) -- advance under the shields
			elseif c.state == "Block" then
				CombatService.Unblock(c)
			end
			face(c, if wall then p + slot.LookVector else slot.Position)
			moveTo(c, slot.Position)
			return
		end
	end

	-- archers: sidearm when the enemy is on top of them, bow again once there is room
	if troop.class == "Ranged" and c.state == "Idle" then
		local near, nd = nearestEnemy(s, p, 8, false)
		if near and ranged then
			CombatService.Equip(c, 2)
			ranged = false
			t, dist = near, nd
		elseif not near and not ranged and (c.ammo[1] == nil or c.ammo[1] > 0) then
			CombatService.Equip(c, 1)
			ranged = true
		end
	end

	if t then
		if mounted then
			cavalryStep(s, t, now)
		elseif ranged then
			rangedStep(s, t, dist, now)
			if order == "Charge" and dist > B.BowRange * 0.8 then
				moveTo(c, t.root.Position)
			else
				moveTo(c, c.root.Position)
			end
		else
			meleeStep(s, t, dist, now)
		end
		return
	end

	-- nothing to fight: back to the slot (a shield wall keeps its shields up while enemies are about)
	if wall and nearestEnemy(s, p, B.BowRange + 15, false) then
		raiseShield(c)
	elseif c.state == "Block" then
		CombatService.Unblock(c)
	end
	local slot = slotCFrame(f, s.slot, math.max(1, f.count or 1))
	if mounted then
		rideToSlot(s, slot.Position, slot.LookVector)
	else
		local d = flat(slot.Position - p).Magnitude
		if d > 1.2 then
			face(c, if wall and d < 6 then p + slot.LookVector else slot.Position)
			moveTo(c, slot.Position)
		else
			face(c, p + slot.LookVector)
			moveTo(c, p)
		end
	end
end

-- Enemy commander (side B) ---------------------------------------------------------

local function centroid(f): Vector3?
	local sum, n = Vector3.zero, 0
	for _, s in f.soldiers do
		if alive(s.c) then
			sum += s.c.root.Position
			n += 1
		end
	end
	return if n > 0 then sum / n else nil
end

-- Once a second the enemy commander reads the field and gives side B's formations their orders.
--   Posture: Attack when side B is about as strong as the player's army (cavalry count double), or when it is losing
--   the archery duel (waiting under arrows would lose); Defend otherwise: hold in a shield wall and let the player
--   come. Re-judged every 10 s; 45 s of defending with nothing happening turns into an attack.
--   Infantry: advances (shield wall against archers, line otherwise); braces in a square (circle when few) when enemy
--   cavalry comes at it while it isn't fighting; charges when it meets the enemy (engaged, or within
--   EnemyChargeDistance of their infantry).
--   Infantry marches in column while far off and out of reach of their archers.
--   Archers: loose order against archers; walk up to bow range when attacking, hold when defending; shoot the
--   player's archers first (f.shootAt) unless enemies are close; fall back behind their infantry when enemies get
--   close; join the melee when most are out of arrows.
--   Cavalry: waits until the infantry lines are within 70 studs (or 12 s), then rides round a flank and charges the
--   enemy cavalry if it is at least half as many, else their archers, else their cavalry, else their infantry once it is fighting or isn't braced; rides back to rescue
--   its own archers (charging the formation that attacks them). With nothing to charge it waits beside its infantry
--   (the reserve point), not wherever its last charge ended. It rides a flank in a wedge, waits in a line, and leaves
--   the last of their riders for their archers when it outnumbers him three to one.
-- Each B formation's folder carries an "Intent" attribute and the battle folder "EnemyPosture" (for testing; the HUD
-- doesn't show them).
local function strengthOf(fs): number
	return (fs[1].count or 0) + (fs[2].count or 0) + 2 * (fs[3].count or 0)
end

-- nearest living enemy of side B (the player included) to p: distance and position. footOnly skips riders.
local function nearestFoeOfB(p: Vector3, footOnly: boolean?): (number, Vector3?)
	local best, at = math.huge, nil
	for _, e in battle.combatA do
		if alive(e) and not (footOnly and e.horse) then
			local d = flat(e.root.Position - p).Magnitude
			if d < best then
				best, at = d, e.root.Position
			end
		end
	end
	return best, at
end

-- soldiers of f in melee right now (their current target within 8 studs). footOnly: only against enemies on foot.
local function engagedCount(f, footOnly: boolean?): number
	local n = 0
	for _, sd in f.soldiers do
		local t = sd.target
		if t and alive(sd.c) and alive(t) and not (footOnly and t.horse) and flat(t.root.Position - sd.c.root.Position).Magnitude < 8 then
			n += 1
		end
	end
	return n
end

-- share of f's living ranged soldiers that still have ammunition
local function ammoShare(f): number
	local total, has = 0, 0
	for _, sd in f.soldiers do
		local c = sd.c
		if alive(c) and c.ammo and c.ammo[1] ~= nil then
			total += 1
			if c.ammo[1] > 0 then
				has += 1
			end
		end
	end
	return if total == 0 then 1 else has / total
end

local function intent(f, text: string)
	if f.folder:GetAttribute("Intent") ~= text then
		f.folder:SetAttribute("Intent", text)
	end
end

local BRACED = { ShieldWall = true, Square = true, Circle = true }

local function commanderTick(now: number)
	if workspace:GetAttribute("CommanderPaused") then
		return -- testing aid: the enemy commander gives no orders (side B holds where it stands)
	end
	local mine, theirs = battle.formations.B, battle.formations.A
	local cmd = battle.cmd
	if not cmd then
		cmd = { cav = "Wait", since = now, infMove = 0, archMove = 0, judged = 0, defendSince = now }
		battle.cmd = cmd
	end
	local myInf, myArch, myCav = centroid(mine[1]), centroid(mine[2]), centroid(mine[3])
	local thInf, thArch, thCav = centroid(theirs[1]), centroid(theirs[2]), centroid(theirs[3])
	local thAny = thInf or thArch or thCav or (alive(battle.playerC) and battle.playerC.root.Position or nil)
	if not thAny then
		return
	end
	local theirArchers, myArchers = theirs[2].count or 0, mine[2].count or 0

	-- posture
	if now - cmd.judged > 10 or not cmd.posture then
		cmd.judged = now
		local strong = strengthOf(mine) >= (strengthOf(theirs) + 1) * 0.8
		local outshot = myArchers < theirArchers * 0.8
		local was = cmd.posture
		cmd.posture = if strong or outshot then "Attack" else "Defend"
		if cmd.posture == "Defend" and was ~= "Defend" then
			cmd.defendSince = now
		end
	end
	if cmd.posture == "Defend" and now - cmd.defendSince > 45 and engagedCount(mine[1]) == 0 then
		cmd.posture = "Attack" -- nothing is happening: go and get them
		cmd.judged = now + 60
	end
	battle.folder:SetAttribute("EnemyPosture", cmd.posture)
	local attacking = cmd.posture == "Attack"

	-- Infantry ---------------------------------------------------------------------------
	local inf = mine[1]
	if myInf then
		-- only enemies on foot count as meeting the enemy: riders hitting a braced square shouldn't break it into a chase
		local foeD = nearestFoeOfB(myInf, true)
		local engaged = engagedCount(inf, true)
		local cavD = if thCav and (theirs[3].count or 0) >= 2 then flat(thCav - myInf).Magnitude else math.huge
		-- brace when their cavalry itself rides at us (not when our own advance closes the gap): from 110 studs, since a
		-- gallop covers 60 in about two commander ticks; stay braced while charging riders are close
		-- (closing by more than 8 studs a tick: riders circling in a fight nearby wobble their middle about but don't close)
		local cavRiding = cmd.prevCavD ~= nil and cavD < 110 and cmd.prevCavD - cavD > 8
		cmd.prevCavD = if cavD < math.huge then cavD else nil
		-- stay braced only while charging riders are on the infantry itself: riders fighting our archers behind it
		-- shouldn't pin it in a square under their arrows
		if (cavRiding or (cavD < 30 and theirs[3].order == "Charge")) and now > (cmd.braceBan or 0) then
			if (cmd.bracedUntil or 0) <= now then
				cmd.braceStart = now
			end
			cmd.bracedUntil = now + 5
			-- a square is a sitting target for archers: after 12 s of it against an army with archers, give it up for
			-- 20 s (riders circling nearby could otherwise pin the infantry under their arrows for the whole battle)
			if theirArchers >= 3 and now - cmd.braceStart > 12 then
				cmd.braceBan = now + 20
				cmd.bracedUntil = now
			end
		end
		if inf.order == "Charge" then
			intent(inf, "Charge")
		elseif engaged >= 3 or foeD < 10 then
			setOrder(inf, "Charge", nil, if thInf and flat(thInf - myInf).Magnitude < 35 then theirs[1] else nil)
			intent(inf, "Charge")
		elseif (cmd.bracedUntil or 0) > now then
			setArrangement(inf, if (inf.count or 0) >= 12 then "Square" else "Circle")
			if inf.order ~= "Hold" then
				setOrder(inf, "Hold")
			end
			intent(inf, "Brace against cavalry")
		elseif not attacking then
			setArrangement(inf, if theirArchers > 0 then "ShieldWall" else "Line")
			if inf.order ~= "Hold" then
				setOrder(inf, "Hold")
			end
			intent(inf, "Hold the line")
		else
			local goal = thInf or thAny
			local d = flat(goal - myInf).Magnitude
			-- a long march out of their arrows' reach goes in column; the shield wall (or line) forms as it gets close
			local march = d > 110 and not (thArch and flat(thArch - myInf).Magnitude < B.BowRange + 25)
			setArrangement(inf, if march then "Column" elseif theirArchers >= 3 then "ShieldWall" else "Line")
			if thInf and d < B.EnemyChargeDistance then
				setOrder(inf, "Charge", nil, theirs[1])
				intent(inf, "Charge")
			elseif now - cmd.infMove > 2 then
				cmd.infMove = now
				setOrder(inf, "Move", myInf + flat(goal - myInf).Unit * math.min(30, math.max(4, d - 10)))
				intent(inf, "Advance")
			end
		end
	end

	-- Archers ----------------------------------------------------------------------------
	local arch = mine[2]
	if myArch then
		setArrangement(arch, if theirArchers >= 3 then "Loose" else "Line")
		local foeD, foeAt = nearestFoeOfB(myArch)
		-- an archery duel: shoot their archers (arrows into a shield wall are wasted) unless someone is close to ours
		arch.shootAt = if theirArchers >= 2 and foeD > 25 then theirs[2] else nil
		if arch.order == "Charge" then
			intent(arch, "Out of arrows: charge")
		elseif ammoShare(arch) < 0.25 then
			setOrder(arch, "Charge")
			intent(arch, "Out of arrows: charge")
		elseif foeD < 22 and myInf and foeAt and inf.order ~= "Charge" then
			if now - cmd.archMove > 3 then
				cmd.archMove = now
				-- behind our infantry, on the side away from the threat
				local away = flat(myInf - foeAt)
				setOrder(arch, "Move", myInf + (if away.Magnitude > 1 then away.Unit else Vector3.new(0, 0, -1)) * 16)
				intent(arch, "Fall back behind the infantry")
			end
		elseif foeD > B.BowRange * 0.9 then
			if attacking and now - cmd.archMove > 3 then
				cmd.archMove = now
				setOrder(arch, "Move", myArch + flat(thAny - myArch).Unit * 15)
				intent(arch, "Close to bow range")
			elseif not attacking then
				if arch.order ~= "Hold" then
					setOrder(arch, "Hold")
				end
				intent(arch, "Wait behind the line")
			end
		else
			if arch.order == "Move" then
				setOrder(arch, "Hold")
			end
			intent(arch, "Shoot")
		end
	end

	-- Cavalry ----------------------------------------------------------------------------
	local cav = mine[3]
	if myCav then
		-- where the cavalry waits: beside and a little behind its own infantry, on the side it already is
		local function reserve(): (Vector3, Vector3)
			local anchor = myInf or myArch or myCav
			local fwd = flat(thAny - anchor)
			fwd = if fwd.Magnitude > 1 then fwd.Unit else Vector3.new(0, 0, 1)
			local right = fwd:Cross(Vector3.yAxis)
			local side = if (myCav - anchor):Dot(right) >= 0 then 1 else -1
			return anchor - fwd * 12 + right * side * 30, fwd
		end
		local function toReserve(why: string)
			local rp, fwd = reserve()
			setArrangement(cav, "Line")
			if flat(myCav - rp).Magnitude > 20 and now - (cmd.cavMove or 0) > 3 then
				cmd.cavMove = now
				setOrder(cav, "Move", rp)
				cav.facing = fwd -- face the enemy, not the way back
			end
			intent(cav, why)
		end

		-- the enemy formation with a soldier nearest our archers, and that distance
		local threatF, threatD = nil, math.huge
		if myArch then
			for _, ef in theirs do
				for _, es in ef.soldiers do
					if alive(es.c) then
						local d = flat(es.c.root.Position - myArch).Magnitude
						if d < threatD then
							threatF, threatD = ef, d
						end
					end
				end
			end
		end
		-- a rescue starts when an enemy is within 20 of the archers and lasts while one is within 45 (riders making passes
		-- through the archers leave and come back), ending 6 s after the last one left
		local foeNear = if myArch then nearestFoeOfB(myArch) else math.huge
		local archThreat = math.min(threatD, foeNear) < (if cmd.cav == "Rescue" then 45 else 20)
		if archThreat then
			cmd.threatSeen = now
		end
		if archThreat and (cmd.cav ~= "Rescue" or (threatF and cav.focus ~= threatF and threatD < 45)) then
			cmd.cav, cmd.since = "Rescue", now
			-- go for whoever is attacking the archers, not the nearest enemy anywhere (which rode them into the main line)
			setOrder(cav, "Charge", nil, if threatD < 45 then threatF else nil)
			intent(cav, "Rescue the archers")
		elseif cmd.cav == "Rescue" and not archThreat and now - (cmd.threatSeen or 0) > 6 then
			cmd.cav, cmd.since = "Wait", now
			cmd.cavMove = 0
			toReserve("Back from the rescue")
		end

		if cmd.cav == "Wait" then
			local linesClose = myInf and thInf and flat(thInf - myInf).Magnitude < 70
			if linesClose or now - battle.started > 12 then
				local target
				local theirRiders = theirs[3].count or 0
				if theirRiders >= math.max(2, (cav.count or 0) * 0.5) then
					target = theirs[3] -- a real cavalry force first: left alone it rides down our archers
				elseif theirArchers >= 2 then
					target = theirs[2]
				elseif theirRiders >= 1 then
					target = theirs[3]
				elseif (theirs[1].count or 0) > 0 and (engagedCount(theirs[1]) >= 3 or not BRACED[theirs[1].arrangement]) then
					target = theirs[1]
				end
				if target then
					local tc = centroid(target) :: Vector3
					local fwd = flat((thInf or thAny) - (myInf or myCav))
					fwd = if fwd.Magnitude > 1 then fwd.Unit else Vector3.new(0, 0, 1)
					local right = fwd:Cross(Vector3.yAxis)
					local side = if (myCav - (myInf or myCav)):Dot(right) >= 0 then 1 else -1
					cmd.flankPoint = tc + right * side * 45 + fwd * 6
					cmd.target = target
					cmd.cav, cmd.since = "Flank", now
					setArrangement(cav, "Wedge") -- ride round in a wedge, point first
					setOrder(cav, "Move", cmd.flankPoint)
					cav.flanking = true
					intent(cav, "Flank: " .. Troops.FormationNames[target.index])
				else
					toReserve("Wait: their infantry is braced")
				end
			else
				toReserve("Wait")
			end
		elseif cmd.cav == "Flank" then
			local tc = centroid(cmd.target)
			if not tc then
				cmd.cav, cmd.since = "Wait", now
				cmd.cavMove = 0
				toReserve("Wait")
			elseif flat(myCav - cmd.flankPoint).Magnitude < 18 or flat(myCav - tc).Magnitude < 30 or now - cmd.since > 12 then
				cmd.cav, cmd.since = "Charge", now
				setOrder(cav, "Charge", nil, cmd.target)
				intent(cav, "Charge: " .. Troops.FormationNames[cmd.target.index])
			end
		elseif cmd.cav == "Charge" then
			if (cmd.target.count or 0) == 0 then
				cmd.cav, cmd.since = "Wait", now -- that formation is gone: choose the next (or ride back to the reserve)
				cmd.cavMove = 0
				toReserve("Wait")
			elseif cmd.target == theirs[3] and (theirs[3].count or 0) <= 1 and (cav.count or 0) >= 3 and theirArchers >= 3 then
				-- one rider left of theirs: don't let him hold the whole squadron while their archers shoot freely
				cmd.target = theirs[2]
				setOrder(cav, "Charge", nil, theirs[2])
				intent(cav, "Charge: " .. Troops.FormationNames[2])
			end
		end
	end
end

-- Battle lifecycle -----------------------------------------------------------------

local function counts(): (number, number)
	local a, b = 0, 0
	for _, c in battle.combatA do
		if alive(c) then
			a += 1
		end
	end
	for _, c in battle.combatB do
		if alive(c) then
			b += 1
		end
	end
	return a, b
end

function BattleService.Cleanup()
	if not battle then
		return
	end
	local b = battle
	battle = nil
	if b.conn then
		b.conn:Disconnect()
	end
	if b.playerC then
		b.playerC.team = nil
		b.playerC.model:SetAttribute("CTeam", nil)
		-- off any horse first, so their client can move them back to the yard
		if b.playerC.horse then
			MountService.Dismount(b.playerC)
		end
	end
	b.folder:Destroy()
	-- yard horses ridden or left out on the field go back to their posts
	local strays = {}
	for _, h in MountService.All() do
		if not h.noRespawn and h.model.PrimaryPart and (h.model.PrimaryPart.Position - h.spawn[3].Position).Magnitude > 40 then
			table.insert(strays, h)
		end
	end
	for _, h in strays do
		MountService.SendHome(h)
	end
	if b.player and b.player.Parent then
		Remote:FireClient(b.player, "End")
	end
end

local function finish(result: string)
	if battle.result then
		return
	end
	battle.result = result
	local a, bb = counts()
	battle.folder:SetAttribute("Result", result)
	battle.folder:SetAttribute("LostA", battle.startA - a)
	battle.folder:SetAttribute("LostB", battle.startB - bb)
	local this = battle
	task.delay(B.CleanupDelay, function()
		if battle == this then
			BattleService.Cleanup()
		end
	end)
end

function BattleService.Start(player: Player, armyName: string?)
	if battle then
		return false
	end
	local pc = CombatService.Get(player.Character)
	if not pc or pc.state == "Dead" then
		return false
	end
	local army = Troops.Armies[armyName or "Small"] or Troops.Armies.Small
	local folder = Instance.new("Folder")
	folder.Name = "Battle"
	local soldiersFolder = Instance.new("Folder")
	soldiersFolder.Name = "Soldiers"
	soldiersFolder.Parent = folder
	local formationsFolder = Instance.new("Folder")
	formationsFolder.Name = "Formations"
	formationsFolder.Parent = folder
	folder:SetAttribute("Active", true)
	folder:SetAttribute("Result", "")
	folder.Parent = workspace

	battle = {
		folder = folder,
		soldiers = {},
		combatA = {},
		combatB = {},
		onTarget = {},
		formations = { A = {}, B = {} },
		player = player,
		playerC = pc,
		started = os.clock(),
	}
	pc.team = "A"
	pc.model:SetAttribute("CTeam", "A")
	table.insert(battle.combatA, pc)

	-- layout: side A south of the field centre facing north (-Z), side B north facing south
	local centre = B.FieldCenter + Vector3.new(0, 3, 0)
	for _, side in { "A", "B" } do
		local facing = if side == "A" then Vector3.new(0, 0, -1) else Vector3.new(0, 0, 1)
		local front = centre - facing * (B.Separation / 2)
		local right = Vector3.new(-facing.Z, 0, facing.X)
		local spots = {
			[1] = front,
			[2] = front - facing * B.Gap * 1.6, -- archers behind the infantry
			[3] = front + right * (Troops.Shapes[1].perRank * Troops.Shapes[1].across / 2 + B.Gap * 2), -- cavalry on the right wing
		}
		for i = 1, 3 do
			battle.formations[side][i] = newFormation(side, i, spots[i], facing)
		end
		-- spawn troops into their formations
		local byFormation = { {}, {}, {} }
		for troopId, n in army do
			local troop = Troops.Types[troopId]
			for _ = 1, n do
				table.insert(byFormation[Troops.FormationOf[troop.class]], troop)
			end
		end
		for i, list in byFormation do
			local f = battle.formations[side][i]
			f.count = #list
			for k, troop in list do
				local cf = slotCFrame(f, k, #list)
				local c = spawnSoldier(troop, side, cf)
				local s = { c = c, troop = troop, side = side, formation = f, slot = k, nextTick = os.clock() + rng:NextNumber(0, B.Tick) }
				if troop.horse then
					local h = MountService.Spawn(troop.horse, troop.barding, CFrame.new(cf.Position.X, B.FieldCenter.Y, cf.Position.Z) * cf.Rotation,
						troop.name .. "'s horse", { parent = folder.Soldiers, noRespawn = true })
					c.root.CFrame = h.model.PrimaryPart.CFrame * CFrame.new(-3, -1, 0)
					toSoldierGroup(h.model)
					MountService.Mount(c, h, true)
				end
				table.insert(f.soldiers, s)
				table.insert(battle.soldiers, s)
				table.insert(if side == "A" then battle.combatA else battle.combatB, c)
			end
			task.wait() -- spread the spawning over frames
		end
	end
	battle.startA = #battle.combatA
	battle.startB = #battle.combatB
	folder:SetAttribute("StartA", battle.startA)
	folder:SetAttribute("StartB", battle.startB)

	-- the player stands just behind their infantry
	local f1 = battle.formations.A[1]
	Remote:FireClient(player, "Begin", CFrame.lookAt(f1.center + Vector3.new(0, 0, 8), f1.center + Vector3.new(0, 0, -10)))

	local commanderClock, bookClock = 0, 0
	battle.conn = RunService.Heartbeat:Connect(function(dt)
		if not battle or battle.result then
			return
		end
		local now = os.clock()
		for _, s in battle.soldiers do
			if now >= s.nextTick then
				s.nextTick = now + B.Tick
				soldierTick(s, now)
				if s.target and not battle.contact and (s.target.root.Position - s.c.root.Position).Magnitude < 12 then
					battle.contact = true
				end
			end
		end
		-- follow orders track the player
		local pcNow = battle.playerC
		for _, f in battle.formations.A do
			if f.order == "Follow" and alive(pcNow) then
				local look = flat(pcNow.root.CFrame.LookVector)
				if look.Magnitude > 0.01 then
					f.facing = look.Unit
				end
				f.center = pcNow.root.Position - f.facing * (6 + (f.index - 1) * B.Gap)
			end
		end
		commanderClock += dt
		if commanderClock >= 1 then
			commanderClock = 0
			commanderTick(now)
		end
		bookClock += dt
		if bookClock >= 0.5 then
			bookClock = 0
			for _, side in { "A", "B" } do
				for _, f in battle.formations[side] do
					local n = compact(f)
					f.folder:SetAttribute("Count", n)
					f.folder:SetAttribute("Center", centroid(f) or f.center)
				end
			end
			local a, b = counts()
			battle.folder:SetAttribute("CountA", a)
			battle.folder:SetAttribute("CountB", b)
			if b == 0 then
				finish("Victory")
			elseif a == 0 then
				finish("Defeat")
			end
		end
	end)
	return true
end

-- The player's arrangement order (Line, ShieldWall, Loose, Circle, Square, Column, Wedge) for their formations.
function BattleService.Arrange(player: Player, indices: any, arr: any)
	if not battle or battle.player ~= player or battle.result then
		return
	end
	if type(indices) ~= "table" or type(arr) ~= "string" or not Troops.ArrangementIndex[arr] then
		return
	end
	for _, i in indices do
		local f = type(i) == "number" and battle.formations.A[i]
		if f then
			setArrangement(f, arr)
		end
	end
end

-- The player's orders to their formations.
function BattleService.Order(player: Player, indices: any, order: string, point: any)
	if not battle or battle.player ~= player or battle.result then
		return
	end
	if order ~= "Hold" and order ~= "Move" and order ~= "Charge" and order ~= "Follow" then
		return
	end
	if order == "Move" and typeof(point) ~= "Vector3" then
		return
	end
	if type(indices) ~= "table" then
		return
	end
	for _, i in indices do
		local f = type(i) == "number" and battle.formations.A[i]
		if f then
			setOrder(f, order, if order == "Move" then point else nil)
		end
	end
end

function BattleService.Active()
	return battle
end

Remote.OnServerEvent:Connect(function(player, action, a1, a2, a3)
	if action == "Start" then
		BattleService.Start(player, if type(a1) == "string" then a1 else nil)
	elseif action == "Order" then
		BattleService.Order(player, a1, a2, a3)
	elseif action == "Arrange" then
		BattleService.Arrange(player, a1, a2)
	elseif action == "Leave" then
		if battle and battle.player == player then
			BattleService.Cleanup()
		end
	end
end)

Players.PlayerRemoving:Connect(function(p)
	if battle and battle.player == p then
		BattleService.Cleanup()
	end
end)

-- War Banners by the training yard: take the prompt (B / gamepad Y / tap) to start a test battle on the field south
-- of the yard. One small army, one large (the ~200-soldier performance target).
local function banner(name: string, armyName: string, pos: Vector3, color: Color3)
	local yard = workspace:FindFirstChild("TrainingYard") or workspace
	local model = Instance.new("Model")
	model.Name = name
	local pole = Instance.new("Part")
	pole.Name = "Pole"
	pole.Size = Vector3.new(0.4, 12, 0.4)
	pole.CFrame = CFrame.new(pos + Vector3.new(0, 6, 0))
	pole.Color = Color3.fromRGB(100, 74, 50)
	pole.Material = Enum.Material.Wood
	pole.Anchored = true
	pole.Parent = model
	local cloth = Instance.new("Part")
	cloth.Name = "Cloth"
	cloth.Size = Vector3.new(0.1, 4, 2.6)
	cloth.CFrame = CFrame.new(pos + Vector3.new(0, 9.6, 1.5))
	cloth.Color = color
	cloth.Material = Enum.Material.Fabric
	cloth.Anchored = true
	cloth.CanCollide = false
	cloth.Parent = model
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Start battle"
	prompt.ObjectText = name
	prompt.KeyboardKeyCode = Enum.KeyCode.B
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonY
	prompt.HoldDuration = 0.5
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Parent = pole
	prompt.Triggered:Connect(function(player)
		BattleService.Start(player, armyName)
	end)
	model.Parent = yard
end
banner("War Banner (small battle)", "Small", Vector3.new(18, 0, 12), Troops.Sides.A.color)
banner("War Banner (large battle)", "Large", Vector3.new(26, 0, 12), Troops.Sides.B.color)

-- Studio-only test hook for battle tests (the commander cases), e.g.
-- ServerStorage.BattleDebug:Invoke("Kill", "B", 1, 10)   -- kill 10 of side B's infantry
-- Verbs: Start(armyName), State, Kill(side, index, n), Ammo(side, index, n), Order(side, index, order, point?),
-- Arrange(side, index, arrangement), Place(side, index, centre) (moves that formation's soldiers there at once).
if RunService:IsStudio() then
	local hook = Instance.new("BindableFunction")
	hook.Name = "BattleDebug"
	hook.OnInvoke = function(verb: string, side: any, index: any, a: any, b: any)
		if verb == "Start" then
			local player = Players:GetPlayers()[1]
			return player and BattleService.Start(player, side)
		end
		if not battle then
			return nil
		end
		local f = if side then battle.formations[side][index] else nil
		if verb == "State" then
			local out = {
				posture = battle.cmd and battle.cmd.posture,
				cav = battle.cmd and battle.cmd.cav,
				result = battle.result,
				t = os.clock() - battle.started,
			}
			for _, sd in { "A", "B" } do
				for i, fm in battle.formations[sd] do
					local ce = centroid(fm)
					local n = 0
					for _, s in fm.soldiers do
						if alive(s.c) then
							n += 1
						end
					end
					out[sd .. i] = string.format("%d %s %s eng=%d ammo=%.2f at=%s | %s", n, fm.order or "-", fm.arrangement,
						engagedCount(fm), ammoShare(fm), if ce then string.format("%.0f,%.0f", ce.X, ce.Z) else "-",
						fm.folder:GetAttribute("Intent") or "")
				end
			end
			return out
		elseif verb == "Kill" then
			local k = 0
			for _, s in f.soldiers do
				if k >= a then
					break
				end
				if alive(s.c) then
					s.c.humanoid.Health = 0
					k += 1
				end
			end
			return k
		elseif verb == "Ammo" then
			for _, s in f.soldiers do
				if s.c.ammo and s.c.ammo[1] ~= nil then
					s.c.ammo[1] = a
				end
			end
			return true
		elseif verb == "Order" then
			setOrder(f, a, b)
			return true
		elseif verb == "Arrange" then
			setArrangement(f, a)
			return true
		elseif verb == "Place" then
			local shift = flat(a - (centroid(f) or a))
			f.center += shift
			for _, s in f.soldiers do
				if alive(s.c) then
					local model = if s.c.horse then s.c.horse.model else s.c.model
					model:PivotTo(model:GetPivot() + shift)
				end
			end
			return true
		end
		return nil
	end
	hook.Parent = game:GetService("ServerStorage")
end

return BattleService
