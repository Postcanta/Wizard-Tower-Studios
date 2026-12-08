--[[
	Viewmodel (client): first-person gun plus sleeved arms built from parts.
	The arms are posed every frame with two-bone IK from fixed shoulder points
	(relative to the camera) to the gun's RightGrip / LeftGrip attachments,
	or to any hand target the weapon controller sets (magazine, bolt, ...).
]]

local RS = game:GetService("ReplicatedStorage")
local Gunplay = RS:WaitForChild("Gunplay")
local Config = require(Gunplay.Config)
local Weapons = require(Gunplay.Weapons)

local GunRig = require(script.Parent.GunRig)

local Viewmodel = {}
Viewmodel.__index = Viewmodel

local UPPER, FORE = 1.3, 1.25
local SHOULDER = {
	Right = Vector3.new(0.85, -1.5, 0.45),
	Left = Vector3.new(-0.85, -1.5, 0.45),
}
-- hands sit a little below the grip points so they stay out of the sight picture
local HAND_DROP = {
	Right = Vector3.new(0, -0.14, 0.03),
	Left = Vector3.new(0, -0.09, 0),
}
local POLE = {
	Right = Vector3.new(0.8, -1, 0.25),
	Left = Vector3.new(-0.8, -1, 0.25),
}

local function part(parent, name, size, color, material, shape)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = material or Enum.Material.Fabric
	if shape then
		p.Shape = shape
	end
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Massless = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function buildArm(parent, side, colors)
	local arm = {}
	arm.Upper = part(parent, side .. "Upper", Vector3.new(UPPER, 0.5, 0.5), colors.Sleeve, nil, Enum.PartType.Cylinder)
	arm.Fore = part(parent, side .. "Fore", Vector3.new(FORE, 0.42, 0.42), colors.Sleeve, nil, Enum.PartType.Cylinder)
	arm.Cuff = part(parent, side .. "Cuff", Vector3.new(0.16, 0.45, 0.45), colors.Cuff, nil, Enum.PartType.Cylinder)
	arm.Hand = part(parent, side .. "Hand", Vector3.new(0.3, 0.17, 0.4), colors.Glove, Enum.Material.Leather)
	arm.Thumb = part(parent, side .. "Thumb", Vector3.new(0.09, 0.09, 0.22), colors.Glove, Enum.Material.Leather)
	return arm
end

-- Segment CFrame for a cylinder (axis = X) between a and b.
local function segment(a: Vector3, b: Vector3): CFrame
	return CFrame.lookAt((a + b) * 0.5, b) * CFrame.Angles(0, math.pi / 2, 0)
end

local function solveElbow(shoulder: Vector3, wrist: Vector3, pole: Vector3): (Vector3, number, number)
	local d = wrist - shoulder
	local dist = d.Magnitude
	local a, b = UPPER, FORE
	if dist >= a + b - 0.01 then
		-- out of reach: stretch evenly so the hand still meets its target
		local k = dist / (a + b - 0.01)
		a *= k
		b *= k
	end
	local dir = dist > 1e-4 and d / dist or Vector3.new(0, -1, 0)
	local cosA = math.clamp((a * a + dist * dist - b * b) / (2 * a * math.max(dist, 1e-4)), -1, 1)
	local angA = math.acos(cosA)
	local perp = pole - dir * pole:Dot(dir)
	if perp.Magnitude < 1e-3 then
		perp = Vector3.new(0, -1, 0)
	end
	perp = perp.Unit
	local elbow = shoulder + dir * (math.cos(angA) * a) + perp * (math.sin(angA) * a)
	return elbow, a, b
end

-- default hand orientations relative to the gun (Handle space)
local GRIP_LOOK = {
	Right = Vector3.new(-0.1, 0.25, -0.95).Unit, -- wrist below/behind, knuckles forward
	Left = Vector3.new(0.35, 0.2, -0.9).Unit,
	LeftFore = Vector3.new(0.1, 0.5, -0.85).Unit, -- vertical foregrip / spade grip
	LeftPistol = Vector3.new(0.45, 0.4, -0.8).Unit,
}
local GRIP_UP = {
	Right = Vector3.new(1, 0, 0),
	Left = Vector3.new(-0.6, -0.8, 0).Unit,
	LeftFore = Vector3.new(-1, 0, 0),
	LeftPistol = Vector3.new(-0.7, -0.4, 0).Unit,
}

function Viewmodel.new(weaponId: string, faction: string?)
	local cam = workspace.CurrentCamera
	local colors = Config.Factions[faction or "A"] or Config.Factions.A
	local folder = Instance.new("Model")
	folder.Name = "Viewmodel"
	folder.Parent = cam
	local rig = GunRig.new(weaponId, folder, { NoShadow = true })
	local w = Weapons.get(weaponId)
	local leftStyle = "Left"
	if w.Class == "Pistol" then
		leftStyle = "LeftPistol"
	elseif weaponId == "R36A" or w.Class == "HMG" then
		leftStyle = "LeftFore"
	end
	local self = setmetatable({
		Id = weaponId,
		Weapon = w,
		Folder = folder,
		Rig = rig,
		Arms = { Right = buildArm(folder, "Right", colors), Left = buildArm(folder, "Left", colors) },
		HandTarget = { Right = nil, Left = nil }, -- world CFrame overrides
		HandBlend = { Right = 0, Left = 0 },
		LeftStyle = leftStyle,
		ArmsVisible = true,
	}, Viewmodel)
	return self
end

function Viewmodel:GripCFrame(side: string): CFrame
	local att = self.Rig:Attachment(side == "Right" and "RightGrip" or "LeftGrip")
	local style = side == "Right" and "Right" or self.LeftStyle
	local gun = self.Rig.CFrame
	local pos = gun * (att.Position + HAND_DROP[side])
	local look = gun:VectorToWorldSpace(GRIP_LOOK[style])
	local up = gun:VectorToWorldSpace(GRIP_UP[style])
	return CFrame.lookAt(pos, pos + look, up)
end

function Viewmodel:SetArmsVisible(v: boolean)
	self.ArmsVisible = v
	for _, arm in pairs(self.Arms) do
		for _, p in pairs(arm) do
			p.LocalTransparencyModifier = v and 0 or 1
		end
	end
end

function Viewmodel:Render(handleCF: CFrame, camCF: CFrame)
	self.Rig:Render(handleCF)
	if not self.ArmsVisible then
		return
	end
	for side, arm in pairs(self.Arms) do
		local hand = self:GripCFrame(side)
		local target = self.HandTarget[side]
		local blend = self.HandBlend[side]
		if target and blend > 0 then
			hand = hand:Lerp(target, blend)
		end
		local shoulder = camCF * SHOULDER[side]
		local pole = camCF:VectorToWorldSpace(POLE[side])
		local wrist = hand.Position - hand.LookVector * 0.2
		local elbow = solveElbow(shoulder, wrist, pole)
		arm.Upper.CFrame = segment(shoulder, elbow)
		arm.Upper.Size = Vector3.new((elbow - shoulder).Magnitude + 0.15, 0.5, 0.5)
		arm.Fore.CFrame = segment(elbow, wrist)
		arm.Fore.Size = Vector3.new((wrist - elbow).Magnitude + 0.1, 0.42, 0.42)
		arm.Cuff.CFrame = segment(wrist + (elbow - wrist).Unit * 0.12, wrist)
		arm.Hand.CFrame = hand
		local thumbSide = side == "Right" and -1 or 1
		arm.Thumb.CFrame = hand * CFrame.new(0.13 * thumbSide, -0.06, -0.05) * CFrame.Angles(0, 0.4 * thumbSide, 0)
	end
end

function Viewmodel:Destroy()
	self.Folder:Destroy()
end

return Viewmodel
