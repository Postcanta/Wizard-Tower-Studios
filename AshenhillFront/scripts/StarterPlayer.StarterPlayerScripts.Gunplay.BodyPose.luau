--[[
	BodyPose (client): poses other players' bodies with code, from what every client
	already knows (char attributes Stance / Weapon, HipHeight, velocity), because
	code-driven poses don't replicate. Runs on RunService.Stepped, after the
	Animator has written the walk / idle animation.

	Crouch: legs bend (IKControl foot -> ground under the hip, knee forward), so the
	  feet stay on the ground instead of the whole body sinking into it. Short
	  steps when moving.
	Prone: the walk animation's hip / torso motion is cancelled (joint Transform
	  reset); chest propped up and head lifted to look forward (Stances.upperBend;
	  ThirdPerson does this when armed); legs lie straight back on the ground with
	  a frog-crawl when moving; without a rifle the arms reach forward (with one,
	  ThirdPerson's hand IK holds it).
	Stand: nothing (the normal animation).

	Bodies farther than CULL studs are left alone. The local player's own body is
	only posed in the Studio third-person debug view (State.DebugView).
	Hitboxes match these poses (Stances.layout).
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local State = require(script.Parent.State)
local Stances = require(game:GetService("ReplicatedStorage"):WaitForChild("Gunplay").Stances)

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

local BodyPose = {}

local CULL = 350
local bodies = {} -- [Model] = { IK = {}, Target = {}, Pole = {}, Phase, Joints }

local function attachment(name: string): Attachment
	local a = Instance.new("Attachment")
	a.Name = name
	a.Parent = workspace.Terrain -- world-space points; moved every frame
	return a
end

local function cleanup(char: Model)
	local b = bodies[char]
	if not b then
		return
	end
	for _, ik in pairs(b.IK) do
		ik:Destroy()
	end
	for _, a in pairs(b.Target) do
		a:Destroy()
	end
	for _, a in pairs(b.Pole) do
		a:Destroy()
	end
	bodies[char] = nil
end

local CHAINS = {
	LeftLeg = { "LeftUpperLeg", "LeftFoot", "LeftHipRigAttachment", "LowerTorso" },
	RightLeg = { "RightUpperLeg", "RightFoot", "RightHipRigAttachment", "LowerTorso" },
	LeftArm = { "LeftUpperArm", "LeftHand", "LeftShoulderRigAttachment", "UpperTorso" },
	RightArm = { "RightUpperArm", "RightHand", "RightShoulderRigAttachment", "UpperTorso" },
}

local function ensure(char: Model, hum: Humanoid)
	local b = bodies[char]
	if b then
		return b
	end
	b = { IK = {}, Target = {}, Pole = {}, Anchor = {}, Phase = 0, Joints = {} }
	for name, c in pairs(CHAINS) do
		local root, tip = char:FindFirstChild(c[1]), char:FindFirstChild(c[2])
		local base = char:FindFirstChild(c[4])
		local anchor = base and base:FindFirstChild(c[3])
		if root and tip and anchor then
			local ik = Instance.new("IKControl")
			ik.Name = "GunplayPose" .. name
			ik.Type = Enum.IKControlType.Position
			ik.ChainRoot = root
			ik.EndEffector = tip
			ik.SmoothTime = 0.06
			ik.Weight = 0
			b.Target[name] = attachment("GunplayPoseTarget")
			b.Pole[name] = attachment("GunplayPosePole")
			ik.Target = b.Target[name]
			ik.Pole = b.Pole[name]
			ik.Parent = hum
			b.IK[name] = ik
			b.Anchor[name] = anchor -- hip / shoulder joint (follows the body live)
		end
	end
	local lower, upper = char:FindFirstChild("LowerTorso"), char:FindFirstChild("UpperTorso")
	b.Joints.Root = lower and lower:FindFirstChild("Root")
	b.Joints.Waist = upper and upper:FindFirstChild("Waist")
	local head = char:FindFirstChild("Head")
	b.Joints.Neck = head and head:FindFirstChild("Neck")
	-- how far a leg reaches from the hip (standing, unanimated)
	local ul, ll = char:FindFirstChild("LeftUpperLeg"), char:FindFirstChild("LeftLowerLeg")
	b.LegLen = (ul and ll) and (ul.Size.Y + ll.Size.Y) * 0.8 or 2
	bodies[char] = b
	char.AncestryChanged:Connect(function()
		if not char:IsDescendantOf(workspace) then
			cleanup(char)
		end
	end)
	return b
end

local function setWeight(b, name: string, w: number)
	local ik = b.IK[name]
	if ik and ik.Weight ~= w then
		ik.Weight = w
	end
end

local function allOff(b)
	for name in pairs(b.IK) do
		setWeight(b, name, 0)
	end
end

local function resetTransform(j)
	if j and j.Parent then
		pcall(function()
			j.Transform = CFrame.identity
		end)
	end
end

local function pose(char: Model, dt: number)
	local hum = char:FindFirstChildOfClass("Humanoid")
	local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hum or not root then
		return
	end
	local b = ensure(char, hum)
	local stance = char:GetAttribute("Stance")
	local unarmed = (char:GetAttribute("Weapon") or "") == ""
	-- chest / head lift while prone without a rifle (ThirdPerson owns these joints when armed)
	if unarmed then
		local wantUp = stance == "Prone" and hum.Health > 0 and not char:GetAttribute("Downed")
		if wantUp then
			local w, n = Stances.upperBend("Prone", 0)
			Stances.poseJoint(b.Joints.Waist, function(base)
				return base * CFrame.Angles(w, 0, 0)
			end)
			Stances.poseJoint(b.Joints.Neck, function(base)
				return base * CFrame.Angles(n, 0, 0)
			end)
			b.UpperPosed = true
		elseif b.UpperPosed then
			local function restore(base)
				return base
			end
			Stances.poseJoint(b.Joints.Waist, restore)
			Stances.poseJoint(b.Joints.Neck, restore)
			b.UpperPosed = false
		end
	end
	local far = (root.Position - camera.CFrame.Position).Magnitude > CULL
	if far or hum.Health <= 0 or char:GetAttribute("Downed") or char:GetAttribute("Mounted")
		or (stance ~= "Crouch" and stance ~= "Prone") then
		allOff(b)
		return
	end

	local cf = root.CFrame
	local flat = cf.LookVector * Vector3.new(1, 0, 1)
	flat = flat.Magnitude > 0.01 and flat.Unit or Vector3.new(0, 0, -1)
	local right = cf.RightVector
	local ground = root.Position.Y - hum.HipHeight - root.Size.Y * 0.5
	local vel = root.AssemblyLinearVelocity * Vector3.new(1, 0, 1)
	local speed = vel.Magnitude
	local moving = speed > 0.5
	b.Phase += dt * speed * (stance == "Prone" and 1.6 or 1.1)
	local armed = (char:GetAttribute("Weapon") or "") ~= ""

	if stance == "Crouch" then
		local stride = math.clamp(speed / 8, 0, 1) * 0.6
		for _, s in ipairs({ { "LeftLeg", 0 }, { "RightLeg", math.pi } }) do
			local name, off = s[1], s[2]
			local hip = b.Anchor[name] and b.Anchor[name].WorldPosition
			if hip then
				local step = moving and math.sin(b.Phase + off) * stride or 0
				local lift = moving and math.max(0, math.cos(b.Phase + off)) * 0.25 * (stride / 0.6) or 0
				b.Target[name].WorldPosition = Vector3.new(hip.X, ground + 0.2 + lift, hip.Z) + flat * (0.15 + step)
				b.Pole[name].WorldPosition = hip + flat * 3 - Vector3.new(0, 0.5, 0) -- knee forward
				setWeight(b, name, 1)
			end
		end
		setWeight(b, "LeftArm", 0)
		setWeight(b, "RightArm", 0)
		return
	end

	-- prone: no walk bob on the lying body
	resetTransform(b.Joints.Root)
	resetTransform(b.Joints.Waist)
	for _, s in ipairs({ { "LeftLeg", -1, 0 }, { "RightLeg", 1, math.pi } }) do
		local name, side, off = s[1], s[2], s[3]
		local hip = b.Anchor[name] and b.Anchor[name].WorldPosition
		if hip then
			-- frog crawl: one knee at a time drawn up and out
			local draw = moving and math.max(0, math.sin(b.Phase + off)) or 0
			local foot = hip - flat * (b.LegLen * (1 - 0.45 * draw)) + right * side * (0.15 + 0.5 * draw)
			b.Target[name].WorldPosition = Vector3.new(foot.X, ground + 0.25, foot.Z)
			b.Pole[name].WorldPosition = hip - flat * 1.2 + right * side * (0.3 + 1.5 * draw) - Vector3.new(0, 2, 0)
			setWeight(b, name, 1)
		end
	end
	if armed then
		-- ThirdPerson's hand IK holds the rifle
		setWeight(b, "LeftArm", 0)
		setWeight(b, "RightArm", 0)
	else
		for _, s in ipairs({ { "LeftArm", -1, math.pi }, { "RightArm", 1, 0 } }) do
			local name, side, off = s[1], s[2], s[3]
			local shoulder = b.Anchor[name] and b.Anchor[name].WorldPosition
			if shoulder then
				local reach = moving and math.max(0, math.sin(b.Phase + off)) * 0.6 or 0
				local hand = shoulder + flat * (1.3 + reach) + right * side * 0.35
				b.Target[name].WorldPosition = Vector3.new(hand.X, ground + 0.3, hand.Z)
				b.Pole[name].WorldPosition = shoulder + right * side * 1.5 - Vector3.new(0, 1.5, 0)
				setWeight(b, name, 1)
			end
		end
	end
end

local function step(_, dt: number)
	for _, p in ipairs(Players:GetPlayers()) do
		local char = p.Character
		if char and (p ~= player or State.DebugView) then
			pose(char, dt)
		elseif char and bodies[char] then
			allOff(bodies[char])
		end
	end
end

function BodyPose.init()
	RunService.Stepped:Connect(step)
end

return BodyPose
