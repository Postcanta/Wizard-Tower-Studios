--[[
	Gunplay client entry point: starts the client modules and handles the
	spawn / death / menu / mount / downed transitions between them.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local RS = game:GetService("ReplicatedStorage")

local Gunplay = RS:WaitForChild("Gunplay")
local Remotes = Gunplay:WaitForChild("Remotes")

local folder = script.Parent
local State = require(folder.State)
local Controls = require(folder.Controls)
local Movement = require(folder.Movement)
local WeaponController = require(folder.WeaponController)
local ThirdPerson = require(folder.ThirdPerson)
local EmplacementClient = require(folder.EmplacementClient)
local HUD = require(folder.HUD)
local Deployment = require(folder.Deployment)
local BodyPose = require(folder.BodyPose)

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

Controls.init()
Movement.init()
WeaponController.init()
ThirdPerson.init()
EmplacementClient.init()
HUD.init()
Deployment.init()
BodyPose.init()

-- Studio only: P toggles a third-person view of your own body (poses, lean,
-- held rifle) so stances can be reviewed without a second player.
if RunService:IsStudio() then
	Controls.on("DebugView", function(begin)
		if not begin then
			return false
		end
		State.DebugView = not State.DebugView
		if State.Alive and not State.MenuOpen then
			Movement.setFirstPerson(true)
		end
		State.emit("Notify", State.DebugView and "Debug view: third person (P to return)" or "First person")
		return true
	end)
end

local function canHoldWeapon(): boolean
	return State.Alive and not State.MenuOpen and not State.Mounted and not State.Downed
end

local function equipIfReady()
	if canHoldWeapon() and not WeaponController.current() and State.Loadout then
		WeaponController.equip(State.Loadout.Equipped or 1)
	end
end

local function menuCamera()
	local gp = workspace:FindFirstChild("Gunplay")
	local cam = gp and gp:FindFirstChild("MenuCamera")
	if cam and cam:IsA("BasePart") then
		camera.CameraType = Enum.CameraType.Scriptable
		camera.CFrame = cam.CFrame
		camera.FieldOfView = 70
	end
end

Remotes.Loadout.OnClientEvent:Connect(function(snap)
	State.Loadout = snap
	WeaponController.applyLoadout(snap)
	Deployment.render()
	equipIfReady()
end)

State.on("MenuChanged", function(open)
	if open then
		WeaponController.holster()
		Movement.setFirstPerson(false)
		if not State.Alive then
			menuCamera()
		end
	else
		if State.Alive then
			camera.CameraType = Enum.CameraType.Custom
			Movement.setFirstPerson(true)
		end
		equipIfReady()
	end
end)

State.on("Mounted", function(on)
	if on then
		WeaponController.holster()
	else
		equipIfReady()
	end
end)

State.on("DownedChanged", function(downed)
	if downed then
		WeaponController.holster()
		if State.MenuOpen then
			Deployment.close()
		end
	else
		equipIfReady()
	end
end)

local function onCharacter(char: Model)
	local hum = char:WaitForChild("Humanoid") :: Humanoid
	State.Alive = true
	State.Downed = false
	State.Suppression = 0
	camera.CameraType = Enum.CameraType.Custom
	camera.CameraSubject = hum
	Movement.onSpawn(char)
	Deployment.close()
	Movement.setFirstPerson(true)
	WeaponController.onSpawn()
	equipIfReady()
	hum.Died:Connect(function()
		State.Alive = false
		State.Downed = false
		State.DiedAt = os.clock()
		WeaponController.onDeath()
		EmplacementClient.forceExit()
		task.delay(2.5, function()
			if not State.Alive then
				Deployment.open("Deploy")
			end
		end)
	end)
end

player.CharacterAdded:Connect(onCharacter)
player.CharacterRemoving:Connect(function()
	State.Alive = false
	WeaponController.onDeath()
	EmplacementClient.forceExit()
	if State.MenuOpen then
		task.defer(menuCamera)
	end
end)
if player.Character then
	task.spawn(onCharacter, player.Character)
end
menuCamera()

-- Self-repair: if anything outside these scripts leaves the camera frozen
-- (Scriptable) or unlocked while we're alive on foot, put it back.
RunService:BindToRenderStep("GunplayCameraGuard", Enum.RenderPriority.Camera.Value - 1, function()
	if not State.Alive or State.MenuOpen or State.Mounted then
		return
	end
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum then
		return
	end
	if camera.CameraType ~= Enum.CameraType.Custom then
		camera.CameraType = Enum.CameraType.Custom
	end
	if camera.CameraSubject ~= hum then
		camera.CameraSubject = hum
	end
	local wantMode = State.DebugView and Enum.CameraMode.Classic or Enum.CameraMode.LockFirstPerson
	if player.CameraMode ~= wantMode then
		Movement.setFirstPerson(true)
	end
end)
