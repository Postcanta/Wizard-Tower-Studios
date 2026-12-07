--!strict
-- Studio-side builder for the A20 world (academy courtyard and library, Hollowmere Wood, Sunken Ruins, the three
-- characters and the quest zones). Owner: A. Not synced by Rojo and not run by the game.
-- `lune run tools/studio/make-world-script` wraps this with the data from WorldBlueprint and the palette; the
-- result is run once in Studio (command bar or the Studio MCP). It replaces only Workspace.World.

local CollectionService = game:GetService("CollectionService")
local Workspace = game:GetService("Workspace")

type Data = {
	areas: { { name: string, pieces: { any } } },
	palette: { [string]: string },
}

return function(data: Data): string
	local function color(name: string): Color3
		return Color3.fromHex(assert(data.palette[name], name))
	end

	local function nameTag(part: BasePart, label: string)
		local gui = Instance.new("BillboardGui")
		gui.Name = "NameTag"
		gui.Size = UDim2.fromOffset(200, 30)
		gui.StudsOffsetWorldSpace = Vector3.new(0, part.Size.Y / 2 + 2, 0)
		gui.MaxDistance = 60
		gui.AlwaysOnTop = false
		gui.LightInfluence = 0
		local text = Instance.new("TextLabel")
		text.Size = UDim2.fromScale(1, 1)
		text.BackgroundTransparency = 1
		text.Font = Enum.Font.GothamBold
		text.TextSize = 18
		text.TextColor3 = color("Parchment")
		text.TextStrokeTransparency = 0.3
		text.Text = label
		text.Parent = gui
		gui.Parent = part
	end

	local function makePart(piece: any): BasePart
		local part = Instance.new("Part")
		part.Name = piece.name
		part.Anchored = true
		part.CanCollide = piece.collide
		part.CanTouch = false
		part.CanQuery = piece.collide or piece.prompt ~= nil
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		part.Color = color(piece.color)
		part.Material = (Enum.Material :: any)[piece.material]
		part.Transparency = piece.transparency or 0
		part.CastShadow = part.Transparency < 1 and piece.material ~= "Neon"
		local at = CFrame.new(piece.position.x, piece.position.y, piece.position.z)
			* CFrame.Angles(0, math.rad(piece.rotationY or 0), 0)
		if piece.shape == "Cylinder" then
			part.Shape = Enum.PartType.Cylinder
			part.Size = Vector3.new(piece.height, piece.radius * 2, piece.radius * 2)
			part.CFrame = at * CFrame.Angles(0, 0, math.pi / 2) -- cylinder axis is X; turn it upright
		else
			part.Shape = if piece.shape == "Ball" then Enum.PartType.Ball else Enum.PartType.Block
			part.Size = Vector3.new(piece.size.x, piece.size.y, piece.size.z)
			part.CFrame = at
		end
		if piece.light then
			local light = Instance.new("PointLight")
			light.Color = color(piece.light.color)
			light.Range = piece.light.range
			light.Brightness = piece.light.brightness
			light.Shadows = false
			light.Parent = part
		end
		if piece.prompt then
			local prompt = Instance.new("ProximityPrompt")
			prompt.ActionText = piece.prompt.actionText
			prompt.ObjectText = piece.prompt.objectText
			prompt.HoldDuration = piece.prompt.holdSeconds
			prompt.MaxActivationDistance = piece.prompt.distance
			prompt.RequiresLineOfSight = false
			for key, value in piece.promptAttributes or {} do
				prompt:SetAttribute(key, value)
			end
			prompt.Parent = part
			CollectionService:AddTag(prompt, piece.prompt.tag)
		end
		for key, value in piece.attributes or {} do
			part:SetAttribute(key, value)
		end
		for _, tag in piece.tags or {} do
			CollectionService:AddTag(part, tag)
		end
		if piece.billboard then
			nameTag(part, piece.billboard)
		end
		return part
	end

	local world = Instance.new("Model")
	world.Name = "World"
	world:SetAttribute("Placeholder", true)
	world:SetAttribute("BuiltBy", "tools/studio/make-world-script (A20)")
	local parts = 0
	for _, area in data.areas do
		local model = Instance.new("Model")
		model.Name = area.name
		for _, piece in area.pieces do
			makePart(piece).Parent = model
			parts += 1
		end
		model.Parent = world
	end
	local old = Workspace:FindFirstChild("World")
	if old then
		old:Destroy()
	end
	world.Parent = Workspace
	return `built World ({#data.areas} areas, {parts} parts)`
end
