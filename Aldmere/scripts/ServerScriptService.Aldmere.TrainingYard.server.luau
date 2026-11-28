-- Training yard: sparring NPCs that use the same CombatService as players.
-- This is a stand-in duel AI for testing stage 1; battle/formation AI comes in stage 2.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local Shared = ReplicatedStorage:WaitForChild("Aldmere")
local Config = require(Shared.Config)
local Data = require(Shared.Weapons)
local CombatService = require(script.Parent.CombatService)
local MountService = require(script.Parent.MountService)

local yard = workspace:FindFirstChild("TrainingYard") or Instance.new("Folder")
yard.Name = "TrainingYard"
yard.Parent = workspace

local SPARRERS = {
	{ name = "Sparring Partner", loadout = Data.Loadouts.SwordAndShield, armor = Data.ArmorSets.Soldier, pos = Vector3.new(-12, 4, -25), color = Color3.fromRGB(150, 40, 40), ai = true },
	{ name = "Axeman", loadout = Data.Loadouts.TwoHander, armor = Data.ArmorSets.Levy, pos = Vector3.new(12, 4, -25), color = Color3.fromRGB(40, 70, 130), ai = true },
	{ name = "Training Post", loadout = Data.Loadouts.Spearman, armor = Data.ArmorSets.Knight, pos = Vector3.new(0, 4, -40), color = Color3.fromRGB(120, 110, 90), ai = false },
	-- shoots at players who come within ARCHER_RANGE of it (off to the east of the yard)
	{ name = "Archer", loadout = Data.Loadouts.Archer, armor = Data.ArmorSets.Archer, pos = Vector3.new(80, 4, -30), color = Color3.fromRGB(70, 110, 60), ai = "archer" },
}
local ARCHER_RANGE = 55

-- Straw target butts west of the yard for practice shots (not combatants; arrows just stick in them).
local function buildRange()

	if yard:FindFirstChild("Range") then
		return
	end
	local range = Instance.new("Model")
	range.Name = "Range"
	for i, z in { -20, -40, -60 } do
		local x = -45 - i * 8
		local function disc(name: string, radius: number, depth: number, color: Color3, offset: number)
			local p = Instance.new("Part")
			p.Name = name
			p.Shape = Enum.PartType.Cylinder
			p.Size = Vector3.new(depth, radius * 2, radius * 2)
			p.CFrame = CFrame.new(x + offset, 4.5, z) -- cylinder axis along X: the face looks back at the yard
			p.Color = color
			p.Material = Enum.Material.Fabric
			p.Anchored = true
			p.Parent = range
		end
		disc("Straw", 2.6, 1.6, Color3.fromRGB(205, 176, 104), 0)
		disc("RingOuter", 2.1, 0.1, Color3.fromRGB(236, 232, 220), 0.82)
		disc("RingMid", 1.4, 0.12, Color3.fromRGB(60, 80, 140), 0.84)
		disc("Bull", 0.6, 0.14, Color3.fromRGB(170, 40, 34), 0.86)
		local leg = Instance.new("Part")
		leg.Name = "Stand"
		leg.Size = Vector3.new(0.4, 4, 0.4)
		leg.CFrame = CFrame.new(x - 0.6, 1.5, z)
		leg.Color = Color3.fromRGB(100, 74, 50)
		leg.Material = Enum.Material.Wood
		leg.Anchored = true
		leg.Parent = range
	end
	range.Parent = yard
end
buildRange()

-- Horses tied up south-west of the yard, facing the open field (they respawn where they were after dying).
MountService.Spawn("Courser", "Caparison", CFrame.new(-24, 0, 22))
MountService.Spawn("Destrier", "PlatedBarding", CFrame.new(-36, 0, 22))
MountService.Spawn("Rouncey", "None", CFrame.new(-48, 0, 22))

-- Archer AI: holds its ground, draws, leads the target and looses; backs off and draws its seax up close.
local function archerLoop(model: Model, humanoid: Humanoid, c)
	local rng = Random.new()
	local nextShot = 0
	while model.Parent and humanoid.Health > 0 do
		task.wait(0.15)
		if workspace:GetAttribute("AIPaused") then
			humanoid:MoveTo(c.root.Position)
			continue -- leave its state alone so tests can drive it through CombatDebug
		end
		local target, targetDist = nil, ARCHER_RANGE
		for _, p in Players:GetPlayers() do
			local char = p.Character
			local tr = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
			local th = char and char:FindFirstChildOfClass("Humanoid")
			if tr and th and th.Health > 0 then
				local d = (tr.Position - c.root.Position).Magnitude
				if d < targetDist then
					target, targetDist = char, d
				end
			end
		end
		if not target then
			humanoid:MoveTo(c.root.Position)
			if c.state == "Ready" then
				CombatService.Cancel(c)
			end
			continue
		end
		local tRoot = target.HumanoidRootPart :: BasePart
		local flatTo = Vector3.new(tRoot.Position.X - c.root.Position.X, 0, tRoot.Position.Z - c.root.Position.Z)
		if flatTo.Magnitude > 0.1 then
			c.root.CFrame = CFrame.lookAt(c.root.Position, c.root.Position + flatTo)
		end
		local close = targetDist < 9
		if close and targetDist < 6 then
			humanoid:MoveTo(c.root.Position - flatTo.Unit * 5)
		else
			humanoid:MoveTo(c.root.Position)
		end
		-- bow at range, seax up close (or when out of arrows)
		local wantSlot = if close or (c.ammo[1] or 1) <= 0 then 2 else 1
		if c.slot ~= wantSlot and c.state == "Idle" then
			CombatService.Equip(c, wantSlot)
		end
		local now = os.clock()
		if c.state == "Idle" and now >= nextShot then
			if c.weapon.ranged then
				local r = c.weapon.ranged
				CombatService.Ready(c, "Aim")
				local hold = r.drawTime + rng:NextNumber(0.3, 0.9)
				local token = c.token
				task.delay(hold, function()
					if c.token ~= token or not tRoot.Parent then
						return
					end
					-- lead the target and allow for the drop, with some human error
					local tof = (tRoot.Position - c.root.Position).Magnitude / r.speed
					local aim = tRoot.Position + tRoot.AssemblyLinearVelocity * tof * rng:NextNumber(0.6, 1.1)
						+ Vector3.new(0, 0.5 * r.gravity * tof * tof + rng:NextNumber(-0.6, 0.9), 0)
					CombatService.Release(c, aim)
				end)
				nextShot = now + hold + rng:NextNumber(1.2, 2.4)
			else
				local dirs = c.weapon.dirs
				CombatService.Ready(c, dirs[rng:NextInteger(1, #dirs)])
				local token = c.token
				task.delay(rng:NextNumber(0.3, 0.6), function()
					if c.token == token then
						CombatService.Release(c)
					end
				end)
				nextShot = now + rng:NextNumber(1, 1.8)
			end
		end
	end
end

local engaged: { [Model]: Model } = {} -- target character -> the one sparrer allowed to fight it

local function spawnSparrer(spec)
	local model = StarterPlayer.StarterCharacter:Clone()
	model.Name = spec.name
	local humanoid = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	humanoid.DisplayName = spec.name
	humanoid.AutoRotate = false
	local colors = model:FindFirstChildOfClass("BodyColors")
	if colors then
		colors.TorsoColor3 = spec.color
	end
	model:PivotTo(CFrame.new(spec.pos) * CFrame.Angles(0, math.pi, 0))
	model.Parent = yard
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") then
			p:SetNetworkOwner(nil)
		end
	end
	local c = CombatService.Register(model, { loadout = spec.loadout, armor = spec.armor, walkSpeed = 13 })
	humanoid.Died:Connect(function()
		task.wait(Config.NpcRespawnTime)
		model:Destroy()
		spawnSparrer(spec)
	end)
	if spec.ai == "archer" then
		task.spawn(archerLoop, model, humanoid, c)
	elseif spec.ai then
		task.spawn(function()
			local rng = Random.new()
			local nextAttack = 0
			local blockUntil = 0
			local reactAt: number? = nil
			while model.Parent and humanoid.Health > 0 do
				task.wait(0.1)
				if workspace:GetAttribute("AIPaused") then
					humanoid:MoveTo(c.root.Position)
					continue
				end
				-- nearest living player
				local target, targetDist = nil, 70
				for _, p in Players:GetPlayers() do
					local char = p.Character
					local tr = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
					local th = char and char:FindFirstChildOfClass("Humanoid")
					if tr and th and th.Health > 0 then
						local d = (tr.Position - c.root.Position).Magnitude
						if d < targetDist then
							target, targetDist = char, d
						end
					end
				end
				if not target then
					humanoid:MoveTo(c.root.Position)
					if c.state == "Block" then
						CombatService.Unblock(c)
					end
					continue
				end
				local tRoot = target.HumanoidRootPart :: BasePart
				local flatTo = Vector3.new(tRoot.Position.X - c.root.Position.X, 0, tRoot.Position.Z - c.root.Position.Z)
				if flatTo.Magnitude > 0.1 then
					c.root.CFrame = CFrame.lookAt(c.root.Position, c.root.Position + flatTo)
				end
				-- One sparrer duels a player at a time; the others wait their turn nearby.
				local holder = engaged[target]
				if not holder or not holder.Parent or (holder:FindFirstChildOfClass("Humanoid") :: Humanoid).Health <= 0 then
					engaged[target] = model
					holder = model
				end
				if holder ~= model then
					if c.state == "Block" then
						CombatService.Unblock(c)
					end
					if targetDist > 11 then
						humanoid:MoveTo(tRoot.Position - flatTo.Unit * 9)
					elseif targetDist < 8 then
						humanoid:MoveTo(c.root.Position - flatTo.Unit * 3)
					else
						humanoid:MoveTo(c.root.Position)
					end
					continue
				end

				local reach = c.weapon.reach + Config.BodyRadius - 0.6
				local tooClose = math.max(2.8, reach * 0.55)
				if targetDist > reach then
					humanoid:MoveTo(tRoot.Position)
				elseif targetDist < tooClose then
					humanoid:MoveTo(c.root.Position - flatTo.Unit * 3)
				else
					humanoid:MoveTo(c.root.Position)
				end

				local tc = CombatService.Get(target)
				local now = os.clock()
				local threatened = tc and tc.state == "Ready" and targetDist < tc.weapon.reach + 4
				if threatened then
					reactAt = reactAt or (now + rng:NextNumber(0.18, 0.35))
					if now >= reactAt and c.state ~= "Block" and c.state ~= "Swing" then
						-- Guess the right side most of the time.
						local right = Config.BlockFor[tc.dir]
						local guess = rng:NextNumber() < 0.65 and right or Config.Directions[rng:NextInteger(1, 4)]
						CombatService.Block(c, guess)
						blockUntil = now + 0.9
					end
				else
					reactAt = nil
					if c.state == "Block" and now > blockUntil then
						CombatService.Unblock(c)
					end
					if c.state == "Idle" and targetDist <= reach + 0.5 and now >= nextAttack then
						local dirs = c.weapon.dirs
						CombatService.Ready(c, dirs[rng:NextInteger(1, #dirs)])
						local hold = rng:NextNumber(0.3, 0.75)
						local token = c.token
						task.delay(hold, function()
							if c.token == token then
								CombatService.Release(c)
							end
						end)
						nextAttack = now + hold + rng:NextNumber(0.6, 1.4)
					end
				end
			end
		end)
	end
end

for _, spec in SPARRERS do
	task.spawn(spawnSparrer, spec)
end
