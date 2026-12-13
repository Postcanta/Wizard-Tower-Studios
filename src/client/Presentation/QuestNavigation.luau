--!strict
-- P10l: QuestNavigationController. Owner: U. Leads the player to their followed quest's objective with the quest
-- arrow (QuestArrow), using QuestNav's rules. Client-side and visual only: the server still decides every step.
--
-- Each frame: find the objective (the live NPC if it is streamed in, else QuestNav's registered anchors), decide
-- between pointing straight at it (in clear sight and near) or along a PathfindingService route (computed in the
-- background, never more often than QuestNav.Rules.RepathMin), then float the arrow ahead of the character on the
-- ground (raycast, so it rides stairs and slopes) and turn it smoothly. Hidden in battle, while dead, with no
-- followed quest, or with the arrow setting off; a short pulse when the objective is reached.

local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local PathfindingService = game:GetService("PathfindingService")
local Players = game:GetService("Players")

local ProgressTypes = require("@game/ReplicatedStorage/Shared/ProgressTypes")
local QuestArrow = require("./QuestArrow")
local QuestNav = require("@game/ReplicatedStorage/Shared/Progression/QuestNav")

type Vec = QuestNav.Vec
type Target = QuestNav.Target

local QuestNavigation = {}

QuestNavigation.Ahead = 5 -- studs in front of the character's root, toward where the arrow points
QuestNavigation.Hover = 1.5 -- studs above the floor under it
QuestNavigation.TurnRate = 9 -- how fast it turns toward a new heading (per second)
QuestNavigation.FollowRate = 14 -- how fast it follows the character (per second)

export type Controller = {
	arrow: QuestArrow.Arrow?,
	route: QuestNav.RouteState,
	computing: number, -- route request in flight (its token), 0 when none
	token: number,
	path: Path?,
	blockedConnection: RBXScriptConnection?,
	yaw: number?, -- current heading (radians)
	pitch: number,
	position: Vector3?, -- current smoothed position
	reachedTarget: Target?, -- the objective last reached (hidden until the player leaves it)
	noRoute: boolean, -- the last route request found no path
	destroyed: boolean,
}

export type Inputs = {
	entry: QuestNav.Entry?, -- the followed quest (nil: hide)
	enabled: boolean, -- the arrow setting
	inBattle: boolean,
}

local function vec(v: Vector3): Vec
	return { x = v.X, y = v.Y, z = v.Z }
end

local function v3(p: Vec): Vector3
	return Vector3.new(p.x, p.y, p.z)
end

local function reduceMotion(): boolean
	local ok, reduced = pcall(function()
		return (GuiService :: any).ReducedMotionEnabled
	end)
	return ok and reduced == true
end

function QuestNavigation.new(): Controller
	return {
		arrow = nil,
		route = { target = nil, goal = nil, madeAt = -math.huge, waypoints = {}, index = 1, blocked = false },
		computing = 0,
		token = 0,
		path = nil,
		blockedConnection = nil,
		yaw = nil,
		pitch = 0,
		position = nil,
		reachedTarget = nil,
		noRoute = false,
		destroyed = false,
	}
end

-- The NPC's live position when their prompt is streamed in (they may move), else nil (QuestNav uses the anchor).
local function liveNpc(id: string): Vec?
	for _, prompt in CollectionService:GetTagged(ProgressTypes.World.NpcTag) do
		if prompt:GetAttribute(ProgressTypes.World.NpcAttribute) == id then
			local holder = prompt.Parent
			if holder and holder:IsA("BasePart") then
				return vec(holder.Position)
			end
		end
	end
	return nil
end

local function ignoreList(character: Model, c: Controller): { Instance }
	local list: { Instance } = { character }
	if c.arrow then
		table.insert(list, c.arrow.model)
	end
	return list
end

-- Whether nothing solid stands between the character and the goal.
local function clearSight(from: Vector3, goal: Vector3, ignore: { Instance }): boolean
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.RespectCanCollide = true
	params.IgnoreWater = true
	local hit = workspace:Raycast(from, goal - from, params)
	return hit == nil or (hit.Position - goal).Magnitude < 3
end

-- The floor under a point (nil if none within reach).
local function floorUnder(point: Vector3, ignore: { Instance }): Vector3?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.RespectCanCollide = true
	params.IgnoreWater = false
	local hit = workspace:Raycast(point + Vector3.new(0, 4, 0), Vector3.new(0, -14, 0), params)
	return if hit then hit.Position else nil
end

local function clearRoute(c: Controller)
	if c.blockedConnection then
		c.blockedConnection:Disconnect()
		c.blockedConnection = nil
	end
	c.path = nil
end

-- Asks PathfindingService for a route in the background; the newest request wins.
local function requestRoute(c: Controller, target: Target, from: Vector3, goal: Vec, now: number)
	c.token += 1
	local token = c.token
	c.computing = token
	c.route.target = target
	c.route.madeAt = now
	task.spawn(function()
		local path = PathfindingService:CreatePath({
			AgentRadius = 2,
			AgentHeight = 5,
			AgentCanJump = true,
			AgentCanClimb = false,
			WaypointSpacing = 6,
			Costs = { Water = 20 },
		})
		local ok = pcall(function()
			path:ComputeAsync(from, v3(goal))
		end)
		if c.destroyed or c.token ~= token then
			return
		end
		c.computing = 0
		clearRoute(c)
		local waypoints: { Vec } = {}
		if ok and path.Status == Enum.PathStatus.Success then
			for _, w in path:GetWaypoints() do
				table.insert(waypoints, vec(w.Position))
			end
			c.path = path
			c.blockedConnection = path.Blocked:Connect(function(index: number)
				if c.token == token and index >= c.route.index then
					c.route.blocked = true
				end
			end)
		end
		c.noRoute = #waypoints == 0
		c.route.goal = goal
		c.route.waypoints = waypoints
		c.route.index = 1
		c.route.blocked = false
	end)
end

local function angleLerp(a: number, b: number, t: number): number
	local d = (b - a + math.pi) % (2 * math.pi) - math.pi
	return a + d * t
end

local function hide(c: Controller, now: number, dt: number)
	local arrow = c.arrow
	if arrow then
		QuestArrow.render(arrow, {
			visible = false,
			pivot = arrow.model:GetPivot(),
			ground = nil,
			glow = 0,
			ready = false,
			text = "",
			note = "",
			reduce = reduceMotion(), -- a reach pulse still plays out while hidden
		}, now, dt)
	end
end

-- Call every frame.
function QuestNavigation.step(c: Controller, inputs: Inputs, now: number, dt: number)
	if c.destroyed then
		return
	end
	local entry = inputs.entry
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local alive = root ~= nil and root:IsA("BasePart") and humanoid ~= nil and humanoid.Health > 0
	if not entry or not inputs.enabled or not alive then
		hide(c, now, dt)
		return
	end
	if inputs.inBattle then
		-- Hide at once (no fade) and forget the route: the battle moves the character.
		if c.arrow then
			c.arrow.shown = 0
			c.arrow.pulse = nil
		end
		hide(c, now, dt)
		c.position = nil
		c.route.madeAt = -math.huge
		c.route.waypoints = {}
		return
	end
	local rootPart = root :: BasePart
	local target = entry.target
	local here = vec(rootPart.Position)
	local live = if target.kind == "Npc" then liveNpc(target.id) else nil
	local goal = QuestNav.goal(target, here, live)
	if not goal then
		hide(c, now, dt) -- never point at an unknown place
		return
	end
	if not c.arrow then
		c.arrow = QuestArrow.new(workspace)
	end
	local arrow = c.arrow :: QuestArrow.Arrow
	local reduce = reduceMotion()

	-- Reached: pulse once, then stay hidden until the objective changes or the player walks away.
	if c.reachedTarget and not QuestNav.sameTarget(c.reachedTarget, target) then
		c.reachedTarget = nil
	end
	if c.reachedTarget then
		if QuestNav.rearmed(target, here, goal) then
			c.reachedTarget = nil
		else
			hide(c, now, dt)
			return
		end
	elseif QuestNav.reached(target, here, goal) then
		c.reachedTarget = target
		QuestArrow.pulse(arrow, now)
	end

	-- Straight at it when near and in clear sight; else along a route (asked for in the background).
	local goal3 = v3(goal)
	local ignore = ignoreList(character :: Model, c)
	local straight = QuestNav.distance(here, goal)
	local direct = straight <= QuestNav.Rules.DirectMax
		and clearSight(rootPart.Position + Vector3.new(0, 1.5, 0), goal3 + Vector3.new(0, 1, 0), ignore)
	local aim: Vec = goal
	local remaining = straight
	if not direct then
		if c.computing == 0 and QuestNav.needsRoute(c.route, target, goal, here, now) then
			requestRoute(c, target, rootPart.Position, goal, now)
		end
		local route = c.route
		if QuestNav.sameTarget(route.target, target) and #route.waypoints > 0 then
			local index, point, left = QuestNav.follow(route.waypoints, route.index, here)
			route.index = index
			if point then
				aim, remaining = point, left
			end
		end
	end
	local note = if not direct and c.noRoute and c.computing == 0 then "No clear path" else ""

	-- Heading and tilt toward the aim point, smoothed.
	local dx, dz = aim.x - here.x, aim.z - here.z
	local flatLen = math.sqrt(dx * dx + dz * dz)
	local wantYaw = if flatLen > 0.01 then math.atan2(-dx, -dz) else (c.yaw or 0)
	local wantPitch = math.clamp(math.atan2(aim.y - here.y, math.max(flatLen, 1)), -0.35, 0.35)
	local turn = math.min(1, dt * QuestNavigation.TurnRate)
	c.yaw = if c.yaw then angleLerp(c.yaw :: number, wantYaw, turn) else wantYaw
	c.pitch += (wantPitch - c.pitch) * turn
	local yaw = c.yaw :: number
	local forward = Vector3.new(-math.sin(yaw), 0, -math.cos(yaw))

	-- Float ahead of the character, over the floor there (never inside a step or a slope).
	local spot = rootPart.Position + forward * QuestNavigation.Ahead
	local floor = floorUnder(spot, ignore)
	local floorY = if floor then floor.Y else rootPart.Position.Y - 3
	local bob = if reduce then 0 else math.sin(now * 2.4) * 0.12
	local want = Vector3.new(spot.X, floorY + QuestNavigation.Hover + bob, spot.Z)
	local follow = math.min(1, dt * QuestNavigation.FollowRate)
	c.position = if c.position then (c.position :: Vector3):Lerp(want, follow) else want
	local position = c.position :: Vector3
	local pivot = CFrame.new(position) * CFrame.Angles(0, yaw, 0) * CFrame.Angles(c.pitch, 0, 0)

	QuestArrow.render(arrow, {
		visible = c.reachedTarget == nil,
		pivot = pivot,
		ground = if floor then Vector3.new(position.X, floorY, position.Z) else nil,
		glow = QuestNav.glow(remaining),
		ready = entry.ready,
		text = QuestNav.distanceText(remaining),
		note = note,
		reduce = reduce,
	}, now, dt)
end

-- Removes the arrow, the route and its connection. Safe to call twice.
function QuestNavigation.destroy(c: Controller)
	c.destroyed = true
	c.token += 1
	clearRoute(c)
	if c.arrow then
		QuestArrow.destroy(c.arrow)
		c.arrow = nil
	end
end

return table.freeze(QuestNavigation)
