--!strict
-- Build step (Edit mode only): turns the Blender clips (Anims + AnimPlayer, from Aldmere-Reference/blender) into
-- KeyframeSequences in ReplicatedStorage.Aldmere.AnimClips, which the game plays as AnimationTracks.
--
-- Run after pasting a new export. Studio caches required modules, so run a fresh copy from the command bar:
--   local s = game.ServerStorage.AldmereAnimSource local c = s.BuildClips:Clone() c.Parent = s print(require(c)()) c:Destroy()
-- Then publish any changed clip (right-click the KeyframeSequence > Save to Roblox) and put its id in
-- ReplicatedStorage.Aldmere.AnimIds. Unpublished clips still play in Studio playtests (registered locally).
--
-- What gets keyed (user direction 2026-11-26: the legs keep the original walk, the sword sits square in the fist):
--   Torso (RootJoint): turn and lean about the pelvis only; the pelvis never moves.
--   Head, Right Arm, Left Arm: the Blender rotations about the R6 shoulder and neck pivots.
--   Grip (under Right Arm): the weapon's WeaponGrip Motor6D, i.e. the wrist (posing.py `wrist`). Every current
--   clip keeps it at the square grip; it is keyed so a clip can turn the sword into line with the arm.
--   Legs and the shield weld are not keyed. CharacterAnimator counter-rotates the hips so the legs stay put.
-- Each clip is sampled at every Blender frame (30 fps) with Linear easing, so it plays back the same curve Blender
-- shows. Markers: Wind (end of the wind-up, Ready holds here), Impact, Hold (blocks hold here) and End (the
-- last authored frame; one-shots hold here until the combat state moves on). Two padding frames repeat the
-- final pose so the hold markers never sit on a track's very last frame.
-- Studio caches a required module for the whole edit session, so a plain require here could hand back clip data
-- from before the last paste. Each build requires fresh copies of AnimPlayer and Anims instead.
local AnimPlayer: any

local function loadFresh()
	local tmp = Instance.new("Folder")
	script.Parent.Anims:Clone().Parent = tmp
	local player = script.Parent.AnimPlayer:Clone()
	player.Parent = tmp
	AnimPlayer = require(player) :: any
	return tmp
end

local FPS = 30
local PAD = 2

-- Default R6 joints (StarterCharacter): Transform = C0^-1 * wanted(Part0 -> Part1) * C1
local function joints()
	local rig = game:GetService("StarterPlayer"):FindFirstChild("StarterCharacter") :: Model
	local function m(parent: string, name: string): Motor6D
		return (rig:FindFirstChild(parent) :: Instance):FindFirstChild(name) :: Motor6D
	end
	return {
		root = m("HumanoidRootPart", "RootJoint"),
		[4] = m("Torso", "Neck"),
		[5] = m("Torso", "Right Shoulder"),
		[6] = m("Torso", "Left Shoulder"),
	}
end

local PART1 = { [4] = "Head", [5] = "Right Arm", [6] = "Left Arm" }
-- WeaponGrip rest C0 (CombatService GEAR_REST); C1 is identity
local GRIP_REST = CFrame.new(0, -0.95, 0) * CFrame.Angles(-math.pi / 2, 0, 0) * CFrame.Angles(0, math.pi / 2, 0)
local PELVIS = Vector3.new(0, -1, 0) -- the same point in HumanoidRootPart and Torso space at rest

local function pose(parent: Instance, name: string, cf: CFrame): Pose
	local p = Instance.new("Pose")
	p.Name = name
	p.CFrame = cf
	p.Weight = 1
	p.EasingStyle = Enum.PoseEasingStyle.Linear
	p.EasingDirection = Enum.PoseEasingDirection.In
	p.Parent = parent
	return p
end

local function keyframe(seq: KeyframeSequence, j: any, p: { CFrame }, frame: number, markers: { string })
	local kf = Instance.new("Keyframe")
	kf.Time = frame / FPS
	kf.Name = tostring(frame)
	-- torso: keep only the rotation about the pelvis
	local rot = p[1].Rotation
	local torso = CFrame.new(PELVIS - rot * PELVIS) * rot
	local root = pose(kf, "HumanoidRootPart", CFrame.identity)
	root.Weight = 0
	local torsoPose = pose(root, "Torso", j.root.C0:Inverse() * torso * j.root.C1)
	for i = 4, 6 do
		local motor: Motor6D = j[i]
		local limb = pose(torsoPose, PART1[i], motor.C0:Inverse() * AnimPlayer.C0(p, i) * motor.C1)
		if i == 5 then
			pose(limb, "Grip", GRIP_REST:Inverse() * AnimPlayer.C0(p, 7))
		end
	end
	for _, name in markers do
		local mk = Instance.new("KeyframeMarker")
		mk.Name = name
		mk.Value = ""
		kf:AddMarker(mk)
	end
	kf.Parent = seq
end

local function build(name: string, clip: any, j: any): KeyframeSequence
	local seq = Instance.new("KeyframeSequence")
	seq.Name = name
	seq.Loop = clip.loop
	seq.Priority = if string.find(name, "_idle") then Enum.AnimationPriority.Idle else Enum.AnimationPriority.Action
	local isBlock = string.find(name, "block") ~= nil
	local last = clip.last + (clip.loop and 0 or PAD)
	for f = clip.first, last do
		local marks = {}
		if clip.wind and f == clip.wind then
			table.insert(marks, "Wind")
		end
		if clip.impact and f == clip.impact then
			table.insert(marks, "Impact")
		end
		if not clip.loop and f == clip.last then
			table.insert(marks, if isBlock then "Hold" else "End")
		end
		keyframe(seq, j, AnimPlayer.Sample(clip, math.min(f, clip.last)), f, marks)
	end
	seq:SetAttribute("Wind", clip.wind)
	seq:SetAttribute("Impact", clip.impact)
	seq:SetAttribute("Last", clip.last)
	return seq
end

return function(): string
	assert(not game:GetService("RunService"):IsRunning(), "BuildClips runs in Edit mode")
	local shared = game:GetService("ReplicatedStorage"):WaitForChild("Aldmere")
	local folder = shared:FindFirstChild("AnimClips") or Instance.new("Folder")
	folder.Name = "AnimClips"
	folder:ClearAllChildren()
	local j = joints()
	local tmp = loadFresh()
	local names = {}
	for _, m in (tmp :: any).Anims:GetChildren() do
		if m:IsA("ModuleScript") then
			for name, raw in require(m) :: any do
				if raw.layout == "R6" then
					table.insert(names, name)
				end
			end
		end
	end
	table.sort(names)
	for _, name in names do
		build(name, AnimPlayer.Get(name), j).Parent = folder
		task.wait()
	end
	tmp:Destroy()
	folder.Parent = shared
	return ("built %d clips into %s"):format(#names, folder:GetFullName())
end
