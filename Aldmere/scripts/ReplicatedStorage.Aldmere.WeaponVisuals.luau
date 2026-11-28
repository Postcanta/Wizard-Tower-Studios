--!strict
-- Builds blocky weapon, shield, armor and projectile models from the definitions in Weapons.
-- Every weapon model has an invisible "Grip" part at the hand; the weapon extends along the Grip's +Y.
-- Layouts match the Blender rig props (Aldmere-Reference/blender/rig.py):
--   Bow (left fist): limbs along +Y, the string on +Z (toward the archer). Attachments TipTop/TipBottom/Nock and
--     the beams StringA/StringB; CharacterAnimator moves the string to the drawing hand.
--   Crossbow: the stock runs along +X (out past the fist, in line with the forearm), pistol grip up +Y, prod across Z.
--   Thrown weapons carry a "TipOffset" attribute (studs from the grip to the point) for sticking into things.
local WeaponVisuals = {}

local WOOD = Color3.fromRGB(120, 86, 56)
local METAL = Color3.fromRGB(190, 192, 198)
local DARK = Color3.fromRGB(70, 66, 62)

local function part(model: Model, grip: BasePart, name: string, size: Vector3, offset: CFrame, color: Color3, material: Enum.Material?)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.CastShadow = true
	p.CFrame = grip.CFrame * offset
	local w = Instance.new("WeldConstraint")
	w.Part0 = grip
	w.Part1 = p
	w.Parent = p
	p.Parent = model
	return p
end

local function newModel(name: string): (Model, BasePart)
	local model = Instance.new("Model")
	model.Name = name
	local grip = Instance.new("Part")
	grip.Name = "Grip"
	grip.Size = Vector3.new(0.2, 0.2, 0.2)
	grip.Transparency = 1
	grip.CanCollide = false
	grip.CanQuery = false
	grip.CanTouch = false
	grip.Massless = true
	grip.CFrame = CFrame.new()
	grip.Parent = model
	model.PrimaryPart = grip
	return model, grip
end

function WeaponVisuals.BuildWeapon(def: any): Model
	local model, grip = newModel(def.id)
	local v = def.visual
	local L: number = v.length
	local metal = v.metal or METAL
	local wood = v.color or WOOD
	local kind = v.kind
	if kind == "Sword" or kind == "Greatsword" then
		local handle = kind == "Greatsword" and 1.3 or 0.7
		part(model, grip, "Handle", Vector3.new(0.22, handle, 0.22), CFrame.new(0, handle / 2 - 0.45, 0), DARK)
		part(model, grip, "Pommel", Vector3.new(0.32, 0.25, 0.32), CFrame.new(0, -0.5, 0), metal, Enum.Material.Metal)
		local guardY = handle - 0.35
		part(model, grip, "Guard", Vector3.new(1.1, 0.18, 0.28), CFrame.new(0, guardY, 0), metal, Enum.Material.Metal)
		local blade = L - handle
		part(model, grip, "Blade", Vector3.new(0.3, blade, 0.08), CFrame.new(0, guardY + blade / 2 + 0.09, 0), metal, Enum.Material.Metal)
	elseif kind == "Axe" then
		part(model, grip, "Shaft", Vector3.new(0.22, L, 0.22), CFrame.new(0, L / 2 - 0.5, 0), wood, Enum.Material.Wood)
		part(model, grip, "Head", Vector3.new(0.9, 0.75, 0.1), CFrame.new(0.4, L - 0.85, 0), metal, Enum.Material.Metal)
		part(model, grip, "Edge", Vector3.new(0.12, 1.05, 0.1), CFrame.new(0.88, L - 0.85, 0), metal, Enum.Material.Metal)
	elseif kind == "Mace" or kind == "Maul" then
		local head = kind == "Maul" and 0.95 or 0.6
		part(model, grip, "Shaft", Vector3.new(0.22, L, 0.22), CFrame.new(0, L / 2 - 0.5, 0), wood, Enum.Material.Wood)
		part(model, grip, "Head", Vector3.new(head, head * 1.1, head), CFrame.new(0, L - 0.5 - head * 0.45, 0), DARK, Enum.Material.Metal)
		part(model, grip, "Flange", Vector3.new(head * 1.35, head * 0.5, 0.12), CFrame.new(0, L - 0.5 - head * 0.45, 0), metal, Enum.Material.Metal)
	elseif kind == "Spear" then
		-- grip sits a third of the way up the shaft
		local base = -L * 0.3
		part(model, grip, "Shaft", Vector3.new(0.2, L, 0.2), CFrame.new(0, base + L / 2, 0), wood, Enum.Material.Wood)
		part(model, grip, "Tip", Vector3.new(0.3, 1, 0.08), CFrame.new(0, base + L + 0.45, 0), metal, Enum.Material.Metal)
	elseif kind == "Bow" then
		local s = L / 4
		part(model, grip, "Riser", Vector3.new(0.22, 0.9, 0.28), CFrame.new(), wood, Enum.Material.Wood)
		for _, sgn in { 1, -1 } do
			part(model, grip, "Limb", Vector3.new(0.16, 1.3 * s, 0.16), CFrame.new(0, sgn * (0.45 + 0.6 * s), 0.1) * CFrame.Angles(sgn * math.rad(-8), 0, 0), wood, Enum.Material.Wood)
			part(model, grip, "Tip", Vector3.new(0.14, 0.4, 0.14), CFrame.new(0, sgn * (0.45 + 1.35 * s), 0.28), DARK)
		end
		local tipY = 0.45 + 1.5 * s
		local function att(name: string, pos: Vector3)
			local a = Instance.new("Attachment")
			a.Name = name
			a.Position = pos
			a.Parent = grip
			return a
		end
		local top, bottom = att("TipTop", Vector3.new(0, tipY, 0.3)), att("TipBottom", Vector3.new(0, -tipY, 0.3))
		local nock = att("Nock", Vector3.new(0, 0, 0.3))
		for name, ends in { StringA = { top, nock }, StringB = { nock, bottom } } do
			local b = Instance.new("Beam")
			b.Name = name
			b.Attachment0 = ends[1]
			b.Attachment1 = ends[2]
			b.Width0 = 0.05
			b.Width1 = 0.05
			b.Segments = 1
			b.FaceCamera = true
			b.LightInfluence = 1
			b.Color = ColorSequence.new(Color3.fromRGB(230, 224, 205))
			b.Parent = grip
		end
	elseif kind == "Crossbow" then
		part(model, grip, "PistolGrip", Vector3.new(0.2, 0.45, 0.2), CFrame.new(0, 0.15, 0), wood, Enum.Material.Wood)
		part(model, grip, "Tiller", Vector3.new(2.6, 0.25, 0.25), CFrame.new(0.3, 0.45, 0), wood, Enum.Material.Wood)
		part(model, grip, "Prod", Vector3.new(0.2, 0.18, 2.2), CFrame.new(1.5, 0.5, 0), metal, Enum.Material.Metal)
		part(model, grip, "Stirrup", Vector3.new(0.1, 0.4, 0.6), CFrame.new(1.72, 0.4, 0), DARK, Enum.Material.Metal)
		part(model, grip, "Bolt", Vector3.new(1.2, 0.08, 0.08), CFrame.new(0.9, 0.62, 0), DARK)
	elseif kind == "Lance" then
		-- gripped 30% from the butt, a vamplate over the hand and a pennon below the point
		local base = -L * 0.3
		part(model, grip, "Shaft", Vector3.new(0.22, L, 0.22), CFrame.new(0, base + L / 2, 0), wood, Enum.Material.Wood)
		part(model, grip, "Vamplate", Vector3.new(0.7, 0.35, 0.7), CFrame.new(0, 0.55, 0), metal, Enum.Material.Metal)
		part(model, grip, "Tip", Vector3.new(0.18, 0.8, 0.18), CFrame.new(0, base + L + 0.35, 0), metal, Enum.Material.Metal)
		part(model, grip, "Pennon", Vector3.new(0.04, 0.5, 0.9), CFrame.new(0, base + L - 0.6, 0.45), Color3.fromRGB(150, 40, 40), Enum.Material.Fabric)
	elseif kind == "Javelin" then
		part(model, grip, "Shaft", Vector3.new(0.16, L, 0.16), CFrame.new(0, L / 2 - L * 0.34, 0), wood, Enum.Material.Wood)
		part(model, grip, "Tip", Vector3.new(0.24, 0.7, 0.08), CFrame.new(0, L * 0.66 + 0.3, 0), metal, Enum.Material.Metal)
		model:SetAttribute("TipOffset", L * 0.66 + 0.6)
	elseif kind == "Glaive" then
		local base = -L * 0.3
		part(model, grip, "Shaft", Vector3.new(0.2, L, 0.2), CFrame.new(0, base + L / 2, 0), wood, Enum.Material.Wood)
		part(model, grip, "Blade", Vector3.new(0.45, 1.6, 0.08), CFrame.new(0.12, base + L + 0.7, 0), metal, Enum.Material.Metal)
		part(model, grip, "Hook", Vector3.new(0.4, 0.2, 0.08), CFrame.new(-0.25, base + L + 0.2, 0), metal, Enum.Material.Metal)
	else
		part(model, grip, "Stick", Vector3.new(0.22, L, 0.22), CFrame.new(0, L / 2, 0), wood)
	end
	if model:GetAttribute("TipOffset") == nil then
		model:SetAttribute("TipOffset", if kind == "Axe" then L - 0.6 else L - 0.4)
	end
	return model
end

-- Arrows and bolts. The pivot sits just behind the point, so a stuck arrow is placed at the hit position.
-- Thrown weapons fly as a copy of the weapon itself (BuildWeapon).
function WeaponVisuals.BuildProjectile(def: any): Model
	if def.style == "Throw" then
		return WeaponVisuals.BuildWeapon(def)
	end
	local model, grip = newModel(def.id .. "Shot")
	local bolt = def.style == "Crossbow"
	local len = bolt and 1.3 or 2.4
	part(model, grip, "Shaft", Vector3.new(0.08, len, 0.08), CFrame.new(0, -len / 2, 0), bolt and DARK or WOOD, Enum.Material.Wood)
	part(model, grip, "Head", Vector3.new(0.14, 0.3, 0.05), CFrame.new(0, 0.1, 0), METAL, Enum.Material.Metal)
	local fletch = bolt and Color3.fromRGB(60, 50, 40) or Color3.fromRGB(236, 232, 220)
	part(model, grip, "FletchA", Vector3.new(0.26, 0.4, 0.02), CFrame.new(0, -len + 0.25, 0), fletch)
	part(model, grip, "FletchB", Vector3.new(0.02, 0.4, 0.26), CFrame.new(0, -len + 0.25, 0), fletch)
	model:SetAttribute("TipOffset", 0.25)
	return model
end

-- A quiver of arrows (or a bolt case) slung on the back, welded to the Torso.
function WeaponVisuals.AttachQuiver(character: Model, bolts: boolean)
	local torso = character:FindFirstChild("Torso") :: BasePart?
	if not torso or character:FindFirstChild("Quiver") then
		return
	end
	local model, grip = newModel("Quiver")
	grip.CFrame = torso.CFrame * CFrame.new(0.55, 0.15, 0.62) * CFrame.Angles(0, 0, math.rad(-18))
	local h = bolts and 1.2 or 1.7
	part(model, grip, "Case", Vector3.new(0.5, h, 0.45), CFrame.new(), Color3.fromRGB(92, 62, 40))
	part(model, grip, "Strap", Vector3.new(0.55, 0.12, 0.5), CFrame.new(0, h * 0.25, 0), DARK)
	for i = -1, 1 do
		part(model, grip, "Nock", Vector3.new(0.08, 0.4, 0.08), CFrame.new(i * 0.12, h / 2 + 0.15, (i % 2) * 0.08 - 0.04),
			bolts and DARK or Color3.fromRGB(236, 232, 220))
	end
	local w = Instance.new("WeldConstraint")
	w.Part0 = torso
	w.Part1 = grip
	w.Parent = grip
	model.Parent = character
end

-- Armor --------------------------------------------------------------------------
-- Pieces are welded to the body parts. They never take raycasts (CanQuery off): hits land on the body part and
-- CombatService works out the zone from it.
local MAIL = Enum.Material.DiamondPlate

local function shell(character: Model, model: Model, grip: BasePart, bodyPart: string, name: string, size: Vector3, offset: CFrame, color: Color3, material: Enum.Material?)
	local body = character:FindFirstChild(bodyPart) :: BasePart?
	if not body then
		return
	end
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = material or Enum.Material.Fabric
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.CFrame = body.CFrame * offset
	local w = Instance.new("WeldConstraint")
	w.Part0 = body
	w.Part1 = p
	w.Parent = p
	p.Parent = model
end

function WeaponVisuals.AttachArmor(character: Model, piece: any)
	local name = "Armor_" .. piece.slot
	local old = character:FindFirstChild(name)
	if old then
		old:Destroy()
	end
	local model, grip = newModel(name)
	grip:Destroy()
	model.PrimaryPart = nil
	local c: Color3 = piece.color
	local look: string = piece.look
	local function on(part: string, n: string, size: Vector3, offset: CFrame, color: Color3?, material: Enum.Material?)
		shell(character, model, grip, part, n, size, offset, color or c, material)
	end
	if look == "Hood" then
		on("Head", "Hood", Vector3.new(1.36, 0.6, 1.36), CFrame.new(0, 0.4, 0.04))
		on("Head", "Drape", Vector3.new(1.36, 1.1, 0.3), CFrame.new(0, -0.05, 0.56))
	elseif look == "Cap" then
		on("Head", "Cap", Vector3.new(1.32, 0.45, 1.32), CFrame.new(0, 0.48, 0))
	elseif look == "NasalHelm" then
		on("Head", "Dome", Vector3.new(1.36, 0.5, 1.36), CFrame.new(0, 0.5, 0), nil, Enum.Material.Metal)
		on("Head", "Band", Vector3.new(1.42, 0.16, 1.42), CFrame.new(0, 0.26, 0), Color3.fromRGB(110, 90, 60), Enum.Material.Metal)
		on("Head", "Nasal", Vector3.new(0.14, 0.55, 0.1), CFrame.new(0, 0.02, -0.7), nil, Enum.Material.Metal)
	elseif look == "GreatHelm" then
		on("Head", "Barrel", Vector3.new(1.42, 1.42, 1.42), CFrame.new(0, 0.08, 0), nil, Enum.Material.Metal)
		on("Head", "Slit", Vector3.new(1.0, 0.1, 0.05), CFrame.new(0, 0.2, -0.72), Color3.fromRGB(20, 20, 22))
		on("Head", "Cross", Vector3.new(0.12, 0.9, 0.05), CFrame.new(0, -0.15, -0.72), Color3.fromRGB(110, 90, 60), Enum.Material.Metal)
	elseif look == "Tunic" then
		on("Torso", "Body", Vector3.new(2.08, 2.04, 1.08), CFrame.new())
		on("Torso", "Skirt", Vector3.new(2.1, 0.45, 1.1), CFrame.new(0, -1.18, 0))
		on("Torso", "Belt", Vector3.new(2.12, 0.16, 1.12), CFrame.new(0, -0.7, 0), Color3.fromRGB(60, 42, 30), Enum.Material.Leather)
	elseif look == "Gambeson" then
		on("Torso", "Body", Vector3.new(2.14, 2.08, 1.14), CFrame.new())
		on("Torso", "Skirt", Vector3.new(2.16, 0.65, 1.16), CFrame.new(0, -1.28, 0))
		on("Torso", "Collar", Vector3.new(1.2, 0.25, 1.0), CFrame.new(0, 1.08, 0))
		for _, arm in { "Left Arm", "Right Arm" } do
			on(arm, "Sleeve", Vector3.new(1.1, 1.3, 1.1), CFrame.new(0, 0.38, 0))
		end
	elseif look == "Mail" or look == "Plated" then
		on("Torso", "Body", Vector3.new(2.12, 2.06, 1.12), CFrame.new(), nil, MAIL)
		on("Torso", "Skirt", Vector3.new(2.14, 0.8, 1.14), CFrame.new(0, -1.35, 0), nil, MAIL)
		on("Torso", "Belt", Vector3.new(2.16, 0.16, 1.16), CFrame.new(0, -0.82, 0), Color3.fromRGB(60, 42, 30), Enum.Material.Leather)
		for _, arm in { "Left Arm", "Right Arm" } do
			on(arm, "Sleeve", Vector3.new(1.1, 1.0, 1.1), CFrame.new(0, 0.52, 0), nil, MAIL)
		end
		if look == "Plated" then
			on("Torso", "Plate", Vector3.new(1.9, 1.3, 0.2), CFrame.new(0, 0.3, -0.62), Color3.fromRGB(196, 198, 206), Enum.Material.Metal)
			for _, arm in { "Left Arm", "Right Arm" } do
				on(arm, "Pauldron", Vector3.new(1.22, 0.5, 1.22), CFrame.new(0, 0.82, 0), Color3.fromRGB(196, 198, 206), Enum.Material.Metal)
			end
		end
	elseif look == "Wraps" then
		for _, leg in { "Left Leg", "Right Leg" } do
			on(leg, "Wrap", Vector3.new(1.06, 1.1, 1.06), CFrame.new(0, -0.35, 0))
		end
	elseif look == "Boots" then
		for _, leg in { "Left Leg", "Right Leg" } do
			on(leg, "Boot", Vector3.new(1.08, 0.85, 1.12), CFrame.new(0, -0.6, -0.02), nil, Enum.Material.Leather)
		end
	elseif look == "Chausses" then
		for _, leg in { "Left Leg", "Right Leg" } do
			on(leg, "Chausse", Vector3.new(1.07, 1.75, 1.07), CFrame.new(0, -0.1, 0), nil, MAIL)
			on(leg, "Boot", Vector3.new(1.1, 0.5, 1.14), CFrame.new(0, -0.77, -0.02), Color3.fromRGB(70, 50, 36), Enum.Material.Leather)
		end
	end
	model.Parent = character
end

-- Shield: the face points along the Grip's -Z.
function WeaponVisuals.BuildShield(def: any): Model
	local model, grip = newModel(def.id)
	part(model, grip, "Board", def.size, CFrame.new(0, 0, -0.25), def.color, Enum.Material.Wood)
	part(model, grip, "Rim", Vector3.new(def.size.X + 0.12, 0.16, def.size.Z + 0.04), CFrame.new(0, def.size.Y / 2, -0.25), DARK, Enum.Material.Metal)
	part(model, grip, "Boss", Vector3.new(0.6, 0.6, 0.3), CFrame.new(0, 0, -0.45), METAL, Enum.Material.Metal)
	return model
end

return WeaponVisuals
