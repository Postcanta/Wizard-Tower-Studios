--[[
	Targets (server): range dummies in workspace.Gunplay.Targets.
	Each dummy is an anchored R15 rig with a Humanoid and attributes:
	  Target = true, HP (number), MoveAxis (Vector3, optional), MoveDist, MoveSpeed (studs/s)
	Dummies keep Humanoid.Health untouched and track their own HP so they never break apart.
	A hit shows zone / damage / range above the dummy; at 0 HP it drops and resets.
]]

local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("Gunplay").Config)

local Targets = {}

local home = {} -- [Model] = CFrame
local downUntil = {} -- [Model] = os.clock()
local RESET = 3

local function feedback(model: Model, text: string, color: Color3)
	local head = model:FindFirstChild("Head")
	if not head then
		return
	end
	local gui = head:FindFirstChild("HitInfo")
	if not gui then
		gui = Instance.new("BillboardGui")
		gui.Name = "HitInfo"
		gui.Size = UDim2.fromOffset(220, 46)
		gui.StudsOffset = Vector3.new(0, 2.6, 0)
		gui.AlwaysOnTop = true
		gui.MaxDistance = 2000
		local label = Instance.new("TextLabel")
		label.Name = "Text"
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundTransparency = 1
		label.Font = Enum.Font.GothamBold
		label.TextScaled = true
		label.TextStrokeTransparency = 0.4
		label.Parent = gui
		gui.Parent = head
	end
	gui.Text.Text = text
	gui.Text.TextColor3 = color
end

local function pose(model: Model)
	local base = home[model]
	if not base then
		return base
	end
	local axis = model:GetAttribute("MoveAxis")
	if typeof(axis) == "Vector3" and axis.Magnitude > 0 then
		local dist = model:GetAttribute("MoveDist") or 10
		local speed = model:GetAttribute("MoveSpeed") or 8
		-- triangle wave so speed is constant between turns
		local period = (dist * 4) / speed
		local ph = (os.clock() % period) / period
		local tri = (ph < 0.5) and (ph * 4 - 1) or (3 - ph * 4)
		base = base + axis.Unit * (tri * dist)
	end
	return base
end

function Targets.hit(model: Model, damage: number, info)
	if downUntil[model] then
		return
	end
	local hp = (model:GetAttribute("HP") or 100) - damage
	model:SetAttribute("HP", hp)
	local metres = math.floor((info.Distance or 0) * Config.STUD_M + 0.5)
	local text = string.format("%s  -%d  @%dm", info.Zone or "?", math.floor(damage + 0.5), metres)
	if hp <= 0 then
		downUntil[model] = os.clock() + RESET
		feedback(model, text .. "  DOWN", Color3.fromRGB(255, 90, 80))
	else
		feedback(model, text, Color3.fromRGB(255, 230, 120))
	end
end

function Targets.init()
	local gp = workspace:WaitForChild("Gunplay")
	local folder = gp:WaitForChild("Targets")
	local function add(model)
		if model:IsA("Model") and model:GetAttribute("Target") then
			home[model] = model:GetPivot()
			model:SetAttribute("HP", 100)
			local hum = model:FindFirstChildOfClass("Humanoid")
			if hum then
				hum.BreakJointsOnDeath = false
				hum.MaxHealth = 100
				hum.Health = 100
			end
		end
	end
	for _, m in ipairs(folder:GetChildren()) do
		add(m)
	end
	folder.ChildAdded:Connect(add)
	folder.ChildRemoved:Connect(function(m)
		home[m] = nil
		downUntil[m] = nil
	end)

	RunService.Heartbeat:Connect(function()
		local now = os.clock()
		for model in pairs(home) do
			local cf = pose(model)
			local du = downUntil[model]
			if du then
				if now >= du then
					downUntil[model] = nil
					model:SetAttribute("HP", 100)
				else
					-- tip over backwards around the feet
					local a = math.clamp((RESET - (du - now)) / 0.35, 0, 1)
					local feet = cf * CFrame.new(0, -2.9, 0)
					cf = feet * CFrame.Angles(-math.rad(85) * a, 0, 0) * CFrame.new(0, 2.9, 0)
				end
			end
			if cf then
				model:PivotTo(cf)
			end
		end
	end)
end

return Targets
