--!strict
-- Animates every combatant (players and NPCs) with the Blender-authored clips, played as AnimationTracks.
-- The clips are KeyframeSequences in ReplicatedStorage.Aldmere.AnimClips (built by
-- ServerStorage.AldmereAnimSource.BuildClips); published ids live in ReplicatedStorage.Aldmere.AnimIds.
--
-- Who plays what:
--   * the local player's character: this client plays its tracks, and the Animator replicates them to everyone;
--   * NPCs: every client plays them locally (cheap, nothing replicates), driven by the combat attributes;
--   * other players' characters: their own client plays them, so this client only does their legs.
-- Tracks cover the torso turn, head, arms and the weapon's grip Motor6D (every current clip keeps it at the
-- square grip); the shield stays on its weld. The legs keep the
-- original procedural walk (user direction 2026-11-26), counter-rotated against the torso turn so the feet
-- stay put.
-- Timing comes from the server's combat state: Ready plays the wind-up and holds at the Wind marker, Swing plays
-- Wind -> End over the weapon's swingTime, blocks hold at Hold, and one-shots hold at End until the state moves on.
-- Ranged weapons draw over their drawTime, and the crossbow's Reload plays over its reloadTime. Bows get their string
-- pulled to the drawing hand and a nocked arrow (both client-only). A Kick swings the right leg out (only while
-- kicking; the walk itself is unchanged). Mounted riders (CMounted) straddle the horse instead of walking, turn their
-- upper body toward where they look (own camera, or CAimYaw for others), and Couch plays the couched-lance hold.
local CollectionService = game:GetService("CollectionService")
local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Aldmere")
local Clips = Shared:WaitForChild("AnimClips")
local AnimIds = require(Shared:WaitForChild("AnimIds")) :: { [string]: number }
local Data = require(Shared.Weapons)
local Config = require(Shared.Config)
local ClientState = require(Shared.ClientState)

local player = Players.LocalPlayer
local MAX_ANIM_DISTANCE = 130 -- legs (procedural) only this close to the camera
local ANIM_LOD_DISTANCE = 160 -- NPCs further than this stop animating altogether (big battles)
local farRigs: { [Model]: boolean } = {}
local FPS = 30
local IDLE_FADE = 0.25

-- Animations ---------------------------------------------------------------

local animations: { [string]: Animation | false } = {} -- false: tried and unavailable (warned once)

local function animationFor(name: string): Animation?
	local existing = animations[name]
	if existing ~= nil then
		return existing or nil
	end
	local id = AnimIds[name]
	local content: string? = nil
	if id and id ~= 0 then
		content = "rbxassetid://" .. id
	elseif RunService:IsStudio() then
		-- not published yet: register the KeyframeSequence for this Studio session only
		local seq = Clips:FindFirstChild(name)
		if seq then
			local ok, res = pcall(function()
				return (game:GetService("KeyframeSequenceProvider") :: any):RegisterKeyframeSequence(seq)
			end)
			if ok then
				content = tostring(res)
			else
				warn("[CharacterAnimator] could not register", name, res)
			end
		end
	else
		warn("[CharacterAnimator] clip not published:", name)
	end
	if not content then
		animations[name] = false
		return nil
	end
	local anim = Instance.new("Animation")
	anim.Name = name
	anim.AnimationId = content
	animations[name] = anim
	return anim
end

-- Frame numbers stored on the clip (Blender frames at 30 fps)
local function clipFrame(name: string, attr: string, default: number): number
	local seq = Clips:FindFirstChild(name)
	return seq and seq:GetAttribute(attr) or default
end

-- Preload the published clips so the first swing doesn't hitch
task.spawn(function()
	local list = {}
	for name, id in AnimIds do
		if id ~= 0 then
			local anim = animationFor(name)
			if anim then
				table.insert(list, anim)
			end
		end
	end
	if #list > 0 then
		ContentProvider:PreloadAsync(list)
	end
end)

-- Rigs ---------------------------------------------------------------------

type Rig = {
	model: Model,
	root: BasePart,
	rj: Motor6D,
	rh: Motor6D?,
	lh: Motor6D?,
	animator: Animator?, -- nil for other players' characters (their client animates them)
	tracks: { [string]: AnimationTrack },
	conns: { RBXScriptConnection },
	idle: AnimationTrack?,
	action: AnimationTrack?,
	key: string,
	holdAtWind: boolean,
	walk: number,
}

local rigs: { [Model]: Rig } = {}

local function untrack(model: Model)
	local r = rigs[model]
	if not r then
		return
	end
	rigs[model] = nil
	for _, c in r.conns do
		c:Disconnect()
	end
	for _, t in r.tracks do
		t:Stop(0)
		t:Destroy()
	end
end

local function track(model: Instance)
	if not model:IsA("Model") or rigs[model] then
		return
	end
	task.spawn(function()
		local root = model:WaitForChild("HumanoidRootPart", 10) :: BasePart?
		local torso = model:WaitForChild("Torso", 10)
		local rj = root and root:WaitForChild("RootJoint", 5) :: Motor6D?
		if not root or not torso or not rj or not model.Parent or rigs[model :: Model] then
			return
		end
		local owner = Players:GetPlayerFromCharacter(model)
		local animator: Animator? = nil
		if owner == nil or owner == player then
			local hum = model:WaitForChild("Humanoid", 5)
			animator = hum and hum:WaitForChild("Animator", 5) :: Animator?
		end
		rigs[model :: Model] = {
			model = model :: Model,
			root = root,
			rj = rj,
			rh = torso:WaitForChild("Right Hip", 5) :: Motor6D?,
			lh = torso:WaitForChild("Left Hip", 5) :: Motor6D?,
			animator = animator,
			tracks = {},
			conns = {},
			idle = nil,
			action = nil,
			key = "",
			holdAtWind = false,
			walk = 0,
		}
	end)
end

CollectionService:GetInstanceAddedSignal("Combatant"):Connect(track)
CollectionService:GetInstanceRemovedSignal("Combatant"):Connect(function(m)
	untrack(m :: Model)
end)
for _, m in CollectionService:GetTagged("Combatant") do
	track(m)
end

-- Loads (once per rig) and returns the track for a clip, wiring its hold markers.
local function getTrack(r: Rig, name: string): AnimationTrack?
	local t = r.tracks[name]
	if t then
		return t
	end
	local anim = animationFor(name)
	if not anim or not r.animator then
		return nil
	end
	local loaded = (r.animator :: Animator):LoadAnimation(anim)
	r.tracks[name] = loaded
	local function holdAt(frame: number)
		if r.action == loaded then
			loaded:AdjustSpeed(0)
			loaded.TimePosition = frame / FPS
		end
	end
	table.insert(r.conns, loaded:GetMarkerReachedSignal("Wind"):Connect(function()
		if r.holdAtWind then
			holdAt(clipFrame(name, "Wind", 7))
		end
	end))
	table.insert(r.conns, loaded:GetMarkerReachedSignal("Hold"):Connect(function()
		holdAt(clipFrame(name, "Last", 4))
	end))
	table.insert(r.conns, loaded:GetMarkerReachedSignal("End"):Connect(function()
		holdAt(clipFrame(name, "Last", 21))
	end))
	return loaded
end

-- Combat state -> tracks -----------------------------------------------------

local function currentState(model: Model): (string, string, number)
	local state = model:GetAttribute("CState") or "Idle"
	local dir = model:GetAttribute("CDir") or "Right"
	local t = model:GetAttribute("CStateT") or 0
	if model == player.Character and ClientState.t > t and workspace:GetServerTimeNow() - ClientState.t < 0.3 then
		return ClientState.state, ClientState.dir, ClientState.t
	end
	return state, dir, t
end

local function clipName(style: string, clip: string): string
	local name = style .. "_" .. clip
	if Clips:FindFirstChild(name) then
		return name
	end
	return "1H_" .. clip
end

-- Spears and lances use their own straight-line thrusts (weapon.anim = "Spear" / "SpearS", user direction
-- 2026-11-27); everything else uses its style's attack clips.
local function attackClip(weapon: any, style: string, dir: string): string
	local anim = weapon and weapon.anim
	if anim and Clips:FindFirstChild(anim .. "_attack_" .. dir) then
		return anim .. "_attack_" .. dir
	end
	return clipName(style, "attack_" .. dir)
end

local function stopAction(r: Rig, fade: number)
	if r.action then
		r.action:Stop(fade)
		r.action = nil
	end
end

-- Start (or keep) the action track, then put it at the given frame and speed.
local function playAction(r: Rig, name: string, fade: number, frame: number, speed: number)
	local t = getTrack(r, name)
	if not t then
		return
	end
	if r.action ~= t then
		stopAction(r, fade)
		t:Play(fade, 1, speed)
		r.action = t
	else
		t:AdjustSpeed(speed)
	end
	t.TimePosition = frame / FPS
end

local function setIdle(r: Rig, name: string)
	local t = getTrack(r, name)
	if t and r.idle ~= t then
		if r.idle then
			r.idle:Stop(IDLE_FADE)
		end
		t:Play(IDLE_FADE)
		r.idle = t
	end
end

local function updateTracks(r: Rig, now: number)
	local model = r.model
	local state, dir, t = currentState(model)
	local weapon = Data.Weapons[model:GetAttribute("CWeapon") or ""]
	local style = weapon and weapon.style or "1H"
	local hasShield = (model:GetAttribute("CShield") or "") ~= ""
	local since = math.max(0, now - t)

	if state == "Dead" then
		if r.key ~= "Dead" then
			r.key = "Dead"
			stopAction(r, 0.1)
			if r.idle then
				r.idle:Stop(0.1)
				r.idle = nil
			end
		end
		return
	end
	setIdle(r, clipName(style, "idle"))

	local key = state .. dir .. t .. style
	if key == r.key then
		return
	end
	r.key = key
	r.holdAtWind = state == "Ready"

	if state == "Ready" then
		local name = attackClip(weapon, style, dir)
		local wind = clipFrame(name, "Wind", 7)
		local rate, fade = 1, 0.06
		if weapon and weapon.ranged then
			rate = (wind / FPS) / weapon.ranged.drawTime -- the draw lasts the weapon's drawTime
			fade = 0.15 -- the bow/crossbow comes up from the idle carry
		end
		local frame = math.min(wind, since * FPS * rate)
		playAction(r, name, fade, frame, if frame >= wind then 0 else rate)
	elseif state == "Couch" then
		local name = "1H_couch"
		local last = clipFrame(name, "Last", 6)
		local frame = math.min(last, since * FPS)
		playAction(r, name, 0.12, frame, if frame >= last then 0 else 1)
	elseif state == "Reload" then
		local name = clipName(style, "reload")
		local last = clipFrame(name, "Last", 60)
		local reloadTime = weapon and weapon.ranged and weapon.ranged.reloadTime or 2
		local frame = math.min(last, since / reloadTime * last)
		playAction(r, name, 0.12, frame, if frame >= last then 0 else (last / FPS) / reloadTime)
	elseif state == "Swing" then
		local name = attackClip(weapon, style, dir)
		local wind = clipFrame(name, "Wind", 7)
		local last = clipFrame(name, "Last", 21)
		local swingTime = weapon and weapon.swingTime or 0.35
		local phase = math.clamp(since / swingTime, 0, 1)
		playAction(r, name, 0.04, wind + phase * (last - wind), ((last - wind) / FPS) / swingTime)
	elseif state == "Block" then
		local name = if hasShield then "1H_shieldblock" else clipName(style, "block_" .. dir)
		local last = clipFrame(name, "Last", 4)
		local frame = math.min(last, since * FPS)
		playAction(r, name, 0.06, frame, if frame >= last then 0 else 1)
	elseif state == "Recoil" or state == "Stagger" or state == "Stun" then
		local name = clipName(style, string.lower(state))
		local last = clipFrame(name, "Last", 10)
		local frame = math.min(last, since * FPS)
		playAction(r, name, 0.05, frame, if frame >= last then 0 else 1)
	elseif state == "Recover" then
		stopAction(r, Config.RecoverTime)
	else
		stopAction(r, 0.18)
	end
end

RunService.RenderStepped:Connect(function()
	local now = workspace:GetServerTimeNow()
	for model, r in rigs do
		if not model.Parent then
			untrack(model)
		elseif r.animator then
			local cam = workspace.CurrentCamera
			local far = cam ~= nil and model ~= player.Character
				and (r.root.Position - cam.CFrame.Position).Magnitude > ANIM_LOD_DISTANCE
			if far then
				if not farRigs[model] then
					farRigs[model] = true
					stopAction(r, 0.2)
					if r.idle then
						r.idle:Stop(0.2)
						r.idle = nil
					end
					r.key = ""
				end
			else
				farRigs[model] = nil
				updateTracks(r, now)
			end
		end
	end
end)

-- Bowstring and nocked arrow ---------------------------------------------------
-- The bow model carries TipTop/TipBottom/Nock attachments and the StringA/StringB beams. While drawing, the string's
-- middle moves to an attachment at the right hand, and an arrow sits from the hand to the bow. After a shot the
-- arrow reappears once the hand is back at the bow (the end of the release clip).
local hands: { [Model]: Attachment } = {}
local arrows: { [Model]: BasePart } = {}

local function handPoint(model: Model): Attachment?
	local a = hands[model]
	if a and a.Parent then
		return a
	end
	local arm = model:FindFirstChild("Right Arm")
	if not arm then
		return nil
	end
	a = Instance.new("Attachment")
	a.Name = "DrawPoint"
	a.Position = Vector3.new(0, -1, 0)
	a.Parent = arm
	hands[model] = a
	return a
end

local function nockedArrow(model: Model): BasePart
	local p = arrows[model]
	if p and p.Parent then
		return p
	end
	p = Instance.new("Part")
	p.Name = "NockedArrow"
	p.Size = Vector3.new(0.08, 0.08, 2.6)
	p.Color = Color3.fromRGB(120, 86, 56)
	p.Material = Enum.Material.Wood
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Parent = workspace
	arrows[model] = p
	return p
end

RunService.Heartbeat:Connect(function()
	local now = workspace:GetServerTimeNow()
	for model, p in arrows do
		if not rigs[model] then
			p:Destroy()
			arrows[model] = nil
		end
	end
	for model, r in rigs do
		local bow = model:FindFirstChild("EquippedWeapon")
		local grip = bow and bow:FindFirstChild("Grip") :: BasePart?
		local sa = grip and grip:FindFirstChild("StringA") :: Beam?
		local sb = grip and grip:FindFirstChild("StringB") :: Beam?
		local rest = grip and grip:FindFirstChild("Nock") :: Attachment?
		local hand = (sa and handPoint(model)) or nil
		if not (grip and sa and sb and rest and hand) then
			local p = arrows[model]
			if p then
				p.Transparency = 1
			end
			continue
		end
		local state, _, t = currentState(model)
		local weapon = Data.Weapons[model:GetAttribute("CWeapon") or ""]
		local phase = if weapon and state == "Swing" then (now - t) / weapon.swingTime else 0
		local drawn = state == "Ready" and model:GetAttribute("CState") ~= "Dead"
		local ammo = model:GetAttribute("CAmmo") or 0
		local nocked = ammo > 0 and (drawn or (state == "Swing" and phase > 0.9))
		local mid = if drawn then hand else rest
		sa.Attachment1 = mid
		sb.Attachment0 = mid
		local arrow = nockedArrow(model)
		if nocked then
			local from = hand.WorldPosition
			local to = grip.Position
			local span = to - from
			if span.Magnitude > 0.2 then
				local len = span.Magnitude + 0.5
				arrow.Size = Vector3.new(0.08, 0.08, len)
				arrow.CFrame = CFrame.lookAt(from, to) * CFrame.new(0, 0, -len / 2)
				arrow.Transparency = 0
			else
				arrow.Transparency = 1
			end
		else
			arrow.Transparency = 1
		end
	end
end)

-- Legs: the original walk cycle --------------------------------------------
-- Runs after the Animator has set this frame's joint Transforms, so it can undo the torso turn on the hips.

local HIP_R = Vector3.new(0.5, -1, 0)
local HIP_L = Vector3.new(-0.5, -1, 0)
-- riding: hips over the horse's flanks (the horse is about 0.9 to each side, barding a little more), legs hanging
-- down its sides, a little forward
local MOUNT_HIP_R = Vector3.new(1.4, -0.85, 0)
local MOUNT_HIP_L = Vector3.new(-1.4, -0.85, 0)
local MOUNT_LEG_R = Vector3.new(0.1, -1, -0.25).Unit
local MOUNT_LEG_L = Vector3.new(-0.1, -1, -0.25).Unit

local function frame(pos: Vector3, yAxis: Vector3, xHint: Vector3): CFrame
	local x = xHint - yAxis * yAxis:Dot(xHint)
	if x.Magnitude < 0.1 then
		local alt = Vector3.zAxis
		x = alt - yAxis * yAxis:Dot(alt)
	end
	x = x.Unit
	return CFrame.fromMatrix(pos, x, yAxis, x:Cross(yAxis))
end

local function limbC0(top: Vector3, dir: Vector3, c1: CFrame): CFrame
	return frame(top + dir, -dir, Vector3.xAxis) * c1
end

RunService.PreSimulation:Connect(function(dt)
	local cam = workspace.CurrentCamera
	local camPos = cam and cam.CFrame.Position or Vector3.zero
	for model, r in rigs do
		if model.Parent and (model:GetAttribute("CState") or "Idle") ~= "Dead"
			and (r.root.Position - camPos).Magnitude < MAX_ANIM_DISTANCE then
			local vel = r.root.AssemblyLinearVelocity
			local speed = Vector3.new(vel.X, 0, vel.Z).Magnitude
			r.walk += dt * speed * 0.55
			local amp = math.clamp(speed / 16, 0, 1) * 0.75
			local swingAngle = math.sin(r.walk) * amp
			local legR = Vector3.new(0, -math.cos(swingAngle), -math.sin(swingAngle))
			local legL = Vector3.new(0, -math.cos(-swingAngle), -math.sin(-swingAngle))
			local isMounted = model:GetAttribute("CMounted") == true
			local topR, topL = HIP_R, HIP_L
			if isMounted then
				-- astride the horse, legs still (user direction 2026-11-27): the R6 hips are only a stud apart and the horse
				-- is over two wide, so the hip joints move out over its flanks and the legs hang down its sides
				topR, topL = MOUNT_HIP_R, MOUNT_HIP_L
				legR = MOUNT_LEG_R
				legL = MOUNT_LEG_L
				-- upper body turns toward the rider's aim (up to Config.Horse.MaxAimYaw off the horse's heading)
				local yaw = model:GetAttribute("CAimYaw") or 0
				if model == player.Character then
					local link = model:FindFirstChild("Mount") :: ObjectValue?
					local horse = link and link.Value :: Model?
					local hroot = horse and horse.PrimaryPart
					if hroot and cam then
						local f = Vector3.new(hroot.CFrame.LookVector.X, 0, hroot.CFrame.LookVector.Z)
						local l = Vector3.new(cam.CFrame.LookVector.X, 0, cam.CFrame.LookVector.Z)
						if f.Magnitude > 1e-3 and l.Magnitude > 1e-3 then
							f, l = f.Unit, l.Unit
							yaw = math.clamp(math.atan2(f:Cross(l).Y, f:Dot(l)), -Config.Horse.MaxAimYaw, Config.Horse.MaxAimYaw)
						end
					end
				end
				if math.abs(yaw) > 1e-3 then
					r.rj.Transform = r.rj.C0:Inverse() * CFrame.Angles(0, yaw, 0) * r.rj.C0 * r.rj.Transform
				end
			end
			if not isMounted and model:GetAttribute("CState") == "Kick" then
				-- front kick: the right leg swings up and out, then back down
				local p = (workspace:GetServerTimeNow() - (model:GetAttribute("CStateT") or 0)) / Config.Kick.time
				if p >= 0 and p < 1 then
					local a = math.sin(math.pi * math.min(1, p / 0.8)) * 1.35
					legR = Vector3.new(0, -math.cos(a), -math.sin(a))
					legL = Vector3.new(0, -1, 0)
				end
			end
			-- torso as posed this frame vs at rest, both relative to the HumanoidRootPart
			local rest = r.rj.C0 * r.rj.C1:Inverse()
			local posed = r.rj.C0 * r.rj.Transform * r.rj.C1:Inverse()
			local undo = posed:Inverse() * rest
			if r.rh then
				r.rh.C0 = undo * limbC0(topR, legR, r.rh.C1)
			end
			if r.lh then
				r.lh.C0 = undo * limbC0(topL, legL, r.lh.C1)
			end
		end
	end
end)
