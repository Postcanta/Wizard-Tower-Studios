--!strict
-- Battle HUD and orders (stage 2). Reads workspace.Battle (BattleService) and talks over Remote "Battle".
--   Strength bar along the top: your army against the enemy, shrinking as soldiers fall.
--   Hold Ctrl: formation markers over every formation (yours blue, the enemy red; selected ones bright), and orders:
--     1 / 2 / 3 toggle Infantry / Archers / Cavalry, 0 selects all;
--     F1 Move here (the ground under the crosshair), F2 Hold, F3 Charge, F4 Follow me;
--     F5 opens the arrangement menu, then 1-7: Line, Shield Wall, Loose, Circle, Square, Column, Wedge.
--   Touch / no keyboard: an ORDERS button opens a panel with the same choices (and shows the markers).
--   Results: Victory / Defeat with each side's losses, and a button to leave the field (it clears itself anyway).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Aldmere")
local Troops = require(Shared:WaitForChild("Troops"))
local Remote: RemoteEvent = Shared.Remotes:WaitForChild("Battle")

local player = Players.LocalPlayer
local GOLD = Color3.fromRGB(214, 178, 104)
local PANEL = Color3.fromRGB(28, 24, 20)
local ICON = { "⚔", "➶", "♞" } -- infantry, archers, cavalry
local ORDER_LABEL = { Move = "Move", Hold = "Hold", Charge = "Charge!", Follow = "Follow me" }

local selected = { true, true, true }
local SHORT = { Line = "Line", ShieldWall = "Wall", Loose = "Loose", Circle = "Circle", Square = "Square", Column = "Column", Wedge = "Wedge" }

-- GUI -----------------------------------------------------------------------------
local gui = Instance.new("ScreenGui")
gui.Name = "BattleHUD"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.Enabled = false
gui.Parent = player:WaitForChild("PlayerGui")

local function corner(o: GuiObject, r: number?)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r or 6)
	c.Parent = o
end

local function label(parent: Instance, text: string, size: UDim2, pos: UDim2, ts: number?): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Size = size
	l.Position = pos
	l.Font = Enum.Font.GothamBold
	l.TextSize = ts or 14
	l.TextColor3 = Color3.new(1, 1, 1)
	l.TextStrokeTransparency = 0.5
	l.Text = text
	l.Parent = parent
	return l
end

-- strength bar
local bar = Instance.new("Frame")
bar.AnchorPoint = Vector2.new(0.5, 0)
bar.Position = UDim2.new(0.5, 0, 0, 62)
bar.Size = UDim2.fromOffset(420, 18)
bar.BackgroundColor3 = Troops.Sides.B.color
bar.BorderSizePixel = 0
bar.Parent = gui
corner(bar, 4)
local barA = Instance.new("Frame")
barA.Size = UDim2.fromScale(0.5, 1)
barA.BackgroundColor3 = Troops.Sides.A.color
barA.BorderSizePixel = 0
barA.Parent = bar
corner(barA, 4)
local countA = label(bar, "", UDim2.new(0, 80, 1, 0), UDim2.fromOffset(-86, 0))
countA.TextXAlignment = Enum.TextXAlignment.Right
local countB = label(bar, "", UDim2.new(0, 80, 1, 0), UDim2.new(1, 6, 0, 0))
countB.TextXAlignment = Enum.TextXAlignment.Left

-- order toast
local toast = label(gui, "", UDim2.fromOffset(500, 28), UDim2.new(0.5, -250, 0, 88), 18)
toast.TextColor3 = GOLD
local toastUntil = 0
local function say(text: string)
	toast.Text = text
	toastUntil = os.clock() + 2.5
end

-- results
local results = Instance.new("Frame")
results.AnchorPoint = Vector2.new(0.5, 0.5)
results.Position = UDim2.fromScale(0.5, 0.42)
results.Size = UDim2.fromOffset(420, 170)
results.BackgroundColor3 = PANEL
results.BackgroundTransparency = 0.15
results.Visible = false
results.Parent = gui
corner(results, 8)
local stroke = Instance.new("UIStroke")
stroke.Color = GOLD
stroke.Parent = results
local resultTitle = label(results, "", UDim2.new(1, 0, 0, 50), UDim2.fromOffset(0, 12), 34)
resultTitle.Font = Enum.Font.Fantasy
resultTitle.TextColor3 = GOLD
local resultText = label(results, "", UDim2.new(1, -30, 0, 40), UDim2.fromOffset(15, 66), 15)
resultText.TextWrapped = true
local leave = Instance.new("TextButton")
leave.AnchorPoint = Vector2.new(0.5, 0)
leave.Position = UDim2.new(0.5, 0, 0, 118)
leave.Size = UDim2.fromOffset(180, 36)
leave.BackgroundColor3 = Color3.fromRGB(70, 56, 36)
leave.Font = Enum.Font.GothamBold
leave.TextSize = 15
leave.TextColor3 = GOLD
leave.Text = "Leave the field"
leave.Parent = results
corner(leave)
leave.Activated:Connect(function()
	Remote:FireServer("Leave")
end)

-- Orders --------------------------------------------------------------------------
local function selectedList(): { number }
	local list = {}
	for i = 1, 3 do
		if selected[i] then
			table.insert(list, i)
		end
	end
	return list
end

local function selectionName(): string
	local list = selectedList()
	if #list == 3 then
		return "Everyone"
	end
	local names = {}
	for _, i in list do
		table.insert(names, Troops.FormationNames[i])
	end
	return table.concat(names, " & ")
end

-- the ground under the crosshair (screen centre)
local function groundPoint(): Vector3
	local cam = workspace.CurrentCamera
	local ray = cam:ViewportPointToRay(cam.ViewportSize.X / 2, cam.ViewportSize.Y / 2)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore: { Instance } = {}
	if player.Character then
		table.insert(ignore, player.Character)
	end
	local b = workspace:FindFirstChild("Battle")
	if b then
		table.insert(ignore, b)
	end
	params.FilterDescendantsInstances = ignore
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 600, params)
	if hit then
		return hit.Position
	end
	local flatDir = Vector3.new(ray.Direction.X, 0, ray.Direction.Z)
	return ray.Origin + (if flatDir.Magnitude > 0 then flatDir.Unit else Vector3.new(0, 0, -1)) * 40
end

local function order(name: string)
	local list = selectedList()
	if #list == 0 then
		say("No formation selected")
		return
	end
	Remote:FireServer("Order", list, name, if name == "Move" then groundPoint() else nil)
	say(selectionName() .. ": " .. ORDER_LABEL[name])
end

local function arrange(id: string)
	local list = selectedList()
	if #list == 0 then
		say("No formation selected")
		return
	end
	Remote:FireServer("Arrange", list, id)
	local a = Troops.Arrangements[Troops.ArrangementIndex[id]]
	say(selectionName() .. ": " .. a.name)
end

-- arrangement menu (Ctrl+F5, then a number)
local shapeMenu = Instance.new("Frame")
shapeMenu.AnchorPoint = Vector2.new(0.5, 0)
shapeMenu.Position = UDim2.new(0.5, 0, 0, 120)
shapeMenu.Size = UDim2.fromOffset(330, 30 + #Troops.Arrangements * 24)
shapeMenu.BackgroundColor3 = PANEL
shapeMenu.BackgroundTransparency = 0.15
shapeMenu.Visible = false
shapeMenu.Parent = gui
corner(shapeMenu, 8)
local menuTitle = label(shapeMenu, "ARRANGEMENT", UDim2.new(1, 0, 0, 24), UDim2.fromOffset(0, 4), 14)
menuTitle.TextColor3 = GOLD
for i, a in Troops.Arrangements do
	local l = label(shapeMenu, ("%d  %s"):format(i, a.name), UDim2.new(0, 120, 0, 22), UDim2.fromOffset(14, 26 + (i - 1) * 24), 14)
	l.TextXAlignment = Enum.TextXAlignment.Left
	local h = label(shapeMenu, a.hint, UDim2.new(0, 190, 0, 22), UDim2.fromOffset(132, 26 + (i - 1) * 24), 11)
	h.TextXAlignment = Enum.TextXAlignment.Left
	h.TextColor3 = Color3.fromRGB(200, 190, 170)
end

local function toggle(i: number)
	if i == 0 then
		selected = { true, true, true }
	else
		selected[i] = not selected[i]
	end
	say("Selected: " .. (if #selectedList() > 0 then selectionName() else "nobody"))
end

local ORDER_KEYS = { [Enum.KeyCode.F1] = "Move", [Enum.KeyCode.F2] = "Hold", [Enum.KeyCode.F3] = "Charge", [Enum.KeyCode.F4] = "Follow" }
local PICK_KEYS = { [Enum.KeyCode.One] = 1, [Enum.KeyCode.Two] = 2, [Enum.KeyCode.Three] = 3, [Enum.KeyCode.Zero] = 0 }
local SHAPE_KEYS = { [Enum.KeyCode.One] = 1, [Enum.KeyCode.Two] = 2, [Enum.KeyCode.Three] = 3, [Enum.KeyCode.Four] = 4,
	[Enum.KeyCode.Five] = 5, [Enum.KeyCode.Six] = 6, [Enum.KeyCode.Seven] = 7 }

local function ctrlHeld(): boolean
	return UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) or UserInputService:IsKeyDown(Enum.KeyCode.RightControl)
end

UserInputService.InputBegan:Connect(function(input, processed)
	if processed or not gui.Enabled then
		return
	end
	local k = input.KeyCode
	if ctrlHeld() then
		if k == Enum.KeyCode.F5 then
			shapeMenu.Visible = not shapeMenu.Visible
		elseif shapeMenu.Visible and SHAPE_KEYS[k] then
			local a = Troops.Arrangements[SHAPE_KEYS[k]]
			if a then
				arrange(a.id)
			end
			shapeMenu.Visible = false
		elseif PICK_KEYS[k] then
			toggle(PICK_KEYS[k])
		elseif ORDER_KEYS[k] then
			order(ORDER_KEYS[k])
		end
	end
end)

-- touch / no keyboard: an ORDERS panel
local ordersButton = Instance.new("TextButton")
ordersButton.AnchorPoint = Vector2.new(0, 0)
ordersButton.Position = UDim2.fromOffset(12, 120)
ordersButton.Size = UDim2.fromOffset(84, 36)
ordersButton.BackgroundColor3 = PANEL
ordersButton.BackgroundTransparency = 0.2
ordersButton.Font = Enum.Font.GothamBold
ordersButton.TextSize = 14
ordersButton.TextColor3 = GOLD
ordersButton.Text = "ORDERS"
ordersButton.Parent = gui
corner(ordersButton)
local panel = Instance.new("Frame")
panel.Position = UDim2.fromOffset(12, 162)
panel.Size = UDim2.fromOffset(252, 208)
panel.BackgroundColor3 = PANEL
panel.BackgroundTransparency = 0.2
panel.Visible = false
panel.Parent = gui
corner(panel, 8)
local pickButtons: { TextButton } = {}
local function smallButton(text: string, x: number, y: number, w: number, fn: () -> ()): TextButton
	local b = Instance.new("TextButton")
	b.Position = UDim2.fromOffset(x, y)
	b.Size = UDim2.fromOffset(w, 40)
	b.BackgroundColor3 = Color3.fromRGB(50, 42, 32)
	b.Font = Enum.Font.GothamBold
	b.TextSize = 13
	b.TextColor3 = GOLD
	b.Text = text
	b.Parent = panel
	corner(b)
	b.Activated:Connect(fn)
	return b
end
for i = 1, 3 do
	pickButtons[i] = smallButton(ICON[i] .. " " .. Troops.FormationNames[i], 6 + (i - 1) * 82, 8, 76, function()
		toggle(i)
	end)
end
for j, name in { "Move", "Hold", "Charge", "Follow" } do
	smallButton(ORDER_LABEL[name], 6 + (j - 1) * 61, 62, 56, function()
		order(name)
	end)
end
for j, a in Troops.Arrangements do
	local row, col = math.floor((j - 1) / 4), (j - 1) % 4
	local b = smallButton(SHORT[a.id], 6 + col * 61, 112 + row * 46, 56, function()
		arrange(a.id)
	end)
	b.TextSize = 12
end
ordersButton.Activated:Connect(function()
	panel.Visible = not panel.Visible
end)

-- Formation markers -----------------------------------------------------------------
local markers: { [Instance]: { att: Attachment, board: BillboardGui, text: TextLabel } } = {}

local function marker(f: Instance)
	local m = markers[f]
	if m then
		return m
	end
	local att = Instance.new("Attachment")
	att.Parent = workspace.Terrain
	local board = Instance.new("BillboardGui")
	board.Size = UDim2.fromOffset(118, 30)
	board.StudsOffsetWorldSpace = Vector3.new(0, 9, 0)
	board.AlwaysOnTop = true
	board.Adornee = att
	board.Parent = gui
	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundColor3 = Color3.new(0, 0, 0)
	text.BackgroundTransparency = 0.35
	text.Font = Enum.Font.GothamBold
	text.TextSize = 15
	text.TextColor3 = Color3.new(1, 1, 1)
	text.Parent = board
	corner(text, 8)
	local s = Instance.new("UIStroke")
	s.Thickness = 2
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = text
	m = { att = att, board = board, text = text }
	markers[f] = m
	return m
end

local function clearMarkers()
	for _, m in markers do
		m.att:Destroy()
		m.board:Destroy()
	end
	table.clear(markers)
end

-- Begin / End -------------------------------------------------------------------------
Remote.OnClientEvent:Connect(function(kind: string, a: any)
	if kind == "Begin" and typeof(a) == "CFrame" then
		local char = player.Character
		if char then
			char:PivotTo(a)
		end
		selected = { true, true, true }
		say("Battle! Hold Ctrl to give orders (1-3 pick, F1 move, F2 hold, F3 charge, F4 follow, F5 arrangement)")
	elseif kind == "End" then
		clearMarkers()
		results.Visible = false
		panel.Visible = false
		shapeMenu.Visible = false
		local char = player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if char and hum and hum.Health > 0 then
			task.spawn(function()
				-- the server dismounts a mounted player first; wait for that to arrive before moving them
				local t0 = os.clock()
				while hum.SeatPart and os.clock() - t0 < 2 do
					task.wait()
				end
				if hum.SeatPart then
					hum.Sit = false
					task.wait(0.1)
				end
				if hum.Health > 0 and char.Parent then
					char:PivotTo(CFrame.new(0, 4, 12)) -- back to the training yard
				end
			end)
		end
	end
end)

-- Per frame -----------------------------------------------------------------------------
RunService.RenderStepped:Connect(function()
	local b = workspace:FindFirstChild("Battle")
	gui.Enabled = b ~= nil
	if not b then
		if next(markers) then
			clearMarkers()
		end
		return
	end
	local a, e = b:GetAttribute("CountA") or 0, b:GetAttribute("CountB") or 0
	local sa, sb = b:GetAttribute("StartA") or 1, b:GetAttribute("StartB") or 1
	local total = math.max(1, a + e)
	barA.Size = UDim2.fromScale(a / total, 1)
	countA.Text = ("%d / %d"):format(a, sa)
	countB.Text = ("%d / %d"):format(e, sb)
	toast.Visible = os.clock() < toastUntil

	local touch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
	ordersButton.Visible = touch or player:GetAttribute("ForceTouchControls") == true
	if not ordersButton.Visible then
		panel.Visible = false
	end
	for i, pb in pickButtons do
		pb.BackgroundColor3 = if selected[i] then Color3.fromRGB(86, 68, 40) else Color3.fromRGB(50, 42, 32)
	end

	-- markers while Ctrl is held or the orders panel is open
	local show = ctrlHeld() or panel.Visible
	if shapeMenu.Visible and not ctrlHeld() then
		shapeMenu.Visible = false -- the menu lives while Ctrl is held
	end
	local formations = b:FindFirstChild("Formations")
	if formations then
		for _, f in formations:GetChildren() do
			local count = f:GetAttribute("Count") or 0
			local m = marker(f)
			local side = f:GetAttribute("Side")
			local i = f:GetAttribute("Index") or 1
			m.board.Enabled = show and count > 0
			local center = f:GetAttribute("Center")
			if typeof(center) == "Vector3" then
				m.att.WorldPosition = center
			end
			local mine = side == "A"
			m.text.Text = (if mine then tostring(i) .. " " else "") .. ICON[i] .. " " .. count .. "  " .. (SHORT[f:GetAttribute("Arrangement") or "Line"] or "")
			m.text.BackgroundColor3 = Troops.Sides[side].color
			local stroke2 = m.text:FindFirstChildOfClass("UIStroke")
			if stroke2 then
				stroke2.Color = if mine and selected[i] then GOLD else Color3.new(0, 0, 0)
			end
		end
	end

	-- results
	local result = b:GetAttribute("Result") or ""
	if result ~= "" then
		results.Visible = true
		resultTitle.Text = if result == "Victory" then "VICTORY" else "DEFEAT"
		resultText.Text = ("Your army lost %d of %d.  The enemy lost %d of %d."):format(b:GetAttribute("LostA") or 0, sa, b:GetAttribute("LostB") or 0, sb)
	else
		results.Visible = false
	end
end)
