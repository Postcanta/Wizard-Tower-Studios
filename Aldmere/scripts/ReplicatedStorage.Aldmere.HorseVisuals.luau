--!strict
-- Builds a horse from ReplicatedStorage.Aldmere.HorseTemplate: the rigged, animated horse from the Creator Store
-- ("horse rigged and animated" by BlckBrryJam, asset 3381058398; free to use, credit asked: see the reference
-- folder's CREDITS.md). Its gaits live in ReplicatedStorage.Aldmere.HorseClips (Horse_idle/walk/trot/canter/gallop),
-- played by HorseClient.
--
-- The template faces -Z with its HumanoidRootPart at the origin; that tall, thin root box is the horse's collision
-- and reaches the ground. Every visible part has a "Zone" attribute (head / body / legs) for CombatService.
-- This adds: a saddle, blanket and the Seat ("HorseSeat") on the back (welded to the Torso so a rider rears with
-- it), the breed's coat, and barding: shells cloned from the body meshes, slightly larger and recoloured, so the
-- armour follows the horse's own shape (cloth caparison, mail, or mail with a plate chanfron and peytral).
local HorseVisuals = {}

local Template = script.Parent:WaitForChild("HorseTemplate") :: Model
local ROOT = Template.PrimaryPart :: BasePart

-- The template's root box ran from the ground up; a Humanoid dragging its root along the floor fights its own
-- movement (jerky speed, no jumping). The box is cut down to the body's depth around the same centre (the joints
-- hang off its centre, so nothing moves) and the Humanoid holds it up at HipHeight instead.
local ROOT_SIZE = Vector3.new(1.6, 3, 3.8)
local GROUND = ROOT.Size.Y / 2 -- the template's root centre stood this high, with the hooves on the ground
HorseVisuals.HipHeight = GROUND - ROOT_SIZE.Y / 2
-- from the ground to the root's centre
HorseVisuals.RootHeight = GROUND
-- the saddle sits in the dip of the back (measured on the mesh: lowest at z = 1.5, y = 3.13)
local SADDLE = CFrame.new(0, 3.32, 0.9)
local LEATHER = Color3.fromRGB(95, 62, 38)

local function weld(p0: BasePart, p1: BasePart)
	local w = Instance.new("WeldConstraint")
	w.Part0 = p0
	w.Part1 = p1
	w.Parent = p1
end

local function add(model: Model, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material): BasePart
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.Massless = true
	p.Parent = model
	return p
end

-- A barding shell: a copy of a body mesh a little larger, recoloured, welded on.
local function shell(model: Model, part: BasePart, scale: number, color: Color3, material: Enum.Material)
	if not part:IsA("MeshPart") then
		return
	end
	local s = part:Clone()
	s:ClearAllChildren()
	s.Name = "Bard_" .. part.Name
	s.TextureID = ""
	s.Color = color
	s.Material = material
	s.Size = part.Size * scale
	s.CFrame = part.CFrame
	s.CanCollide = false
	s.CanTouch = false
	s.CanQuery = false -- hits land on the horse part underneath
	s.Massless = true
	s:SetAttribute("Zone", nil)
	s.Parent = model
	weld(part, s)
end

function HorseVisuals.Build(def: any, barding: any): Model
	local model = Template:Clone()
	model.Name = def.name
	model:PivotTo(CFrame.new())
	local root = model.PrimaryPart :: BasePart
	root.Size = ROOT_SIZE
	local torso = model:FindFirstChild("Torso") :: BasePart

	-- coat: the template's bay texture, or a solid colour
	if def.solidCoat then
		for _, p in model:GetDescendants() do
			if p:IsA("MeshPart") then
				p.TextureID = ""
				p.Color = def.color
			end
		end
	end

	-- tack
	weld(torso, add(model, "Saddle", Vector3.new(1.6, 0.3, 1.7), SADDLE, LEATHER, Enum.Material.Leather))
	weld(torso, add(model, "Blanket", Vector3.new(1.95, 0.08, 2.2), SADDLE * CFrame.new(0, -0.12, 0), Color3.fromRGB(150, 40, 40), Enum.Material.Fabric))
	local seat = Instance.new("Seat")
	seat.Name = "HorseSeat"
	seat.Size = Vector3.new(1.4, 0.2, 1.4)
	-- a seated R6 root rides 0.5 above the seat's top: this puts the rider's seat on the saddle
	seat.CFrame = SADDLE * CFrame.new(0, 0.15 - 0.49 - 0.1, 0)
	seat.Transparency = 1
	seat.CanCollide = false
	seat.CanTouch = false -- only MountService seats people (no sitting by bumping into it)
	seat.CanQuery = false
	seat.Massless = true
	seat.Parent = model
	weld(torso, seat)

	-- barding
	local look = barding and barding.look or "None"
	if look ~= "None" then
		local mat = if look == "Cloth" then Enum.Material.Fabric else Enum.Material.DiamondPlate
		local c: Color3 = if look == "Plate" then Color3.fromRGB(128, 130, 136) else barding.color
		for _, n in { "Torso", "torsoback", "neck" } do
			local p = model:FindFirstChild(n) :: BasePart?
			if p then
				shell(model, p, if look == "Cloth" then 1.07 else 1.05, c, mat)
			end
		end
		if look == "Plate" then
			local plate: Color3 = barding.color
			local head = model:FindFirstChild("head2") :: BasePart?
			if head then
				shell(model, head, 1.08, plate, Enum.Material.Metal) -- chanfron
			end
			local neck = model:FindFirstChild("neck") :: BasePart?
			if neck then
				-- peytral across the chest, below the neck
				local cf = CFrame.new(0, 1.7, -2.15)
				weld(torso, add(model, "Peytral", Vector3.new(2.0, 1.3, 0.25), cf, plate, Enum.Material.Metal))
			end
		end
	end

	local hum = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	hum.RigType = Enum.HumanoidRigType.R15 -- R15 so HipHeight sets the ride height of a non-standard rig
	hum.RequiresNeck = false
	hum.BreakJointsOnDeath = false
	hum.AutoRotate = false
	hum.MaxHealth = def.hp
	hum.Health = def.hp
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	hum.WalkSpeed = 0
	hum.UseJumpPower = true
	hum.JumpPower = 0
	hum.HipHeight = HorseVisuals.HipHeight
	if not hum:FindFirstChildOfClass("Animator") then
		Instance.new("Animator").Parent = hum
	end

	model:SetAttribute("Horse", def.id)
	model:SetAttribute("Barding", barding and barding.id or "None")
	model:AddTag("Horse")
	return model
end

return HorseVisuals
