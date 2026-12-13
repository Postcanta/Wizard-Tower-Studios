--!strict
-- Progress client entry point (U20). Owner: U. Listens for the player's progress (ProgressTypes.Update), keeps
-- ProgressState up to date, draws it with ProgressScreens, and sends the player's choices as requests. The
-- server decides everything; this only shows it.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ProgressScreens = require("./UI/ProgressScreens")
local QuestNavigation = require("./Presentation/QuestNavigation")
local ProgressState = require("./UI/ProgressState")
local ProgressTypes = require("@game/ReplicatedStorage/Shared/ProgressTypes")

local remotesFolder = ReplicatedStorage:WaitForChild("Remotes")
local request = remotesFolder:WaitForChild(ProgressTypes.Remotes.Request) :: RemoteEvent
local updates = remotesFolder:WaitForChild(ProgressTypes.Remotes.Update) :: RemoteEvent

local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
local state = ProgressState.new()
local screens = ProgressScreens.new(playerGui, state, {
	onSend = function(message)
		request:FireServer(message)
	end,
	onChanged = function() end, -- ProgressState bumps its version; render picks it up next frame
})

updates.OnClientEvent:Connect(function(update)
	ProgressState.applyUpdate(state, update, os.clock())
end)
-- The first update may have been sent before this script connected: ask for the current view.
request:FireServer({ kind = "Refresh" })

-- The battle HUD (U10) owns the screen during a battle.
local function inBattle(): boolean
	local hud = playerGui:FindFirstChild("ArcaneBattleHud")
	return hud ~= nil and hud:IsA("ScreenGui") and hud.Enabled
end

-- P10l: the quest arrow, toward the followed quest's objective (hidden in battle).
local navigation = QuestNavigation.new()
local last = os.clock()

local stepped = RunService.RenderStepped:Connect(function()
	local now = os.clock()
	local battle = inBattle()
	ProgressScreens.render(screens, now, battle)
	QuestNavigation.step(navigation, {
		entry = ProgressState.tracked(state),
		enabled = state.view ~= nil and ProgressState.questArrowOn(state),
		inBattle = battle,
	}, now, math.min(now - last, 0.1))
	last = now
end)
script.Destroying:Connect(function()
	stepped:Disconnect()
	QuestNavigation.destroy(navigation)
end)
