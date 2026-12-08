--[[
	GunRig (client): a posable copy of a weapon model. Every part is anchored and placed
	by code each frame from the Handle CFrame plus per-part animation offsets, using the
	Motor6D pivots baked into ReplicatedStorage.Gunplay.WeaponModels.

	Offsets are expressed at each part's pivot, in Handle space
	(+X right, +Y up, -Z toward the muzzle).
]]

local RS = game:GetService("ReplicatedStorage")
local Gunplay = RS:WaitForChild("Gunplay")
local Weapons = require(Gunplay.Weapons)

local GunRig = {}
GunRig.__index = GunRig

local AXES = {
	X = Weapons.dbToHandle(Vector3.new(1, 0, 0)),
	Y = Weapons.dbToHandle(Vector3.new(0, 1, 0)),
	Z = Weapons.dbToHandle(Vector3.new(0, 0, 1)),
}

function GunRig.rot(axis: string?, deg: number): CFrame
	return CFrame.fromAxisAngle(AXES[axis or "Y"], math.rad(deg))
end

-- slide along a gun-db direction vector by dist studs
function GunRig.slide(dbDir: Vector3, dist: number): CFrame
	return CFrame.new(Weapons.dbToHandle(dbDir) * dist)
end

-- bolt / slide pulled rearward by dist studs
function GunRig.back(dist: number): CFrame
	return CFrame.new(0, 0, dist)
end

function GunRig.new(weaponId: string, parent: Instance, opts)
	opts = opts or {}
	local src = Gunplay.WeaponModels:FindFirstChild(weaponId)
	assert(src, "no weapon model " .. tostring(weaponId))
	local model = src:Clone()
	local handle = model:FindFirstChild("Handle")
	local self = setmetatable({
		Id = weaponId,
		Model = model,
		Handle = handle,
		Parts = {},
		Offsets = {},
		Hidden = {},
		CFrame = CFrame.new(),
	}, GunRig)
	for _, m in ipairs(handle:GetChildren()) do
		if m:IsA("Motor6D") and m.Part1 then
			self.Parts[m.Name] = { Part = m.Part1, C0 = m.C0, C1i = m.C1:Inverse() }
			m:Destroy()
		end
	end
	for _, p in ipairs(model:GetDescendants()) do
		if p:IsA("BasePart") then
			p.Anchored = true
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
			p.Massless = true
			if opts.NoShadow then
				p.CastShadow = false
			end
		end
	end
	model.Parent = parent
	return self
end

function GunRig:Has(name: string): boolean
	return self.Parts[name] ~= nil
end

function GunRig:SetOffset(name: string, cf: CFrame?)
	if self.Parts[name] then
		self.Offsets[name] = cf
	end
end

function GunRig:SetVisible(name: string, visible: boolean)
	local entry = self.Parts[name]
	if entry then
		entry.Part.LocalTransparencyModifier = visible and 0 or 1
		self.Hidden[name] = not visible
	end
end

-- World CFrame of a part's pivot (after its offset).
function GunRig:PivotWorld(name: string): CFrame?
	local entry = self.Parts[name]
	if not entry then
		return nil
	end
	return self.CFrame * entry.C0 * (self.Offsets[name] or CFrame.identity)
end

function GunRig:Attachment(name: string): Attachment?
	return self.Handle:FindFirstChild(name)
end

function GunRig:Render(cf: CFrame)
	self.CFrame = cf
	self.Handle.CFrame = cf
	for name, entry in pairs(self.Parts) do
		local off = self.Offsets[name]
		if off then
			entry.Part.CFrame = cf * entry.C0 * off * entry.C1i
		else
			entry.Part.CFrame = cf * entry.C0 * entry.C1i
		end
	end
end

--[[
	Eye relief: how far (studs) the gun must sit forward of the ADS_Eye point, along the
	sight line, so moving parts (bolts, slides, levers) never reach the camera.
	Moving along the sight line keeps the sight picture aligned.
	Returns the need with the bolt/slide forward, and with it fully back.
]]
function GunRig:EyeRelief(w, margin: number): (number, number)
	local att = self:Attachment("ADS_Eye")
	if not att then
		return 0, 0
	end
	local eye = att.Position
	local A = w.Anim or {}
	local rest, back = 0, 0
	for name, e in pairs(self.Parts) do
		local fixed = name:match("^body_") or name:match("^stock") or name:match("^bipod") or name:match("^mag") or name == "mount"
		if not fixed then
			local travel = 0
			if A.Bolt and (A.Bolt.part == name or (A.Bolt.follow and table.find(A.Bolt.follow, name))) then
				travel = A.Bolt.travel
			elseif A.Slide and A.Slide.part == name then
				travel = A.Slide.travel
			end
			for i, t in ipairs({ 0, travel }) do
				local cf = e.C0 * CFrame.new(0, 0, t) * e.C1i
				local h = e.Part.Size / 2
				local mnX, mxX, mnY, mxY, mxZ = math.huge, -math.huge, math.huge, -math.huge, -math.huge
				for _, sx in ipairs({ -1, 1 }) do
					for _, sy in ipairs({ -1, 1 }) do
						for _, sz in ipairs({ -1, 1 }) do
							local c = cf * Vector3.new(h.X * sx, h.Y * sy, h.Z * sz)
							mnX, mxX = math.min(mnX, c.X), math.max(mxX, c.X)
							mnY, mxY = math.min(mnY, c.Y), math.max(mxY, c.Y)
							mxZ = math.max(mxZ, c.Z)
						end
					end
				end
				-- only parts near the line of sight matter
				if mnX < eye.X + 0.4 and mxX > eye.X - 0.4 and mnY < eye.Y + 0.4 and mxY > eye.Y - 0.4 then
					local need = math.max(0, mxZ - eye.Z + margin)
					if i == 1 then
						rest = math.max(rest, need)
					end
					back = math.max(back, need)
				end
			end
		end
	end
	return rest, back
end

function GunRig:Destroy()
	self.Model:Destroy()
end

return GunRig
