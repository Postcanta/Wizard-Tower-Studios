--[[
	Controls (client): the single input layer. Every game action is listed once in
	Actions below with its keyboard / mouse and gamepad bindings. Other modules listen
	by action name and never check keys themselves, so new actions (lean, prone,
	build, radio) get controller support by adding one row here.

	Built on ContextActionService: typing in chat or clicking a GUI button never
	reaches a game action, and Roblox's own movement / camera / jump stay untouched
	(left stick, right stick and A are not bound here).

	Controls.on(action, fn(begin: boolean, input: InputObject): boolean?)
		fn returns true when it used the input. Otherwise the input passes on to the
		next action bound to the same button, which is how one gamepad button does
		different jobs by situation (B: crouch on foot, leave a mounted gun, give up
		while downed).
	Controls.hint(action) -> "[F]" or "[B]", for the device the player last used.
	Controls.usingGamepad() -> boolean
	Controls.helpText() -> the controls list for the menu, for the current device.
	Controls.lookStick() -> Vector2, right stick with a dead zone (for code that
		drives a Scriptable camera itself, such as a mounted gun).
]]

local CAS = game:GetService("ContextActionService")
local UIS = game:GetService("UserInputService")

local K = Enum.KeyCode
local U = Enum.UserInputType

local Controls = {}

-- Gamepad layout (Xbox names; PlayStation is the same positions):
--   RT fire, LT aim, X reload, Y switch weapon, B crouch (hold: prone) / leave / give up,
--   LS click sprint (hold while aiming = hold breath), RB interact / revive,
--   D-pad up bipod, down check ammo, left fire mode, right launcher, View = deploy menu,
--   hold LB + left stick = lean.
-- Keyboard: Q / E lean (hold); F interacts (revive, man / leave a gun, give up).
-- World ProximityPrompts must use the same buttons as Interact (F / RB); the server
-- sets that on each prompt (Emplacements.init).
-- Not bound here on purpose: WASD / left stick and Space / A are read every frame by
-- Movement through Controls.moveVector() / Controls.jumpHeld() (it replaces Roblox's
-- PlayerModule movement so it can add inertia); mouse / right stick drive the camera.
local Actions = {
	Fire = { keys = { U.MouseButton1 }, pad = { K.ButtonR2 } },
	Aim = { keys = { U.MouseButton2 }, pad = { K.ButtonL2 } },
	Reload = { keys = { K.R }, pad = { K.ButtonX } },
	Primary = { keys = { K.One }, pad = {} },
	Secondary = { keys = { K.Two }, pad = {} },
	SwitchWeapon = { keys = {}, pad = { K.ButtonY } },
	FireMode = { keys = { K.X }, pad = { K.DPadLeft } },
	Bipod = { keys = { K.V }, pad = { K.DPadUp } },
	CheckAmmo = { keys = { K.T }, pad = { K.DPadDown } },
	Launcher = { keys = { K.G }, pad = { K.DPadRight } }, -- under-barrel launcher: fire, or reload when empty
	Sprint = { keys = { K.LeftShift }, pad = { K.ButtonL3 } },
	Crouch = { keys = { K.C, K.LeftControl }, pad = { K.ButtonB } }, -- pad: tap B (hold B = prone, in Movement)
	Prone = { keys = { K.Z }, pad = {} },
	Interact = { keys = { K.F }, pad = { K.ButtonR1 } },
	LeanLeft = { keys = { K.Q }, pad = {} },
	LeanRight = { keys = { K.E }, pad = {} },
	LeanMode = { keys = {}, pad = { K.ButtonL1 } }, -- held: the left stick leans instead of moving
	Leave = { keys = { K.F }, pad = { K.ButtonB } },
	GiveUp = { keys = { K.F }, pad = { K.ButtonB } },
	Map = { keys = { K.M }, pad = { K.ButtonSelect } },
	DebugView = { keys = { K.P }, pad = {} }, -- Studio only: third-person view of your own body (F-keys are Studio's)
}
Controls.Actions = Actions

local listeners = {} -- [action] = { fn, ... }

local KEY_NAMES = {
	MouseButton1 = "LMB", MouseButton2 = "RMB",
	LeftShift = "Shift", LeftControl = "Ctrl",
	One = "1", Two = "2",
	ButtonR2 = "RT", ButtonL2 = "LT", ButtonR1 = "RB", ButtonL1 = "LB",
	ButtonL3 = "LS", ButtonR3 = "RS",
	ButtonA = "A", ButtonB = "B", ButtonX = "X", ButtonY = "Y",
	DPadUp = "D-pad Up", DPadDown = "D-pad Down", DPadLeft = "D-pad Left", DPadRight = "D-pad Right",
	ButtonSelect = "View",
}

local function isGamepadType(t: Enum.UserInputType): boolean
	return t.Name:sub(1, 7) == "Gamepad"
end

function Controls.usingGamepad(): boolean
	return isGamepadType(UIS:GetLastInputType())
end

function Controls.hint(action: string): string
	local a = Actions[action]
	if not a then
		return "[?]"
	end
	local list = Controls.usingGamepad() and a.pad or a.keys
	local first = list[1] or a.keys[1] or a.pad[1]
	if not first then
		return "[?]"
	end
	return "[" .. (KEY_NAMES[first.Name] or first.Name) .. "]"
end

-- Rows for the controls list in the deployment menu: { actions, description }
local HELP = {
	{ { "Fire" }, "fire" },
	{ { "Aim" }, "aim down sights (hold)" },
	{ { "Sprint" }, "sprint  /  hold breath while aiming" },
	{ { "Crouch" }, "crouch" },
	{ { "Prone" }, "prone" },
	{ { "LeanLeft", "LeanRight", "LeanMode" }, "lean (hold)" },
	{ { "Reload" }, "reload" },
	{ { "FireMode" }, "fire mode" },
	{ { "Bipod" }, "bipod (over a wall, sandbags or the ground)" },
	{ { "CheckAmmo" }, "check ammunition" },
	{ { "Launcher" }, "under-barrel launcher (FE1112): fire / reload when empty" },
	{ { "Primary", "Secondary", "SwitchWeapon" }, "primary / side arm" },
	{ { "Interact" }, "revive (medics) / man a gun" },
	{ { "Leave", "GiveUp" }, "leave gun  /  give up when down" },
	{ { "Map" }, "deployment screen" },
}

function Controls.helpText(): string
	local pad = Controls.usingGamepad()
	local lines = {}
	for _, row in ipairs(HELP) do
		local names, seen = {}, {}
		for _, action in ipairs(row[1]) do
			local a = Actions[action]
			local k = a and (pad and a.pad or a.keys)[1]
			if k then
				local n = KEY_NAMES[k.Name] or k.Name
				if not seen[n] then
					seen[n] = true
					table.insert(names, n)
				end
			end
		end
		if #names > 0 then
			table.insert(lines, table.concat(names, " / ") .. "  " .. row[2])
		end
	end
	if pad then
		table.insert(lines, "hold B  prone")
		table.insert(lines, "hold LB + left stick  lean")
		table.insert(lines, "LS click toggles sprint")
	end
	return table.concat(lines, "\n")
end

local DEAD = 0.15
function Controls.lookStick(): Vector2
	for _, io in ipairs(UIS:GetGamepadState(U.Gamepad1)) do
		if io.KeyCode == K.Thumbstick2 then
			local v = Vector2.new(io.Position.X, io.Position.Y)
			local m = v.Magnitude
			if m < DEAD then
				return Vector2.zero
			end
			-- rescale past the dead zone, then square for fine control near centre
			local k = math.min(1, (m - DEAD) / (1 - DEAD))
			return v.Unit * k * k
		end
	end
	return Vector2.zero
end

-- left stick X with a dead zone (gamepad lean), -1..1
function Controls.moveStickX(): number
	for _, io in ipairs(UIS:GetGamepadState(U.Gamepad1)) do
		if io.KeyCode == K.Thumbstick1 then
			local x = io.Position.X
			if math.abs(x) < DEAD then
				return 0
			end
			return math.sign(x) * math.min(1, (math.abs(x) - DEAD) / (1 - DEAD))
		end
	end
	return 0
end

local function typing(): boolean
	return UIS:GetFocusedTextBox() ~= nil
end

-- Movement input: X = right, Y = forward, magnitude 0..1 (WASD or left stick).
function Controls.moveVector(): Vector2
	if typing() then
		return Vector2.zero
	end
	local x = (UIS:IsKeyDown(K.D) and 1 or 0) - (UIS:IsKeyDown(K.A) and 1 or 0)
	local y = (UIS:IsKeyDown(K.W) and 1 or 0) - (UIS:IsKeyDown(K.S) and 1 or 0)
	local v = Vector2.new(x, y)
	if v.Magnitude > 0 then
		return v.Unit
	end
	for _, io in ipairs(UIS:GetGamepadState(U.Gamepad1)) do
		if io.KeyCode == K.Thumbstick1 then
			local s = Vector2.new(io.Position.X, io.Position.Y)
			local m = s.Magnitude
			if m < DEAD then
				return Vector2.zero
			end
			return s.Unit * math.min(1, (m - DEAD) / (1 - DEAD))
		end
	end
	return Vector2.zero
end

-- Jump button held (Space / A)
function Controls.jumpHeld(): boolean
	if typing() then
		return false
	end
	if UIS:IsKeyDown(K.Space) then
		return true
	end
	return UIS:IsGamepadButtonDown(U.Gamepad1, K.ButtonA)
end

function Controls.on(action: string, fn: (boolean, InputObject) -> boolean?)
	assert(Actions[action], "Controls: unknown action " .. tostring(action))
	listeners[action] = listeners[action] or {}
	table.insert(listeners[action], fn)
end

local function dispatch(action: string, inputState: Enum.UserInputState, input: InputObject)
	if inputState ~= Enum.UserInputState.Begin and inputState ~= Enum.UserInputState.End then
		return Enum.ContextActionResult.Pass
	end
	local begin = inputState == Enum.UserInputState.Begin
	local used = false
	for _, fn in ipairs(listeners[action] or {}) do
		if fn(begin, input) then
			used = true
		end
	end
	-- releases always pass on, so every action sharing a button sees its release
	return (begin and used) and Enum.ContextActionResult.Sink or Enum.ContextActionResult.Pass
end

local started = false
function Controls.init()
	if started then
		return
	end
	started = true
	for name, a in pairs(Actions) do
		local inputs = {}
		for _, k in ipairs(a.keys) do
			table.insert(inputs, k)
		end
		for _, k in ipairs(a.pad) do
			table.insert(inputs, k)
		end
		if #inputs > 0 then
			CAS:BindActionAtPriority("Gunplay_" .. name, function(_, st, input)
				return dispatch(name, st, input)
			end, false, Enum.ContextActionPriority.High.Value, table.unpack(inputs))
		end
	end
end

return Controls
