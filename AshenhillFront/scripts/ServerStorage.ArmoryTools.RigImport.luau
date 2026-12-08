--[[
	RigImport (Studio tool, edit time only): turns an Armory FBX import (File > Import 3D of
	export/<key>/<key>_Roblox.fbx) into a Gunplay weapon model in
	ReplicatedStorage.Gunplay.WeaponModels.<Id>, the same layout as the existing guns:

	  Handle (invisible 0.2 cube) at the trigger origin, -Z = muzzle, +Y = up, +X = shooter's right
	  one Motor6D per part under Handle: C0 = the part's pivot in Handle space (no rotation),
	  C1 = that pivot in the part's own space; GunRig reads these to pose the parts
	  Attachments on Handle: Muzzle, SightRear, SightFront, ADS_Eye, RightGrip, LeftGrip (+ extras)

	Import frame (Blender -> FBX -> Roblox): -X = muzzle, +Y = up, +Z = shooter's left, parts keep
	their Blender origins as pivots, body parts pivot at the trigger origin. Imports may come in at
	any scale (Size / MeshSize); the rig rescales every part to 1 m = 1 / 0.28 studs.

	Usage (Command Bar or MCP):
	  local RigImport = require(game.ServerStorage.ArmoryTools.RigImport)
	  RigImport.rig(workspace.IP_Lauden_FE1112_Roblox, "FE1112", {
	    SourceKey = "IP_Lauden_FE1112",
	    -- points in gun-db metres (x toward muzzle, y shooter's left, z up, origin at the trigger)
	    Muzzle = Vector3.new(0.1446, 0, 0),
	    Sights = { SightRear = Vector3.new(...), SightFront = ..., ADS_Eye = ... },
	    RightGrip = Vector3.new(...), LeftGrip = Vector3.new(...),
	    Extra = { LauncherMuzzle = Vector3.new(...) },
	  })
]]

local RS = game:GetService("ReplicatedStorage")

local RigImport = {}

local STUD_PER_M = 1 / 0.28

local function dbToHandle(v: Vector3): Vector3
	return Vector3.new(-v.Y, v.Z, -v.X)
end
RigImport.dbToHandle = dbToHandle

-- gun-db metres -> Handle studs
function RigImport.point(v: Vector3): Vector3
	return dbToHandle(v * STUD_PER_M)
end

function RigImport.rig(src: Model, id: string, opts)
	local parts = {}
	for _, d in ipairs(src:GetDescendants()) do
		if d:IsA("MeshPart") then
			parts[d.Name] = d
		end
	end
	local body = parts.body_1
	assert(body, "import has no body_1: " .. src:GetFullName())
	-- Handle frame in the import's world: origin at body_1's pivot, -Z toward the muzzle (-X import)
	local frame = CFrame.new(body:GetPivot().Position) * body.CFrame.Rotation * CFrame.Angles(0, math.pi / 2, 0)
	local model = Instance.new("Model")
	model.Name = id
	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = Vector3.new(0.2, 0.2, 0.2)
	handle.Transparency = 1
	handle.CanCollide = false
	handle.CanQuery = false
	handle.CanTouch = false
	handle.Massless = true
	handle.Anchored = true
	handle.CFrame = CFrame.new()
	handle.Parent = model
	local report = {}
	for name, p in pairs(parts) do
		local scale = STUD_PER_M / (p.Size.X / p.MeshSize.X)
		local rel = frame:ToObjectSpace(p.CFrame)
		local pivRel = frame:PointToObjectSpace(p:GetPivot().Position)
		local partCF = CFrame.new(rel.Position * scale) * rel.Rotation
		local pivot = pivRel * scale
		local c = p:Clone()
		for _, ch in ipairs(c:GetChildren()) do
			if not ch:IsA("SurfaceAppearance") then
				ch:Destroy()
			end
		end
		c.Size = p.Size * scale
		c.CFrame = partCF
		c.PivotOffset = CFrame.new()
		c.Anchored = false
		c.CanCollide = false
		c.CanQuery = false
		c.CanTouch = false
		c.Massless = true
		c.CastShadow = true
		c.Parent = model
		local m = Instance.new("Motor6D")
		m.Name = name
		m.Part0 = handle
		m.Part1 = c
		m.C0 = CFrame.new(pivot)
		m.C1 = partCF:Inverse() * CFrame.new(pivot)
		m.Parent = handle
		table.insert(report, string.format("%s size %.3f,%.3f,%.3f pivot %.3f,%.3f,%.3f", name, c.Size.X, c.Size.Y, c.Size.Z, pivot.X, pivot.Y, pivot.Z))
	end
	local function att(name, dbPoint)
		if dbPoint then
			local a = Instance.new("Attachment")
			a.Name = name
			a.Position = RigImport.point(dbPoint)
			a.Parent = handle
		end
	end
	att("Muzzle", opts.Muzzle)
	for name, v in pairs(opts.Sights or {}) do
		att(name, v)
	end
	att("RightGrip", opts.RightGrip)
	att("LeftGrip", opts.LeftGrip)
	for name, v in pairs(opts.Extra or {}) do
		att(name, v)
	end
	model.PrimaryPart = handle
	model:SetAttribute("SourceKey", opts.SourceKey or src.Name)
	local folder = RS.Gunplay.WeaponModels
	local old = folder:FindFirstChild(id)
	if old then
		old:Destroy()
	end
	model.Parent = folder
	table.sort(report)
	return model, report
end

return RigImport
