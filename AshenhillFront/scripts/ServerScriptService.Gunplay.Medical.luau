--[[
	Medical (server): damage, incapacitation (downed), bleed-out, revive, give up.
	Character attributes: Downed (bool), BleedOutAt (server os.time seconds, for UI)
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local RS = game:GetService("ReplicatedStorage")

local Gunplay = RS:WaitForChild("Gunplay")
local Config = require(Gunplay.Config)
local Remotes = Gunplay.Remotes

local Medical = {}
Medical.Loadout = nil -- set by Main
Medical.Targets = nil -- set by Main

local bleeding = {} -- [Model] = deadline (os.clock)
local reviving = {} -- [Player] = { Target = Model, EndsAt = number }

local function notify(player: Player?, text: string)
	if player then
		Remotes.Notify:FireClient(player, text)
	end
end

function Medical.isDowned(model: Model): boolean
	return model:GetAttribute("Downed") == true
end

function Medical.kill(model: Model)
	local hum = model:FindFirstChildOfClass("Humanoid")
	bleeding[model] = nil
	model:SetAttribute("Downed", false)
	if hum then
		hum.Health = 0
	end
end

function Medical.down(model: Model, hum: Humanoid)
	hum.Health = 1
	model:SetAttribute("Downed", true)
	model:SetAttribute("BleedOutAt", os.time() + Config.Health.BleedOutTime)
	bleeding[model] = os.clock() + Config.Health.BleedOutTime
	hum.WalkSpeed = 0
	hum.JumpHeight = 0
	local player = Players:GetPlayerFromCharacter(model)
	if player then
		local st = Medical.Loadout.get(player)
		if st.Mounted then
			Medical.Emplacements.leave(player)
		end
		notify(player, "You are incapacitated. A medic can revive you.")
	end
end

-- info = { Attacker = Player?, Zone = string, Dir = Vector3, Weapon = string, Distance = number }
function Medical.applyDamage(model: Model, hum: Humanoid, damage: number, info)
	if hum.Health <= 0 then
		return
	end
	if model:GetAttribute("Target") then
		Medical.Targets.hit(model, damage, info)
		return
	end
	local victim = Players:GetPlayerFromCharacter(model)
	if victim then
		Remotes.Damaged:FireClient(victim, damage, info.Dir, info.Zone)
	end
	if Medical.isDowned(model) then
		Medical.kill(model)
		return
	end
	local newHealth = hum.Health - damage
	if newHealth > 0.5 then
		hum.Health = newHealth
		return
	end
	local instant = damage >= Config.Health.OverkillDamage
		or (Config.Health.HeadshotSkipsDowned and info.Zone == "Head")
	if instant then
		Medical.kill(model)
	else
		Medical.down(model, hum)
	end
	if info.Attacker then
		notify(info.Attacker, instant and "Kill" or "Incapacitated")
	end
end

function Medical.revive(model: Model, medic: Player?)
	local hum = model:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then
		return
	end
	bleeding[model] = nil
	model:SetAttribute("Downed", false)
	model:SetAttribute("BleedOutAt", nil)
	hum.Health = Config.Health.ReviveHealth
	hum.WalkSpeed = Config.Movement.Walk
	hum.JumpHeight = 7.2
	local player = Players:GetPlayerFromCharacter(model)
	notify(player, medic and ("Revived by " .. medic.DisplayName) or "Revived")
end

local function cancelRevive(player: Player)
	local r = reviving[player]
	if r then
		reviving[player] = nil
		if r.Target and r.Target.Parent then
			r.Target:SetAttribute("BeingRevived", nil)
		end
	end
end

local function canRevive(player: Player, target: Model): boolean
	local char = player.Character
	if not char or not target or not target.Parent then
		return false
	end
	local hum = char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 or Medical.isDowned(char) then
		return false
	end
	if not Medical.isDowned(target) then
		return false
	end
	local tPlayer = Players:GetPlayerFromCharacter(target)
	if tPlayer and tPlayer.Team ~= player.Team then
		return false
	end
	local st = Medical.Loadout.get(player)
	if Config.Health.ReviveRequiresMedic and not (st.Kit and st.Kit.Medic) then
		return false
	end
	local a = char:FindFirstChild("HumanoidRootPart")
	local b = target:FindFirstChild("HumanoidRootPart")
	if not a or not b then
		return false
	end
	return (a.Position - b.Position).Magnitude <= Config.Health.ReviveRange
end

function Medical.init()
	Remotes.ReviveStart.OnServerEvent:Connect(function(player, target)
		if typeof(target) ~= "Instance" or not target:IsA("Model") then
			return
		end
		if not canRevive(player, target) then
			return
		end
		cancelRevive(player)
		reviving[player] = { Target = target, EndsAt = os.clock() + Config.Health.ReviveTime }
		target:SetAttribute("BeingRevived", true)
	end)
	Remotes.ReviveCancel.OnServerEvent:Connect(cancelRevive)
	Remotes.GiveUp.OnServerEvent:Connect(function(player)
		local char = player.Character
		if char and Medical.isDowned(char) then
			Medical.kill(char)
		end
	end)
	Players.PlayerRemoving:Connect(cancelRevive)

	RunService.Heartbeat:Connect(function()
		local now = os.clock()
		for model, deadline in pairs(bleeding) do
			if not model.Parent then
				bleeding[model] = nil
			elseif now >= deadline and not model:GetAttribute("BeingRevived") then
				Medical.kill(model)
			end
		end
		for player, r in pairs(reviving) do
			if not canRevive(player, r.Target) then
				cancelRevive(player)
			elseif now >= r.EndsAt then
				local target = r.Target
				cancelRevive(player)
				Medical.revive(target, player)
			end
		end
	end)
end

return Medical
