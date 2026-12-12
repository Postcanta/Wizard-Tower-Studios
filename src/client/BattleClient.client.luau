--!strict
-- Combat client entry point (U10). Owner: U. Listens to the server's battle messages, keeps BattleState up to
-- date, draws it with BattleHud every frame, and sends the player's choices as requests. The server decides
-- everything; this only shows it. ArenaView and SpellEffects (A10) show the same battle in the 3D arena.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local ArenaView = require("./Presentation/ArenaView")
local BattleCamera = require("./Presentation/BattleCamera")
local BattleHud = require("./UI/BattleHud")
local BattleState = require("./UI/BattleState")
local CameraSetting = require("@game/ReplicatedStorage/Shared/Progression/CameraSetting")
local CircleView = require("./Presentation/CircleView")
local CombatTypes = require("@game/ReplicatedStorage/Shared/CombatTypes")
local GuideHud = require("./UI/GuideHud")
local GuideTips = require("./UI/GuideTips")
local ProgressTypes = require("@game/ReplicatedStorage/Shared/ProgressTypes")
local SpellEffects = require("./Presentation/SpellEffects")
local StatusFx = require("./Presentation/StatusFx")
local TapTargeting = require("./UI/TapTargeting")
local TelegraphFx = require("./Presentation/TelegraphFx")

local remotesFolder = ReplicatedStorage:WaitForChild("Remotes")
local function remote(name: string): RemoteEvent
	return remotesFolder:WaitForChild(name) :: RemoteEvent
end
local request = remote(CombatTypes.Remotes.Request)

local function now(): number
	return workspace:GetServerTimeNow()
end

-- P10d: no Reset Character in the Roblox menu (found in the external playtest: resetting mid-battle left the player
-- at the academy while the battle went on). SetCore waits until the core scripts have registered it.
task.spawn(function()
	local StarterGui = game:GetService("StarterGui")
	for _ = 1, 20 do
		if pcall(StarterGui.SetCore, StarterGui, "ResetButtonCallback", false) then
			return
		end
		task.wait(0.5)
	end
end)

local state = BattleState.new()
local arena = ArenaView.new() -- 3D side of the battle (A10)
local battleCamera = BattleCamera.new() -- P8e: the battle camera director
local circle = CircleView.new() -- P10h: the dueling circle on the arena floor
local progressRequest = remote(ProgressTypes.Remotes.Request)
local function send(message: CombatTypes.ClientRequest?)
	if message then
		request:FireServer(message)
	end
end

local hud = BattleHud.new(Players.LocalPlayer:WaitForChild("PlayerGui"), {
	onCard = function(cardId)
		send(BattleState.tapCard(state, cardId, now()))
	end,
	onHover = function(cardId) -- P8a
		BattleState.hoverCard(state, cardId)
	end,
	onHoldCard = function(cardId) -- P8f
		BattleState.holdCard(state, cardId)
	end,
	onLog = function() -- P8c
		BattleState.toggleLog(state)
	end,
	onCamera = function() -- P8e: step the setting now; the server saves it
		local mode = CameraSetting.next(battleCamera.mode)
		BattleCamera.setMode(battleCamera, mode)
		progressRequest:FireServer({ kind = "SetCamera", mode = mode })
	end,
	onHoverRow = function(participantId) -- P8b
		BattleState.hoverRow(state, participantId)
	end,
	onHoldRow = function(participantId) -- P8b
		BattleState.holdRow(state, participantId)
	end,
	onTarget = function(participantId)
		send(BattleState.tapTarget(state, participantId))
	end,
	onPass = function()
		send(BattleState.pass(state))
	end,
	onLeave = function()
		send(BattleState.leave(state))
	end,
	onRematch = function()
		send(BattleState.rematch(state))
	end,
})

-- U23: snapshots and hands that arrive while a round is still being shown wait in BattleState until it has been;
-- each round's effects play after the one before, and the HUD changes as each effect lands.
remote(CombatTypes.Remotes.Snapshot).OnClientEvent:Connect(function(snapshot)
	BattleState.applySnapshot(state, snapshot, now())
	ArenaView.sync(arena, state.snapshot, state.myId, state.closed)
end)
remote(CombatTypes.Remotes.PrivateHand).OnClientEvent:Connect(function(hand)
	BattleState.applyHand(state, hand, now())
	ArenaView.sync(arena, state.snapshot, state.myId, state.closed)
end)
remote(CombatTypes.Remotes.Presentation).OnClientEvent:Connect(function(batch)
	local reduce = SpellEffects.reduceMotion()
	state.reduceMotion = reduce
	local wait = BattleState.applyPresentation(state, batch, now())
	task.delay(wait, SpellEffects.play, arena, batch, reduce)
	BattleCamera.play(battleCamera, batch, now() + wait, reduce) -- P8e: the same plan and clock as the effects
	CircleView.play(circle, batch, now() + wait, reduce) -- P10h: casters' seals flare as they draw
end)
remote(CombatTypes.Remotes.Rejected).OnClientEvent:Connect(function(notice)
	BattleState.applyRejection(state, notice, now())
end)

-- Tap or click a figure in the arena to target it (U22), as well as its row in the panels. Only taps the HUD didn't
-- take, and only while a card that needs a target is selected.
local function tapArena(x: number, y: number)
	local camera = workspace.CurrentCamera
	if not camera or not state.selectedCardId then
		return
	end
	local points = {}
	for id in BattleState.validTargets(state) do
		local p = ArenaView.aimPoint(arena, id)
		if p then
			points[id] = { x = p.X, y = p.Y, z = p.Z }
		end
	end
	local ray = camera:ViewportPointToRay(x, y)
	local o, d = ray.Origin, ray.Direction
	local id = TapTargeting.pick({ x = o.X, y = o.Y, z = o.Z }, { x = d.X, y = d.Y, z = d.Z }, points)
	if id then
		send(BattleState.tapTarget(state, id))
	end
end
UserInputService.InputEnded:Connect(function(input: InputObject, processed: boolean)
	local kind = input.UserInputType
	if not processed and (kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch) then
		tapArena(input.Position.X, input.Position.Y)
	end
end)

-- P10c: battle tips (GuideTips picks one, GuideHud draws it). The player's guide state comes with their progress
-- updates; seen tips and "Skip tips" go back as progress requests.
local guide = GuideTips.new()
local guideHud = GuideHud.new(hud.root, {
	onGotIt = function()
		local id = GuideTips.dismiss(guide)
		if id then
			progressRequest:FireServer({ kind = "SeenTip", tipId = id })
		end
	end,
	onSkip = function()
		GuideTips.skip(guide)
		progressRequest:FireServer({ kind = "SkipGuide" })
	end,
})
remote(ProgressTypes.Remotes.Update).OnClientEvent:Connect(function(update)
	if type(update) == "table" and type(update.view) == "table" then
		GuideTips.applyView(guide, update.view.guide)
		BattleCamera.setMode(battleCamera, update.view.camera) -- P8e
	end
end)
progressRequest:FireServer({ kind = "Refresh" }) -- the guide state, in case the first update came before this listened
local function stepGuide(view: BattleState.View, shown: CombatTypes.BattleSnapshot?)
	local ctx = GuideTips.context(view, shown, BattleState.isPlaying(state))
	local tip, newly = GuideTips.step(guide, ctx)
	for _, id in newly do
		progressRequest:FireServer({ kind = "SeenTip", tipId = id })
	end
	local myRow
	for i, row in view.party do
		if row.isMe then
			myRow = i
		end
	end
	GuideHud.render(guideHud, tip, hud.layout, hud.root.AbsoluteSize, myRow)
end

-- P8e: the player's reduce motion setting, read once a second.
local reduceAt, reduced = -math.huge, false
local shownMode = ""
local function reduceMotion(t: number): boolean
	if t - reduceAt >= 1 then
		reduceAt, reduced = t, BattleCamera.reduceMotion()
	end
	return reduced
end

RunService.RenderStepped:Connect(function()
	local t = now()
	ArenaView.keepPlaced(arena, t) -- P10d: a character not on its dais yet (loading, respawned) is placed
	if BattleState.advance(state, t) then
		ArenaView.sync(arena, state.snapshot, state.myId, state.closed)
	end
	local shown = BattleState.shownSnapshot(state, t)
	ArenaView.showStatuses(arena, shown)
	StatusFx.sync(arena, shown, state.reduceMotion)
	-- A batch 7: enemy plans on the targets' daises. P10a: only while players plan; they fade as soon as a round
	-- starts playing (the screen still shows the planning snapshot until it has played).
	TelegraphFx.sync(arena, if BattleState.isPlaying(state) then nil else shown, state.reduceMotion)
	local view = BattleState.view(state, t)
	BattleHud.render(hud, view)
	stepGuide(view, shown) -- P10c
	-- P8e: the camera films what the screen shows, after the HUD has its layout for this frame.
	BattleCamera.sync(battleCamera, arena, state.snapshot)
	local selecting = state.selectedCardId ~= nil and not BattleState.isPlaying(state)
	CircleView.step(circle, { -- P10h: seals light for who stands on them; aimed-at ones pulse
		now = t,
		shown = shown,
		targets = if selecting then BattleState.validTargets(state) else nil,
		hover = state.holdRowId or state.hoverRowId,
		reduce = reduceMotion(t),
	})
	BattleCamera.step(battleCamera, arena, {
		now = t,
		shown = shown,
		playing = BattleState.isPlaying(state),
		selecting = selecting,
		targets = if selecting then BattleState.validTargets(state) else nil,
		hover = state.holdRowId or state.hoverRowId,
		layout = hud.layout,
		root = hud.root,
		reduce = reduceMotion(t),
	})
	if battleCamera.mode ~= shownMode then
		shownMode = battleCamera.mode
		BattleHud.setCameraMode(hud, battleCamera.mode)
	end
end)

print(`[ArcaneAcademy] client loaded, combat protocol v{CombatTypes.ProtocolVersion}`)
