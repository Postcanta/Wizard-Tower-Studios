--!strict
-- P10l: the quest navigation arrow's rules (external playtest: new players didn't know where to go). Owner: U. Data
-- and small rules, no Roblox calls; QuestNavigation (client) draws the arrow and asks PathfindingService for routes.
--
-- What it points at comes from the quest definitions (QuestConfig) and the world's registered anchors
-- (WorldBlueprint's NPC spots and zone boxes, and every battle start point in WorldBlueprint and ArenaBlueprint):
--   * a quest you can start: its giver;  a quest ready to hand in: its turn-in NPC;
--   * an active step: the NPC to talk to, the zone to walk into, or the nearest start point of the enemy to defeat.
-- Navigation is only a guide: the server still decides every step (Quests, World).

local ArenaBlueprint = require("../Art/ArenaBlueprint")
local BattleRules = require("../Spells/BattleRules")
local QuestConfig = require("./QuestConfig")
local WorldBlueprint = require("../Art/WorldBlueprint")

export type Vec = { x: number, y: number, z: number }
export type Target = { kind: "Npc", id: string } | { kind: "Zone", id: string } | { kind: "Encounter", enemy: string }
export type QuestView = { id: string, status: string, step: number?, progress: number? }
export type Entry = {
	questId: string,
	title: string,
	status: string, -- "ReadyToTurnIn" | "Active" | "Available"
	target: Target,
	ready: boolean, -- ready to hand in: the arrow is a little brighter and shows a small marker
}

local QuestNav = {}

QuestNav.Rules = table.freeze({
	ReachNpc = 8, -- studs from the NPC: reached (talk prompts reach 10)
	ReachStart = 9, -- studs from a battle start point (its prompt reaches 10)
	Near = 32, -- inside this the glow softens toward GlowNear
	GlowNear = 0.45,
	Rearm = 2, -- after a reach, the arrow comes back once the player is this many reach radii away
	DirectMax = 140, -- farther than this, always follow a route
	WaypointReach = 5, -- a route waypoint this close is passed
	Lookahead = 9, -- point at the first route waypoint at least this far ahead
	Deviation = 14, -- this far off the route: compute a new one
	TargetMoved = 8, -- the target moved this far since the route was made: compute a new one
	RepathMin = 1.5, -- seconds between routes, at the most often
	RepathMax = 8, -- seconds a route is trusted while the player walks it
	NpcHeight = 2.5, -- an NPC anchor is their feet; aim at their chest
})

QuestNav.OffKey = "setting:quest_arrow_off" -- Profile.claimed: the player turned the arrow off
QuestNav.Modes = table.freeze({ "On", "Off" })

-- Order in the tracker when nothing is chosen: hand-ins, then quests under way, then quests to start.
local ORDER = table.freeze({ ReadyToTurnIn = 1, Active = 2, Available = 3 })

local function vec(x: number, y: number, z: number): Vec
	return table.freeze({ x = x, y = y, z = z })
end

-- Registered anchors, from the blueprints the world is built from.
local npcs: { [string]: Vec } = {}
for _, spot in WorldBlueprint.Npcs do
	npcs[spot.id] = vec(spot.position.x, spot.position.y + QuestNav.Rules.NpcHeight, spot.position.z)
end
local zones: { [string]: { center: Vec, size: Vec } } = {}
for _, zone in WorldBlueprint.Zones do
	zones[zone.id] = table.freeze({ center = zone.center, size = zone.size })
end
local starts: { { encounter: string, position: Vec } } = {}
local function addStart(piece: any, offset: Vec)
	local prompt = piece.prompt
	if prompt and prompt.tag == ArenaBlueprint.StartTag then
		local attributes = piece.promptAttributes
		local id = attributes and attributes[ArenaBlueprint.EncounterAttribute] or BattleRules.DefaultEncounter
		local p = piece.position
		table.insert(
			starts,
			table.freeze({ encounter = id, position = vec(p.x + offset.x, p.y + offset.y, p.z + offset.z) })
		)
	end
end
for _, area in WorldBlueprint.Areas do
	for _, piece in area.pieces do
		addStart(piece, vec(0, 0, 0))
	end
end
for _, piece in ArenaBlueprint.Arena do
	addStart(piece, ArenaBlueprint.Origin)
end

QuestNav.Anchors = table.freeze({
	npcs = table.freeze(npcs),
	zones = table.freeze(zones),
	starts = table.freeze(starts),
})

-- Where a quest leads now, or nil (finished, locked, or an unknown quest).
function QuestNav.targetFor(quest: QuestView): Target?
	local config = QuestConfig.get(quest.id)
	if not config then
		return nil
	end
	if quest.status == "Available" then
		return { kind = "Npc", id = config.giver }
	elseif quest.status == "ReadyToTurnIn" then
		return { kind = "Npc", id = config.turnIn }
	elseif quest.status ~= "Active" then
		return nil
	end
	local step = config.steps[quest.step or 1]
	if not step then
		return { kind = "Npc", id = config.turnIn }
	elseif step.kind == "TalkTo" then
		return { kind = "Npc", id = step.npc }
	elseif step.kind == "Visit" then
		return { kind = "Zone", id = step.zone }
	end
	return { kind = "Encounter", enemy = step.enemy }
end

-- Every quest the arrow can lead to, in tracker order.
function QuestNav.entries(quests: { QuestView }): { Entry }
	local list: { Entry } = {}
	for _, quest in quests do
		local config = QuestConfig.get(quest.id)
		local target = QuestNav.targetFor(quest)
		if config and target then
			table.insert(list, {
				questId = quest.id,
				title = config.title,
				status = quest.status,
				target = target,
				ready = quest.status == "ReadyToTurnIn",
			})
		end
	end
	table.sort(list, function(a, b)
		local oa, ob = (ORDER :: any)[a.status] or 9, (ORDER :: any)[b.status] or 9
		return if oa == ob then a.questId < b.questId else oa < ob
	end)
	return list
end

-- The tracked entry: the chosen quest while it still leads somewhere, else the first (so finishing a quest moves on).
function QuestNav.pick(entries: { Entry }, chosen: string?): Entry?
	if chosen then
		for _, entry in entries do
			if entry.questId == chosen then
				return entry
			end
		end
	end
	return entries[1]
end

-- The quest after the tracked one (the tracker's click), wrapping round.
function QuestNav.nextAfter(entries: { Entry }, chosen: string?): string?
	local current = QuestNav.pick(entries, chosen)
	for i, entry in entries do
		if current and entry.questId == current.questId then
			local after = entries[i % #entries + 1]
			return after.questId
		end
	end
	return if entries[1] then entries[1].questId else nil
end

function QuestNav.sameTarget(a: Target?, b: Target?): boolean
	if a == nil or b == nil then
		return a == b
	end
	local x, y = a :: any, b :: any
	return x.kind == y.kind and x.id == y.id and x.enemy == y.enemy
end

local function flat(a: Vec, b: Vec): number
	return math.sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2)
end
QuestNav.flatDistance = flat

local function distance(a: Vec, b: Vec): number
	return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 + (a.z - b.z) ^ 2)
end
QuestNav.distance = distance

-- Whether `point` is inside the zone's box (the server's rule for Visit, World.luau).
function QuestNav.insideZone(id: string, point: Vec): boolean
	local zone = zones[id]
	if not zone then
		return false
	end
	local c, s = zone.center, zone.size
	return math.abs(point.x - c.x) <= s.x / 2
		and math.abs(point.y - c.y) <= s.y / 2
		and math.abs(point.z - c.z) <= s.z / 2
end

-- Where to head for a target from `from`: the NPC (`live` overrides the anchor: NPCs may move), the nearest
-- point of the zone's box at the player's height, or the nearest start point for the enemy. Nil if unknown.
function QuestNav.goal(target: Target, from: Vec, live: Vec?): Vec?
	if target.kind == "Npc" then
		return live or npcs[target.id]
	elseif target.kind == "Zone" then
		local zone = zones[target.id]
		if not zone then
			return nil
		end
		local c, s = zone.center, zone.size
		-- Aim a little inside the box so reaching the point is inside the zone.
		local hx, hz = math.max(0, s.x / 2 - 2), math.max(0, s.z / 2 - 2)
		return vec(math.clamp(from.x, c.x - hx, c.x + hx), from.y, math.clamp(from.z, c.z - hz, c.z + hz))
	end
	local best: Vec?, bestDistance = nil, math.huge
	for _, start in starts do
		if start.encounter == target.enemy then
			local d = flat(from, start.position)
			if d < bestDistance then
				best, bestDistance = start.position, d
			end
		end
	end
	return best
end

-- Whether the player has reached the target (flat distance to `goal`; zones: inside the box).
function QuestNav.reached(target: Target, from: Vec, goal: Vec): boolean
	if target.kind == "Zone" then
		return QuestNav.insideZone(target.id, from)
	end
	local reach = if target.kind == "Npc" then QuestNav.Rules.ReachNpc else QuestNav.Rules.ReachStart
	return flat(from, goal) <= reach
end

-- After a reach, whether the player has walked far enough away for the arrow to come back.
function QuestNav.rearmed(target: Target, from: Vec, goal: Vec): boolean
	if target.kind == "Zone" then
		return not QuestNav.insideZone(target.id, from)
	end
	local reach = if target.kind == "Npc" then QuestNav.Rules.ReachNpc else QuestNav.Rules.ReachStart
	return flat(from, goal) > reach * QuestNav.Rules.Rearm
end

-- Glow strength (1 far away, softening to GlowNear as the player arrives).
function QuestNav.glow(remaining: number): number
	local r = QuestNav.Rules
	if remaining >= r.Near then
		return 1
	end
	local t = math.max(0, remaining) / r.Near
	return r.GlowNear + (1 - r.GlowNear) * t
end

function QuestNav.distanceText(remaining: number): string
	local n = math.max(0, math.floor(remaining + 0.5))
	return if n <= 1 then "Here" else `{n} studs`
end

-- Follows a route: passes waypoints the player has reached, then aims at the first one at least Lookahead ahead
-- (the last waypoint if none is). Returns the new index, the point to aim at, and the distance left along the route.
function QuestNav.follow(waypoints: { Vec }, index: number, from: Vec): (number, Vec?, number)
	local r = QuestNav.Rules
	local n = #waypoints
	if n == 0 then
		return index, nil, 0
	end
	local i = math.clamp(index, 1, n)
	-- Pass reached waypoints, and any the player has cut past (the next one is nearer than this one).
	while
		i < n
		and (flat(from, waypoints[i]) <= r.WaypointReach or flat(from, waypoints[i + 1]) < flat(from, waypoints[i]))
	do
		i += 1
	end
	local aim = i
	while aim < n and flat(from, waypoints[aim]) < r.Lookahead do
		aim += 1
	end
	local remaining = flat(from, waypoints[i])
	for k = i, n - 1 do
		remaining += distance(waypoints[k], waypoints[k + 1])
	end
	return i, waypoints[aim], remaining
end

-- How far the player is from a route: the distance to its nearest segment from `index` on.
function QuestNav.offRoute(waypoints: { Vec }, index: number, from: Vec): number
	local best = math.huge
	for k = math.max(1, index - 1), #waypoints - 1 do
		local a, b = waypoints[k], waypoints[k + 1]
		local dx, dz = b.x - a.x, b.z - a.z
		local len2 = dx * dx + dz * dz
		local t = if len2 > 0 then math.clamp(((from.x - a.x) * dx + (from.z - a.z) * dz) / len2, 0, 1) else 0
		best = math.min(best, flat(from, vec(a.x + dx * t, 0, a.z + dz * t)))
	end
	if #waypoints == 1 then
		best = flat(from, waypoints[1])
	end
	return best
end

export type RouteState = {
	target: Target?,
	goal: Vec?, -- where the route was made to
	madeAt: number, -- os.clock() of the last route request (-math.huge: never)
	waypoints: { Vec },
	index: number,
	blocked: boolean, -- the route was reported blocked
}

-- Whether to ask for a new route now. Never more often than RepathMin; new target, the target moved, the player
-- wandered off the route, the route was blocked, or it is older than RepathMax.
function QuestNav.needsRoute(route: RouteState, target: Target, goal: Vec, from: Vec, now: number): boolean
	local r = QuestNav.Rules
	if not QuestNav.sameTarget(route.target, target) then
		return true -- a new objective: right away
	end
	if now - route.madeAt < r.RepathMin then
		return false
	end
	if route.blocked or route.goal == nil or #route.waypoints == 0 then
		return true
	end
	if flat(route.goal :: Vec, goal) > r.TargetMoved then
		return true
	end
	if QuestNav.offRoute(route.waypoints, route.index, from) > r.Deviation then
		return true
	end
	return now - route.madeAt > r.RepathMax
end

-- The arrow setting from a profile's claimed keys (on unless turned off).
function QuestNav.arrowOn(claimed: { [string]: boolean }): boolean
	return claimed[QuestNav.OffKey] ~= true
end

-- Sets the arrow setting ("On" or "Off"). Returns false for anything else.
function QuestNav.setArrow(claimed: { [string]: boolean }, mode: string): boolean
	if mode == "On" then
		claimed[QuestNav.OffKey] = nil
		return true
	elseif mode == "Off" then
		claimed[QuestNav.OffKey] = true
		return true
	end
	return false
end

return table.freeze(QuestNav)
