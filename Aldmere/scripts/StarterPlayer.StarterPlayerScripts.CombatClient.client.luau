-- Player combat input, over-the-shoulder camera, battle HUD and hit effects.
-- PC: move the mouse toward a side, then hold LMB to wind up / release to swing.
--     RMB blocks toward the side the mouse last moved. 1-7 switch weapons. E kicks.
--     Ranged: hold LMB to draw/aim at the crosshair, release to shoot; RMB lowers it; R reloads a crossbow.
--     V toggles first person, LeftAlt frees the mouse.
-- Gamepad: right stick picks the direction, RT attacks, LT blocks, B kicks, X reloads, DPad switches.
-- Horses: walk up to one and take the Mount prompt (F / gamepad Y / tap). Mounted: W/S speed up and rein in, A/D
--     turn, the mouse aims your upper body; Space (gamepad A) jumps the horse; C (gamepad R3) couches a lance at
--     speed; F (gamepad Y) dismounts. G (gamepad LB) picks up arrows, bolts and thrown weapons stuck in the ground.
-- Touch: on-screen buttons from ReplicatedStorage.Aldmere.TouchControls (attack pad by quadrant, auto-directed block,
--     kick, reload, view, weapon slots); Roblox's thumbstick moves and dragging the screen looks around.
local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Aldmere")
local Config = require(Shared.Config)
local Data = require(Shared.Weapons)
local ClientState = require(Shared.ClientState)
local Visuals = require(Shared.WeaponVisuals)
local TouchControls = require(Shared.TouchControls)
local Remote: RemoteEvent = Shared.Remotes:WaitForChild("Combat")
local Fx: RemoteEvent = Shared.Remotes:WaitForChild("CombatFx")

local shotsFolder = Instance.new("Folder")
shotsFolder.Name = "AldmereShots" -- client-only projectile visuals
shotsFolder.Parent = workspace

local player = Players.LocalPlayer

-- Direction sampling ----------------------------------------------------------

local samples: { { t: number, x: number, y: number } } = {}
local lastDir = "Right"
local stick = Vector2.zero

UserInputService.InputChanged:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseMovement then
		table.insert(samples, { t = os.clock(), x = input.Delta.X, y = input.Delta.Y })
		if #samples > 64 then
			table.remove(samples, 1)
		end
	elseif input.KeyCode == Enum.KeyCode.Thumbstick2 then
		stick = Vector2.new(input.Position.X, input.Position.Y)
	end
end)

local function dirFrom(x: number, y: number): string
	-- y is screen-down positive for the mouse
	if math.abs(x) >= math.abs(y) then
		return x < 0 and "Left" or "Right"
	end
	return y < 0 and "Overhead" or "Thrust"
end

-- The direction the player is currently "pointing" with recent mouse/stick movement.
local function sampleDirection(): string
	if stick.Magnitude > 0.5 then
		lastDir = dirFrom(stick.X, -stick.Y)
		return lastDir
	end
	local now = os.clock()
	local sx, sy = 0, 0
	for i = #samples, 1, -1 do
		local s = samples[i]
		if now - s.t > Config.DirectionSampleTime then
			break
		end
		sx += s.x
		sy += s.y
	end
	if math.abs(sx) + math.abs(sy) >= Config.DirectionDeadzone then
		lastDir = dirFrom(sx, sy)
	end
	return lastDir
end

local function myWeapon()
	local char = player.Character
	return char and Data.Weapons[char:GetAttribute("CWeapon") or ""]
end

local function rangedWeapon()
	local w = myWeapon()
	return if w and w.ranged then w else nil
end

-- World point under the crosshair (the centre of the screen; the mouse is locked there).
local aimParams = RaycastParams.new()
aimParams.FilterType = Enum.RaycastFilterType.Exclude
local function aimPoint(): Vector3
	local cam = workspace.CurrentCamera
	local ray = cam:ViewportPointToRay(cam.ViewportSize.X / 2, cam.ViewportSize.Y / 2)
	aimParams.FilterDescendantsInstances = { player.Character :: Instance, shotsFolder }
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 1000, aimParams)
	return if hit then hit.Position else ray.Origin + ray.Direction * 1000
end

local function attackDirFor(dir: string): string
	local w = myWeapon()
	if w and not table.find(w.dirs, dir) then
		return w.dirs[1]
	end
	return dir
end

local function serverState(): string
	local char = player.Character
	return char and char:GetAttribute("CState") or "Idle"
end

local function predict(state: string, dir: string?)
	ClientState.state = state
	if dir then
		ClientState.dir = dir
	end
	ClientState.t = workspace:GetServerTimeNow()
end

-- Actions -----------------------------------------------------------------------

local attackHeld, blockHeld = false, false
local blockAuto = false -- touch block: the direction follows the incoming threat instead of the mouse
-- PC and gamepad: the same auto-block assist, off by default, toggled with T (touch blocks always have it)
local autoBlock = false
local autoBlockLabel: TextLabel? = nil
local function showAutoBlock()
	if autoBlockLabel then
		autoBlockLabel.Text = "Auto-block (T): " .. (if autoBlock then "on" else "off")
	end
end
local touchMode = false
local readySentAt = 0
local lastBlockSend = 0

local function canAct(): boolean
	local s = serverState()
	return s ~= "Dead" and s ~= "Stun" and s ~= "Stagger" and s ~= "Recoil"
end

-- dirOverride: the touch pad passes the side that was pressed; nil uses the mouse / stick direction
local function startAttack(dirOverride: string?)
	attackHeld = true
	if not canAct() then
		return
	end
	if rangedWeapon() then
		readySentAt = os.clock()
		predict("Ready", "Aim")
		Remote:FireServer("Ready", "Aim")
		return
	end
	if dirOverride then
		lastDir = dirOverride
	end
	local dir = attackDirFor(dirOverride or sampleDirection())
	readySentAt = os.clock()
	predict("Ready", dir)
	Remote:FireServer("Ready", dir)
end

local function releaseAttack()
	if not attackHeld then
		return
	end
	attackHeld = false
	local ranged = rangedWeapon()
	if ranged then
		Remote:FireServer("Release", aimPoint())
		if ClientState.state == "Ready" and (ranged.style == "Crossbow" or os.clock() - readySentAt >= ranged.ranged.drawTime * Config.MinDraw) then
			predict("Swing")
		end
		return
	end
	Remote:FireServer("Release", aimPoint()) -- the swing lands on whoever is under the crosshair
	local wait = math.max(0, Config.MinWindup - (os.clock() - readySentAt))
	task.delay(wait, function()
		if ClientState.state == "Ready" then
			predict("Swing")
		end
	end)
end

-- auto: the block turns toward whoever is attacking (touch; the auto-block assist), otherwise it follows the mouse
local function startBlock(auto: boolean?)
	if rangedWeapon() then
		-- no blocking with a bow or crossbow: RMB lowers it without shooting
		if ClientState.state == "Ready" then
			attackHeld = false
			predict("Idle")
			Remote:FireServer("Cancel")
		end
		return
	end
	blockHeld = true
	blockAuto = auto == true
	if not canAct() then
		return
	end
	local dir = if blockAuto then lastDir else sampleDirection()
	predict("Block", dir)
	Remote:FireServer("Block", dir)
	lastBlockSend = os.clock()
end

local function endBlock()
	if not blockHeld then
		return
	end
	blockHeld = false
	predict("Idle")
	Remote:FireServer("Unblock")
end

local function equip(slot: number)
	Remote:FireServer("Equip", slot)
end

local function kick()
	if canAct() then
		Remote:FireServer("Kick")
	end
end

local function mounted(): boolean
	local char = player.Character
	return char ~= nil and char:GetAttribute("CMounted") == true
end

local function dismount()
	Remote:FireServer("Dismount")
end

local function couch()
	if mounted() then
		Remote:FireServer("Couch")
	end
end

-- Camera ------------------------------------------------------------------------

local freeMouse = false
local firstPerson = false

local function applyCameraMode()
	if firstPerson then
		player.CameraMaxZoomDistance = 0.5
		player.CameraMinZoomDistance = 0.5
	else
		player.CameraMinZoomDistance = 6
		player.CameraMaxZoomDistance = 16
	end
end

local function toggleView()
	firstPerson = not firstPerson
	applyCameraMode()
end

local function setupCharacter(char: Model)
	local humanoid = char:WaitForChild("Humanoid") :: Humanoid
	humanoid.AutoRotate = false
	humanoid.CameraOffset = Vector3.new(1.7, 0.5, 0)
	predict("Idle")
	applyCameraMode()
end

player.CharacterAdded:Connect(setupCharacter)
if player.Character then
	task.spawn(setupCharacter, player.Character)
end

-- Input -------------------------------------------------------------------------

local SLOT_KEYS = {
	[Enum.KeyCode.One] = 1,
	[Enum.KeyCode.Two] = 2,
	[Enum.KeyCode.Three] = 3,
	[Enum.KeyCode.Four] = 4,
	[Enum.KeyCode.Five] = 5,
	[Enum.KeyCode.Six] = 6,
	[Enum.KeyCode.Seven] = 7,
	[Enum.KeyCode.DPadUp] = 1,
	[Enum.KeyCode.DPadRight] = 2,
	[Enum.KeyCode.DPadDown] = 3,
	[Enum.KeyCode.DPadLeft] = 4,
}

UserInputService.InputBegan:Connect(function(input, processed)
	if processed then
		return
	end
	local t, k = input.UserInputType, input.KeyCode
	if t == Enum.UserInputType.MouseButton1 or k == Enum.KeyCode.ButtonR2 then
		startAttack()
	elseif t == Enum.UserInputType.MouseButton2 or k == Enum.KeyCode.ButtonL2 then
		startBlock(autoBlock)
	elseif k == Enum.KeyCode.T then
		autoBlock = not autoBlock
		showAutoBlock()
	elseif SLOT_KEYS[k] and not (UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) or UserInputService:IsKeyDown(Enum.KeyCode.RightControl)) then
		equip(SLOT_KEYS[k]) -- (with Ctrl held, the number keys pick formations instead: BattleClient)
	elseif (k == Enum.KeyCode.F or k == Enum.KeyCode.ButtonY) and mounted() then
		dismount() -- (on foot, F / Y is the horse's Mount prompt)
	elseif k == Enum.KeyCode.C or k == Enum.KeyCode.ButtonR3 then
		couch()
	elseif k == Enum.KeyCode.E or k == Enum.KeyCode.ButtonB then
		kick()
	elseif k == Enum.KeyCode.R or k == Enum.KeyCode.ButtonX then
		Remote:FireServer("Reload")
	elseif k == Enum.KeyCode.V then
		toggleView()
	elseif k == Enum.KeyCode.LeftAlt then
		freeMouse = true
	end
end)

UserInputService.InputEnded:Connect(function(input)
	local t, k = input.UserInputType, input.KeyCode
	if t == Enum.UserInputType.MouseButton1 or k == Enum.KeyCode.ButtonR2 then
		releaseAttack()
	elseif t == Enum.UserInputType.MouseButton2 or k == Enum.KeyCode.ButtonL2 then
		endBlock()
	elseif k == Enum.KeyCode.LeftAlt then
		freeMouse = false
	end
end)

-- HUD ---------------------------------------------------------------------------

local gui = Instance.new("ScreenGui")
gui.Name = "CombatHUD"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.Parent = player:WaitForChild("PlayerGui")

local GOLD = Color3.fromRGB(214, 178, 104)
local PANEL = Color3.fromRGB(28, 24, 20)

local indicator = Instance.new("Frame")
indicator.Name = "Direction"
indicator.AnchorPoint = Vector2.new(0.5, 0.5)
indicator.Position = UDim2.fromScale(0.5, 0.5)
indicator.Size = UDim2.fromOffset(120, 120)
indicator.BackgroundTransparency = 1
indicator.Parent = gui

local arrows: { [string]: TextLabel } = {}
local ARROW_LAYOUT = {
	Left = { "◀", UDim2.fromScale(0.08, 0.5) },
	Right = { "▶", UDim2.fromScale(0.92, 0.5) },
	Overhead = { "▲", UDim2.fromScale(0.5, 0.08) },
	Thrust = { "▼", UDim2.fromScale(0.5, 0.92) },
}
for dir, info in ARROW_LAYOUT do
	local a = Instance.new("TextLabel")
	a.Name = dir
	a.Text = info[1]
	a.AnchorPoint = Vector2.new(0.5, 0.5)
	a.Position = info[2]
	a.Size = UDim2.fromOffset(28, 28)
	a.BackgroundTransparency = 1
	a.Font = Enum.Font.GothamBold
	a.TextScaled = true
	a.TextStrokeTransparency = 0.4
	a.Parent = indicator
	arrows[dir] = a
end
local dot = Instance.new("Frame")
dot.AnchorPoint = Vector2.new(0.5, 0.5)
dot.Position = UDim2.fromScale(0.5, 0.5)
dot.Size = UDim2.fromOffset(4, 4)
dot.BackgroundColor3 = Color3.new(1, 1, 1)
dot.BorderSizePixel = 0
dot.Parent = indicator

local status = Instance.new("Frame")
status.Name = "Status"
status.AnchorPoint = Vector2.new(1, 1)
status.Position = UDim2.new(1, -24, 1, -24)
status.Size = UDim2.fromOffset(320, if UserInputService.KeyboardEnabled then 128 else 110)
status.BackgroundColor3 = PANEL
status.BackgroundTransparency = 0.25
status.BorderSizePixel = 0
status.Parent = gui
Instance.new("UICorner", status).CornerRadius = UDim.new(0, 6)
local stroke = Instance.new("UIStroke", status)
stroke.Color = GOLD
stroke.Transparency = 0.4

local weaponLabel = Instance.new("TextLabel")
weaponLabel.BackgroundTransparency = 1
weaponLabel.Position = UDim2.fromOffset(12, 6)
weaponLabel.Size = UDim2.new(1, -24, 0, 22)
weaponLabel.Font = Enum.Font.Fantasy
weaponLabel.TextColor3 = GOLD
weaponLabel.TextXAlignment = Enum.TextXAlignment.Left
weaponLabel.TextScaled = true
weaponLabel.Parent = status

local hpBack = Instance.new("Frame")
hpBack.Position = UDim2.fromOffset(12, 36)
hpBack.Size = UDim2.new(1, -24, 0, 20)
hpBack.BackgroundColor3 = Color3.fromRGB(60, 20, 18)
hpBack.BorderSizePixel = 0
hpBack.Parent = status
Instance.new("UICorner", hpBack).CornerRadius = UDim.new(0, 4)
local hpFill = Instance.new("Frame")
hpFill.Size = UDim2.fromScale(1, 1)
hpFill.BackgroundColor3 = Color3.fromRGB(196, 52, 44)
hpFill.BorderSizePixel = 0
hpFill.Parent = hpBack
Instance.new("UICorner", hpFill).CornerRadius = UDim.new(0, 4)
local hpText = Instance.new("TextLabel")
hpText.BackgroundTransparency = 1
hpText.Size = UDim2.fromScale(1, 1)
hpText.Font = Enum.Font.GothamBold
hpText.TextColor3 = Color3.new(1, 1, 1)
hpText.TextSize = 14
hpText.ZIndex = 2
hpText.Parent = hpBack

local function infoLine(y: number): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Position = UDim2.fromOffset(12, y)
	l.Size = UDim2.new(1, -24, 0, 16)
	l.Font = Enum.Font.Gotham
	l.TextSize = 14
	l.TextColor3 = Color3.fromRGB(230, 222, 205)
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.Parent = status
	return l
end
local gearLine = infoLine(62) -- ammo or shield
local armorLine = infoLine(84)
if UserInputService.KeyboardEnabled then
	local ab = infoLine(104)
	ab.TextSize = 12
	ab.TextColor3 = Color3.fromRGB(170, 160, 140)
	autoBlockLabel = ab
	showAutoBlock()
end

-- Crosshair for ranged weapons: four ticks whose gap follows the spread cone.
local crosshair = Instance.new("Frame")
crosshair.Name = "Crosshair"
crosshair.AnchorPoint = Vector2.new(0.5, 0.5)
crosshair.Position = UDim2.fromScale(0.5, 0.5)
crosshair.Size = UDim2.fromOffset(0, 0)
crosshair.BackgroundTransparency = 1
crosshair.Visible = false
crosshair.Parent = gui
local ticks: { [Vector2]: Frame } = {}
for _, d in { Vector2.new(1, 0), Vector2.new(-1, 0), Vector2.new(0, 1), Vector2.new(0, -1) } do
	local t = Instance.new("Frame")
	t.AnchorPoint = Vector2.new(0.5, 0.5)
	t.Size = if d.X ~= 0 then UDim2.fromOffset(10, 2) else UDim2.fromOffset(2, 10)
	t.BackgroundColor3 = Color3.new(1, 1, 1)
	t.BorderSizePixel = 0
	t.Parent = crosshair
	ticks[d] = t
end
local centreDot = Instance.new("Frame")
centreDot.AnchorPoint = Vector2.new(0.5, 0.5)
centreDot.Size = UDim2.fromOffset(4, 4)
local dotStroke = Instance.new("UIStroke")
dotStroke.Thickness = 1
dotStroke.Transparency = 0.4
dotStroke.Parent = centreDot
centreDot.BackgroundColor3 = Color3.new(1, 1, 1)
centreDot.BorderSizePixel = 0
centreDot.Parent = crosshair

local help = Instance.new("TextLabel")
help.AnchorPoint = Vector2.new(0, 1)
help.Position = UDim2.new(0, 24, 1, -24)
help.Size = UDim2.fromOffset(560, 76)
help.BackgroundTransparency = 1
help.Font = Enum.Font.Gotham
help.TextSize = 14
help.TextColor3 = Color3.fromRGB(230, 222, 205)
help.TextStrokeTransparency = 0.5
help.TextXAlignment = Enum.TextXAlignment.Left
help.TextYAlignment = Enum.TextYAlignment.Bottom
help.Text = "Move the mouse toward a side, then hold LMB to wind up and release to strike.\nRMB blocks toward the side the attack comes from (T: auto-block picks the side for you).  E kick  ·  1-7 weapons  ·  V first person  ·  Alt free mouse\nBows, crossbows, javelins: hold LMB to draw, release to shoot at the crosshair. RMB lowers. R reloads.\nHorses: F mounts / dismounts. W/S speed, A/D turn, Space jumps, C couches a lance at a gallop.  G picks up arrows."
help.Parent = gui

-- Nearest enemy winding up at us -> which side to block.
local function incomingThreat(myRoot: BasePart): string?
	local best, bestDist = nil, 14
	for _, m in CollectionService:GetTagged("Combatant") do
		if m ~= player.Character and m:GetAttribute("CState") == "Ready" then
			local root = m:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root then
				local off = myRoot.Position - root.Position
				local dist = off.Magnitude
				if dist < bestDist and dist > 0.01 and root.CFrame.LookVector:Dot(off.Unit) > 0.5 then
					best, bestDist = m, dist
				end
			end
		end
	end
	return best and Config.BlockFor[best:GetAttribute("CDir") or "Right"] or nil
end

local COLORS = {
	preview = Color3.fromRGB(150, 150, 150),
	attack = Color3.fromRGB(255, 255, 255),
	block = Color3.fromRGB(120, 200, 255),
	threat = Color3.fromRGB(255, 70, 60),
}

-- Touch screens: on-screen controls, and the HUD moves out of their way (status to the top right, no key help).
TouchControls.Init(gui, {
	startAttack = startAttack,
	releaseAttack = releaseAttack,
	startBlock = startBlock,
	endBlock = endBlock,
	cancel = function()
		if ClientState.state == "Ready" then
			attackHeld = false
			predict("Idle")
			Remote:FireServer("Cancel")
		end
	end,
	kick = kick,
	dismount = dismount,
	couch = couch,
	reload = function()
		Remote:FireServer("Reload")
	end,
	equip = equip,
	toggleView = toggleView,
	state = function(): string
		local char = player.Character
		return if ClientState.t > (char and char:GetAttribute("CStateT") or 0) then ClientState.state else serverState()
	end,
	threat = function(): string?
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		return root and incomingThreat(root) or nil
	end,
}, function(on: boolean)
	touchMode = on
	help.Visible = not on
	local statusScale = status:FindFirstChildOfClass("UIScale") or Instance.new("UIScale")
	statusScale.Parent = status
	if on then
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		status.AnchorPoint = Vector2.new(1, 0)
		status.Position = UDim2.new(1, -12, 0, 64)
		statusScale.Scale = 0.75 -- phones: keep it clear of the weapon row along the top
	else
		status.AnchorPoint = Vector2.new(1, 1)
		status.Position = UDim2.new(1, -24, 1, -24)
		statusScale.Scale = 1
	end
end)

RunService:BindToRenderStep("AldmereCombat", Enum.RenderPriority.Camera.Value + 1, function()
	local char = player.Character
	local humanoid = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local cam = workspace.CurrentCamera

	-- Shoulder camera: lock the mouse (not on touch screens) and face where the camera looks.
	if not touchMode then
		UserInputService.MouseBehavior = freeMouse and Enum.MouseBehavior.Default or Enum.MouseBehavior.LockCenter
	end
	if root and humanoid and humanoid.Health > 0 and cam then
		local look = cam.CFrame.LookVector
		local flatLook = Vector3.new(look.X, 0, look.Z)
		-- (in the saddle the body rides the horse; HorseClient sends the look direction instead)
		if flatLook.Magnitude > 0.01 and not humanoid.SeatPart then
			root.CFrame = CFrame.lookAt(root.Position, root.Position + flatLook)
		end
		humanoid.CameraOffset = firstPerson and Vector3.zero or Vector3.new(1.7, 0.5, 0)
	end

	-- Keep the block direction following the mouse while RMB is held.
	if blockHeld and ClientState.state == "Block" then
		local dir = if blockAuto then ((root and incomingThreat(root)) or ClientState.dir) else sampleDirection()
		if dir ~= ClientState.dir and os.clock() - lastBlockSend > 0.05 then
			predict("Block", dir)
			Remote:FireServer("Block", dir)
			lastBlockSend = os.clock()
		end
	end

	-- Ranged: crosshair instead of the direction arrows, and a tighter view while aiming
	local ranged = rangedWeapon()
	local predicted = ClientState.t > (char and char:GetAttribute("CStateT") or 0)
	local rstate = if predicted then ClientState.state else serverState()
	indicator.Visible = ranged == nil
	crosshair.Visible = true -- melee shows just the centre dot: swings land where it points
	for _, t in ticks do
		t.Visible = ranged ~= nil
	end
	if cam then
		local aiming = ranged ~= nil and rstate == "Ready" and ranged.style ~= "Throw"
		local fov = if aiming then Config.AimFov else 70
		cam.FieldOfView += (fov - cam.FieldOfView) * 0.25
		if ranged and root then
			local v = root.AssemblyLinearVelocity
			local held = if rstate == "Ready" then workspace:GetServerTimeNow() - (if predicted then ClientState.t else (char and char:GetAttribute("CStateT") or 0)) else 0
			local spread = Config.Spread(ranged.ranged, ranged.style, held, Vector3.new(v.X, 0, v.Z).Magnitude)
			local px = (cam.ViewportSize.Y / 2) * math.tan(math.rad(spread)) / math.tan(math.rad(cam.FieldOfView / 2))
			local gap = math.clamp(px, 3, 140) + 6
			for d, t in ticks do
				t.Position = UDim2.fromOffset(d.X * gap, d.Y * gap)
				t.BackgroundTransparency = if rstate == "Ready" then 0 else 0.5
			end
		end
	end

	-- Direction indicator
	local state = ClientState.t > (char and char:GetAttribute("CStateT") or 0) and ClientState.state or serverState()
	local dir = ClientState.t > (char and char:GetAttribute("CStateT") or 0) and ClientState.dir or (char and char:GetAttribute("CDir")) or "Right"
	local threat = root and incomingThreat(root)
	for d, a in arrows do
		local color, transparency = COLORS.preview, 0.75
		if (state == "Ready" or state == "Swing") and d == dir then
			color, transparency = COLORS.attack, 0
		elseif state == "Block" and d == dir then
			color, transparency = COLORS.block, 0
		elseif d == sampleDirection() then
			transparency = 0.45
		end
		if threat == d then
			color, transparency = COLORS.threat, 0
		end
		a.TextColor3 = color
		a.TextTransparency = transparency
	end

	-- Status panel
	if humanoid then
		local frac = math.clamp(humanoid.Health / humanoid.MaxHealth, 0, 1)
		hpFill.Size = UDim2.fromScale(frac, 1)
		hpText.Text = string.format("%d / %d", math.ceil(humanoid.Health), humanoid.MaxHealth)
	end
	local w = myWeapon()
	if w and char then
		local shieldId = char:GetAttribute("CShield") or ""
		local shield = Data.Shields[shieldId]
		weaponLabel.Text = string.format("%d  %s%s", char:GetAttribute("CSlot") or 1, w.name, shield and ("  +  " .. shield.name) or "")
		local ammo = char:GetAttribute("CAmmo") or -1
		if w.ranged then
			local extra = if w.style == "Crossbow" then (if char:GetAttribute("CLoaded") then "  ·  loaded" elseif touchMode then "  ·  tap RELOAD" else "  ·  reload (R)") else ""
			gearLine.Text = string.format("%d %s%s", ammo, w.ranged.ammoName, extra)
		elseif shield then
			gearLine.Text = string.format("Shield  %d / %d", char:GetAttribute("CShieldHP") or 0, char:GetAttribute("CShieldMax") or 0)
		else
			gearLine.Text = ""
		end
		local h, b, l = string.match(char:GetAttribute("CArmor") or "0/0/0", "(%d+)/(%d+)/(%d+)")
		armorLine.Text = string.format("Armor  head %s  ·  body %s  ·  legs %s", h or "0", b or "0", l or "0")
	end
end)

-- Effects -----------------------------------------------------------------------

-- Sound: a battle should sound like metal clashing, a few swings and men yelling, not a wall of noise.
-- Every one-shot goes through voice(), which drops it when that kind already has enough sounds playing, started one
-- too recently, or is too far from the camera. Two quiet loops (blades and shouting) swell with the fighting nearby.
-- All of it plays through SoundService.Combat, so COMBAT_VOLUME is the one master volume.
-- Sounds: Pro Sound Effects library on the Creator Store (licensed by Roblox for all experiences); see CREDITS.md.
local COMBAT_VOLUME = 0.55
local SFX = {
	Clash = { "rbxassetid://9119747120", "rbxassetid://9119747138", "rbxassetid://9116653976" }, -- sword impacts, metal hits
	Heavy = { "rbxassetid://9113224751" }, -- axe clang: shield breaks
	Swing = { "rbxassetid://9126012813", "rbxassetid://9126013024", "rbxassetid://9126014020" }, -- blade swishes
	Thrust = { "rbxassetid://9126013302", "rbxassetid://9126013644" }, -- shorter, sharper swishes
	Kick = { "rbxassetid://9113530386", "rbxassetid://9113510182" }, -- boot in the gut, forceful body hit
	Bow = { "rbxassetid://9113166206", "rbxassetid://9113166218", "rbxassetid://9113166361" }, -- arrow launch whooshes
	Bolt = { "rbxassetid://9114001369" }, -- crossbow fire
	ArrowHit = { "rbxassetid://9113160396", "rbxassetid://9113160683" }, -- arrow thunks
	Yell = { -- male yells, grunts and death cries
		"rbxassetid://9125650883", "rbxassetid://9125651079", "rbxassetid://9125652466", "rbxassetid://9125652443",
		"rbxassetid://9125652432", "rbxassetid://9125651364", "rbxassetid://9125652666", "rbxassetid://9125652949",
		"rbxassetid://9125653559", "rbxassetid://9120415730", "rbxassetid://9120415873", "rbxassetid://9120415958",
	},
	WarCry = { "rbxassetid://9114360476" }, -- group of men shouting: a formation charges
}
-- where to start a sample (seconds): the arrow samples have a lead-in before the whoosh or the thunk
local START = {
	["rbxassetid://9113166206"] = 0.8, ["rbxassetid://9113166218"] = 0.8, ["rbxassetid://9113166361"] = 0.8,
	["rbxassetid://9113160396"] = 0.58, ["rbxassetid://9113160683"] = 0.6,
	["rbxassetid://9113530386"] = 0.7, -- the kick lands 0.73 s in
	["rbxassetid://9126012813"] = 0.07, ["rbxassetid://9126013024"] = 0.12, ["rbxassetid://9126013302"] = 0.1,
	["rbxassetid://9126013644"] = 0.1, ["rbxassetid://9126014020"] = 0.05,
}
-- per kind: most at once, least time between two, farthest from the camera, volume
local VOICES = {
	Clash = { max = 4, gap = 0.08, range = 110, volume = 0.45 }, -- far clashes still sound, just quietly (roll-off)
	Heavy = { max = 2, gap = 0.2, range = 80, volume = 0.6 },
	Swing = { max = 2, gap = 0.3, range = 25, volume = 0.22 }, -- a few swings close by; the player's own always
	Shot = { max = 2, gap = 0.15, range = 45, volume = 0.25 },
	Thud = { max = 2, gap = 0.15, range = 45, volume = 0.3 },
	Yell = { max = 2, gap = 0.35, range = 90, volume = 0.5 },
	WarCry = { max = 2, gap = 3, range = 160, volume = 0.8 },
}
local BEDS = {
	Blades = { id = "rbxassetid://9119746597", volume = 0.22 }, -- sword duel foley, looped
	Shouts = { id = "rbxassetid://9114526505", volume = 0.3 }, -- crowd of men yelling, fighting, in pain
}

local SoundService = game:GetService("SoundService")
local combatGroup = SoundService:FindFirstChild("Combat") :: SoundGroup?
if not combatGroup then
	local g = Instance.new("SoundGroup")
	g.Name = "Combat"
	g.Parent = SoundService
	combatGroup = g
end
(combatGroup :: SoundGroup).Volume = COMBAT_VOLUME

-- load every sample up front, so the first clash or shot of a battle isn't late (or silent).
-- PreloadAsync gets Sound instances: given bare id strings it fetches them as images ("Asset type does not match").
task.spawn(function()
	local list: { Instance } = {}
	local function add(id: string)
		local s = Instance.new("Sound")
		s.SoundId = id
		table.insert(list, s)
	end
	for _, pool in SFX do
		for _, id in pool do
			add(id)
		end
	end
	for _, b in BEDS do
		add(b.id)
	end
	pcall(function()
		game:GetService("ContentProvider"):PreloadAsync(list)
	end)
end)

local playing: { [string]: number } = {}
local lastStart: { [string]: number } = {}

local function camPos(): Vector3
	local cam = workspace.CurrentCamera
	return if cam then cam.CFrame.Position else Vector3.zero
end

-- play one sound of kind at pos (pool: the SFX list to pick from); returns whether it played
local function voice(kind: string, pool: { string }, pos: Vector3, pitch: number?, loud: number?, force: boolean?): boolean
	local v = VOICES[kind]
	local now = os.clock()
	local n = playing[kind] or 0
	if not force then
		if n >= v.max or now - (lastStart[kind] or 0) < v.gap or (pos - camPos()).Magnitude > v.range then
			return false
		end
	end
	playing[kind] = n + 1
	lastStart[kind] = now
	local a = Instance.new("Attachment")
	a.WorldPosition = pos
	a.Parent = workspace.Terrain
	local s = Instance.new("Sound")
	local id = pool[math.random(1, #pool)]
	s.SoundId = id
	s.TimePosition = START[id] or 0
	s.Volume = v.volume * (loud or 1)
	s.PlaybackSpeed = (pitch or 1) * (0.92 + math.random() * 0.16)
	s.RollOffMode = Enum.RollOffMode.InverseTapered
	s.RollOffMinDistance = 8
	s.RollOffMaxDistance = v.range + 30
	s.SoundGroup = combatGroup
	s.Parent = a
	s:Play()
	local done = false
	local function finish()
		if not done then
			done = true
			playing[kind] = math.max(0, (playing[kind] or 1) - 1)
			a:Destroy()
		end
	end
	s.Ended:Once(finish)
	task.delay(4, finish) -- in case it never loads or never ends
	return true
end

-- how much fighting is near the camera: each clash or hit adds 1, fading over a few seconds
local heat = 0
local lastFight: Vector3? = nil
local function fight(pos: Vector3)
	if (pos - camPos()).Magnitude < 110 then
		heat += 1
		lastFight = pos
	end
end

local beds: { [string]: Sound } = {}
for name, b in BEDS do
	local s = Instance.new("Sound")
	s.Name = "Bed" .. name
	s.SoundId = b.id
	s.Looped = true
	s.Volume = 0
	s.SoundGroup = combatGroup
	s.Parent = SoundService
	beds[name] = s
end
local yellClock = 0
RunService.Heartbeat:Connect(function(dt)
	heat *= math.exp(-dt / 3)
	local level = math.clamp(heat / 14, 0, 1) -- about 14 clashes in the last few seconds = a full melee
	for name, s in beds do
		local target = BEDS[name].volume * level
		s.Volume += (target - s.Volume) * math.min(1, dt * 1.5)
		if target > 0.005 and not s.Playing then
			s.TimePosition = math.random() * 4
			s:Play()
		elseif s.Volume < 0.003 and target <= 0.005 and s.Playing then
			s:Stop()
		end
	end
	-- now and then a man shouts somewhere in the fight
	yellClock += dt
	if yellClock >= 0.5 then
		yellClock = 0
		if lastFight and math.random() < level * 0.35 then
			voice("Yell", SFX.Yell, lastFight + Vector3.new(math.random(-6, 6), 0, math.random(-6, 6)), 1, 0.8)
		end
	end
end)

-- war cry when a formation (either side) is ordered to charge
local function watchFormation(f: Instance)
	f:GetAttributeChangedSignal("Order"):Connect(function()
		local center = f:GetAttribute("Center")
		if f:GetAttribute("Order") == "Charge" and typeof(center) == "Vector3" and (f:GetAttribute("Count") or 1) > 2 then
			voice("WarCry", SFX.WarCry, center, 0.95 + math.random() * 0.1)
		end
	end)
end
local function watchBattle(b: Instance)
	if b.Name ~= "Battle" then
		return
	end
	local forms = b:WaitForChild("Formations", 5)
	if forms then
		for _, f in forms:GetChildren() do
			watchFormation(f)
		end
		forms.ChildAdded:Connect(watchFormation)
	end
end
workspace.ChildAdded:Connect(watchBattle)
if workspace:FindFirstChild("Battle") then
	task.spawn(watchBattle, workspace.Battle)
end

local function sparks(pos: Vector3, color: Color3, count: number, speed: number)
	local a = Instance.new("Attachment")
	a.WorldPosition = pos
	a.Parent = workspace.Terrain
	local p = Instance.new("ParticleEmitter")
	p.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	p.Color = ColorSequence.new(color)
	p.LightEmission = 1
	p.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0) })
	p.Lifetime = NumberRange.new(0.12, 0.3)
	p.Speed = NumberRange.new(speed * 0.5, speed)
	p.SpreadAngle = Vector2.new(180, 180)
	p.Drag = 4
	p.Enabled = false
	p.Parent = a
	p:Emit(count)
	Debris:AddItem(a, 1)
end

local function damageNumber(pos: Vector3, amount: number)
	local a = Instance.new("Attachment")
	a.WorldPosition = pos
	a.Parent = workspace.Terrain
	local b = Instance.new("BillboardGui")
	b.Size = UDim2.fromOffset(80, 30)
	b.AlwaysOnTop = true
	b.Parent = a
	local l = Instance.new("TextLabel")
	l.Size = UDim2.fromScale(1, 1)
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.GothamBlack
	l.TextScaled = true
	l.TextColor3 = Color3.fromRGB(255, 220, 150)
	l.TextStrokeTransparency = 0.2
	l.Text = tostring(amount)
	l.Parent = b
	task.spawn(function()
		for i = 1, 30 do
			a.WorldPosition += Vector3.new(0, 0.05, 0)
			l.TextTransparency = i / 30
			l.TextStrokeTransparency = 0.2 + i / 30
			task.wait(1 / 60)
		end
		a:Destroy()
	end)
end

-- Projectiles -------------------------------------------------------------------
-- The server sends the launch (origin, velocity, gravity, time); every client flies the same arc. Thrown weapons fly
-- as a copy of the weapon model itself. Models point their tip along +Y, so ORIENT turns +Y onto the travel direction.
local ORIENT = CFrame.Angles(-math.pi / 2, 0, 0)
local EDGE_ON = CFrame.Angles(0, math.pi / 2, 0) -- axes and knives tumble with the blade in the vertical plane
type Flight = { model: Model, grip: BasePart, o: Vector3, v: Vector3, g: number, t0: number, spin: boolean }
local flights: { [number]: Flight } = {}
local stuckModels: { [number]: Model } = {} -- shot id -> its stuck model, so a pickup can remove it

local function flightCFrame(f: Flight, t: number): CFrame
	local pos = f.o + f.v * t + Vector3.new(0, -0.5 * f.g * t * t, 0)
	local vel = f.v + Vector3.new(0, -f.g * t, 0)
	local cf = CFrame.lookAt(pos, pos + vel) * ORIENT
	if f.spin then
		cf *= CFrame.Angles(-t * 14, 0, 0) * EDGE_ON
	end
	return cf
end

local function startFlight(id: number, origin: Vector3, velocity: Vector3, gravity: number, weaponId: string, t0: number)
	local def = Data.Weapons[weaponId]
	if not def then
		return
	end
	local model = Visuals.BuildProjectile(def)
	local grip = model.PrimaryPart :: BasePart
	grip.Anchored = true
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") then
			p.CanQuery = false
			p.CanCollide = false
			p.CastShadow = false
		end
	end
	local f: Flight = { model = model, grip = grip, o = origin, v = velocity, g = gravity, t0 = t0, spin = def.ranged and def.ranged.spin == true }
	model:PivotTo(flightCFrame(f, math.max(0, workspace:GetServerTimeNow() - t0)))
	model.Parent = shotsFolder
	flights[id] = f
end

local function endFlight(id: number, pos: Vector3?, vel: Vector3?, stuck: Instance?)
	local f = flights[id]
	if not f then
		return
	end
	flights[id] = nil
	if not pos or not vel or vel.Magnitude < 1e-3 or stuck == nil then
		f.model:Destroy()
		return
	end
	-- bury the point a little way in, nose along the flight path
	local dir = vel.Unit
	local tip = f.model:GetAttribute("TipOffset") or 0.3
	local cf = CFrame.lookAt(pos, pos + dir) * ORIENT
	if f.spin then
		cf *= EDGE_ON
	end
	f.model:PivotTo(cf + dir * (0.35 - tip))
	stuckModels[id] = f.model
	if stuck:IsA("BasePart") and not stuck.Anchored then
		f.grip.Anchored = false
		local w = Instance.new("WeldConstraint")
		w.Part0 = stuck
		w.Part1 = f.grip
		w.Parent = f.grip
	end
	Debris:AddItem(f.model, Config.StuckLifetime)
end

RunService.RenderStepped:Connect(function()
	local now = workspace:GetServerTimeNow()
	for id, f in flights do
		local t = now - f.t0
		if t > Config.ProjectileLife + 1 then
			f.model:Destroy()
			flights[id] = nil
		else
			f.model:PivotTo(flightCFrame(f, math.max(0, t)))
		end
	end
end)

Fx.OnClientEvent:Connect(function(kind: string, pos: any, a: any, b: any, c: any, d: any, e: any)
	if kind == "Shot" then
		-- pos = id, a = origin, b = velocity, c = gravity, d = weapon id, e = launch time
		startFlight(pos, a, b, c, d, e)
		return
	elseif kind == "PickedUp" then
		local m = stuckModels[pos]
		if m then
			m:Destroy()
			stuckModels[pos] = nil
		end
		return
	elseif kind == "Knock" then
		-- trampled by a horse: this client owns the character, so it applies the shove itself
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root and typeof(pos) == "Vector3" then
			root.AssemblyLinearVelocity = pos
		end
		return
	elseif kind == "ShotEnd" then
		endFlight(pos, a, b, c)
		if a then
			voice("Thud", SFX.ArrowHit, a, 0.9 + math.random() * 0.2)
		end
		return
	end
	-- far-off effects aren't worth drawing in a big battle
	local camNow = workspace.CurrentCamera
	local camDist = if camNow and typeof(pos) == "Vector3" then (pos - camNow.CFrame.Position).Magnitude else 0
	if camDist > 110 then
		return
	end
	-- the player's own actions always sound, whatever else is playing
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local mine = root ~= nil and typeof(pos) == "Vector3" and (pos - root.Position).Magnitude < 6
	if kind == "Loose" then
		local pool = if a == "Bow" then SFX.Bow elseif a == "Crossbow" then SFX.Bolt else SFX.Swing
		voice("Shot", pool, pos, if a == "Throw" then 0.8 else 1, nil, mine)
	elseif kind == "Kick" then
		sparks(pos, Color3.fromRGB(200, 190, 170), 8, 8)
		voice("Thud", SFX.Kick, pos, 1, 1.2, mine)
	elseif kind == "ShieldBreak" then
		sparks(pos, Color3.fromRGB(150, 100, 60), 40, 18)
		voice("Heavy", SFX.Heavy, pos, 0.9, nil, mine)
		fight(pos)
	elseif kind == "Whoosh" then
		voice("Swing", if a then SFX.Thrust else SFX.Swing, pos, 0.95, nil, mine)
	elseif kind == "Hit" then
		sparks(pos, Color3.fromRGB(255, 200, 120), 14, 14)
		voice("Clash", SFX.Clash, pos, 0.75, 0.8, mine) -- a blade on armour or flesh: lower, duller
		if math.random() < 0.3 then
			voice("Yell", SFX.Yell, pos, 1, nil, mine)
		end
		fight(pos)
		if camDist < 40 then
			damageNumber(pos, a)
		end
	elseif kind == "Block" then
		sparks(pos, Color3.fromRGB(255, 255, 230), 20, 20)
		voice("Clash", SFX.Clash, pos, 1.1, nil, mine)
		fight(pos)
	elseif kind == "Shield" then
		sparks(pos, Color3.fromRGB(220, 180, 120), 10, 10)
		voice("Clash", SFX.Clash, pos, 0.85, 0.9, mine)
		fight(pos)
	elseif kind == "Parry" then
		sparks(pos, Color3.fromRGB(160, 220, 255), 40, 28)
		voice("Clash", SFX.Clash, pos, 1.25, 1.1, mine)
		fight(pos)
	end
end)
