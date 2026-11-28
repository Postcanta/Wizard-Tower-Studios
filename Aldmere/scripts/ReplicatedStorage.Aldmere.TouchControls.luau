--!strict
-- On-screen combat controls for touch screens (phones and tablets). CombatClient owns the actions; this module only
-- draws the buttons and calls them. Movement and the camera stay on Roblox's own touch controls (thumbstick on the
-- left, drag anywhere else to look); the default jump button is moved into this cluster.
--
--   Attack pad (bottom right): press a quarter of the pad to wind up from that side (top = Overhead, bottom = Thrust,
--     left / right = Left / Right), lift to strike. With a bow, crossbow or thrown weapon it is one DRAW button: hold
--     to draw, lift to shoot at the crosshair.
--   Block: hold. The direction is picked for you (the auto-block assist): it turns to the side the nearest enemy is
--     winding up from. With a ranged weapon it reads LOWER and puts the weapon down without shooting.
--   Kick, Reload (crossbow, when empty), View (first person), and a row of weapon slots along the top.
--   Mounted: DISMOUNT takes Kick's place, and COUCH (LIFT while couched) takes Reload's when holding a lance.
--
-- Shown while the last input was a touch (so a tablet with a keyboard switches back and forth), or always when the
-- player has the attribute ForceTouchControls = true (for testing in Studio with a mouse: every button also takes
-- MouseButton1).
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = script.Parent
local Data = require(Shared.Weapons)

export type Actions = {
	startAttack: (dir: string?) -> (),
	releaseAttack: () -> (),
	startBlock: (auto: boolean) -> (),
	endBlock: () -> (),
	cancel: () -> (),
	kick: () -> (),
	dismount: () -> (),
	couch: () -> (),
	reload: () -> (),
	equip: (slot: number) -> (),
	toggleView: () -> (),
	state: () -> string, -- the combat state the HUD shows (predicted or from the server)
	threat: () -> string?, -- side the nearest enemy is attacking from
}

local TouchControls = {}

local GOLD = Color3.fromRGB(214, 178, 104)
local PANEL = Color3.fromRGB(28, 24, 20)
local HOT = Color3.fromRGB(255, 255, 255)
local THREAT = Color3.fromRGB(255, 70, 60)

-- Layout in unscaled points inside the cluster (bottom-right corner, CLUSTER wide and tall). Centres and sizes.
-- Round buttons arc around the jump button in the corner (the layout idea from the user's reference, 2026-11-27):
-- the big attack pad to its left, block and kick above, reload further out when a crossbow needs it.
local CLUSTER = Vector2.new(430, 300)
local JUMP = { c = Vector2.new(372, 242), s = 72 }
local PAD = { c = Vector2.new(232, 222), s = 140 }
local BLOCK = { c = Vector2.new(282, 98), s = 78 }
local KICK = { c = Vector2.new(384, 128), s = 62 }
local RELOAD = { c = Vector2.new(140, 118), s = 60 }

local player = Players.LocalPlayer

local function isPress(input: InputObject): boolean
	return input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1
end

local function round(obj: GuiObject, radius: number?)
	local c = Instance.new("UICorner")
	c.CornerRadius = if radius then UDim.new(0, radius) else UDim.new(1, 0)
	c.Parent = obj
	local s = Instance.new("UIStroke")
	s.Color = GOLD
	s.Transparency = 0.35
	s.Thickness = 2
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = obj
end

local function button(parent: Instance, name: string, spec: { c: Vector2, s: number }, text: string): TextButton
	local b = Instance.new("TextButton")
	b.Name = name
	b.AnchorPoint = Vector2.new(0.5, 0.5)
	b.Position = UDim2.fromOffset(spec.c.X, spec.c.Y)
	b.Size = UDim2.fromOffset(spec.s, spec.s)
	b.BackgroundColor3 = PANEL
	b.BackgroundTransparency = 0.3
	b.AutoButtonColor = false
	b.Font = Enum.Font.GothamBold
	b.Text = text
	b.TextColor3 = GOLD
	b.TextSize = 15
	b.Parent = parent
	round(b)
	return b
end

-- Calls onDown when a finger (or the mouse) goes down on the button and onUp once when that same press ends,
-- even if the finger slid off the button first.
local function hold(b: GuiButton, onDown: (input: InputObject) -> (), onUp: (() -> ())?)
	b.InputBegan:Connect(function(input)
		if not isPress(input) then
			return
		end
		onDown(input)
		if not onUp then
			return
		end
		local done = false
		local conn: RBXScriptConnection
		local function finish()
			if not done then
				done = true
				conn:Disconnect()
				onUp()
			end
		end
		conn = input:GetPropertyChangedSignal("UserInputState"):Connect(function()
			if input.UserInputState == Enum.UserInputState.End or input.UserInputState == Enum.UserInputState.Cancel then
				finish()
			end
		end)
		-- the mouse reuses its InputObject differently: catch the release globally as well
		local ended: RBXScriptConnection
		ended = UserInputService.InputEnded:Connect(function(e)
			if e.UserInputType == input.UserInputType and (e == input or input.UserInputType == Enum.UserInputType.MouseButton1) then
				ended:Disconnect()
				finish()
			end
		end)
	end)
end

-- The direction for a press at screen point p on the pad (nil near the middle: keep the last direction).
local function padDirection(pad: GuiObject, p: Vector2): string?
	local centre = pad.AbsolutePosition + pad.AbsoluteSize / 2
	local d = p - centre
	if d.Magnitude < pad.AbsoluteSize.X * 0.12 then
		return nil
	end
	if math.abs(d.X) >= math.abs(d.Y) then
		return if d.X < 0 then "Left" else "Right"
	end
	return if d.Y < 0 then "Overhead" else "Thrust"
end

function TouchControls.Init(gui: ScreenGui, actions: Actions, onModeChanged: (touch: boolean) -> ())
	local root = Instance.new("Frame")
	root.Name = "TouchControls"
	root.BackgroundTransparency = 1
	root.Size = UDim2.fromScale(1, 1)
	root.Visible = false
	root.Parent = gui

	local cluster = Instance.new("Frame")
	cluster.Name = "Cluster"
	cluster.AnchorPoint = Vector2.new(1, 1)
	cluster.Position = UDim2.new(1, -10, 1, -10)
	cluster.Size = UDim2.fromOffset(CLUSTER.X, CLUSTER.Y)
	cluster.BackgroundTransparency = 1
	cluster.Parent = root
	local scale = Instance.new("UIScale")
	scale.Parent = cluster

	-- Attack pad: four wedges marked by arrows, the pressed side lights up.
	local pad = button(cluster, "AttackPad", PAD, "")
	pad.BackgroundTransparency = 0.45
	local arrows: { [string]: TextLabel } = {}
	for dir, info in {
		Left = { "◀", UDim2.fromScale(0.16, 0.5) },
		Right = { "▶", UDim2.fromScale(0.84, 0.5) },
		Overhead = { "▲", UDim2.fromScale(0.5, 0.16) },
		Thrust = { "▼", UDim2.fromScale(0.5, 0.84) },
	} do
		local a = Instance.new("TextLabel")
		a.Name = dir
		a.AnchorPoint = Vector2.new(0.5, 0.5)
		a.Position = info[2]
		a.Size = UDim2.fromOffset(34, 34)
		a.BackgroundTransparency = 1
		a.Font = Enum.Font.GothamBold
		a.Text = info[1]
		a.TextScaled = true
		a.TextColor3 = GOLD
		a.Parent = pad
		arrows[dir] = a
	end
	local padLabel = Instance.new("TextLabel")
	padLabel.AnchorPoint = Vector2.new(0.5, 0.5)
	padLabel.Position = UDim2.fromScale(0.5, 0.5)
	padLabel.Size = UDim2.fromScale(0.6, 0.25)
	padLabel.BackgroundTransparency = 1
	padLabel.Font = Enum.Font.GothamBold
	padLabel.TextScaled = true
	padLabel.TextColor3 = GOLD
	padLabel.Text = "ATTACK"
	padLabel.Parent = pad

	local block = button(cluster, "Block", BLOCK, "BLOCK")
	local kick = button(cluster, "Kick", KICK, "KICK")
	kick.TextSize = 13
	local reload = button(cluster, "Reload", RELOAD, "RELOAD")
	reload.TextSize = 12
	reload.Visible = false
	local dismount = button(cluster, "Dismount", KICK, "DISMOUNT")
	dismount.TextSize = 10
	dismount.Visible = false
	local couch = button(cluster, "Couch", RELOAD, "COUCH")
	couch.TextSize = 12
	couch.Visible = false

	-- View toggle and weapon slots along the top
	local view = Instance.new("TextButton")
	view.Name = "View"
	view.AnchorPoint = Vector2.new(1, 0)
	view.Position = UDim2.new(1, -12, 0, 180)
	view.Size = UDim2.fromOffset(64, 34)
	view.BackgroundColor3 = PANEL
	view.BackgroundTransparency = 0.3
	view.AutoButtonColor = false
	view.Font = Enum.Font.GothamBold
	view.TextSize = 13
	view.TextColor3 = GOLD
	view.Text = "VIEW"
	view.Parent = root
	round(view, 6)

	local slots = Instance.new("Frame")
	slots.Name = "Slots"
	slots.AnchorPoint = Vector2.new(0.5, 0)
	slots.Position = UDim2.new(0.5, 0, 0, 12)
	slots.Size = UDim2.fromOffset(0, 42)
	slots.AutomaticSize = Enum.AutomaticSize.X
	slots.BackgroundTransparency = 1
	slots.Parent = root
	-- the top row and the view button scale with the cluster, so on a phone the row stays clear of the status panel
	local topScale = Instance.new("UIScale")
	topScale.Parent = slots
	local viewScale = Instance.new("UIScale")
	viewScale.Parent = view
	local list = Instance.new("UIListLayout")
	list.FillDirection = Enum.FillDirection.Horizontal
	list.Padding = UDim.new(0, 6)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = slots
	local slotButtons: { TextButton } = {}
	local builtFor = ""

	local function rebuildSlots(loadout: string)
		if loadout == builtFor then
			return
		end
		builtFor = loadout
		for _, b in slotButtons do
			b:Destroy()
		end
		table.clear(slotButtons)
		local i = 0
		for id in string.gmatch(loadout, "[^,]+") do
			i += 1
			local slot = i
			local w = Data.Weapons[id]
			local b = Instance.new("TextButton")
			b.Name = "Slot" .. slot
			b.LayoutOrder = slot
			b.Size = UDim2.fromOffset(64, 42)
			b.BackgroundColor3 = PANEL
			b.BackgroundTransparency = 0.3
			b.AutoButtonColor = false
			b.Font = Enum.Font.GothamBold
			b.TextSize = 11
			b.TextWrapped = true
			b.TextColor3 = GOLD
			b.Text = (w and w.name or id)
			b.Parent = slots
			round(b, 6)
			hold(b, function()
				actions.equip(slot)
			end)
			table.insert(slotButtons, b)
		end
	end

	-- Inputs ----------------------------------------------------------------------
	local rangedNow = false
	local pressedDir: string? = nil

	hold(pad, function(input)
		-- InputObject.Position is measured from the top of the screen, AbsolutePosition from below the top bar (even
		-- in this IgnoreGuiInset ScreenGui; checked in a playtest 2026-11-27), so take the inset off the press
		local p = Vector2.new(input.Position.X, input.Position.Y) - GuiService:GetGuiInset()
		pressedDir = if rangedNow then nil else padDirection(pad, p)
		actions.startAttack(pressedDir)
	end, function()
		pressedDir = nil
		actions.releaseAttack()
	end)
	hold(block, function()
		if rangedNow then
			actions.cancel()
		else
			actions.startBlock(true)
		end
	end, function()
		if not rangedNow then
			actions.endBlock()
		end
	end)
	hold(kick, function()
		actions.kick()
	end)
	hold(reload, function()
		actions.reload()
	end)
	hold(dismount, function()
		actions.dismount()
	end)
	hold(couch, function()
		actions.couch()
	end)
	hold(view, function()
		actions.toggleView()
	end)

	-- Showing / hiding --------------------------------------------------------------
	local lastWasTouch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
	local shown: boolean? = nil
	local function refresh()
		local on = lastWasTouch or player:GetAttribute("ForceTouchControls") == true
		if on ~= shown then
			shown = on
			root.Visible = on
			onModeChanged(on)
		end
	end
	UserInputService.LastInputTypeChanged:Connect(function(t)
		if t == Enum.UserInputType.Touch then
			lastWasTouch = true
		elseif t == Enum.UserInputType.Keyboard or t == Enum.UserInputType.MouseButton1
			or t == Enum.UserInputType.MouseMovement or string.find(t.Name, "Gamepad") then
			lastWasTouch = false
		end
		refresh()
	end)
	player:GetAttributeChangedSignal("ForceTouchControls"):Connect(refresh)
	refresh()

	-- Per frame: fit the screen, follow the weapon and state, keep the jump button in the cluster.
	RunService.RenderStepped:Connect(function()
		if not root.Visible then
			return
		end
		local vp = (workspace.CurrentCamera :: Camera).ViewportSize
		local s = math.clamp(math.min(vp.X / 900, vp.Y / 420), 0.62, 1.35)
		scale.Scale = s
		topScale.Scale = math.min(s, 1)
		viewScale.Scale = math.min(s, 1)

		local char = player.Character
		local w = char and Data.Weapons[char:GetAttribute("CWeapon") or ""]
		rangedNow = w ~= nil and w.ranged ~= nil
		local state = actions.state()
		for dir, a in arrows do
			a.Visible = not rangedNow
			local threat = actions.threat()
			a.TextColor3 = if dir == threat then THREAT elseif (dir == pressedDir and state == "Ready") then HOT else GOLD
		end
		padLabel.Text = if rangedNow then (if w and w.style == "Throw" then "THROW" else "DRAW") else ""
		pad.BackgroundColor3 = if state == "Ready" or state == "Swing" then Color3.fromRGB(70, 56, 36) else PANEL
		block.Text = if rangedNow then "LOWER" else "BLOCK"
		block.BackgroundColor3 = if state == "Block" then Color3.fromRGB(40, 70, 96) else PANEL
		local mounted = char ~= nil and char:GetAttribute("CMounted") == true
		reload.Visible = not mounted and w ~= nil and w.style == "Crossbow" and char ~= nil and char:GetAttribute("CLoaded") ~= true
		kick.Visible = not mounted
		dismount.Visible = mounted
		couch.Visible = mounted and w ~= nil and w.couchDamage ~= nil
		couch.Text = if state == "Couch" then "LIFT" else "COUCH"
		couch.BackgroundColor3 = if state == "Couch" then Color3.fromRGB(86, 68, 40) else PANEL
		if char then
			rebuildSlots(char:GetAttribute("CLoadout") or "")
			local current = char:GetAttribute("CSlot") or 1
			for i, b in slotButtons do
				b.BackgroundColor3 = if i == current then Color3.fromRGB(86, 68, 40) else PANEL
			end
		end

		-- Roblox's jump button lives in PlayerGui.TouchGui; park it in the cluster's free corner
		local touchGui = player:FindFirstChild("PlayerGui") and (player.PlayerGui :: PlayerGui):FindFirstChild("TouchGui")
		local frame = touchGui and touchGui:FindFirstChild("TouchControlFrame")
		local jump = frame and frame:FindFirstChild("JumpButton") :: GuiObject?
		if jump then
			local size = JUMP.s * s
			jump.Size = UDim2.fromOffset(size, size)
			jump.Position = UDim2.new(1, -10 - (CLUSTER.X - JUMP.c.X) * s - size / 2, 1, -10 - (CLUSTER.Y - JUMP.c.Y) * s - size / 2)
		end
	end)
end

return TouchControls
