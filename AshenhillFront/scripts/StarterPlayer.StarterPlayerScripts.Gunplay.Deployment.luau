--[[
	Deployment (client): the team / role / spawn screen.

	Tabs: TEAM SELECTION, ROLE LOADOUT, DEPLOY.
	  Squads column   - every squad on your team, join / leave / create, your squad's members
	  Roles column    - roles grouped by category with per-squad availability and locks
	  Loadout column  - primary and sidearm previews with weapon stats and description
	  Deploy tab      - role quick select, spawn select and a gridded map
	Spawns come from the server (Remotes.SpawnList): only the ones this player may
	use, updated live as rally points / HABs appear, vanish or get blocked.
	Opens on join and after death; the Map action (M / View) toggles it while alive.
	With a gamepad, the D-pad / left stick moves between buttons and A presses.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local RS = game:GetService("ReplicatedStorage")

local Gunplay = RS:WaitForChild("Gunplay")
local Config = require(Gunplay.Config)
local Weapons = require(Gunplay.Weapons)
local Kits = require(Gunplay.Kits)
local Ballistics = require(Gunplay.Ballistics)
local Remotes = Gunplay.Remotes

local State = require(script.Parent.State)
local Theme = require(script.Parent.Theme)
local Controls = require(script.Parent.Controls)

local player = Players.LocalPlayer
local C = Theme.Colors
local T = Theme

local Deployment = {}

local gui, rootFrame, content, tabButtons, factionLabel, roleLabel, squadBadge, actionButton, resumeButton
local activeTab = "Team"
local selectedSpawn = nil -- spawn id
local spawnEntries = {} -- from the server: { {Id, Name, Kind, Position, Blocked}, ... }
local pendingRender = false
local squadNameText = ""

local W, H = 1920, 1080

---------------------------------------------------------------- data helpers
local function myFaction(): string?
	return player:GetAttribute("Faction")
end

local function myRole(): string
	return player:GetAttribute("Role") or "Rifleman"
end

local function mySquadId(): number
	return player:GetAttribute("Squad") or 0
end

local function squadsOf(faction)
	return (State.Squads and faction and State.Squads[faction]) or {}
end

local function mySquad()
	local id = mySquadId()
	if id == 0 then
		return nil
	end
	for _, sq in ipairs(squadsOf(myFaction())) do
		if sq.Id == id then
			return sq
		end
	end
	return nil
end

local function kitFor(faction, id)
	return Kits.find(faction, id)
end

-- available, availability text, reason
local function roleStatus(kit)
	local sq = mySquad()
	local amLeader = player:GetAttribute("SquadLeader") == true
	local used = 0
	if sq then
		for _, m in ipairs(sq.Members) do
			if m.Role == kit.Id and m.UserId ~= player.UserId then
				used += 1
			end
		end
	end
	local text = kit.Limit and (sq and string.format("%d/%d", used, kit.Limit) or ("0/" .. kit.Limit)) or "∞"
	if Config.rolesUnlocked() then
		return true, text .. "  (test)", nil
	end
	if kit.LeaderOnly and not amLeader then
		return false, text, "Squad leader only"
	end
	if kit.RequiresSquad and not sq then
		return false, text, "Join a squad"
	end
	if kit.Limit and sq and used >= kit.Limit then
		return false, text, "Full"
	end
	return true, text, nil
end

-- the server already filtered and ordered the list for us
local function spawnsFor(_faction)
	return spawnEntries
end

local function spawnLabel(sp): string
	if sp.Kind == "Rally" then
		return "RALLY  " .. sp.Name
	elseif sp.Kind == "HAB" then
		return "HAB  " .. sp.Name
	end
	return sp.Name
end

-- keep the selection valid: drop it if that spawn is gone or blocked
local function fixSelection()
	local first = nil
	for _, sp in ipairs(spawnEntries) do
		if sp.Id == selectedSpawn and not sp.Blocked then
			return
		end
		if not first and not sp.Blocked then
			first = sp.Id
		end
	end
	selectedSpawn = first
end

local function gridRef(pos: Vector3): string
	local gp = workspace:FindFirstChild("Gunplay")
	local min = gp and gp:GetAttribute("MapMin") or Vector3.new(-800, 0, -800)
	local cell = 100 / Config.STUD_M
	local col = math.floor((pos.X - min.X) / cell)
	local row = math.floor((pos.Z - min.Z) / cell) + 1
	return string.char(65 + math.clamp(col, 0, 25)) .. row
end

---------------------------------------------------------------- widgets
local function clear(f)
	for _, c in ipairs(f:GetChildren()) do
		c:Destroy()
	end
end

local function column(x, w, h)
	return T.frame({ Position = UDim2.fromOffset(x, 0), Size = UDim2.fromOffset(w, h or 860), BackgroundTransparency = 1, Parent = content })
end

local function list(parent, y, h, pad)
	local s = T.make("ScrollingFrame", {
		Position = UDim2.fromOffset(0, y), Size = UDim2.new(1, 0, 0, h), BackgroundColor3 = C.Panel, BackgroundTransparency = 0.15,
		BorderSizePixel = 0, ScrollBarThickness = 4, ScrollBarImageColor3 = C.Accent, CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y, Parent = parent,
	})
	T.make("UIListLayout", { Padding = UDim.new(0, pad or 4), SortOrder = Enum.SortOrder.LayoutOrder, Parent = s })
	T.pad(s, 8)
	return s
end

local function numberBadge(parent, n, own)
	local b = T.frame({ Size = UDim2.fromOffset(30, 30), BackgroundColor3 = own and C.Good or C.Accent, Parent = parent })
	T.corner(b, 15)
	T.label({ Text = tostring(n), Font = T.Head, TextSize = 18, TextColor3 = C.Panel, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1), Parent = b })
	return b
end

local function weaponViewport(parent, weaponId, size)
	local vp = T.make("ViewportFrame", { Size = size, BackgroundTransparency = 1, Ambient = Color3.fromRGB(150, 145, 130), LightColor = Color3.fromRGB(255, 245, 225), LightDirection = Vector3.new(-1, -1, -0.6), Parent = parent })
	local src = Gunplay.WeaponModels:FindFirstChild(weaponId)
	if not src then
		return vp
	end
	local model = src:Clone()
	model:PivotTo(CFrame.new())
	model.Parent = vp
	local cf, ext = model:GetBoundingBox()
	local cam = Instance.new("Camera")
	cam.FieldOfView = 25
	local len = math.max(ext.Z, ext.Y * 2.2)
	local dist = (len / 2) / math.tan(math.rad(12.5)) * 1.08
	cam.CFrame = CFrame.lookAt(cf.Position + Vector3.new(dist, 0, 0), cf.Position)
	cam.Parent = vp
	vp.CurrentCamera = cam
	return vp
end

---------------------------------------------------------------- squads column (shared by role + deploy tabs)
local function buildSquads(col, compact)
	local faction = myFaction()
	T.header(col, "Squads").Size = UDim2.new(1, 0, 0, 34)
	local listH = compact and 760 or 690
	local s = list(col, 42, listH, 4)
	local mine = mySquadId()
	for i, sq in ipairs(squadsOf(faction)) do
		local own = sq.Id == mine
		local row = T.frame({ Size = UDim2.new(1, 0, 0, 44), BackgroundColor3 = own and C.RowHover or C.Row, LayoutOrder = i * 100, Parent = s })
		T.corner(row, 3)
		local nb = numberBadge(row, sq.Id, own)
		nb.Position = UDim2.fromOffset(8, 7)
		T.label({ Text = sq.Name .. "  <font color='#A09A86'>" .. sq.LeaderName .. "</font>", RichText = true, Font = T.BodyBold, TextSize = 19, Position = UDim2.fromOffset(48, 0), Size = UDim2.new(1, -170, 1, 0), TextTruncate = Enum.TextTruncate.AtEnd, Parent = row })
		local full = #sq.Members >= sq.Max
		T.label({ Text = (full and "FULL  " or "") .. #sq.Members .. "/" .. sq.Max, Font = T.Head, TextSize = 16, TextColor3 = C.TextDim, TextXAlignment = Enum.TextXAlignment.Right, Position = UDim2.new(1, -150, 0, 0), Size = UDim2.fromOffset(70, 44), Parent = row })
		if not own then
			local join = T.button({ Text = "JOIN", Size = UDim2.fromOffset(64, 30), Position = UDim2.new(1, -72, 0, 7), BackgroundColor3 = full and C.Locked or C.AccentDark, Parent = row })
			T.corner(join, 3)
			join.Activated:Connect(function()
				if not full then
					Remotes.SquadJoin:FireServer(sq.Id)
				end
			end)
		else
			-- members of my squad
			for j, m in ipairs(sq.Members) do
				local kit = kitFor(faction, m.Role)
				local mr = T.frame({ Size = UDim2.new(1, 0, 0, 32), BackgroundTransparency = 1, LayoutOrder = i * 100 + j, Parent = s })
				T.frame({ Size = UDim2.new(0, 2, 1, 0), Position = UDim2.fromOffset(22, 0), BackgroundColor3 = C.Good, Parent = mr })
				local bd = T.badge(mr, kit and kit.Badge or "?", m.Leader and C.Accent or C.AccentDark)
				bd.Position = UDim2.fromOffset(36, 4)
				T.label({ Text = m.Name .. (m.Leader and "  (leader)" or ""), TextSize = 18, TextColor3 = m.Alive and C.Text or C.TextDim, Position = UDim2.fromOffset(86, 0), Size = UDim2.new(1, -90, 1, 0), Parent = mr })
			end
		end
	end
	local un = State.Squads and State.Squads.Unassigned and faction and State.Squads.Unassigned[faction] or {}
	T.label({ Text = "UNASSIGNED: " .. #un, Font = T.Head, TextSize = 16, TextColor3 = C.TextDim, LayoutOrder = 100000, Size = UDim2.new(1, 0, 0, 26), Parent = s })

	if compact then
		return
	end
	-- create / leave
	local bar = T.frame({ Position = UDim2.fromOffset(0, 42 + listH + 10), Size = UDim2.new(1, 0, 0, 44), BackgroundTransparency = 1, Parent = col })
	if mine ~= 0 then
		local leave = T.button({ Text = "LEAVE SQUAD", Size = UDim2.fromOffset(170, 44), BackgroundColor3 = C.PanelLight, Parent = bar })
		T.corner(leave, 3)
		leave.Activated:Connect(function()
			Remotes.SquadLeave:FireServer()
		end)
		local sq = mySquad()
		T.label({ Text = sq and string.upper(sq.Name) or "", Font = T.Head, TextSize = 20, Position = UDim2.fromOffset(186, 0), Size = UDim2.new(1, -186, 1, 0), Parent = bar })
	else
		local box = T.make("TextBox", { PlaceholderText = "Squad name", Text = squadNameText, ClearTextOnFocus = false, Font = T.Body, TextSize = 19, TextColor3 = C.Text, PlaceholderColor3 = C.TextDim,
			BackgroundColor3 = C.Row, BorderSizePixel = 0, Size = UDim2.new(1, -150, 1, 0), TextXAlignment = Enum.TextXAlignment.Left, Parent = bar })
		T.corner(box, 3)
		T.pad(box, 8)
		box:GetPropertyChangedSignal("Text"):Connect(function()
			squadNameText = box.Text:sub(1, 20)
		end)
		local create = T.button({ Text = "CREATE SQUAD", Size = UDim2.fromOffset(140, 44), Position = UDim2.new(1, -140, 0, 0), BackgroundColor3 = C.AccentDark, Parent = bar })
		T.corner(create, 3)
		create.Activated:Connect(function()
			Remotes.SquadCreate:FireServer(squadNameText)
			squadNameText = ""
		end)
	end
end

---------------------------------------------------------------- tabs
local function renderTeam()
	local counts = { A = 0, B = 0 }
	local names = { A = {}, B = {} }
	for _, p in ipairs(Players:GetPlayers()) do
		local f = p:GetAttribute("Faction")
		if f and counts[f] then
			counts[f] += 1
			table.insert(names[f], p.DisplayName)
		end
	end
	local makers = { A = "Ardent Arms  ·  Halden Firearms", B = "Voss & Keller  ·  Imperial Ordnance  ·  IP Lauden" }
	for i, key in ipairs({ "A", "B" }) do
		local fac = Config.Factions[key]
		local card = T.frame({ Position = UDim2.fromOffset(150 + (i - 1) * 860, 40), Size = UDim2.fromOffset(760, 700), BackgroundTransparency = 0.1, Parent = content })
		T.corner(card, 4)
		T.stroke(card, myFaction() == key and C.Accent or C.AccentDark, myFaction() == key and 2 or 1)
		T.pad(card, 24)
		T.frame({ Size = UDim2.new(1, 0, 0, 6), BackgroundColor3 = fac.TeamColor.Color, Parent = card })
		T.label({ Text = string.upper(fac.Name), Font = T.Head, TextSize = 40, Position = UDim2.fromOffset(0, 18), Size = UDim2.new(1, 0, 0, 48), Parent = card })
		T.label({ Text = makers[key], TextSize = 20, TextColor3 = C.Accent, Position = UDim2.fromOffset(0, 66), Size = UDim2.new(1, 0, 0, 26), Parent = card })
		local arms = {}
		local seen = {}
		for _, kit in ipairs(Kits.Faction[key]) do
			for _, list in ipairs({ kit.Primaries, kit.Secondaries }) do
				for _, wid in ipairs(list) do
					if not seen[wid] then
						seen[wid] = true
						table.insert(arms, Weapons.get(wid).Name)
					end
				end
			end
		end
		T.label({ Text = "SMALL ARMS", Font = T.Head, TextSize = 18, TextColor3 = C.TextDim, Position = UDim2.fromOffset(0, 112), Size = UDim2.new(1, 0, 0, 22), Parent = card })
		T.label({ Text = table.concat(arms, "\n"), TextSize = 21, TextYAlignment = Enum.TextYAlignment.Top, Position = UDim2.fromOffset(0, 138), Size = UDim2.new(1, 0, 0, 170), Parent = card })
		T.label({ Text = "PLAYERS (" .. counts[key] .. ")", Font = T.Head, TextSize = 18, TextColor3 = C.TextDim, Position = UDim2.fromOffset(0, 330), Size = UDim2.new(1, 0, 0, 22), Parent = card })
		T.label({ Text = table.concat(names[key], "\n"), TextSize = 19, TextYAlignment = Enum.TextYAlignment.Top, Position = UDim2.fromOffset(0, 356), Size = UDim2.new(1, 0, 0, 200), TextTruncate = Enum.TextTruncate.AtEnd, Parent = card })
		local joined = myFaction() == key
		local b = T.button({ Text = joined and "JOINED" or "JOIN " .. string.upper(fac.Short), TextSize = 24, Size = UDim2.new(1, 0, 0, 56), Position = UDim2.new(0, 0, 1, -56), BackgroundColor3 = joined and C.Good or C.AccentDark, Parent = card })
		T.corner(b, 3)
		b.Activated:Connect(function()
			if not joined then
				Remotes.TeamSelect:FireServer(key)
			end
		end)
	end
end

local function renderRoles(col, compact)
	local faction = myFaction()
	if not faction then
		return
	end
	local y = 0
	for _, cat in ipairs(Kits.Categories) do
		local h = T.header(col, cat)
		h.Position = UDim2.fromOffset(0, y)
		T.label({ Text = "AVAILABILITY", Font = T.Head, TextSize = 16, TextColor3 = C.TextDim, TextXAlignment = Enum.TextXAlignment.Right, Size = UDim2.new(1, 0, 1, -3), Parent = h })
		y += 40
		for _, kit in ipairs(Kits.Faction[faction]) do
			if kit.Category == cat then
				local ok, avail, reason = roleStatus(kit)
				local selected = myRole() == kit.Id
				local row = T.button({ Text = "", Position = UDim2.fromOffset(0, y), Size = UDim2.new(1, 0, 0, 40),
					BackgroundColor3 = selected and C.AccentDark or (ok and C.Row or C.Locked), Parent = col })
				T.corner(row, 3)
				if selected then
					T.stroke(row, C.Accent, 2)
				end
				local bd = T.badge(row, kit.Badge, selected and C.Accent or C.PanelLight)
				bd.Position = UDim2.fromOffset(8, 8)
				T.label({ Text = string.upper(kit.Name), Font = T.Head, TextSize = 18, TextColor3 = ok and C.Text or C.TextDim, Position = UDim2.fromOffset(58, 0), Size = UDim2.new(1, -170, 1, 0), Parent = row })
				T.label({ Text = ok and avail or (reason or "") .. "  " .. avail, Font = T.Head, TextSize = 16, TextColor3 = ok and C.Text or C.TextDim, TextXAlignment = Enum.TextXAlignment.Right, Position = UDim2.new(1, -170, 0, 0), Size = UDim2.fromOffset(160, 40), Parent = row })
				row.Activated:Connect(function()
					if ok then
						Remotes.RoleSelect:FireServer(kit.Id)
					else
						State.emit("Notify", reason or "Unavailable")
					end
				end)
				y += 44
			end
		end
		y += 16
	end
end

local function statsText(w)
	local cal = Ballistics.Calibers[w.Caliber]
	local cap = tostring(w.MagSize) .. ((w.ChamberPlusOne and not w.OpenBolt) and "+1" or "")
	if w.Reload.Style == "Revolver" then
		cap = w.MagSize .. "-round cylinder"
	elseif w.Reload.Style == "Belt" then
		cap = w.MagSize .. "-round belt"
	end
	local rpm = math.floor(60 / w.Interval + 0.5)
	local modes = table.concat(w.Modes, ", ")
	return string.format(
		"<b>%s</b>\nMagazine: %s\nCaliber: %s\nRate of fire: %s\nFire mode: %s\nMuzzle velocity: %d m/s\nZeroing: %d m\n\n%s",
		w.Name, cap, w.Caliber, (w.Action == "Bolt" or w.Action == "Revolver") and ("~" .. rpm .. " RPM (manual)") or (rpm .. " RPM"),
		modes, cal.Velocity, w.ZeroM or 100, w.Desc or ""
	)
end

local function renderLoadout(col, kit)
	local faction = myFaction()
	T.header(col, "Loadout : " .. kit.Name)
	local choice = State.Loadout and State.Loadout.Choice and State.Loadout.Choice[kit.Id]
	local primary, secondary = Kits.weapons(kit, choice)
	local function weaponPanel(y, h, title, wid, count, slot, options)
		local p = T.frame({ Position = UDim2.fromOffset(0, y), Size = UDim2.new(1, 0, 0, h), BackgroundTransparency = 0.15, Parent = col })
		T.corner(p, 3)
		T.pad(p, 10)
		T.label({ Text = title, Font = T.Head, TextSize = 16, TextColor3 = C.TextDim, Size = UDim2.new(1, 0, 0, 18), Parent = p })
		-- weapon choice for this role: cycle through the allowed list
		if #options > 1 then
			local idx = table.find(options, wid) or 1
			local function pick(step)
				local n = (idx - 1 + step) % #options + 1
				Remotes.WeaponSelect:FireServer(kit.Id, slot, options[n])
			end
			local prev = T.button({ Text = "<", TextSize = 20, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -78, 0, 0), Size = UDim2.fromOffset(34, 30), BackgroundColor3 = C.AccentDark, Parent = p })
			T.corner(prev, 3)
			T.label({ Text = idx .. " / " .. #options, Font = T.Head, TextSize = 16, TextColor3 = C.TextDim, TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -38, 0, 0), Size = UDim2.fromOffset(40, 30), Parent = p })
			local nxt = T.button({ Text = ">", TextSize = 20, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 0), Size = UDim2.fromOffset(34, 30), BackgroundColor3 = C.AccentDark, Parent = p })
			T.corner(nxt, 3)
			prev.Activated:Connect(function()
				pick(-1)
			end)
			nxt.Activated:Connect(function()
				pick(1)
			end)
		end
		T.label({ Text = Weapons.get(wid).Name, Font = T.Head, TextSize = 18, Position = UDim2.fromOffset(0, 18), Size = UDim2.new(1, 0, 0, 22), Parent = p })
		weaponViewport(p, wid, UDim2.new(1, 0, 1, -44)).Position = UDim2.fromOffset(0, 42)
		T.label({ Text = count, Font = T.Head, TextSize = 18, TextColor3 = C.Accent, TextXAlignment = Enum.TextXAlignment.Right, AnchorPoint = Vector2.new(1, 1), Position = UDim2.fromScale(1, 1), Size = UDim2.fromOffset(120, 22), Parent = p })
	end
	local function spare(wid)
		local w = Weapons.get(wid)
		if w.Reload.Style == "Revolver" then
			return math.floor((w.SpareRounds or 24) * (kit.MagMult or 1) + 0.5) .. " rds"
		end
		return "x" .. (math.max(1, math.floor((w.SpareMags or 3) * (kit.MagMult or 1) + 0.5)) + 1)
	end
	weaponPanel(42, 240, "PRIMARY WEAPON", primary, spare(primary), "Primary", kit.Primaries)
	if secondary then
		weaponPanel(292, 170, "SIDE ARM", secondary, spare(secondary), "Secondary", kit.Secondaries)
	end
	local desc = T.frame({ Position = UDim2.fromOffset(0, 472), Size = UDim2.new(1, 0, 0, 388), BackgroundTransparency = 0.15, Parent = col })
	T.corner(desc, 3)
	T.pad(desc, 12)
	local s = T.make("ScrollingFrame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 3, AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(), Parent = desc })
	local text = statsText(Weapons.get(primary))
	if secondary then
		text ..= "\n\n" .. statsText(Weapons.get(secondary))
	end
	T.label({ Text = text, RichText = true, TextWrapped = true, TextSize = 18, TextYAlignment = Enum.TextYAlignment.Top, AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.new(1, -8, 0, 0), Parent = s })
end

local function renderRoleCard(col, kit)
	local card = T.frame({ Position = UDim2.fromOffset(0, 42), Size = UDim2.new(1, 0, 0, 300), BackgroundTransparency = 0.15, Parent = col })
	T.corner(card, 3)
	T.pad(card, 16)
	local bd = T.badge(card, kit.Badge, C.Accent)
	bd.Size = UDim2.fromOffset(70, 40)
	T.label({ Text = string.upper(kit.Name), Font = T.Head, TextSize = 30, Position = UDim2.fromOffset(84, 0), Size = UDim2.new(1, -84, 0, 40), TextWrapped = true, Parent = card })
	T.frame({ Position = UDim2.fromOffset(0, 52), Size = UDim2.new(1, 0, 0, 2), BackgroundColor3 = C.Good, Parent = card })
	T.label({ Text = kit.Blurb or "", TextSize = 19, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Position = UDim2.fromOffset(0, 64), Size = UDim2.new(1, 0, 1, -64), Parent = card })
	T.header(col, "Controls").Position = UDim2.fromOffset(0, 360)
	local help = T.frame({ Position = UDim2.fromOffset(0, 400), Size = UDim2.new(1, 0, 0, 460), BackgroundTransparency = 0.15, Parent = col })
	T.corner(help, 3)
	T.pad(help, 14)
	T.label({
		Text = Controls.helpText(),
		TextSize = 18, TextColor3 = C.TextDim, TextYAlignment = Enum.TextYAlignment.Top, Size = UDim2.fromScale(1, 1), Parent = help,
	})
end

local function renderRoleTab()
	local faction = myFaction()
	if not faction then
		T.label({ Text = "Pick a team first.", Font = T.Head, TextSize = 28, Position = UDim2.fromOffset(40, 40), Size = UDim2.fromOffset(600, 40), Parent = content })
		return
	end
	buildSquads(column(0, 470), false)
	renderRoles(column(500, 460), false)
	local kit = kitFor(faction, myRole()) or kitFor(faction, "Rifleman")
	renderLoadout(column(990, 460), kit)
	renderRoleCard(column(1480, 400), kit)
end

local function renderMap(col)
	T.header(col, "Map")
	local gp = workspace:FindFirstChild("Gunplay")
	local min = gp and gp:GetAttribute("MapMin") or Vector3.new(-800, 0, -800)
	local max = gp and gp:GetAttribute("MapMax") or Vector3.new(800, 0, 800)
	local size = max - min
	local box = 800
	local scale = box / math.max(size.X, size.Z)
	local map = T.frame({ Position = UDim2.fromOffset(0, 46), Size = UDim2.fromOffset(size.X * scale, size.Z * scale), BackgroundColor3 = Color3.fromRGB(78, 82, 60), ClipsDescendants = true, Parent = col })
	T.stroke(map, C.AccentDark, 2)
	local cell = 100 / Config.STUD_M
	for gx = 0, math.floor(size.X / cell) do
		T.frame({ Position = UDim2.fromOffset(gx * cell * scale, 0), Size = UDim2.new(0, 1, 1, 0), BackgroundColor3 = C.Panel, BackgroundTransparency = 0.6, Parent = map })
		T.label({ Text = string.char(65 + gx), Font = T.Head, TextSize = 14, TextColor3 = C.Text, Position = UDim2.fromOffset(gx * cell * scale + 4, 2), Size = UDim2.fromOffset(20, 16), Parent = map })
	end
	for gz = 0, math.floor(size.Z / cell) do
		T.frame({ Position = UDim2.fromOffset(0, gz * cell * scale), Size = UDim2.new(1, 0, 0, 1), BackgroundColor3 = C.Panel, BackgroundTransparency = 0.6, Parent = map })
		T.label({ Text = tostring(gz + 1), Font = T.Head, TextSize = 14, TextColor3 = C.Text, Position = UDim2.fromOffset(2, gz * cell * scale + 4), Size = UDim2.fromOffset(20, 16), Parent = map })
	end
	local function marker(pos: Vector3, color: Color3, text: string?, sizePx: number?, onClick)
		local p = Vector2.new((pos.X - min.X) * scale, (pos.Z - min.Z) * scale)
		local m = T.button({ Text = "", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(p.X, p.Y), Size = UDim2.fromOffset(sizePx or 14, sizePx or 14), BackgroundColor3 = color, Parent = map })
		T.corner(m, (sizePx or 14) // 2)
		T.stroke(m, C.Panel, 1)
		if text then
			T.label({ Text = text, Font = T.Head, TextSize = 15, TextStrokeTransparency = 0.4, Position = UDim2.fromOffset(p.X + 10, p.Y - 10), Size = UDim2.fromOffset(220, 20), Parent = map })
		end
		if onClick then
			m.Activated:Connect(onClick)
		end
	end
	local emps = gp and gp:FindFirstChild("Emplacements")
	if emps then
		for _, e in ipairs(emps:GetChildren()) do
			if e:IsA("Model") and e:FindFirstChild("Mount") then
				marker(e.Mount.Position, C.TextDim, Weapons.get(e:GetAttribute("WeaponId")).Name, 10)
			end
		end
	end
	local labels = gp and gp:FindFirstChild("MapLabels")
	if labels then
		for _, l in ipairs(labels:GetChildren()) do
			if l:IsA("BasePart") then
				marker(l.Position, C.PanelLight, l.Name, 8)
			end
		end
	end
	for _, sp in ipairs(spawnsFor(myFaction())) do
		local color = sp.Blocked and C.Locked or (selectedSpawn == sp.Id and C.Good or C.Accent)
		marker(sp.Position, color, spawnLabel(sp), sp.Kind == "Main" and 18 or 14, function()
			if not sp.Blocked then
				selectedSpawn = sp.Id
				Deployment.render()
			end
		end)
	end
	for _, p in ipairs(Players:GetPlayers()) do
		local r = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
		if r and p.Team == player.Team then
			marker(r.Position, p == player and Color3.fromRGB(255, 255, 255) or C.Good, nil, p == player and 10 or 8)
		end
	end
end

local function renderDeployTab()
	local faction = myFaction()
	if not faction then
		T.label({ Text = "Pick a team first.", Font = T.Head, TextSize = 28, Position = UDim2.fromOffset(40, 40), Size = UDim2.fromOffset(600, 40), Parent = content })
		return
	end
	buildSquads(column(0, 470), true)
	local mid = column(500, 460)
	T.header(mid, "Role Quick Select")
	local quick = T.frame({ Position = UDim2.fromOffset(0, 42), Size = UDim2.new(1, 0, 0, 170), BackgroundTransparency = 0.15, Parent = mid })
	T.corner(quick, 3)
	T.pad(quick, 10)
	for r, cat in ipairs(Kits.Categories) do
		local x = 0
		for _, kit in ipairs(Kits.Faction[faction]) do
			if kit.Category == cat then
				local ok, _, reason = roleStatus(kit)
				local selected = myRole() == kit.Id
				local b = T.button({ Text = kit.Badge, TextSize = 15, Position = UDim2.fromOffset(x, (r - 1) * 50), Size = UDim2.fromOffset(58, 42),
					BackgroundColor3 = selected and C.Accent or (ok and C.Row or C.Locked), TextColor3 = selected and C.Panel or C.Text, Parent = quick })
				T.corner(b, 3)
				b.Activated:Connect(function()
					if ok then
						Remotes.RoleSelect:FireServer(kit.Id)
					else
						State.emit("Notify", kit.Name .. ": " .. (reason or "unavailable"))
					end
				end)
				x += 64
			end
		end
	end
	T.header(mid, "Spawn Select").Position = UDim2.fromOffset(0, 230)
	local spawnList = T.frame({ Position = UDim2.fromOffset(0, 272), Size = UDim2.new(1, 0, 0, 200), BackgroundTransparency = 0.15, Parent = mid })
	T.corner(spawnList, 3)
	T.pad(spawnList, 8)
	T.make("UIListLayout", { Padding = UDim.new(0, 4), Parent = spawnList })
	local spawns = spawnsFor(faction)
	fixSelection()
	if #spawns == 0 then
		T.label({ Text = "  No spawn points available", TextColor3 = C.TextDim, Size = UDim2.new(1, 0, 0, 40), Parent = spawnList })
	end
	for _, sp in ipairs(spawns) do
		local sel = selectedSpawn == sp.Id
		local text = "  " .. string.upper(spawnLabel(sp)) .. "   (" .. gridRef(sp.Position) .. ")" .. (sp.Blocked and "   BLOCKED" or "")
		local b = T.button({ Text = text, TextXAlignment = Enum.TextXAlignment.Left, Size = UDim2.new(1, 0, 0, 40),
			BackgroundColor3 = sp.Blocked and C.Locked or (sel and C.AccentDark or C.Row), TextColor3 = sp.Blocked and C.TextDim or C.Text, Parent = spawnList })
		T.corner(b, 3)
		if sel then
			T.stroke(b, C.Accent, 2)
		end
		b.Activated:Connect(function()
			if sp.Blocked then
				State.emit("Notify", sp.Name .. " is blocked by enemies nearby")
				return
			end
			selectedSpawn = sp.Id
			Deployment.render()
		end)
	end
	local obj = T.frame({ Position = UDim2.fromOffset(0, 490), Size = UDim2.new(1, 0, 0, 160), BackgroundTransparency = 0.15, Parent = mid })
	T.corner(obj, 3)
	T.pad(obj, 14)
	T.label({ Text = "TRAINING GROUND\n\nZero your rifle on the range lanes (25-400 m), test penetration in the timber house, and man the emplacements. Friendly fire is on.",
		TextSize = 18, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Size = UDim2.fromScale(1, 1), Parent = obj })
	renderMap(column(990, 890))
end

function Deployment.render()
	if pendingRender then
		return
	end
	pendingRender = true
	task.defer(function()
		pendingRender = false
		if not gui or not gui.Enabled then
			return
		end
		clear(content)
		for name, b in pairs(tabButtons) do
			b.TextColor3 = name == activeTab and C.Text or C.TextDim
			b.Underline.Visible = name == activeTab
		end
		local faction = myFaction()
		factionLabel.Text = faction and string.upper(Config.Factions[faction].Name) or "NO TEAM"
		local kit = faction and (kitFor(faction, myRole()) or kitFor(faction, "Rifleman"))
		roleLabel.Text = kit and string.upper(kit.Name) or "-"
		local sq = mySquadId()
		squadBadge.Visible = sq ~= 0
		squadBadge.Label.Text = tostring(sq)
		if activeTab == "Team" then
			renderTeam()
		elseif activeTab == "Role" then
			renderRoleTab()
		else
			renderDeployTab()
		end
		Deployment.updateButtons()
		Deployment.focusGamepad()
	end)
end

-- Gamepad: keep a button selected while the menu is open. A re-render destroys
-- the old buttons, so re-select the main action button when selection is lost.
function Deployment.focusGamepad()
	if not gui or not gui.Enabled or not Controls.usingGamepad() then
		return
	end
	local sel = GuiService.SelectedObject
	if sel and sel:IsDescendantOf(gui) and sel.Visible then
		return
	end
	if actionButton and actionButton.Visible then
		GuiService.SelectedObject = actionButton
	else
		GuiService:Select(gui)
	end
end

function Deployment.updateButtons()
	if not actionButton then
		return
	end
	local alive = State.Alive
	resumeButton.Visible = alive
	if not myFaction() then
		actionButton.Text = "SELECT TEAM"
	elseif activeTab ~= "Deploy" then
		actionButton.Text = "SELECT SPAWN  ▶"
	else
		local wait = State.DiedAt and (Config.Health.RespawnDelay - (os.clock() - State.DiedAt)) or 0
		if not alive and wait > 0 then
			actionButton.Text = string.format("DEPLOY IN %d", math.ceil(wait))
		else
			actionButton.Text = alive and "REDEPLOY  ▶" or "DEPLOY  ▶"
		end
	end
end

local function setTab(name)
	activeTab = name
	Deployment.render()
end

function Deployment.open(tab)
	State.MenuOpen = true
	gui.Enabled = true
	if tab then
		activeTab = tab
	elseif not myFaction() then
		activeTab = "Team"
	end
	State.emit("MenuChanged", true)
	Deployment.render()
end

function Deployment.close()
	if not State.Alive then
		return
	end
	State.MenuOpen = false
	gui.Enabled = false
	local sel = GuiService.SelectedObject
	if sel and sel:IsDescendantOf(gui) then
		GuiService.SelectedObject = nil
	end
	State.emit("MenuChanged", false)
end

function Deployment.isOpen()
	return gui.Enabled
end

local function build()
	gui = T.make("ScreenGui", { Name = "Deployment", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 10, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Parent = player:WaitForChild("PlayerGui") })
	local bg = T.frame({ Name = "Backdrop", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(18, 19, 15), BackgroundTransparency = 0.25, Parent = gui })
	T.make("UIGradient", { Rotation = 90, Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.5, 0.25), NumberSequenceKeypoint.new(1, 0) }), Parent = bg })
	rootFrame = T.frame({ Name = "Root", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(W, H), BackgroundTransparency = 1, Parent = gui })
	local scale = T.make("UIScale", { Parent = rootFrame })
	local function rescale()
		local vp = workspace.CurrentCamera.ViewportSize
		scale.Scale = math.clamp(math.min(vp.X / W, vp.Y / H), 0.4, 1.5)
	end
	rescale()
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)

	-- top bar
	T.label({ Text = "DEPLOYMENT", Font = T.Head, TextSize = 46, Position = UDim2.fromOffset(48, 26), Size = UDim2.fromOffset(500, 56), Parent = rootFrame })
	factionLabel = T.label({ Text = "", Font = T.Head, TextSize = 36, TextXAlignment = Enum.TextXAlignment.Right, Position = UDim2.fromOffset(W - 760, 30), Size = UDim2.fromOffset(712, 50), Parent = rootFrame })
	tabButtons = {}
	for i, t in ipairs({ { "Team", "TEAM SELECTION" }, { "Role", "ROLE LOADOUT" }, { "Deploy", "DEPLOY" } }) do
		local b = T.button({ Text = t[2], TextSize = 22, BackgroundTransparency = 1, Position = UDim2.fromOffset(48 + (i - 1) * 230, 92), Size = UDim2.fromOffset(210, 40), Parent = rootFrame })
		T.frame({ Name = "Underline", Position = UDim2.new(0, 0, 1, -3), Size = UDim2.new(1, 0, 0, 3), BackgroundColor3 = C.Accent, Parent = b })
		b.Activated:Connect(function()
			setTab(t[1])
		end)
		tabButtons[t[1]] = b
	end
	T.frame({ Position = UDim2.fromOffset(0, 136), Size = UDim2.new(1, 0, 0, 1), BackgroundColor3 = C.AccentDark, Parent = rootFrame })
	content = T.frame({ Name = "Content", Position = UDim2.fromOffset(40, 150), Size = UDim2.fromOffset(W - 80, 860), BackgroundTransparency = 1, Parent = rootFrame })

	-- bottom bar
	local bottom = T.frame({ Position = UDim2.fromOffset(0, H - 62), Size = UDim2.new(1, 0, 0, 62), BackgroundColor3 = C.Panel, BackgroundTransparency = 0.1, Parent = rootFrame })
	T.frame({ Size = UDim2.new(1, 0, 0, 3), BackgroundColor3 = C.AccentDark, Parent = bottom })
	T.label({ Text = "CURRENT ROLE", Font = T.Head, TextSize = 22, Position = UDim2.fromOffset(32, 3), Size = UDim2.fromOffset(170, 59), Parent = bottom })
	T.frame({ Position = UDim2.fromOffset(206, 16), Size = UDim2.fromOffset(2, 34), BackgroundColor3 = C.TextDim, Parent = bottom })
	squadBadge = T.frame({ Position = UDim2.fromOffset(222, 18), Size = UDim2.fromOffset(28, 28), BackgroundColor3 = C.Good, Parent = bottom })
	T.corner(squadBadge, 14)
	T.label({ Name = "Label", Text = "", Font = T.Head, TextSize = 16, TextColor3 = C.Panel, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1), Parent = squadBadge })
	roleLabel = T.label({ Text = "", Font = T.Head, TextSize = 22, TextColor3 = C.Good, Position = UDim2.fromOffset(260, 3), Size = UDim2.fromOffset(500, 59), Parent = bottom })
	actionButton = T.button({ Text = "", TextSize = 24, Position = UDim2.new(1, -330, 0, 8), Size = UDim2.fromOffset(300, 48), BackgroundColor3 = C.Good, TextColor3 = C.Panel, Parent = bottom })
	T.corner(actionButton, 3)
	resumeButton = T.button({ Text = "RESUME", TextSize = 22, Position = UDim2.new(1, -560, 0, 8), Size = UDim2.fromOffset(210, 48), BackgroundColor3 = C.PanelLight, Parent = bottom })
	T.corner(resumeButton, 3)
	resumeButton.Activated:Connect(Deployment.close)
	actionButton.Activated:Connect(function()
		if not myFaction() then
			setTab("Team")
		elseif activeTab ~= "Deploy" then
			setTab("Deploy")
		else
			Remotes.Deploy:FireServer(selectedSpawn)
		end
	end)
end

function Deployment.init()
	build()
	Remotes.SquadState.OnClientEvent:Connect(function(snap)
		State.Squads = snap
		Deployment.render()
	end)
	Remotes.SpawnList.OnClientEvent:Connect(function(list)
		if typeof(list) ~= "table" then
			Remotes.SpawnList:FireServer() -- server says ours is stale: ask again
			return
		end
		spawnEntries = list
		State.Spawns = list
		fixSelection()
		Deployment.render()
	end)
	Remotes.SpawnList:FireServer()
	for _, attr in ipairs({ "Faction", "Role", "Squad", "SquadLeader" }) do
		player:GetAttributeChangedSignal(attr):Connect(function()
			if attr == "Faction" then
				selectedSpawn = nil
				if activeTab == "Team" and myFaction() then
					activeTab = "Role"
				end
			end
			Deployment.render()
		end)
	end
	Controls.on("Map", function(begin)
		if not begin then
			return false
		end
		if gui.Enabled then
			Deployment.close()
		elseif not State.Downed then
			Deployment.open("Role")
		else
			return false
		end
		return true
	end)
	-- switching between keyboard and controller: redraw the controls list, and
	-- select a button when a controller is picked up with the menu open
	local wasPad = Controls.usingGamepad()
	UIS.LastInputTypeChanged:Connect(function()
		local pad = Controls.usingGamepad()
		if pad ~= wasPad then
			wasPad = pad
			Deployment.render()
		end
		Deployment.focusGamepad()
	end)
	-- countdown text refresh
	task.spawn(function()
		while true do
			task.wait(0.25)
			if gui.Enabled then
				Deployment.updateButtons()
			end
		end
	end)
	Deployment.open("Team")
end

return Deployment
