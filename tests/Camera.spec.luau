--!strict
-- P8e: the battle camera (CameraPlan, CameraFraming). Shots follow the effect timeline and never add time; every spell
-- gets a profile; poses keep their subjects on screen above the cards on every test screen, keep the camera on one side
-- of the action so players always act toward the screen's left, and never go under the floor.
local ArenaBlueprint = require("@game/ReplicatedStorage/Shared/Art/ArenaBlueprint")
local ArenaLayout = require("@game/ReplicatedStorage/Shared/Art/ArenaLayout")
local BattleHub = require("@game/ServerScriptService/Server/Combat/BattleHub")
local BattleRules = require("@game/ReplicatedStorage/Shared/Spells/BattleRules")
local CameraFraming = require("@game/ReplicatedStorage/Shared/Art/CameraFraming")
local CameraPlan = require("@game/ReplicatedStorage/Shared/Art/CameraPlan")
local CameraSetting = require("@game/ReplicatedStorage/Shared/Progression/CameraSetting")
local CombatFixtures = require("@game/ReplicatedStorage/Shared/CombatFixtures")
local CombatRules = require("@game/ServerScriptService/Server/Gameplay/CombatRules")
local CombatTypes = require("@game/ReplicatedStorage/Shared/CombatTypes")
local EffectPlan = require("@game/ReplicatedStorage/Shared/Art/EffectPlan")
local HudLayout = require("../src/client/UI/HudLayout")
local Profile = require("@game/ReplicatedStorage/Shared/Progression/Profile")
local ProgressHub = require("@game/ServerScriptService/Server/Progress/ProgressHub")
local ProgressTypes = require("@game/ReplicatedStorage/Shared/ProgressTypes")
local SpellConfig = require("@game/ReplicatedStorage/Shared/Spells/SpellConfig")

type Vec = CameraFraming.Vec
local vec = CameraFraming.vec

local SCREENS = { { 667, 375 }, { 844, 390 }, { 1024, 768 }, { 1280, 720 }, { 1920, 1080 }, { 1171, 576 } }

-- The prototype arena from ArenaLayout: +Z from the players to the enemies, the stage side +X.
local AXES: CameraFraming.Axes = {
	center = vec(0, 0, 0),
	forward = vec(0, 0, 1),
	stage = vec(1, 0, 0),
	floor = 0,
}

local function slotFigure(team: string, slot: number): CameraPlan.Figure
	local s = ArenaLayout.slot(team :: any, slot) :: ArenaLayout.Slot
	local ground = vec(s.position.x, ArenaBlueprint.DaisHeight, s.position.z)
	local aim = CameraFraming.add(ground, vec(0, if team == "Players" then 3 else 4, 0))
	return { team = team, ground = ground, aim = aim }
end

local function scene(): CameraPlan.Scene
	local figures: { [string]: CameraPlan.Figure } = {
		P1 = slotFigure("Players", 1),
		P2 = slotFigure("Players", 2),
		E1 = slotFigure("Enemies", 1),
		E2 = slotFigure("Enemies", 2),
		E3 = slotFigure("Enemies", 3),
	}
	return {
		axes = AXES,
		figures = figures,
		slots = { figures.P1, figures.P2, figures.E1, figures.E2, figures.E3 },
	}
end

local function viewport(w: number, h: number, planning: boolean): (CameraFraming.Viewport, HudLayout.Layout)
	local layout = HudLayout.compute(w, h, { left = 0, top = 58, right = 0, bottom = 0 }, 2, 3)
	local safe = if planning then CameraPlan.planningSafe(layout, h) else layout.battleView
	return { width = w, height = h, safe = safe }, layout
end

local function inside(x: number?, y: number?, r: CameraFraming.Rect, slack: number): boolean
	return x ~= nil
		and y ~= nil
		and x >= r.x - slack
		and x <= r.x + r.w + slack
		and y >= r.y - slack
		and y <= r.y + r.h + slack
end

-- Seeded battles through the real server, collecting every presentation batch (players picking sensible targets).
local function generator(seed: number)
	local state = seed % 2147483647
	local self = {}
	function self.float(): number
		state = (state * 48271) % 2147483647
		return state / 2147483647
	end
	function self.int(min: number, max: number): number
		return min + math.floor(self.float() * (max - min + 1))
	end
	function self.pick<T>(list: { T }): T
		return list[self.int(1, #list)]
	end
	return self
end

local PLAYER_SPELLS: { string } = {}
for _, spell in SpellConfig.All do
	if string.sub(spell.id, 1, 6) ~= "enemy_" and string.sub(spell.id, 1, 9) ~= "training_" then
		table.insert(PLAYER_SPELLS, spell.id)
	end
end
table.sort(PLAYER_SPELLS)
local ENCOUNTERS: { string } = {}
for id in BattleRules.Encounters do
	table.insert(ENCOUNTERS, id)
end
table.sort(ENCOUNTERS)

local function battles(count: number): { CombatTypes.PresentationBatch }
	local batches: { CombatTypes.PresentationBatch } = {}
	for seed = 1, count do
		local rng = generator(seed * 13 + 5)
		local now = 1000
		local hub = BattleHub.new({
			net = {
				fire = function(_p, remote, payload)
					if remote == CombatTypes.Remotes.Presentation then
						table.insert(batches, payload)
					end
				end,
			},
			clock = function()
				return now
			end,
			rng = function(min: number, max: number): number
				return rng.int(min, max)
			end,
			makeRules = CombatRules.new,
			enemy = { id = "E1", displayName = "Hollow Sentinel" },
			initiative = function(): boolean?
				return seed % 2 == 0
			end,
			loadoutFor = function(_player)
				local deck: { [string]: number } = {}
				for _ = 1, rng.int(4, 8) do
					deck[rng.pick(PLAYER_SPELLS)] = rng.int(1, 3)
				end
				return { deck = deck, bonusHealth = rng.int(0, 400), bonusPower = rng.int(0, 30), bonusEnergy = 2 }
			end,
		})
		local players = {}
		for i = 1, 1 + seed % BattleRules.MaxPlayers do -- P11: 1-4 by seed (rng.int's first draw was always 1)
			table.insert(players, { UserId = seed * 10 + i, DisplayName = `P{i}` })
		end
		local battle = BattleHub.startBattle(hub, players, ENCOUNTERS[(seed - 1) % #ENCOUNTERS + 1]) :: any
		for _ = 1, 400 do
			if not table.find(hub.battles, battle) or battle.phase == "Finished" then
				break
			end
			if battle.phase == "Planning" then
				for i, ref in players do
					local me = battle.byId[`P{i}`]
					if me and me.health > 0 and not me.hasActed and #me.hand > 0 then
						local card = rng.pick(me.hand)
						local spell = SpellConfig.ById[card.spellId]
						local friendly = spell
							and (
								spell.targeting == "SingleAlly"
								or spell.targeting == "AllAllies"
								or spell.targeting == "FallenAlly"
							)
						local options = {}
						for id, p in battle.byId do
							local fallen = p.health <= 0
							if
								(p.team == "Players") == (friendly == true)
								and fallen == (spell and spell.targeting == "FallenAlly")
							then
								table.insert(options, id)
							end
						end
						table.sort(options)
						if #options > 0 then
							pcall(BattleHub.onRequest, hub, ref, {
								kind = "Cast",
								battleId = battle.id,
								round = battle.round,
								cardId = card.cardId,
								targetId = rng.pick(options),
							})
						end
					end
				end
			end
			now += 3
			BattleHub.tick(hub)
		end
	end
	return batches
end

return function(T)
	T.test("P8e: every spell has a camera profile, the prototypes as designed", function()
		for _, spell in SpellConfig.All do
			local profile = CameraPlan.profileOf(spell.id)
			T.truthy(profile ~= nil, `{spell.id} has a camera profile`)
		end
		local function archetype(id: string): string?
			local p = CameraPlan.profileOf(id)
			return p and p.archetype
		end
		T.equal(archetype("ember_cinder_bolt"), "Projectile")
		T.equal(archetype("glacier_crystal_barrier"), "Shield")
		T.equal(archetype("verdant_bloom"), "Heal")
		T.equal(archetype("zephyr_wind_blade"), "Projectile")
		T.truthy((CameraPlan.profileOf("zephyr_wind_blade") :: any).track, "Wind Blade tracks its blade")
		T.equal(archetype("ember_inferno_wyrm"), "Summon")
		T.truthy((CameraPlan.profileOf("ember_inferno_wyrm") :: any).creature, "Inferno Wyrm is a creature")
		T.equal(archetype("tempest_thunder_drake"), "Area")
		T.equal(archetype("enemy_hollow_slam"), "BossAttack")
		T.equal(archetype("enemy_stormbreak"), "BossAttack")
		T.equal(archetype("tempest_static_strike"), "Lightning")
		T.equal(archetype("zephyr_tailwind"), "Buff")
		T.equal(archetype("zephyr_headwind"), "Debuff")
		-- Every school is filmed: the ones without a style of their own use the shared one.
		T.truthy(CameraPlan.motionOf("Arcane") == CameraPlan.SchoolStyles.Shared, "a new school gets the shared style")
	end)

	T.test("P8e: the effect timeline is unchanged by the camera (cues only gain their event)", function()
		local events = CombatFixtures.resolveBatch().events
		local cues, finish = EffectPlan.plan(events)
		for _, cue in cues do
			T.truthy(cue.event ~= nil and events[cue.event :: number] ~= nil, `{cue.effect} cue knows its event`)
		end
		T.equal(EffectPlan.playbackSeconds(events), math.min(finish, EffectPlan.MaxPlaybackSeconds))
	end)

	T.test("P10e: a later cast waits a moment, and the camera is on its caster before the rune starts", function()
		local batches = battles(36)
		local later, led, enemyLed = 0, 0, 0
		for _, batch in batches do
			local cues, finish = EffectPlan.plan(batch.events)
			local shots = CameraPlan.plan(batch.events, cues, finish)
			for index, event in batch.events do
				if event.kind == "SpellCast" then
					local start = math.huge
					for _, cue in cues do
						if cue.event == index then
							start = math.min(start, cue.at)
						end
					end
					if start < math.huge and start > 0 then
						later += 1
						-- The pause: nothing else starts in the BeforeCast seconds before this rune.
						for _, cue in cues do
							if cue.event ~= index and cue.at < start then
								T.truthy(
									cue.at <= start - EffectPlan.Timing.BeforeCast + 1e-6,
									`a {cue.effect} starts {start - cue.at}s before the next cast`
								)
							end
						end
						for _, shot in shots do
							if
								shot.anchor[1] == event.casterId
								and (shot.kind == "Caster" or shot.kind == "Boss")
								and shot.at <= start + 1e-6
								and shot.at + shot.duration > start
							then
								if start - shot.at >= CameraPlan.CasterLead - 1e-6 then
									led += 1
									if string.sub(event.casterId, 1, 1) == "E" then
										enemyLed += 1
									end
								end
								break
							end
						end
					end
				end
			end
		end
		T.truthy(later > 40, `enough later casts ({later})`)
		T.truthy(led >= later * 0.8, `most later casts open on their caster early ({led} of {later})`)
		T.truthy(enemyLed > 10, `enemy casts among them ({enemyLed})`)
	end)

	T.test("P8e: shots from real battles fit inside each round's effects, in order, sized to each spell", function()
		local batches = battles(36)
		T.truthy(#batches > 60, `enough rounds ({#batches})`)
		local kinds: { [string]: number } = {}
		local casters = { Players = 0, Enemies = 0 }
		local problems = {}
		local function problem(text: string)
			if #problems < 12 then
				table.insert(problems, text)
			end
		end
		for _, batch in batches do
			for _, reduce in { false, true } do
				local cues, finish = EffectPlan.plan(batch.events, { reduceMotion = reduce })
				local shots = CameraPlan.plan(batch.events, cues, finish)
				local last = 0
				for _, s in shots do
					kinds[s.kind] = (kinds[s.kind] or 0) + 1
					if s.at < last - 1e-6 then
						problem(`shot {s.kind} at {s.at} overlaps the one before (ends {last})`)
					end
					if s.at + s.duration > finish + 1e-6 or s.at < 0 then
						problem(`shot {s.kind} {s.at}+{s.duration} outside the round (0..{finish})`)
					end
					if #s.anchor == 0 then
						problem(`shot {s.kind} frames nobody`)
					end
					last = s.at + s.duration
				end
				-- Each cast is filmed from its caster, whoever casts (not only this player).
				for index, event in batch.events do
					if event.kind == "SpellCast" then
						local start = math.huge
						for _, cue in cues do
							if cue.event == index then
								start = math.min(start, cue.at)
							end
						end
						local opening = nil
						for _, s in shots do
							if math.abs(s.at - start) < 1e-6 then
								opening = s
							end
						end
						if opening then
							-- Full motion opens on the caster; a quick reduced-motion cast folds into the next shot, which
							-- still frames them.
							local framed = if reduce
								then table.find(opening.subjects, event.casterId) ~= nil
								else opening.anchor[1] == event.casterId
							T.truthy(framed, `the cast opens on its caster ({opening.kind}, reduce {reduce})`)
							local team = if string.sub(event.casterId, 1, 1) == "P" then "Players" else "Enemies"
							casters[team] += 1
						end
						-- No more shots than the spell's weight allows (a team-up earns one more).
						local profile = CameraPlan.profileOf(event.spellId)
						local nextStart = finish
						for _, cue in cues do
							if cue.event and cue.event > index and cue.at > start then
								local e = batch.events[cue.event]
								if e.kind == "SpellCast" or e.kind == "ChargeStarted" or e.kind == "Passed" then
									nextStart = math.min(nextStart, cue.at)
								end
							end
						end
						local count = 0
						for _, s in shots do
							if s.at >= start - 1e-6 and s.at < nextStart - 1e-6 then
								count += 1
							end
						end
						local max = (CameraPlan.MaxShots[profile and profile.tier or 4] or 4) + 1
						if count > max + 1 then
							problem(`{event.spellId}: {count} shots (max {max})`)
						end
					end
				end
			end
		end
		for _, text in problems do
			print("  camera: " .. text)
		end
		T.equal(#problems, 0, "no shot out of place")
		T.truthy(casters.Players > 0 and casters.Enemies > 0, "players' and enemies' casts are both filmed")
		for _, kind in { "Caster", "Impact", "Area", "Shield", "Heal", "Status", "Boss", "Manifest" } do
			T.truthy((kinds[kind] or 0) > 0, `some {kind} shots ({kinds[kind] or 0})`)
		end
		local summary = {}
		for kind, n in kinds do
			table.insert(summary, `{kind} {n}`)
		end
		table.sort(summary)
		print(`  camera: {#batches} rounds, shots: {table.concat(summary, ", ")}`)
	end)

	T.test(
		"P8e: the planning view shows every dais above the cards and clear of the panels, on every screen",
		function()
			local sc = scene()
			for _, screen in SCREENS do
				local w, h = screen[1], screen[2]
				local view, layout = viewport(w, h, true)
				local pose = CameraPlan.planningPose(sc, view)
				T.truthy(CameraFraming.side(AXES, pose.position) >= 0, `{w}x{h}: on the stage side`)
				for id, f in sc.figures do
					local feetX, feetY = CameraFraming.project(pose, f.ground, w, h)
					local top = CameraFraming.add(f.ground, vec(0, if f.team == "Players" then 5 else 9, 0))
					local headX, headY = CameraFraming.project(pose, top, w, h)
					local floorLine = if layout.compact then layout.hand.y - 6 else layout.hint.y
					T.truthy(feetY ~= nil and (feetY :: number) < floorLine, `{w}x{h}: {id}'s feet above the hint`)
					if f.team == "Players" then
						-- The near edge of the dais too (seen in Studio: it sat on the hint line).
						local edge = CameraFraming.add(f.ground, vec(0, 0, -ArenaBlueprint.DaisRadius))
						local _, edgeY = CameraFraming.project(pose, edge, w, h)
						T.truthy(edgeY ~= nil and (edgeY :: number) < floorLine, `{w}x{h}: {id}'s dais above the hint`)
					end
					T.truthy(
						headY ~= nil and (headY :: number) > layout.topBar.y + layout.topBar.h + 0.08 * h,
						`{w}x{h}: {id}'s head under the top bar and log`
					)
					T.truthy(
						feetX ~= nil and feetX > 0 and feetX < w and headX ~= nil,
						`{w}x{h}: {id} across the screen`
					)
					if f.team == "Enemies" then
						local body = CameraFraming.add(f.ground, vec(0, 2.8, 0))
						local x, y = CameraFraming.project(pose, body, w, h)
						T.truthy(not inside(x, y, layout.enemy, 0), `{w}x{h}: {id} not under the enemy panel`)
						T.truthy(not inside(x, y, layout.party, 0), `{w}x{h}: {id} not under the party panel`)
					end
				end
			end
		end
	)

	T.test(
		"P8e: cinematic shots keep their subjects on screen, the camera above the floor and out of the figures",
		function()
			local sc = scene()
			local cases: { CameraPlan.Shot } = {
				{
					kind = "Caster",
					at = 0,
					duration = 1,
					anchor = { "P1" },
					subjects = { "P1" },
					toward = { "E1" },
					cut = false,
				},
				{
					kind = "Caster",
					at = 0,
					duration = 1,
					anchor = { "E2" },
					subjects = { "E2" },
					toward = { "P2" },
					cut = false,
				},
				{
					kind = "Attack",
					at = 0,
					duration = 1,
					anchor = { "P2" },
					subjects = { "P2", "E3" },
					toward = { "E3" },
					cut = false,
				},
				{
					kind = "Attack",
					at = 0,
					duration = 1,
					anchor = { "E1" },
					subjects = { "E1", "P1" },
					toward = { "P1" },
					cut = false,
				},
				{
					kind = "Impact",
					at = 0,
					duration = 1,
					anchor = { "E1" },
					subjects = { "E1" },
					toward = { "P1" },
					cut = false,
				},
				{
					kind = "Impact",
					at = 0,
					duration = 1,
					anchor = { "P2" },
					subjects = { "P2" },
					toward = { "E1" },
					cut = false,
				},
				{
					kind = "Area",
					at = 0,
					duration = 1,
					anchor = { "E1", "E2", "E3" },
					subjects = { "E1", "E2", "E3" },
					toward = { "P1" },
					cut = false,
				},
				{
					kind = "Manifest",
					at = 0,
					duration = 1,
					anchor = { "E1", "E2", "E3" },
					subjects = { "P1", "E1", "E2", "E3" },
					toward = { "P1" },
					look = "Wyrm",
					cut = false,
				},
				{
					kind = "Shield",
					at = 0,
					duration = 1,
					anchor = { "P2" },
					subjects = { "P2" },
					toward = { "P1" },
					cut = false,
				},
				{
					kind = "Heal",
					at = 0,
					duration = 1,
					anchor = { "P1", "P2" },
					subjects = { "P1", "P2" },
					toward = { "P1" },
					cut = false,
				},
				{
					kind = "Status",
					at = 0,
					duration = 1,
					anchor = { "E1", "P2" },
					subjects = { "E1", "P2" },
					cut = false,
				},
				{
					kind = "Boss",
					at = 0,
					duration = 1,
					anchor = { "E1" },
					subjects = { "E1" },
					moment = "Charge",
					cut = false,
				},
				{
					kind = "Victory",
					at = 0,
					duration = 1,
					anchor = { "P1", "P2" },
					subjects = { "P1", "P2" },
					cut = false,
				},
				{
					kind = "Defeat",
					at = 0,
					duration = 1,
					anchor = { "P1", "P2" },
					subjects = { "P1", "P2" },
					cut = false,
				},
			}
			-- A great creature looming over the enemy row (the Ancient Guardian stands about 18 studs tall).
			sc.looks = { Wyrm = { center = vec(0, 12, 16), radius = 9 } }
			for _, screen in SCREENS do
				local w, h = screen[1], screen[2]
				local view = viewport(w, h, false)
				local planning = CameraPlan.planningPose(sc, viewport(w, h, true))
				for _, s in cases do
					for _, progress in { 0, 0.5, 1 } do
						local pose = CameraPlan.pose(
							s,
							sc,
							view,
							progress,
							{ mode = "Full", reduce = false, planning = planning }
						)
						local label = `{w}x{h} {s.kind} {s.anchor[1]} at {progress}`
						T.truthy(
							pose.position.y >= AXES.floor + CameraFraming.MinHeight - 1e-6,
							`{label}: above the floor`
						)
						for _, id in s.subjects do
							local f = sc.figures[id]
							local x, y = CameraFraming.project(pose, f.aim, w, h)
							T.truthy(inside(x, y, view.safe, 0.02 * h), `{label}: {id} on screen`)
						end
						for id, f in sc.figures do
							local sphere = CameraPlan.sphereOf(f)
							local gap = CameraFraming.distance(pose.position, sphere.center) - sphere.radius
							T.truthy(gap > 0.5, `{label}: the camera stays out of {id} ({gap})`)
						end
					end
				end
			end
		end
	)

	T.test("P8e: cinematic shots stay over the arena floor and widen the lens instead (seen in Studio)", function()
		local sc = scene()
		sc.axes = table.clone(AXES)
		sc.axes.reach = ArenaLayout.FloorRadius - 3
		local reach = sc.axes.reach :: number
		-- A creature as wide as the Inferno Wyrm's (about 24 studs across) rising over the enemy row.
		sc.looks = { Wyrm = { center = vec(2, 14, 14), radius = 12 } }
		local held = 0
		for _, screen in SCREENS do
			local w, h = screen[1], screen[2]
			local view = viewport(w, h, false)
			local planning = CameraPlan.planningPose(sc, viewport(w, h, true))
			for _, case in
				{
					{ "Manifest", "P1", { "E1" } },
					{ "Manifest", "E1", { "P1", "P2" } },
					{ "Area", "P2", { "E1", "E2", "E3" } },
				}
			do
				local s: CameraPlan.Shot = {
					kind = case[1] :: any,
					at = 0,
					duration = 1,
					anchor = { case[2] },
					subjects = case[3],
					look = "Wyrm",
					cut = false,
				}
				for _, progress in { 0, 1 } do
					local pose =
						CameraPlan.pose(s, sc, view, progress, { mode = "Full", reduce = false, planning = planning })
					local label = `{w}x{h} {case[1]} from {case[2]} at {progress}`
					local out =
						CameraFraming.length(CameraFraming.flat(CameraFraming.sub(pose.position, sc.axes.center)))
					T.truthy(out <= reach + 0.01, `{label}: the camera stays over the floor ({out})`)
					T.truthy(pose.fov <= CameraFraming.MaxFov + 1e-6, `{label}: lens at most MaxFov`)
					if pose.fov > CameraPlan.Angles[case[1]].fov + 0.5 then
						held += 1
					end
					for _, id in s.subjects do
						local x, y = CameraFraming.project(pose, sc.figures[id].aim, w, h)
						T.truthy(inside(x, y, view.safe, 0.02 * h), `{label}: {id} on screen`)
					end
				end
			end
		end
		T.truthy(held > 0, "the reach held some low shots in")
	end)

	T.test("P8e: close shots keep other fighters out of the foreground (seen in Studio)", function()
		local sc = scene()
		local clear, total = 0, 0
		for _, screen in SCREENS do
			local w, h = screen[1], screen[2]
			local view = viewport(w, h, false)
			local planning = CameraPlan.planningPose(sc, viewport(w, h, true))
			for _, case in
				{
					{ "Caster", "P1", "E1" },
					{ "Caster", "P2", "E2" },
					{ "Caster", "E1", "P1" },
					{ "Shield", "P1", nil },
					{ "Heal", "P2", nil },
					{ "Impact", "E2", "P1" },
				}
			do
				local s: CameraPlan.Shot = {
					kind = case[1] :: any,
					at = 0,
					duration = 1,
					anchor = { case[2] },
					subjects = { case[2] },
					toward = if case[3] then { case[3] } else nil,
					cut = false,
				}
				local pose = CameraPlan.pose(s, sc, view, 0.5, { mode = "Full", reduce = true, planning = planning })
				-- P8i: short screens (phones) frame wider; P1's caster shot used to keep P2 at its edge there.
				total += 1
				if not CameraPlan.cluttered(pose, sc, s, view) then
					clear += 1
				else
					print(`  cluttered: {w}x{h} {case[1]} from {case[2]}`)
				end
			end
		end
		T.equal(clear, total, "clear foregrounds")
	end)

	T.test(
		"P8e: screen direction holds in every shot: players act toward the left, enemies toward the right",
		function()
			local sc = scene()
			local view = viewport(1280, 720, false)
			local planning = CameraPlan.planningPose(sc, viewport(1280, 720, true))
			for _, pair in
				{ { "P1", "E1" }, { "P2", "E3" }, { "P1", "E2" }, { "E1", "P2" }, { "E3", "P1" }, { "E2", "P2" } }
			do
				local from, to = pair[1], pair[2]
				local enemy = string.sub(from, 1, 1) == "E"
				for _, kind in { "Caster", "Attack", "Impact" } do
					local anchor = if kind == "Impact" then to else from
					local toward = if kind == "Impact" then from else to
					local s: CameraPlan.Shot = {
						kind = kind :: any,
						at = 0,
						duration = 1,
						anchor = { anchor },
						subjects = if kind == "Attack" then { from, to } else { anchor },
						toward = { toward },
						cut = false,
					}
					local pose =
						CameraPlan.pose(s, sc, view, 0.5, { mode = "Full", reduce = false, planning = planning })
					-- Where the attack's line goes on screen: from the caster's aim toward the target's.
					local a, b = sc.figures[from].aim, sc.figures[to].aim
					local look = CameraFraming.unit(CameraFraming.sub(pose.lookAt, pose.position))
					local right = CameraFraming.basis(look)
					local travel = CameraFraming.dot(CameraFraming.sub(b, a), right)
					local label = `{kind}: {from} -> {to}`
					if enemy then
						T.truthy(travel > 0, `{label} travels right ({travel})`)
					else
						T.truthy(travel < 0, `{label} travels left ({travel})`)
					end
				end
			end
		end
	)

	T.test("P8e: Minimal leans off the overview, Off holds it, reduced motion keeps still within a shot", function()
		local sc = scene()
		local view = viewport(1280, 720, false)
		local planning = CameraPlan.planningPose(sc, viewport(1280, 720, true))
		local s: CameraPlan.Shot = {
			kind = "Caster",
			at = 0,
			duration = 1,
			anchor = { "P1" },
			subjects = { "P1" },
			toward = { "E1" },
			school = "Ember",
			cut = false,
		}
		local off = CameraPlan.pose(s, sc, view, 0.5, { mode = "Off", reduce = false, planning = planning })
		T.truthy(off == planning, "Off: the overview")
		local full = CameraPlan.pose(s, sc, view, 0.5, { mode = "Full", reduce = false, planning = planning })
		local minimal = CameraPlan.pose(s, sc, view, 0.5, { mode = "Minimal", reduce = false, planning = planning })
		local lean = CameraFraming.distance(minimal.position, planning.position)
		local whole = CameraFraming.distance(full.position, planning.position)
		T.truthy(lean > 0 and lean < whole * 0.5, `Minimal leans only part way ({lean} of {whole})`)
		local a = CameraPlan.pose(s, sc, view, 0, { mode = "Full", reduce = true, planning = planning })
		local b = CameraPlan.pose(s, sc, view, 1, { mode = "Full", reduce = true, planning = planning })
		T.truthy(CameraFraming.distance(a.position, b.position) < 1e-6, "reduced motion: no push-in or drift")
		local c = CameraPlan.pose(s, sc, view, 0, { mode = "Full", reduce = false, planning = planning })
		local d = CameraPlan.pose(s, sc, view, 1, { mode = "Full", reduce = false, planning = planning })
		T.truthy(CameraFraming.distance(c.position, d.position) > 0.5, "Ember pushes in over the shot")
		T.equal(CameraPlan.shakeScale("Full", true, "Ember"), 0)
		T.equal(CameraPlan.shakeScale("Off", false, "Ember"), 0)
		T.truthy(
			CameraPlan.shakeScale("Minimal", false, "Ember") < CameraPlan.shakeScale("Full", false, "Ember"),
			"Minimal shakes less"
		)
	end)

	T.test("P8e: boss moments: entry reveal, stance changes and a vulnerable opening", function()
		local snap = CombatFixtures.planningSnapshot()
		local boss = table.clone(snap)
		boss.participants = table.clone(snap.participants)
		for i, p in boss.participants do
			if p.team == "Enemies" then
				local copy = table.clone(p)
				copy.enemyKind = "stormbound_colossus"
				copy.statuses = {}
				boss.participants[i] = copy
			end
		end
		local entry = CameraPlan.entryShots(boss)
		T.equal(#entry, 2, "a boss fight opens on the arena, then the boss")
		T.equal(entry[2].moment, "Reveal")
		T.equal(#CameraPlan.entryShots(snap), 1, "a plain fight opens on the arena only")
		local function withStatus(round: number, kind: string?): CombatTypes.BattleSnapshot
			local s = table.clone(boss)
			s.round = round
			s.participants = {}
			for _, p in boss.participants do
				local copy = table.clone(p)
				if p.team == "Enemies" and kind then
					copy.statuses = { { kind = kind, amount = 30, turnsLeft = 1 } :: any }
				end
				table.insert(s.participants, copy)
			end
			return s
		end
		local guard = CameraPlan.bossMoment(withStatus(1, nil), withStatus(2, "Guarded"))
		T.truthy(guard ~= nil and guard.moment == "Stance", "Guard stance: a stance shot")
		local open = CameraPlan.bossMoment(withStatus(5, "Guarded"), withStatus(6, "Vulnerable"))
		T.truthy(open ~= nil and open.moment == "Vulnerable", "vulnerable: its own shot")
		T.equal(CameraPlan.bossMoment(withStatus(2, "Guarded"), withStatus(2, "Guarded")), nil, "same round: nothing")
		local won = CameraPlan.outcomeShot(CombatFixtures.finishedSnapshot("Victory"))
		T.truthy(won ~= nil and won.kind == "Victory", "a win is filmed")
		local lost = CameraPlan.outcomeShot(CombatFixtures.finishedSnapshot("Defeat"))
		T.truthy(lost ~= nil and lost.kind == "Defeat", "so is a loss")
		-- P10j: a rematch restarts the same battle: the camera sees Finished, then Planning, and starts a new fight.
		local finished = CombatFixtures.finishedSnapshot("Defeat")
		local again = CombatFixtures.planningSnapshot()
		T.equal(again.battleId, finished.battleId, "a rematch keeps the battle id")
		T.truthy(CameraPlan.isRematch(finished, again), "Finished, then Planning: a rematch")
		T.truthy(not CameraPlan.isRematch(finished, finished), "still finished: no")
		T.truthy(not CameraPlan.isRematch(again, again), "mid-fight: no")
		T.truthy(not CameraPlan.isRematch(nil, again), "nothing before: no")
		local other = table.clone(again)
		other.battleId = "another"
		T.truthy(not CameraPlan.isRematch(finished, other), "a different battle is handled as a new battle")
	end)

	T.test("P8e: the camera setting saves with progress and takes only its three modes", function()
		local data = Profile.new(0)
		T.equal(CameraSetting.modeOf(data), "Full", "Full by default")
		T.equal(ProgressHub.view(data).camera, "Full", "the view carries it")
		T.truthy(CameraSetting.set(data, "Minimal"))
		T.equal(CameraSetting.modeOf(data), "Minimal")
		T.truthy(CameraSetting.set(data, "Off"))
		T.equal(CameraSetting.modeOf(data), "Off")
		T.truthy(not CameraSetting.set(data, "Spin"), "not a mode")
		T.equal(CameraSetting.modeOf(data), "Off", "unchanged by a bad one")
		T.truthy(CameraSetting.set(data, "Full"))
		for key in data.claimed do
			T.truthy(string.sub(key, 1, 7) ~= "camera:", "Full leaves nothing behind")
		end
		T.equal(CameraSetting.next("Full"), "Minimal")
		T.equal(CameraSetting.next("Minimal"), "Off")
		T.equal(CameraSetting.next("Off"), "Full")
		local request = ProgressTypes.validateRequest({ kind = "SetCamera", mode = "Off" })
		T.truthy(request ~= nil and (request :: any).mode == "Off", "the request's shape is accepted")
		T.equal(ProgressTypes.validateRequest({ kind = "SetCamera", mode = "Off", extra = 1 }), nil, "no extra fields")
	end)
end
