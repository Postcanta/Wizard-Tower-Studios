--!strict
-- Draws a caster's school rune in the air before their spell goes off (A29). Owner: A.
-- A glowing tip traces the rune (Runes.luau) in front of the caster, leaving a line of light; a player caster's
-- right hand reaches for the tip (IKControl), with a thin thread of light from the hand. The finished rune flares
-- and fades as the spell flies. Local presentation only: it never changes the battle; if anything is missing it skips.

local RunService = game:GetService("RunService")

local ArenaView = require("./ArenaView")
local EffectPlan = require("@game/ReplicatedStorage/Shared/Art/EffectPlan")
local Palette = require("@game/ReplicatedStorage/Shared/Art/Palette")
local Runes = require("@game/ReplicatedStorage/Shared/Art/Runes")

type Cue = EffectPlan.Cue

local RuneCasting = {}

RuneCasting.Size = 3.2 -- studs across
RuneCasting.Forward = 2.8 -- studs in front of the caster
RuneCasting.Lift = 3.4 -- studs above the caster's aim point: over their head, so the battle camera behind them sees it
-- P10e (external playtest: the symbol floated well above a player's head): a player's rune is drawn lower, from
-- about chest to just over the head in front of them (the aim point is 3 studs up; a Roblox character about 5).
RuneCasting.LiftByTeam = { Players = 1.6 } :: { [string]: number }
RuneCasting.LineWidth = 0.3
RuneCasting.TipSize = 0.5

-- Makes an R15 caster's right hand reach for `target` while the rune is drawn. An IKControl works with both kinds
-- of avatar joints (Motor6D and the newer AnimationConstraint, whose C0 can't be set from a script; found in the
-- A29 Studio check). R6 casters just don't move their arm. Returns the IKControl and the hand.
local function reachFor(char: Model?, target: BasePart): (IKControl?, BasePart?)
	local humanoid = char and char:FindFirstChildOfClass("Humanoid")
	local upper = char and char:FindFirstChild("RightUpperArm")
	local hand = char and char:FindFirstChild("RightHand")
	if not (humanoid and upper and upper:IsA("BasePart") and hand and hand:IsA("BasePart")) then
		return nil, nil
	end
	local ik = Instance.new("IKControl")
	ik.Name = "RuneReach"
	ik.Type = Enum.IKControlType.Position
	ik.ChainRoot = upper
	ik.EndEffector = hand:FindFirstChild("RightGripAttachment") or hand
	ik.Target = target
	ik.Weight = 1
	ik.Priority = 10
	ik.Parent = humanoid
	return ik, hand
end

local function makeLine(holder: BasePart, from: Attachment, to: Attachment, color: Color3): Beam
	local beam = Instance.new("Beam")
	beam.Attachment0 = from
	beam.Attachment1 = to
	beam.Color = ColorSequence.new(color)
	beam.Width0 = RuneCasting.LineWidth
	beam.Width1 = RuneCasting.LineWidth
	beam.FaceCamera = true
	beam.LightEmission = 0.25 -- full glow washed out to beige against the daytime sky (A29 Studio check)
	beam.Brightness = 2.5
	beam.LightInfluence = 0
	beam.Segments = 1
	beam.Enabled = false
	beam.Parent = holder
	return beam
end

-- Draws the rune for one cue. Returns the holder part (already parented to `folder`), or nil if it can't be drawn.
function RuneCasting.draw(view: ArenaView.ArenaView, cue: Cue, folder: Folder): BasePart?
	local rune = cue.rune and (Runes.BySchool :: any)[cue.rune]
	local from = cue.fromId and ArenaView.castFrame(view, cue.fromId)
	if not (rune and from) then
		return nil
	end
	local color = Palette.color(cue.color)
	local team: string? = nil
	for _, p in if view.snapshot then view.snapshot.participants else {} do
		if p.id == cue.fromId then
			team = p.team
		end
	end
	local lift = (team and RuneCasting.LiftByTeam[team]) or RuneCasting.Lift
	local plane = from * CFrame.new(0, lift, -RuneCasting.Forward)
	local half = RuneCasting.Size / 2
	local function local3(point: Runes.Point): Vector3
		return Vector3.new(point.x * half, point.y * half, 0)
	end

	local holder = Instance.new("Part")
	holder.Name = "Rune"
	holder.Anchored, holder.CanCollide, holder.CanQuery, holder.CanTouch = true, false, false, false
	holder.Transparency = 1
	holder.Size = Vector3.new(0.2, 0.2, 0.2)
	holder.CFrame = plane

	-- One attachment per corner and a line per stroke segment, shown as the tip passes.
	local corners: { Attachment } = {}
	for i, point in rune.points do
		local a = Instance.new("Attachment")
		a.Name = `P{i}`
		a.Position = local3(point)
		a.Parent = holder
		corners[i] = a
	end
	local lines: { Beam } = {}
	for i = 2, #corners do
		lines[i - 1] = makeLine(holder, corners[i - 1], corners[i], color)
	end

	-- The moving tip, and the line from the last corner to it.
	local tipAttachment = Instance.new("Attachment")
	tipAttachment.Name = "Tip"
	tipAttachment.Position = local3(rune.points[1])
	tipAttachment.Parent = holder
	local growing = makeLine(holder, corners[1], tipAttachment, color)
	local tip = Instance.new("Part")
	tip.Name = "RuneTip"
	tip.Shape = Enum.PartType.Ball
	tip.Material = Enum.Material.Neon
	tip.Color = color
	tip.Size = Vector3.one * RuneCasting.TipSize
	tip.Anchored, tip.CanCollide, tip.CanQuery, tip.CanTouch, tip.CastShadow = true, false, false, false, false
	tip.CFrame = plane * CFrame.new(tipAttachment.Position)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = 10
	light.Brightness = 1.5
	light.Shadows = false
	light.Parent = tip
	tip.Parent = holder

	local drawSeconds = cue.drawSeconds or 0
	local fadeSeconds = math.max(cue.duration - drawSeconds, 0.05)

	-- The caster's hand reaches for the tip while drawing (not with reduce motion), with a thread of light to it.
	local ik: IKControl? = nil
	local thread: Beam? = nil
	if drawSeconds > 0 then
		local hand: BasePart?
		ik, hand = reachFor(ArenaView.characterAt(view, cue.fromId :: string), tip)
		local grip = hand and hand:FindFirstChild("RightGripAttachment")
		if grip and grip:IsA("Attachment") then
			local t = makeLine(holder, grip, tipAttachment, color)
			t.Width0, t.Width1 = 0.06, 0.1
			t.Transparency = NumberSequence.new(0.4)
			t.Enabled = true
			thread = t
		end
	end
	local function finishArm()
		if ik then
			ik:Destroy()
			ik = nil
		end
	end

	local start = os.clock()
	local connection: RBXScriptConnection
	connection = RunService.RenderStepped:Connect(function()
		local elapsed = os.clock() - start
		if not holder.Parent then
			connection:Disconnect()
			finishArm()
			return
		end
		if elapsed < drawSeconds then
			local point, done = Runes.tipAt(rune, elapsed / drawSeconds)
			tipAttachment.Position = local3(point)
			growing.Attachment0 = corners[done + 1]
			growing.Enabled = true
			for i, line in lines do
				line.Enabled = i <= done
			end
			tip.CFrame = plane * CFrame.new(tipAttachment.Position)
		else
			-- Done: the whole rune glows, flares a little wider, then fades.
			local k = math.clamp((elapsed - drawSeconds) / fadeSeconds, 0, 1)
			growing.Enabled = false
			if thread then
				thread.Enabled = false
			end
			tip.Transparency = k
			light.Brightness = 1.5 * (1 - k) + (if k < 0.3 then 1.5 else 0)
			local width = RuneCasting.LineWidth * (1 + 1.5 * k)
			local fade = NumberSequence.new(k)
			for _, line in lines do
				line.Enabled = true
				line.Width0, line.Width1 = width, width
				line.Transparency = fade
			end
			finishArm()
			if k >= 1 then
				connection:Disconnect()
			end
		end
	end)
	holder.Destroying:Once(function()
		connection:Disconnect()
		finishArm()
	end)
	holder.Parent = folder
	return holder
end

return RuneCasting
