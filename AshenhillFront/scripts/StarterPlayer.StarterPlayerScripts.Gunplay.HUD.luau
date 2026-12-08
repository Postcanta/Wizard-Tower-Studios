--[[
	HUD (client): in-game overlay.
	Ammo / fire mode / magazines, stamina and breath, stance and bipod, hip-fire dot,
	notifications, check-ammo estimate, suppression and damage effects, the downed
	screen (give up: hold the GiveUp action), and medic revives (hold Interact near a
	downed teammate). Key hints follow the device the player last used (Controls.hint).
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local RS = game:GetService("ReplicatedStorage")

local Gunplay = RS:WaitForChild("Gunplay")
local Config = require(Gunplay.Config)
local Weapons = require(Gunplay.Weapons)
local Remotes = Gunplay.Remotes

local State = require(script.Parent.State)
local Theme = require(script.Parent.Theme)
local WeaponController = require(script.Parent.WeaponController)
local EmplacementClient = require(script.Parent.EmplacementClient)
local Controls = require(script.Parent.Controls)

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera
local C = Theme.Colors

local HUD = {}

local gui, ammoPanel, weaponName, modeLabel, magBars, magCount, staminaBar, breathBar, stanceLabel
local hipDot, notifyLabel, centerLabel, downedFrame, downedTimer, giveUpBar, reviveFrame, reviveLabel, reviveBar
local damageVignette, giveUpLabel
local blur, cc

local lastAmmoKey = ""
local notifyUntil = 0
local centerUntil = 0
local damageFlash = 0
local giveUpHeld, giveUpStart = false, 0
local reviveHeld, reviveTarget, reviveStart = false, nil, 0

local function build()
	gui = Theme.make("ScreenGui", { Name = "GunplayHUD", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 5, Enabled = false, Parent = player:WaitForChild("PlayerGui") })

	-- ammo panel (bottom right)
	ammoPanel = Theme.frame({ Name = "Ammo", AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -24, 1, -24), Size = UDim2.fromOffset(260, 92), BackgroundTransparency = 0.25, Parent = gui })
	Theme.corner(ammoPanel, 3)
	Theme.stroke(ammoPanel)
	Theme.pad(ammoPanel, 10)
	weaponName = Theme.label({ Text = "", Font = Theme.Head, TextSize = 20, Size = UDim2.new(1, 0, 0, 24), Parent = ammoPanel })
	modeLabel = Theme.label({ Text = "", Font = Theme.Head, TextSize = 15, TextColor3 = C.Accent, Size = UDim2.new(1, 0, 0, 18), Position = UDim2.fromOffset(0, 24), Parent = ammoPanel })
	magBars = Theme.frame({ Name = "Bars", BackgroundTransparency = 1, Size = UDim2.new(1, -60, 0, 18), Position = UDim2.fromOffset(0, 48), Parent = ammoPanel })
	Theme.make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 3), Parent = magBars })
	magCount = Theme.label({ Text = "", Font = Theme.Head, TextSize = 22, TextXAlignment = Enum.TextXAlignment.Right, Size = UDim2.new(0, 60, 0, 22), Position = UDim2.new(1, -60, 0, 46), Parent = ammoPanel })

	-- stamina / breath (bottom left)
	local left = Theme.frame({ Name = "Status", AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 24, 1, -24), Size = UDim2.fromOffset(230, 62), BackgroundTransparency = 0.25, Parent = gui })
	Theme.corner(left, 3)
	Theme.stroke(left)
	Theme.pad(left, 10)
	stanceLabel = Theme.label({ Text = "STANDING", Font = Theme.Head, TextSize = 15, TextColor3 = C.TextDim, Size = UDim2.new(1, 0, 0, 18), Parent = left })
	local sBack = Theme.frame({ Size = UDim2.new(1, 0, 0, 6), Position = UDim2.fromOffset(0, 24), BackgroundColor3 = C.Row, Parent = left })
	staminaBar = Theme.frame({ Size = UDim2.fromScale(1, 1), BackgroundColor3 = C.Good, Parent = sBack })
	local bBack = Theme.frame({ Size = UDim2.new(1, 0, 0, 4), Position = UDim2.fromOffset(0, 34), BackgroundColor3 = C.Row, Parent = left })
	breathBar = Theme.frame({ Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(150, 170, 190), Parent = bBack })

	-- hip-fire dot
	hipDot = Theme.frame({ Name = "HipDot", AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(4, 4), BackgroundColor3 = C.Text, BackgroundTransparency = 0.45, Parent = gui })
	Theme.corner(hipDot, 2)

	notifyLabel = Theme.label({ Name = "Notify", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 70), Size = UDim2.fromOffset(600, 30), Font = Theme.Head, TextSize = 22, TextXAlignment = Enum.TextXAlignment.Center, TextStrokeTransparency = 0.5, TextTransparency = 1, Parent = gui })
	centerLabel = Theme.label({ Name = "Center", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.62, 0), Size = UDim2.fromOffset(500, 28), Font = Theme.Head, TextSize = 20, TextXAlignment = Enum.TextXAlignment.Center, TextStrokeTransparency = 0.5, TextTransparency = 1, Parent = gui })

	damageVignette = Theme.make("ImageLabel", { Name = "Damage", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Image = "rbxasset://textures/ui/TopBar/WhiteOverlayAsset.png", ImageColor3 = Color3.fromRGB(140, 0, 0), ImageTransparency = 1, Parent = gui })

	-- downed screen
	downedFrame = Theme.frame({ Name = "Downed", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(40, 0, 0), BackgroundTransparency = 0.55, Visible = false, Parent = gui })
	Theme.label({ Text = "INCAPACITATED", Font = Theme.Head, TextSize = 44, TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.4), Size = UDim2.fromOffset(600, 50), Parent = downedFrame })
	downedTimer = Theme.label({ Text = "", Font = Theme.Head, TextSize = 24, TextColor3 = C.Accent, TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.47), Size = UDim2.fromOffset(600, 30), Parent = downedFrame })
	giveUpLabel = Theme.label({ Text = "Wait for a medic, or hold [F] to give up", TextSize = 20, TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.53), Size = UDim2.fromOffset(600, 26), Parent = downedFrame })
	local gBack = Theme.frame({ AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.57), Size = UDim2.fromOffset(240, 6), BackgroundColor3 = C.Row, Parent = downedFrame })
	giveUpBar = Theme.frame({ Size = UDim2.fromScale(0, 1), BackgroundColor3 = C.Bad, Parent = gBack })

	-- revive prompt
	reviveFrame = Theme.frame({ Name = "Revive", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.68), Size = UDim2.fromOffset(300, 44), BackgroundTransparency = 0.25, Visible = false, Parent = gui })
	Theme.corner(reviveFrame, 3)
	reviveLabel = Theme.label({ Text = "", Font = Theme.Head, TextSize = 18, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, 0, 0, 30), Parent = reviveFrame })
	local rBack = Theme.frame({ Position = UDim2.new(0, 10, 1, -10), Size = UDim2.new(1, -20, 0, 5), BackgroundColor3 = C.Row, Parent = reviveFrame })
	reviveBar = Theme.frame({ Size = UDim2.fromScale(0, 1), BackgroundColor3 = C.Good, Parent = rBack })

	-- local post effects for suppression
	blur = Instance.new("BlurEffect")
	blur.Name = "GunplaySuppression"
	blur.Size = 0
	blur.Parent = Lighting
	cc = Instance.new("ColorCorrectionEffect")
	cc.Name = "GunplaySuppression"
	cc.Parent = Lighting
end

function HUD.notify(text: string, seconds: number?)
	notifyLabel.Text = text
	notifyUntil = os.clock() + (seconds or 3)
end

function HUD.center(text: string, seconds: number?)
	centerLabel.Text = text
	centerUntil = os.clock() + (seconds or 2)
end

local function magEstimate(loaded: number, size: number): string
	local f = loaded / math.max(size, 1)
	if loaded <= 0 then
		return "Empty"
	elseif f >= 0.95 then
		return "Full"
	elseif f >= 0.65 then
		return "Heavy"
	elseif f >= 0.35 then
		return "About half"
	elseif f >= 0.12 then
		return "Light"
	end
	return "Nearly empty"
end

local function refreshAmmo()
	local loaded, size, spare, spareText, name, mode
	if State.Mounted then
		local w = Weapons.get(State.Mounted:GetAttribute("WeaponId"))
		name = w.Name
		mode = EmplacementClient.busy() and "RELOADING" or ("MOUNTED  -  " .. Controls.hint("Leave") .. " LEAVE")
		loaded = EmplacementClient.loaded() or 0
		size = w.MagSize
		spareText = ""
	else
		local cur = WeaponController.current()
		local ws = WeaponController.ammo()
		if not cur or not ws then
			ammoPanel.Visible = false
			return
		end
		local w = cur.W
		name = w.Name
		mode = WeaponController.modeName() .. (State.Bipod and "   BIPOD" or "")
		if ws.GL then
			-- under-barrel launcher: loaded or empty, and spare shells
			mode ..= string.format("   %s %s  +%d", Controls.hint("Launcher"), ws.GL.Loaded > 0 and "8GA READY" or "8GA EMPTY", ws.GL.Spare)
		end
		loaded = ws.Loaded
		size = w.MagSize
		if w.Reload.Style == "Revolver" then
			spareText = tostring(ws.Rounds)
		else
			spare = #ws.Mags
			spareText = "x" .. spare
		end
	end
	ammoPanel.Visible = true
	local key = table.concat({ name, mode, loaded, size, spareText }, "|")
	if key == lastAmmoKey then
		return
	end
	lastAmmoKey = key
	weaponName.Text = string.upper(name)
	modeLabel.Text = mode
	magCount.Text = spareText
	-- magazine: exact pips for small mags, otherwise a fill bar
	for _, c in ipairs(magBars:GetChildren()) do
		if c:IsA("Frame") then
			c:Destroy()
		end
	end
	if Config.ExactAmmoCount or size <= 10 then
		local pw = math.clamp(math.floor(170 / size) - 3, 4, 14)
		for i = 1, math.min(size + 1, 40) do
			if i <= size or loaded > size then
				Theme.frame({ Size = UDim2.fromOffset(pw, 16), BackgroundColor3 = i <= loaded and C.Accent or C.Row, LayoutOrder = i, Parent = magBars })
			end
		end
	else
		local back = Theme.frame({ Size = UDim2.fromOffset(170, 16), BackgroundColor3 = C.Row, Parent = magBars })
		-- quantise so the bar is an estimate, not a counter
		local f = math.floor((loaded / size) * 8 + 0.5) / 8
		Theme.frame({ Size = UDim2.fromScale(math.clamp(f, 0, 1), 1), BackgroundColor3 = C.Accent, Parent = back })
	end
end

local function closestDownedTeammate(): Model?
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not root then
		return nil
	end
	local best, bestD = nil, Config.Health.ReviveRange
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= player and p.Team == player.Team and p.Character and p.Character:GetAttribute("Downed") then
			local r = p.Character:FindFirstChild("HumanoidRootPart")
			if r then
				local d = (r.Position - root.Position).Magnitude
				if d < bestD then
					best, bestD = p.Character, d
				end
			end
		end
	end
	return best
end

local function update(dt: number)
	local now = os.clock()
	gui.Enabled = not State.MenuOpen and State.Alive
	if not gui.Enabled then
		blur.Size = 0
		cc.Saturation = 0
		return
	end
	refreshAmmo()

	-- stamina / breath / stance
	staminaBar.Size = UDim2.fromScale(State.Stamina / Config.Stamina.Max, 1)
	staminaBar.BackgroundColor3 = State.Stamina < 25 and C.Bad or C.Good
	breathBar.Size = UDim2.fromScale(State.Breath, 1)
	local stance = State.Prone and "PRONE" or (State.Crouching and "CROUCHED" or "STANDING")
	if os.clock() < (State.StanceBusyUntil or 0) then
		stance ..= "  ..."
	end
	if State.Sprinting then
		stance = "SPRINTING"
	elseif State.HoldingBreath then
		stance = stance .. "  -  HOLDING BREATH"
	end
	stanceLabel.Text = stance

	-- hip dot where the barrel points
	local aim = WeaponController.AimAlpha or 0
	local dotWorld = nil
	if Config.HipFireDot and State.Mounted then
		-- mounted gun, not on the sights: mark where the bullet line goes
		if EmplacementClient.AimAlpha < 0.5 and EmplacementClient.ShotOrigin then
			dotWorld = EmplacementClient.ShotOrigin + EmplacementClient.BarrelDir * 300
		end
	elseif Config.HipFireDot and WeaponController.current() and aim < 0.5 and not State.Sprinting then
		dotWorld = camera.CFrame.Position + WeaponController.BarrelDir * 200
	end
	if dotWorld then
		local sp, onScreen = camera:WorldToViewportPoint(dotWorld)
		hipDot.Visible = onScreen
		hipDot.Position = UDim2.fromOffset(sp.X, sp.Y)
	else
		hipDot.Visible = false
	end

	-- notifications
	notifyLabel.TextTransparency = now < notifyUntil and 0 or math.clamp((now - notifyUntil) / 0.5, 0, 1)
	centerLabel.TextTransparency = (now < centerUntil) and 0 or 1

	-- suppression + damage
	State.Suppression = math.max(0, State.Suppression - Config.Suppression.Decay * dt)
	local s = State.Suppression
	blur.Size = s * 10 + damageFlash * 6
	cc.Saturation = -0.75 * s
	cc.Contrast = 0.15 * s
	cc.Brightness = -0.06 * s
	damageFlash = math.max(0, damageFlash - dt * 1.8)
	damageVignette.ImageTransparency = 1 - damageFlash * 0.55

	-- downed
	downedFrame.Visible = State.Downed
	if State.Downed then
		giveUpLabel.Text = "Wait for a medic, or hold " .. Controls.hint("GiveUp") .. " to give up"
		local at = player.Character and player.Character:GetAttribute("BleedOutAt")
		local left = at and math.max(0, at - os.time()) or 0
		local being = player.Character and player.Character:GetAttribute("BeingRevived")
		downedTimer.Text = being and "A medic is treating you..." or string.format("Bleeding out in %d s", left)
		if giveUpHeld then
			local k = (now - giveUpStart) / 2
			giveUpBar.Size = UDim2.fromScale(math.clamp(k, 0, 1), 1)
			if k >= 1 then
				giveUpHeld = false
				Remotes.GiveUp:FireServer()
			end
		else
			giveUpBar.Size = UDim2.fromScale(0, 1)
		end
	end

	-- medic revive
	local isMedic = State.Loadout and State.Loadout.Medic
	local target = (not State.Downed and (isMedic or not Config.Health.ReviveRequiresMedic)) and closestDownedTeammate() or nil
	if reviveHeld and reviveTarget ~= target then
		reviveHeld = false
		Remotes.ReviveCancel:FireServer()
	end
	reviveFrame.Visible = target ~= nil
	if target then
		local p = Players:GetPlayerFromCharacter(target)
		reviveLabel.Text = reviveHeld and ("Treating " .. (p and p.DisplayName or "") .. "...") or ("Hold " .. Controls.hint("Interact") .. " to revive " .. (p and p.DisplayName or ""))
		reviveBar.Size = UDim2.fromScale(reviveHeld and math.clamp((now - reviveStart) / Config.Health.ReviveTime, 0, 1) or 0, 1)
	end
end

function HUD.init()
	build()
	State.on("Notify", function(text)
		HUD.notify(text)
	end)
	Remotes.Notify.OnClientEvent:Connect(function(text)
		if text == "Kill" or text == "Incapacitated" then
			if Config.HitMarkers then
				HUD.center(text, 1.5)
			end
			return
		end
		HUD.notify(text, 4)
	end)
	Remotes.Damaged.OnClientEvent:Connect(function(damage)
		damageFlash = math.clamp(damageFlash + damage / 60, 0, 1)
	end)
	State.on("CheckAmmo", function()
		local cur = WeaponController.current()
		local ws = WeaponController.ammo()
		if cur and ws then
			local text = "Magazine: " .. magEstimate(ws.Loaded, cur.W.MagSize)
			if cur.W.Reload.Style == "Revolver" then
				text = string.format("Cylinder: %d of %d   Loose rounds: %d", ws.Loaded, cur.W.MagSize, ws.Rounds)
			else
				text ..= string.format("   Spare: %d", #ws.Mags)
			end
			HUD.center(text, 2.5)
		end
	end)
	State.on("BipodChanged", function()
		HUD.center(State.Bipod and "Bipod deployed" or "Bipod stowed", 1.2)
	end)
	Controls.on("GiveUp", function(begin)
		if not begin then
			giveUpHeld = false
			return false
		end
		if not State.Downed then
			return false
		end
		giveUpHeld = true
		giveUpStart = os.clock()
		return true
	end)
	Controls.on("Interact", function(begin)
		if not begin then
			if reviveHeld then
				reviveHeld = false
				Remotes.ReviveCancel:FireServer()
			end
			return false
		end
		if State.Downed or State.MenuOpen then
			return false
		end
		local t = closestDownedTeammate()
		local isMedic = State.Loadout and State.Loadout.Medic
		if t and (isMedic or not Config.Health.ReviveRequiresMedic) then
			reviveHeld = true
			reviveTarget = t
			reviveStart = os.clock()
			Remotes.ReviveStart:FireServer(t)
			return true
		end
		return false -- nothing to revive: let world prompts have the button
	end)
	RunService.RenderStepped:Connect(update)
end

return HUD
