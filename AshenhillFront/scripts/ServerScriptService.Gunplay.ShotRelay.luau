--[[
	ShotRelay (server): tells other players about a shot, each only as much as they
	need (tiers in ShotNet). Full effects go out at once on Remotes.ShotFx; distant
	reports are queued and sent once per server frame per listener on
	Remotes.ShotReport as { {shooter, weaponId, origin}, ... }.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local RS = game:GetService("ReplicatedStorage")

local Gunplay = RS:WaitForChild("Gunplay")
local Config = require(Gunplay.Config)
local Weapons = require(Gunplay.Weapons)
local ShotNet = require(Gunplay.ShotNet)
local Remotes = Gunplay.Remotes

local ShotRelay = {}

local pending = {} -- [Player] = { {shooter, weaponId, origin}, ... }

local function listenerPos(p: Player): Vector3?
	local c = p.Character
	local head = c and c:FindFirstChild("Head")
	local hum = c and c:FindFirstChildOfClass("Humanoid")
	if head and hum and hum.Health > 0 then
		return head.Position
	end
	return nil -- dead / on the deploy screen: no effects
end

function ShotRelay.shot(shooter: Player, weaponId: string, origin: Vector3, dir: Vector3, shotId: number)
	local w = Weapons.get(weaponId)
	if not w then
		return
	end
	local full, report, none = 0, 0, 0
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= shooter then
			local pos = listenerPos(p)
			local tier = pos and ShotNet.tier(w, shotId, origin, dir, pos)
			if tier == "full" then
				full += 1
				Remotes.ShotFx:FireClient(p, shooter, weaponId, origin, dir, shotId)
			elseif tier == "report" then
				report += 1
				local q = pending[p]
				if not q then
					q = {}
					pending[p] = q
				end
				table.insert(q, { shooter, weaponId, origin })
			else
				none += 1
			end
		end
	end
	if Config.DebugShots then
		print(string.format("[Gunplay] shot %s %s #%d: full %d, report %d, nothing %d", shooter.Name, weaponId, shotId, full, report, none))
	end
end

local function flush()
	if next(pending) == nil then
		return
	end
	local batch = pending
	pending = {}
	local max = ShotNet.MAX_REPORTS_PER_PACKET
	for p, q in pairs(batch) do
		if p.Parent then
			for i = 1, #q, max do
				Remotes.ShotReport:FireClient(p, table.move(q, i, math.min(i + max - 1, #q), 1, {}))
			end
		end
	end
end

function ShotRelay.init()
	RunService.Heartbeat:Connect(flush)
end

return ShotRelay
