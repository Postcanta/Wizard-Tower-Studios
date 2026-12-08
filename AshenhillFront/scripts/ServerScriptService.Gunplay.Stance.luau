--[[
	Stance (server): owns every body's stance and hitboxes.

	- Clients ask with Remotes.Stance:FireServer(name). The server checks it (known
	  and enabled stance, alive, not downed or mounted, not too often, room to get
	  taller), then sets the char attribute "Stance" and Humanoid.HipHeight.
	  A refused request is answered with Remotes.Stance:FireClient(player, actual,
	  reason) so the client's prediction snaps back.
	- Room checks: getting taller needs a clear column above the root up to the
	  new head height; going prone needs space for the lying body ahead.
	- Prone: HipHeight 0 and the root joint lays the body forward (Stances.PRONE_POSE),
	  so every client sees it lying. The lying head and torso collide, so the
	  body can't be pushed into walls ahead.
	- Changing into or out of prone takes a moment: char attribute
	  StanceBusyUntil (server time); Stance.busy(char) is checked before a shot.
	- Downed or mounted forces Stand.
	- Hitboxes: char.Hitboxes holds one invisible box per hit zone, welded to the
	  HumanoidRootPart. Their layout comes from Stances.layout (rest pose + stance +
	  armed) and is re-applied when the stance or the held weapon changes.
	  Range targets get the same boxes.
]]

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")

local Gunplay = RS:WaitForChild("Gunplay")
local Config = require(Gunplay.Config)
local Stances = require(Gunplay.Stances)
local Remotes = Gunplay.Remotes

local Stance = {}

local bodies = {} -- [Model] = { Rest, Welds = {[zone] = Weld}, DefaultHip, LastChange, Conns }

---------------------------------------------------------------- hitboxes
-- Rest-pose CFrame of every body part relative to the root, from the Motor6D chain
-- (C0 * C1^-1), so animation and local aim-bend never affect it.
local function restPose(model: Model, root: BasePart)
	local joints = {}
	for _, j in ipairs(model:GetDescendants()) do
		if (j:IsA("Motor6D") or j:IsA("AnimationConstraint")) and j.Part0 and j.Part1 then
			joints[j.Part1] = j
		end
	end
	local cache = { [root] = CFrame.identity }
	local function rel(part: BasePart, depth: number): CFrame?
		if cache[part] then
			return cache[part]
		end
		local j = joints[part]
		if not j or depth > 20 then
			return nil
		end
		local parent = rel(j.Part0, depth + 1)
		if not parent then
			return nil
		end
		local cf = parent * j.C0 * j.C1:Inverse()
		cache[part] = cf
		return cf
	end
	local rest = {}
	for _, p in ipairs(model:GetChildren()) do
		if p:IsA("BasePart") and p ~= root and Config.HitZones[p.Name] then
			local cf = rel(p, 0) or root.CFrame:ToObjectSpace(p.CFrame)
			rest[p.Name] = { Size = p.Size, CFrame = cf }
		end
	end
	return rest
end

local function applyLayout(model: Model)
	local b = bodies[model]
	if not b then
		return
	end
	local stance = model:GetAttribute("Stance") or Stances.Default
	local w = model:GetAttribute("Weapon")
	local armed = typeof(w) == "string" and w ~= "" and not model:GetAttribute("Mounted")
	local layout = Stances.layout(b.Rest, stance, armed, b.Lean)
	for zone, box in pairs(layout) do
		local weld = b.Welds[zone]
		if weld and weld.Part1 then
			if weld.Part1.Size ~= box.Size then
				weld.Part1.Size = box.Size
			end
			if weld.C0 ~= box.CFrame then
				weld.C0 = box.CFrame
			end
		end
	end
end

local function buildHitboxes(model: Model, root: BasePart)
	local old = model:FindFirstChild(Stances.FolderName)
	if old then
		old:Destroy()
	end
	local b = bodies[model]
	b.Rest = restPose(model, root)
	b.Welds = {}
	local folder = Instance.new("Folder")
	folder.Name = Stances.FolderName
	for zone, box in pairs(b.Rest) do
		local p = Instance.new("Part")
		p.Name = zone
		p.Size = box.Size
		p.Transparency = 1
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = true
		p.Massless = true
		p.Anchored = false
		p.CastShadow = false
		p.CFrame = root.CFrame * box.CFrame
		local weld = Instance.new("Weld")
		weld.Name = "HitboxWeld"
		weld.Part0 = root
		weld.Part1 = p
		weld.C0 = box.CFrame
		weld.Parent = p
		p.Parent = folder
		b.Welds[zone] = weld
	end
	folder.Parent = model
	applyLayout(model)
end

---------------------------------------------------------------- stance
-- Returns false (and changes nothing) if the body can't be posed for it.
local function setStance(model: Model, name: string): boolean
	local b = bodies[model]
	if not b then
		return false
	end
	local from = model:GetAttribute("Stance") or Stances.Default
	-- pose the body FIRST: lowering a standing body to prone height pushes it
	-- into the ground and physics flings it
	if not Stances.applyPose(model, name) then
		if name == "Prone" then
			warn("[Gunplay] can't pose", model.Name, "for prone; refused")
			return false
		end
	end
	model:SetAttribute("Stance", name)
	local hum = model:FindFirstChildOfClass("Humanoid")
	if hum and b.DefaultHip then
		hum.HipHeight = Stances.hipHeight(name, b.DefaultHip)
	end
	local t = Stances.transition(from, name)
	if t > 0 then
		model:SetAttribute("StanceBusyUntil", workspace:GetServerTimeNow() + t)
	end
	b.LastChange = os.clock()
	applyLayout(model)
	return true
end

-- Lean the hitboxes (lean already clamped and stepped by Aim). Only re-lays
-- them when the value changes.
function Stance.setLean(model: Model, lean: number)
	local b = bodies[model]
	if b and b.Lean ~= lean then
		b.Lean = lean
		applyLayout(model)
	end
end

-- in a stance change (can't shoot)? A little slack for the client's clock.
function Stance.busy(model: Model): boolean
	local untilT = model:GetAttribute("StanceBusyUntil")
	return typeof(untilT) == "number" and workspace:GetServerTimeNow() < untilT - 0.15
end

function Stance.get(model: Model): string
	return model:GetAttribute("Stance") or Stances.Default
end

function Stance.force(model: Model, name: string)
	if model and Stance.get(model) ~= name then
		setStance(model, name)
	end
end

local headroomParams = RaycastParams.new()
headroomParams.FilterType = Enum.RaycastFilterType.Exclude
headroomParams.IgnoreWater = true

local overlapParams = OverlapParams.new()
overlapParams.FilterType = Enum.RaycastFilterType.Exclude

local function characters()
	local ignore = {}
	for _, p in ipairs(Players:GetPlayers()) do
		if p.Character then
			table.insert(ignore, p.Character)
		end
	end
	return ignore
end

-- Is there room to change from `from` to `to`? Returns ok, reason.
local function roomFor(model: Model, b, from: string, to: string): (boolean, string?)
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hum = model:FindFirstChildOfClass("Humanoid")
	if not root or not hum or not b.DefaultHip then
		return true
	end
	local ignore = characters()
	local curHip = hum.HipHeight
	local newHip = Stances.hipHeight(to, b.DefaultHip)
	local half = root.Size.Y * 0.5
	local groundY = root.Position.Y - curHip - half
	-- getting taller: a clear column above the root up to the new head height
	if newHip > curHip + 0.05 then
		headroomParams.FilterDescendantsInstances = ignore
		local topY = groundY + newHip + half + (b.HeadTop or 2.2) + 0.1
		local rise = topY - root.Position.Y
		for _, dx in ipairs({ 0, -0.45, 0.45 }) do
			local origin = root.Position + root.CFrame.RightVector * dx
			local hit = workspace:Raycast(origin, Vector3.new(0, rise, 0), headroomParams)
			if hit and hit.Instance.CanCollide then
				return false, (to == "Stand") and "No room to stand up" or "No room to crouch"
			end
		end
	end
	-- going prone: the lying body must fit ahead of the hips
	if to == "Prone" and from ~= "Prone" then
		overlapParams.FilterDescendantsInstances = ignore
		local flat = root.CFrame.LookVector * Vector3.new(1, 0, 1)
		if flat.Magnitude < 0.01 then
			flat = Vector3.new(0, 0, -1)
		end
		local y = groundY + Stances.hipHeight("Prone", b.DefaultHip) + half
		local proneRoot = CFrame.lookAt(Vector3.new(root.Position.X, y, root.Position.Z), Vector3.new(root.Position.X, y, root.Position.Z) + flat)
		local fp = Stances.PRONE_FOOTPRINT
		for _, p in ipairs(workspace:GetPartBoundsInBox(proneRoot * fp.CFrame, fp.Size, overlapParams)) do
			if p.CanCollide and p.Transparency < 1 then
				return false, "No room to go prone"
			end
		end
	end
	return true
end

local function onRequest(player: Player, name)
	local char = player.Character
	local b = char and bodies[char]
	if not b then
		return
	end
	local current = Stance.get(char)
	local function refuse(reason: string?)
		Remotes.Stance:FireClient(player, current, reason)
	end
	if not Stances.valid(name) then
		return refuse(nil)
	end
	if name == current then
		return
	end
	local hum = char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 or char:GetAttribute("Downed") or char:GetAttribute("Mounted") then
		return refuse(nil)
	end
	if os.clock() - (b.LastChange or 0) < Stances.MinInterval then
		return refuse(nil)
	end
	local ok, why = roomFor(char, b, current, name)
	if not ok then
		return refuse(why)
	end
	if not setStance(char, name) then
		return refuse("Can't do that here")
	end
end

---------------------------------------------------------------- tracking
function Stance.track(model: Model)
	if bodies[model] then
		return
	end
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hum = model:FindFirstChildOfClass("Humanoid")
	if not root or not hum then
		return
	end
	bodies[model] = { DefaultHip = hum.HipHeight, LastChange = 0, Conns = {}, Welds = {}, Rest = {} }
	local b = bodies[model]
	if not model:GetAttribute("Stance") then
		model:SetAttribute("Stance", Stances.Default)
	end
	buildHitboxes(model, root)
	local headBox = b.Rest.Head
	b.HeadTop = headBox and (headBox.CFrame.Y + headBox.Size.Y * 0.5) or 2.2
	table.insert(b.Conns, model:GetAttributeChangedSignal("Weapon"):Connect(function()
		applyLayout(model)
	end))
	table.insert(b.Conns, model:GetAttributeChangedSignal("Mounted"):Connect(function()
		if model:GetAttribute("Mounted") then
			Stance.force(model, "Stand")
		end
		applyLayout(model)
	end))
	table.insert(b.Conns, model:GetAttributeChangedSignal("Downed"):Connect(function()
		if model:GetAttribute("Downed") then
			Stance.force(model, "Stand")
		end
	end))
	table.insert(b.Conns, model.AncestryChanged:Connect(function()
		if not model:IsDescendantOf(workspace) then
			for _, c in ipairs(b.Conns) do
				c:Disconnect()
			end
			bodies[model] = nil
		end
	end))
end

-- Characters: call once the rig is built and the Humanoid is set up (Main.setupCharacter).
function Stance.setupCharacter(char: Model)
	char:SetAttribute("Stance", Stances.Default)
	Stance.track(char)
end

function Stance.init()
	Remotes.Stance.OnServerEvent:Connect(onRequest)
	local folder = workspace:WaitForChild("Gunplay"):WaitForChild("Targets")
	local function add(m)
		if m:IsA("Model") and m:FindFirstChildOfClass("Humanoid") then
			Stance.track(m)
		end
	end
	for _, m in ipairs(folder:GetChildren()) do
		add(m)
	end
	folder.ChildAdded:Connect(add)
end

return Stance
