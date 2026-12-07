--!strict
-- Combat client entry point (U10). Owner: U. Listens to the server's battle messages, keeps BattleState up to
-- date, draws it with BattleHud every frame, and sends the player's choices as requests. The server decides
-- everything; this only shows it. ArenaView and SpellEffects (A10) show the same battle in the 3D arena.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ArenaView = require("./Presentation/ArenaView")
local BattleHud = require("./UI/BattleHud")
local BattleState = require("./UI/BattleState")
local CombatTypes = require("@game/ReplicatedStorage/Shared/CombatTypes")
local SpellEffects = require("./Presentation/SpellEffects")

local remotesFolder = ReplicatedStorage:WaitForChild("Remotes")
local function remote(name: string): RemoteEvent
	return remotesFolder:WaitForChild(name) :: RemoteEvent
end
local request = remote(CombatTypes.Remotes.Request)

local function now(): number
	return workspace:GetServerTimeNow()
end

local state = BattleState.new()
local arena = ArenaView.new() -- 3D side of the battle (A10)
local function send(message: CombatTypes.ClientRequest?)
	if message then
		request:FireServer(message)
	end
end

local hud = BattleHud.new(Players.LocalPlayer:WaitForChild("PlayerGui"), {
	onCard = function(cardId)
		send(BattleState.tapCard(state, cardId, now()))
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

remote(CombatTypes.Remotes.Snapshot).OnClientEvent:Connect(function(snapshot)
	BattleState.applySnapshot(state, snapshot)
	ArenaView.sync(arena, state.snapshot, state.myId, state.closed)
end)
remote(CombatTypes.Remotes.PrivateHand).OnClientEvent:Connect(function(hand)
	BattleState.applyHand(state, hand)
	ArenaView.sync(arena, state.snapshot, state.myId, state.closed)
end)
remote(CombatTypes.Remotes.Presentation).OnClientEvent:Connect(function(batch)
	BattleState.applyPresentation(state, batch)
	SpellEffects.play(arena, batch)
end)
remote(CombatTypes.Remotes.Rejected).OnClientEvent:Connect(function(notice)
	BattleState.applyRejection(state, notice, now())
end)

RunService.RenderStepped:Connect(function()
	BattleHud.render(hud, BattleState.view(state, now()))
end)

print(`[ArcaneAcademy] client loaded, combat protocol v{CombatTypes.ProtocolVersion}`)
