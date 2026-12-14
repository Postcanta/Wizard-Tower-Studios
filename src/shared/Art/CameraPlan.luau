--!strict
-- Battle camera shots (P8e). Owner: A. Pure, so tests run it outside Roblox; BattleCamera plays the shots.
-- Turns a round's presentation events into camera shots on EffectPlan's clock: a shot starts on the beat its spell's
-- cast, flight, manifestation or impact starts and ends on the next, so the camera follows the effects and never adds a
-- second to a round. The server decides the battle; nothing here is sent back or changes when anything happens.
--
-- Each spell gets a shot profile from its definition (SpellConfig + its EffectPlan visual): an archetype (Projectile,
-- Lightning, Summon, Area, Shield, Heal, Buff, Debuff, BossAttack) and its school's direction (SchoolStyles). A
-- school without a style of its own uses the shared one, so a new school's spells are filmed from day one.

local CameraFraming = require("./CameraFraming")
local CombatTypes = require("../CombatTypes")
local EffectPlan = require("./EffectPlan")
local Glyphs = require("./Glyphs")
local ArenaBlueprint = require("./ArenaBlueprint")
local BattleRules = require("../Spells/BattleRules")
local SpellConfig = require("../Spells/SpellConfig")

type PresentationEvent = CombatTypes.PresentationEvent
type Cue = EffectPlan.Cue
export type Angle = CameraFraming.Angle

export type Mode = "Full" | "Minimal" | "Off"
export type ShotKind =
	"Entry"
	| "Planning"
	| "Caster"
	| "Attack"
	| "Impact"
	| "Manifest"
	| "Area"
	| "Shield"
	| "Heal"
	| "Status"
	| "Reaction"
	| "Boss"
	| "Victory"
	| "Defeat"
export type Archetype =
	"Projectile"
	| "Lightning"
	| "Summon"
	| "Area"
	| "Shield"
	| "Heal"
	| "Buff"
	| "Debuff"
	| "BossAttack"

export type Shot = {
	kind: ShotKind,
	at: number, -- seconds after the round starts playing (EffectPlan's clock)
	duration: number,
	anchor: { string }, -- participants the camera stands round
	subjects: { string }, -- participants framed (the anchor's among them)
	toward: { string }?, -- whom the anchor faces (its facing runs from it to them); nil: across the arena
	look: string?, -- Manifest: the signature look whose live bounds are framed as well
	school: string?, -- the spell's school (its direction: SchoolStyles)
	cut: boolean, -- true: a hard cut into the shot; false: a blend from the last
	track: boolean?, -- Attack: the aim follows the spell from caster to target over the shot
	moment: string?, -- Boss shots: "Charge", "Broken", "Phase", "Summon", "Release", "Stance", "Vulnerable", "Reveal"
}

export type Profile = { archetype: Archetype, creature: boolean, track: boolean, tier: number }

-- How a shot moves while it's on: `push` (share of its distance it dollies in), `drift` (degrees it swings round),
-- `blend` (seconds into it from the last when it isn't a cut), `ease` ("Out": fast then settling; "InOut": smooth).
export type Motion = { push: number, drift: number, blend: number, ease: "Out" | "InOut", shake: number }

local CameraPlan = {}

CameraPlan.Modes = table.freeze({ "Full", "Minimal", "Off" } :: { Mode })
CameraPlan.DefaultMode = "Full" :: Mode
CameraPlan.CasterLead = 0.5 -- P10e: seconds a caster's shot starts before their rune (EffectPlan.Timing.BeforeCast)
CameraPlan.MinShot = 0.4 -- seconds: anything shorter folds into the shot next to it
CameraPlan.MaxShots = table.freeze({ 2, 3, 3, 4 }) -- by spell cost (1, 2, 3, 4+): basic, intermediate, advanced
CameraPlan.CasterShare = 0.5 -- of a creature or area spell's cast: the caster, then the manifestation
CameraPlan.ReturnSeconds = 0.6 -- the blend back to the planning view after a round
CameraPlan.EntrySeconds = 1.8 -- the opening establishing shot (the round's timer runs; cards can be picked meanwhile)
CameraPlan.MomentSeconds = 1.1 -- a boss stance or vulnerable shot at the start of planning
CameraPlan.MinimalPull = 0.3 -- Minimal: how far toward a shot's framing the planning view leans
CameraPlan.RoomYaws = { 90, 60, 35, 15 } -- angles a wide shot tries when its own has no room on the arena floor
-- Close shots kept clear of other fighters in the foreground, and the turns (degrees) they try, in order.
CameraPlan.Uncluttered = table.freeze({
	Caster = true,
	Impact = true,
	Shield = true,
	Heal = true,
	Status = true,
	Reaction = true,
	Boss = true,
})
CameraPlan.ClearTurns = { 0, 18, -18, 36, -36 }
-- P8i: when no turn clears the view, the margins (CameraFraming.Angle.margin) tried in turn: tighter framing, down to
-- a little cropping of the subject's outline (negative: the subject fills past the safe area).
CameraPlan.ClearMargins = { math.huge, 0.1, 0, -0.15, -0.3 }
-- A creature shot's framing before the creature shows (and the least it frames as it grows): a sphere this far over
-- its targets, and the most it frames of a towering one (the rest rises out of the top of the frame).
CameraPlan.Creature = table.freeze({ lift = 9, radius = 8, maxRadius = 13 })

-- How each kind of shot looks at what it frames (CameraFraming.Angle). Yaw is round from the anchor's facing toward
-- the stage side: 0 in front, 90 from the side, 180 behind.
CameraPlan.Angles = table.freeze({
	-- Behind the players and a little to the stage side, high enough to see every dais above the cards.
	Planning = table.freeze({ yaw = 14, pitch = 15, fov = 52, margin = 0.02, minDistance = 20, maxDistance = 140 }),
	Entry = table.freeze({ yaw = 38, pitch = 30, fov = 58, margin = 0, minDistance = 30, maxDistance = 160 }),
	-- Front three-quarter of the caster: upper body, wand hand and the rune over their head.
	Caster = table.freeze({ yaw = 38, pitch = 6, fov = 40, margin = 0.25, minDistance = 7, maxDistance = 22 }),
	-- Behind the caster's stage shoulder, the target across the arena.
	Attack = table.freeze({ yaw = 150, pitch = 9, fov = 50, margin = 0.12, minDistance = 9, maxDistance = 60 }),
	-- In front of the target toward the attacker: the hit coming in and the target taking it.
	Impact = table.freeze({ yaw = 34, pitch = 8, fov = 44, margin = 0.22, minDistance = 8, maxDistance = 30 }),
	-- Low and wide from the attacker's side: the whole manifestation over its targets.
	Manifest = table.freeze({ yaw = 118, pitch = -10, fov = 62, margin = 0.06, minDistance = 14, maxDistance = 50 }),
	-- High and wide on every target at once.
	Area = table.freeze({ yaw = 40, pitch = 20, fov = 56, margin = 0.1, minDistance = 14, maxDistance = 60 }),
	Shield = table.freeze({ yaw = 30, pitch = 10, fov = 44, margin = 0.22, minDistance = 8, maxDistance = 40 }),
	Heal = table.freeze({ yaw = 36, pitch = 16, fov = 46, margin = 0.2, minDistance = 8, maxDistance = 40 }),
	Status = table.freeze({ yaw = 30, pitch = 14, fov = 48, margin = 0.16, minDistance = 9, maxDistance = 60 }),
	Reaction = table.freeze({ yaw = 70, pitch = 10, fov = 52, margin = 0.14, minDistance = 10, maxDistance = 60 }),
	-- Low, looking up at the boss.
	Boss = table.freeze({ yaw = 24, pitch = -12, fov = 50, margin = 0.12, minDistance = 10, maxDistance = 45 }),
	Victory = table.freeze({ yaw = 28, pitch = -6, fov = 46, margin = 0.2, minDistance = 9, maxDistance = 40 }),
	Defeat = table.freeze({ yaw = 22, pitch = 38, fov = 50, margin = 0.24, minDistance = 10, maxDistance = 50 }),
} :: { [string]: Angle })

-- School direction (P8e): Ember pushes in and hits hard, Glacier holds still and majestic, Tempest cuts fast, Verdant
-- moves gracefully, Zephyr tracks fluidly sideways. `Shared` is every other school's (new schools start here).
CameraPlan.SchoolStyles = table.freeze({
	Ember = table.freeze({ push = 0.16, drift = 0, blend = 0.22, ease = "Out", shake = 1 }),
	Glacier = table.freeze({ push = 0, drift = 0, blend = 0.42, ease = "InOut", shake = 0.9 }),
	Tempest = table.freeze({ push = 0.08, drift = 4, blend = 0.12, ease = "Out", shake = 1 }),
	Verdant = table.freeze({ push = 0.05, drift = 3, blend = 0.5, ease = "InOut", shake = 0.5 }),
	Zephyr = table.freeze({ push = 0.04, drift = 12, blend = 0.32, ease = "InOut", shake = 0.6 }),
	Shared = table.freeze({ push = 0.08, drift = 4, blend = 0.3, ease = "InOut", shake = 0.8 }),
} :: { [string]: Motion })

-- Motion for shots that aren't a spell's (planning, boss moments, the outcome).
CameraPlan.SteadyMotion = table.freeze({ push = 0, drift = 0, blend = 0.5, ease = "InOut", shake = 0.6 } :: Motion)
CameraPlan.BossMotion = table.freeze({ push = 0.12, drift = 0, blend = 0.3, ease = "Out", shake = 1 } :: Motion)

-- Schools that cut into a hit rather than blend (fast, sharp schools).
CameraPlan.CutsToImpact = table.freeze({ Tempest = true, Ember = true } :: { [string]: boolean })

-- Signature looks that call up a creature (framed by its live bounds as it manifests).
CameraPlan.Creatures = table.freeze({
	InfernoWyrm = true,
	ThunderDrake = true,
	AncientGuardian = true,
	SkySovereign = true,
	FlameSerpent = true,
} :: { [string]: boolean })

-- Spells whose camera differs from what their definition gives (everything else is derived: profileOf).
CameraPlan.SpellProfiles = table.freeze({
	-- Thunder Drake's storm fills the sky over the whole enemy row: an area attack's wide shots, the drake in them.
	tempest_thunder_drake = table.freeze({ archetype = "Area" :: Archetype }),
	-- Wind Blade tracks its blade across the arena (Zephyr: fluid, directional).
	zephyr_wind_blade = table.freeze({ track = true }),
	-- Cinder Bolt: a basic projectile; the camera follows the bolt in.
	ember_cinder_bolt = table.freeze({ track = true }),
} :: { [string]: { archetype: Archetype?, creature: boolean?, track: boolean? } })

local function has(spell: SpellConfig.Spell, kinds: { [string]: boolean }): boolean
	for _, effect in spell.effects do
		if kinds[effect.kind] then
			return true
		end
	end
	return false
end

local HEALS = { Heal = true, Regen = true, Revive = true, Cleanse = true }
local WARDS = { Shield = true, Evade = true, Deflect = true }

-- A spell's camera profile, from its definition (enemy spells use the spell they look like).
function CameraPlan.profileOf(spellId: string): Profile?
	local spell = SpellConfig.ById[spellId]
	if not spell then
		return nil
	end
	local visual = EffectPlan.visualOf(spellId)
	local look = visual and visual.look
	local creature = look ~= nil and CameraPlan.Creatures[look] == true
	local archetype: Archetype
	local friendly = spell.targeting == "SingleAlly"
		or spell.targeting == "AllAllies"
		or spell.targeting == "FallenAlly"
	if spell.charge then
		archetype = "BossAttack"
	elseif friendly then
		archetype = if has(spell, HEALS) then "Heal" elseif has(spell, WARDS) then "Shield" else "Buff"
	elseif creature then
		archetype = "Summon"
	elseif spell.targeting == "AllEnemies" then
		archetype = "Area"
	elseif not has(spell, { Damage = true }) then
		archetype = "Debuff"
	else
		archetype = if visual and visual.effect == "Strike" then "Lightning" else "Projectile"
	end
	local override = CameraPlan.SpellProfiles[spellId]
		or (if spell.looksLike then CameraPlan.SpellProfiles[spell.looksLike] else nil)
	local track = visual ~= nil and visual.effect == "Projectile" and (spell.school == "Zephyr" or spell.cost >= 3)
	if override then
		-- A charged boss attack keeps its own sequence, whatever spell it looks like.
		archetype = if spell.charge then archetype else override.archetype or archetype
		if override.creature ~= nil then
			creature = override.creature
		end
		if override.track ~= nil then
			track = override.track
		end
	end
	-- Weight: the energy it costs; a creature is at least advanced, a boss's charged attack a major one.
	local tier = math.clamp(spell.cost, 1, 4)
	if archetype == "BossAttack" then
		tier = 4
	elseif creature then
		tier = math.max(tier, 3)
	end
	return { archetype = archetype, creature = creature, track = track, tier = tier }
end

function CameraPlan.motionOf(school: string?): Motion
	return (school and CameraPlan.SchoolStyles[school]) or CameraPlan.SchoolStyles.Shared
end

-- What a stretch of a round is about.
type Segment = {
	kind: "Spell" | "Status" | "Boss" | "Charge" | "Pass" | "Fizzle",
	events: { number },
	casterId: string?,
	spellId: string?,
	targetId: string?,
	start: number,
	finish: number,
	cues: { Cue },
}

-- Events that stand on their own rather than belong to the spell before them (round-end ticks, a lost turn).
local function standalone(event: PresentationEvent): boolean
	if event.kind == "StatusTick" then
		return event.status == "Freeze"
			or event.status == "Interrupt"
			or event.status == "Burn"
			or event.status == "Regen"
	elseif event.kind == "Damage" then
		return event.spellId == nil and event.sourceId == nil and event.reaction == nil -- a burn
	elseif event.kind == "Healed" then
		return event.spellId == nil and event.sourceId == nil -- regrowth
	end
	return false
end

local function segmentsOf(events: { PresentationEvent }, cues: { Cue }, finish: number): { Segment }
	local byEvent: { [number]: { Cue } } = {}
	for _, cue in cues do
		local index = cue.event
		if index then
			byEvent[index] = byEvent[index] or {}
			table.insert(byEvent[index], cue)
		end
	end
	local segments: { Segment } = {}
	local current: Segment? = nil
	local function open(kind: any): Segment
		local segment: Segment = { kind = kind, events = {}, start = math.huge, finish = finish, cues = {} }
		table.insert(segments, segment)
		current = segment
		return segment
	end
	for index, event in events do
		local kind = event.kind
		local segment = current
		if kind == "SpellCast" then
			segment = open("Spell")
			segment.casterId, segment.spellId, segment.targetId = event.casterId, event.spellId, event.targetId
		elseif kind == "ChargeStarted" then
			segment = open("Charge")
			segment.casterId, segment.spellId, segment.targetId = event.casterId, event.spellId, event.targetId
		elseif kind == "Passed" then
			segment = open("Pass")
		elseif kind == "StatusTick" and event.status == "Interrupt" and event.spellId then
			-- P13: a fizzled cast is the caster's own moment (Fizzle), not one of the round's lost turns.
			segment = open("Fizzle")
			segment.casterId, segment.spellId = event.targetId, event.spellId
		elseif kind == "BossPhase" or kind == "Summoned" then
			if not (segment and segment.kind == "Boss") then
				segment = open("Boss")
			end
		elseif standalone(event) then
			if not (segment and segment.kind == "Status") then
				segment = open("Status")
			end
		elseif kind == "Defeated" or kind == "StatusTick" or kind == "Damage" or kind == "Healed" then
			if not segment or segment.kind == "Pass" then
				segment = open("Status")
			end
		end
		if segment then
			table.insert(segment.events, index)
			for _, cue in byEvent[index] or {} do
				table.insert(segment.cues, cue)
				segment.start = math.min(segment.start, cue.at)
			end
		end
	end
	-- Only stretches something plays in; each runs until the next starts.
	local kept: { Segment } = {}
	for _, segment in segments do
		if segment.start < math.huge then
			table.insert(kept, segment)
		end
	end
	table.sort(kept, function(a, b)
		return a.start < b.start
	end)
	for i, segment in kept do
		local nextOne = kept[i + 1]
		segment.finish = if nextOne then math.max(nextOne.start, segment.start) else math.max(finish, segment.start)
	end
	return kept
end

local function ids(list: { string? }): { string }
	local out, seen = {}, {}
	for _, id in list do
		if id and not seen[id] then
			seen[id] = true
			table.insert(out, id)
		end
	end
	return out
end

-- The beats of a spell: when its rune starts, when it leaves the hand, when it first lands (and on whom).
local function beats(segment: Segment): (number, number, number, { string }, Cue?, Cue?)
	local cast, release, land = segment.start, math.huge, math.huge
	local targets: { string? } = {}
	local rune, reaction = nil, nil
	for _, cue in segment.cues do
		if cue.effect == "Rune" then
			rune = rune or cue
			release = math.min(release, cue.at + (cue.drawSeconds or 0))
		else
			release = math.min(release, cue.at)
			if cue.effect ~= "Projectile" and cue.effect ~= "Strike" then
				land = math.min(land, cue.at)
			end
			if cue.effect == "Impact" or cue.effect == "Shield" or cue.effect == "Heal" or cue.effect == "Status" then
				table.insert(targets, cue.toId)
			end
			if cue.look and string.sub(cue.look, 1, 8) == "Reaction" and not reaction then
				reaction = cue
			end
		end
	end
	if release == math.huge then
		release = cast
	end
	if land == math.huge then
		land = math.max(release, cast)
	end
	return cast, math.max(release, cast), math.max(land, release), ids(targets), rune, reaction
end

local function makeShot(kind: ShotKind, at: number, finish: number, o: { [string]: any }): Shot
	return {
		kind = kind,
		at = at,
		duration = math.max(finish - at, 0),
		anchor = o.anchor or {},
		subjects = o.subjects or o.anchor or {},
		toward = o.toward,
		look = o.look,
		school = o.school,
		cut = o.cut == true,
		track = o.track,
		moment = o.moment,
	}
end

-- Folds shots shorter than MinShot into a neighbour, then the shortest together until at most `max` are left.
local function tidy(list: { Shot }, max: number): { Shot }
	local function merge(i: number)
		-- The shot at i gives its time to the one after it (or, last, to the one before).
		local s = list[i]
		local after, before = list[i + 1], list[i - 1]
		if after then
			after.duration += after.at - s.at
			after.at = s.at
			after.cut = s.cut
			-- Whoever the folded shot framed stays in frame (a quick cast still shows its caster).
			local subjects = table.clone(after.subjects)
			for _, id in s.subjects do
				if not table.find(subjects, id) then
					table.insert(subjects, id)
				end
			end
			after.subjects = subjects
		elseif before then
			before.duration = s.at + s.duration - before.at
		end
		table.remove(list, i)
	end
	local i = 1
	while i <= #list and #list > 1 do
		if list[i].duration < CameraPlan.MinShot then
			merge(i)
		else
			i += 1
		end
	end
	while #list > max do
		local shortest, at = math.huge, 1
		for k, s in list do
			if s.duration < shortest then
				shortest, at = s.duration, k
			end
		end
		merge(at)
	end
	return list
end

local function spellShots(segment: Segment, events: { PresentationEvent }): { Shot }
	local caster, spellId = segment.casterId :: string, segment.spellId :: string
	local profile = CameraPlan.profileOf(spellId)
	local spell = SpellConfig.ById[spellId]
	local school = if spell then spell.school else nil
	local cast, release, land, targets, rune, reaction = beats(segment)
	local finish = segment.finish
	if #targets == 0 and segment.targetId then
		targets = { segment.targetId }
	end
	local look = if rune then rune.look else nil
	local list: { Shot } = {}
	if not profile then
		return { makeShot("Impact", cast, finish, { anchor = targets, toward = { caster }, school = school }) }
	end
	local archetype = profile.archetype
	local selfOnly = #targets == 1 and targets[1] == caster
	local cuts = school ~= nil and CameraPlan.CutsToImpact[school] == true
	local everyone = ids({ caster, table.unpack(targets) })

	-- The caster: always first (everyone's spells are filmed, not just this player's).
	local split = release
	if profile.creature or archetype == "Area" or archetype == "BossAttack" then
		split = cast + (release - cast) * CameraPlan.CasterShare
	end
	table.insert(
		list,
		makeShot(if archetype == "BossAttack" then "Boss" else "Caster", cast, split, {
			anchor = { caster },
			toward = targets,
			school = school,
			moment = if archetype == "BossAttack" then "Release" else nil,
		})
	)

	if archetype == "Summon" or archetype == "Area" or archetype == "BossAttack" then
		-- The manifestation, low and wide (a creature) or high and wide (a storm over the row), then the hits together.
		-- It frames what manifests over its targets; the caster was the shot before (seen in Studio: with the caster
		-- too, a creature shot backed out of the arena). A caster shot folded into it brings the caster back in.
		local manifestKind: ShotKind = if archetype == "Area" and not profile.creature then "Area" else "Manifest"
		table.insert(
			list,
			makeShot(manifestKind, split, land, {
				anchor = targets,
				subjects = targets,
				toward = { caster },
				look = look,
				school = school,
			})
		)
		if #targets > 1 then
			table.insert(
				list,
				makeShot("Area", land, finish, { anchor = targets, toward = { caster }, school = school })
			)
		else
			table.insert(
				list,
				makeShot("Impact", land, finish, { anchor = targets, toward = { caster }, school = school, cut = cuts })
			)
		end
	elseif archetype == "Projectile" or archetype == "Lightning" or archetype == "Debuff" then
		if archetype == "Projectile" and land - release >= CameraPlan.MinShot * 0.75 and profile.tier >= 2 then
			table.insert(
				list,
				makeShot("Attack", release, land, {
					anchor = { caster },
					subjects = everyone,
					toward = targets,
					school = school,
					track = profile.track,
				})
			)
			table.insert(
				list,
				makeShot("Impact", land, finish, { anchor = targets, toward = { caster }, school = school })
			)
		else
			-- Basic spells: the caster, then the hit with the spell coming in (it flies into the impact framing).
			table.insert(
				list,
				makeShot("Impact", release, finish, {
					anchor = targets,
					toward = { caster },
					school = school,
					cut = cuts and archetype == "Lightning",
					track = profile.track,
				})
			)
		end
	else -- Shield, Heal, Buff: the caster, then whoever it lands on and the ward or bloom forming round them.
		local kind: ShotKind = if archetype == "Shield"
			then "Shield"
			elseif archetype == "Heal" then "Heal"
			else "Status"
		if selfOnly then
			list[1].duration = finish - cast -- one shot: the caster and their own ward
			list[1].kind = kind
		else
			-- Facing out from whoever it protects, not along the row toward the caster (seen in Studio: the shot looked
			-- along the players' row, past the caster's shoulder).
			table.insert(list, makeShot(kind, release, finish, { anchor = targets, school = school }))
		end
	end

	-- A team-up reaction: both elements and the reaction together, then the hit it brings.
	if reaction then
		local lastShot = list[#list]
		if reaction.at > lastShot.at and reaction.at < finish then
			lastShot.duration = reaction.at - lastShot.at
			local source = nil
			local who: { string? } = { reaction.toId }
			for _, index in segment.events do
				local e = events[index]
				if e.kind == "Reaction" then
					source = e.sourceId
					table.insert(who, e.sourceId)
					for _, id in (e :: any).partners or {} do -- P10p: a team-up frames everyone who took part
						table.insert(who, id)
					end
				end
			end
			table.insert(
				list,
				makeShot("Reaction", reaction.at, finish, {
					anchor = { reaction.toId },
					subjects = ids(who),
					toward = { source or caster },
					look = reaction.look,
					school = school,
				})
			)
		end
	end
	-- An enemy's charge broken by this spell: the gathered power collapsing on it.
	for _, index in segment.events do
		local e = events[index]
		if e.kind == "ChargeBroken" then
			local at = segment.start
			for _, cue in segment.cues do
				if cue.event == index then
					at = cue.at
				end
			end
			local lastShot = list[#list]
			if at > lastShot.at and at < finish then
				lastShot.duration = at - lastShot.at
				table.insert(
					list,
					makeShot("Boss", at, finish, { anchor = { e.casterId }, toward = { caster }, moment = "Broken" })
				)
			end
		end
	end
	local max = CameraPlan.MaxShots[profile.tier] or 4
	if reaction then
		max += 1 -- a team-up earns its own shot
	end
	return tidy(list, max)
end

local function eventIds(segment: Segment, events: { PresentationEvent }): { string }
	local list: { string? } = {}
	for _, cue in segment.cues do
		table.insert(list, cue.toId)
	end
	for _, index in segment.events do
		local e = events[index] :: any
		table.insert(list, e.participantId)
	end
	return ids(list)
end

-- Plans a round's shots. `cues` come from EffectPlan.plan(events) (with the same reduce-motion setting the effects use),
-- `finish` is when its effects end. Minimal and Off modes play the same shots more quietly (BattleCamera), so every
-- mode keeps the same timing.
function CameraPlan.plan(events: { PresentationEvent }, cues: { Cue }, finish: number): { Shot }
	local shots: { Shot } = {}
	for _, segment in segmentsOf(events, cues, finish) do
		if segment.finish - segment.start <= 0 then
			continue
		end
		if segment.kind == "Spell" and segment.casterId and segment.spellId then
			for _, s in spellShots(segment, events) do
				table.insert(shots, s)
			end
		elseif segment.kind == "Charge" and segment.casterId then
			-- An enemy winds up a charged attack: a low push-in on it as the power gathers, facing its target (seen in
			-- Studio: framing the target too put the camera low behind the players, the boss small between them).
			table.insert(
				shots,
				makeShot("Boss", segment.start, segment.finish, {
					anchor = { segment.casterId },
					toward = if segment.targetId then { segment.targetId } else nil,
					moment = "Charge",
				})
			)
		elseif segment.kind == "Boss" then
			local boss, summoned = nil, {}
			for _, index in segment.events do
				local e = events[index]
				if e.kind == "BossPhase" then
					boss = boss or e.participantId
				elseif e.kind == "Summoned" then
					boss = boss or e.sourceId
					table.insert(summoned, e.participantId)
				end
			end
			if boss then
				table.insert(
					shots,
					makeShot("Boss", segment.start, segment.finish, {
						anchor = { boss },
						subjects = ids({ boss, table.unpack(summoned) }),
						moment = if #summoned > 0 and #segment.events == #summoned then "Summon" else "Phase",
					})
				)
			end
		elseif segment.kind == "Fizzle" and segment.casterId then
			-- P13: the camera stays on the caster for the whole failed cast (no target, no manifestation); the pop's
			-- small jolt is FizzleFx's shake, which the battle camera scales by its setting.
			local spell = SpellConfig.ById[segment.spellId or ""]
			table.insert(
				shots,
				makeShot("Caster", segment.start, segment.finish, {
					anchor = { segment.casterId },
					school = if spell then spell.school else nil,
				})
			)
		elseif segment.kind == "Status" then
			-- Burns, regrowth and lost turns at once: one shot on everyone they touch.
			local who = eventIds(segment, events)
			if #who > 0 then
				table.insert(shots, makeShot("Status", segment.start, segment.finish, { anchor = who }))
			end
		end
		-- Passes: the camera holds (no shot of its own).
	end
	-- Shots never overlap and never run past the round's effects.
	table.sort(shots, function(a, b)
		return a.at < b.at
	end)
	for i, s in shots do
		local nextOne = shots[i + 1]
		local limit = if nextOne then nextOne.at else finish
		s.duration = math.max(math.min(s.at + s.duration, limit) - s.at, 0)
	end
	-- P10e: a caster's shot starts a little before their rune (in EffectPlan's pause before a cast), so the camera
	-- has arrived when the rune starts; the shot before gives up that time, keeping at least MinShot.
	for i = 2, #shots do
		local s, before = shots[i], shots[i - 1]
		if s.kind == "Caster" or (s.kind == "Boss" and s.moment == "Release") then
			local lead = math.min(CameraPlan.CasterLead, before.duration - CameraPlan.MinShot)
			if lead > 0 then
				s.at -= lead
				s.duration += lead
				before.duration -= lead
			end
		end
	end
	return shots
end

-- The planning view's subjects: every dais in the arena, so it holds still however many fighters stand on them.
CameraPlan.Figures = table.freeze({
	Players = table.freeze({ lift = 2.6, radius = 2.4 }),
	Enemies = table.freeze({ lift = 4.5, radius = 4.5 }),
})

-- A participant's sphere from its dais top (`ground`): its whole figure.
function CameraPlan.figure(team: string, ground: CameraFraming.Vec, scale: number?): CameraFraming.Sphere
	local f = CameraPlan.Figures[team] or CameraPlan.Figures.Players
	local k = scale or 1
	return { center = CameraFraming.add(ground, CameraFraming.vec(0, f.lift * k, 0)), radius = f.radius * k }
end

-- A caster's upper body and wand hand: a medium shot (seen in Studio: a full-figure one took in the other player
-- beside them).
function CameraPlan.casterSphere(aim: CameraFraming.Vec): CameraFraming.Sphere
	return { center = CameraFraming.add(aim, CameraFraming.vec(0, 1.9, 0)), radius = 2.2 }
end

-- P10f: the glyph a caster draws, hanging in front of them (Glyphs.Place), framed with them in their caster shot
-- (sized for an advanced spell's glyph; a boss's charged attack may reach past it).
function CameraPlan.glyphSphere(team: string, aim: CameraFraming.Vec, forward: CameraFraming.Vec): CameraFraming.Sphere
	local place = Glyphs.Place[team] or Glyphs.Place.Players
	local center = CameraFraming.add(
		CameraFraming.add(aim, CameraFraming.vec(0, place.up, 0)),
		CameraFraming.mul(CameraFraming.unit(CameraFraming.flat(forward)), place.forward)
	)
	return { center = center, radius = place.size * Glyphs.Scale[3] + 0.25 }
end

-- Scenes (P8e): what a pose is solved from, read off the arena by BattleCamera (tests build them from ArenaLayout).
-- `height` and `width`: the figure's live size where known (a boss is bigger than a Thornling).
export type Figure =
	{ team: string, ground: CameraFraming.Vec, aim: CameraFraming.Vec, height: number?, width: number? }
export type Scene = {
	axes: CameraFraming.Axes,
	figures: { [string]: Figure }, -- the battle's participants
	slots: { Figure }, -- every dais in the arena, filled or not (the planning view frames them all)
	looks: { [string]: CameraFraming.Sphere }?, -- live bounds of signature looks playing now, by look name
	cueAt: CameraFraming.Vec?, -- Attack shots that track: where the spell is now
}

function CameraPlan.sphereOf(figure: Figure): CameraFraming.Sphere
	if figure.height then
		local h = math.max(figure.height, 1)
		local r = math.max(h, figure.width or 0) / 2
		return { center = CameraFraming.add(figure.ground, CameraFraming.vec(0, h / 2, 0)), radius = r }
	end
	return CameraPlan.figure(figure.team, figure.ground)
end

local function spheresOf(scene: Scene, list: { string }, caster: string?): { CameraFraming.Sphere }
	local out = {}
	for _, id in list do
		local f = scene.figures[id]
		if f then
			if id == caster and f.team == "Players" then
				table.insert(out, CameraPlan.casterSphere(f.aim))
			else
				table.insert(out, CameraPlan.sphereOf(f))
			end
			if id == caster then
				local forward = if f.team == "Enemies"
					then CameraFraming.mul(scene.axes.forward, -1)
					else scene.axes.forward
				table.insert(out, CameraPlan.glyphSphere(f.team, f.aim, forward))
			end
		end
	end
	return out
end

local function across(scene: Scene, anchor: { string }): CameraFraming.Vec
	local f = scene.figures[anchor[1] or ""]
	local forward = scene.axes.forward
	return if f and f.team == "Enemies" then CameraFraming.mul(forward, -1) else forward
end

-- Whether a fighter the shot isn't about stands in the foreground of `pose`: nearer than its nearest subject and in
-- the frame.
function CameraPlan.cluttered(pose: CameraFraming.Pose, scene: Scene, shot: Shot, view: CameraFraming.Viewport): boolean
	local look = CameraFraming.unit(CameraFraming.sub(pose.lookAt, pose.position))
	local about: { [string]: boolean } = {}
	local nearest = math.huge
	for _, list in { shot.subjects, shot.anchor } do
		for _, id in list do
			local f = scene.figures[id]
			if f and not about[id] then
				about[id] = true
				local s = CameraPlan.sphereOf(f)
				nearest =
					math.min(nearest, CameraFraming.dot(CameraFraming.sub(s.center, pose.position), look) - s.radius)
			end
		end
	end
	local tanV = math.tan(math.rad(pose.fov / 2))
	for id, f in scene.figures do
		if not about[id] then
			local s = CameraPlan.sphereOf(f)
			local depth = CameraFraming.dot(CameraFraming.sub(s.center, pose.position), look)
			if depth > 0.5 and depth < nearest then
				local x, y = CameraFraming.project(pose, s.center, view.width, view.height)
				if x and y then
					local r = s.radius / (depth * tanV) * view.height / 2
					if x + r > 0 and x - r < view.width and y + r > 0 and y - r < view.height then
						return true
					end
				end
			end
		end
	end
	return false
end

-- The planning view's safe area: under the top bar and log line, above the hint line over the cards (HudLayout
-- rects, in pixels; seen in Studio: down to the cards, the players' daises sat on the hint). Phones keep down to the
-- cards: their battle view is short, and the hint line is narrow there.
function CameraPlan.planningSafe(
	layout: {
		topBar: CameraFraming.Rect,
		battleView: CameraFraming.Rect,
		hand: CameraFraming.Rect,
		hint: CameraFraming.Rect?,
		compact: boolean?,
	},
	height: number
): CameraFraming.Rect
	local top = layout.topBar.y + layout.topBar.h + 0.09 * height
	local bottom = if layout.hint and not layout.compact then layout.hint.y - 4 else layout.hand.y - 8
	return { x = layout.battleView.x, y = top, w = layout.battleView.w, h = math.max(bottom - top, 20) }
end

-- The tactical overview: every dais, behind the players and a little to the stage side.
function CameraPlan.planningPose(scene: Scene, view: CameraFraming.Viewport): CameraFraming.Pose
	local spheres = {}
	local back = CameraFraming.mul(scene.axes.forward, -1)
	for _, slot in scene.slots do
		table.insert(spheres, CameraPlan.sphereOf(slot))
		if slot.team == "Players" then
			-- The near edge of the players' daises (the camera stands behind them), so the dais shows whole.
			local edge = CameraFraming.add(slot.ground, CameraFraming.mul(back, ArenaBlueprint.DaisRadius))
			table.insert(spheres, { center = edge, radius = 0.4 })
		end
	end
	if #spheres == 0 then
		for _, f in scene.figures do
			table.insert(spheres, CameraPlan.sphereOf(f))
		end
	end
	return CameraFraming.shot(scene.axes, back, CameraPlan.Angles.Planning, spheres, view)
end

local function eased(t: number, ease: "Out" | "InOut"): number
	t = math.clamp(t, 0, 1)
	if ease == "Out" then
		return 1 - (1 - t) ^ 3
	end
	return t * t * (3 - 2 * t)
end
CameraPlan.eased = eased

-- A shot's pose `progress` (0..1) of the way through it. `planning` is the overview pose (Minimal leans off it).
-- The blend into the shot is BattleCamera's (blendSeconds).
function CameraPlan.pose(
	shot: Shot,
	scene: Scene,
	view: CameraFraming.Viewport,
	progress: number,
	o: { mode: Mode, reduce: boolean, planning: CameraFraming.Pose, yawOffset: number? }
): CameraFraming.Pose
	if o.mode == "Off" then
		return o.planning
	end
	local angle = CameraPlan.Angles[shot.kind] or CameraPlan.Angles.Status
	local motion = if shot.kind == "Boss" then CameraPlan.BossMotion else CameraPlan.motionOf(shot.school)
	if shot.kind == "Victory" or shot.kind == "Defeat" or shot.kind == "Entry" then
		motion = CameraPlan.SteadyMotion
	end
	local caster = if shot.kind == "Caster" then shot.anchor[1] else nil
	local spheres = spheresOf(scene, shot.subjects, caster)
	if #spheres == 0 then
		return o.planning
	end
	local look = shot.look and scene.looks and scene.looks[shot.look]
	if look and not (shot.kind == "Manifest" or shot.kind == "Area" or shot.kind == "Reaction") then
		look = nil
	end
	-- What picks a wide shot's angle (below): its subjects, and for a creature the largest it is framed at, so the
	-- choice holds while the creature shows and grows (seen in Studio: it swung mid-shot).
	local judged = table.clone(spheres)
	if shot.kind == "Manifest" then
		-- Framed for a creature from the start (before it shows, and as it grows), so the shot doesn't pump.
		local base = CameraFraming.middle(spheresOf(scene, shot.anchor)) or scene.axes.center
		local nominal = {
			center = CameraFraming.add(base, CameraFraming.vec(0, CameraPlan.Creature.lift, 0)),
			radius = CameraPlan.Creature.radius,
		}
		table.insert(judged, { center = nominal.center, radius = CameraPlan.Creature.maxRadius })
		if look then
			local mid = CameraFraming.middle({ nominal, look }) :: CameraFraming.Vec
			local r = math.max(
				CameraFraming.distance(nominal.center, mid) + nominal.radius,
				CameraFraming.distance(look.center, mid) + look.radius
			)
			look = { center = mid, radius = math.min(r, CameraPlan.Creature.maxRadius) }
		else
			look = nominal
		end
	end
	if look then
		table.insert(spheres, look)
	end
	local anchorMid = CameraFraming.middle(spheresOf(scene, shot.anchor, caster)) or scene.axes.center
	local facing = across(scene, shot.anchor)
	if shot.toward and #shot.toward > 0 then
		local toward = CameraFraming.middle(spheresOf(scene, shot.toward))
		if toward and CameraFraming.length(CameraFraming.flat(CameraFraming.sub(toward, anchorMid))) > 0.5 then
			facing = CameraFraming.sub(toward, anchorMid)
		end
	end
	local p = eased(progress, motion.ease)
	local drift = if o.reduce then 0 else motion.drift
	local shotView = view
	if (shot.kind == "Manifest" or shot.kind == "Area") and look then
		-- A creature or a storm may rise behind the top bar (the HUD stays over it): the safe area runs to the top.
		local s = view.safe
		shotView = { width = view.width, height = view.height, safe = { x = s.x, y = 0, w = s.w, h = s.y + s.h } }
	end
	local tuned = table.clone(angle)
	-- `yawOffset`: BattleCamera swings round a wall or tree in the way (staying on the stage side).
	local function framed(yaw: number, sway: number, by: { CameraFraming.Sphere }?): CameraFraming.Pose
		tuned.yaw = math.clamp(yaw + sway + (o.yawOffset or 0), 5, 175)
		return CameraFraming.shot(scene.axes, facing, tuned, by or spheres, shotView)
	end
	-- A wide shot with no room on the floor at its own angle takes the stage-side angle that needs the least lens
	-- (judged without the drift, so it holds for the whole shot), rather than framing tighter.
	local yaw = angle.yaw
	local held = shot.kind ~= "Planning" and shot.kind ~= "Entry"
	if (shot.kind == "Manifest" or shot.kind == "Area") and scene.axes.reach then
		local _, tight, need = CameraFraming.keepIn(framed(yaw, 0, judged), scene.axes)
		if tight then
			for _, other in CameraPlan.RoomYaws do
				local _, tighter, needed = CameraFraming.keepIn(framed(other, 0, judged), scene.axes)
				if needed < need then
					yaw, need = other, needed
				end
				if not tighter then
					break
				end
			end
		end
	end
	-- A fighter the shot isn't about standing in the foreground (seen in Studio: the other player's shoulder filled a
	-- side of a caster shot): turn a little until the view is clear, judged without the drift.
	-- No turn clears it (phones: the short view frames wide, so P2 stood at the edge of P1's caster shot): frame a
	-- little tighter, step by step, before turning again.
	if CameraPlan.Uncluttered[shot.kind] then
		local base, margin = yaw, tuned.margin
		local clear = false
		for _, tighter in CameraPlan.ClearMargins do
			tuned.margin = math.min(margin, tighter)
			for _, turn in CameraPlan.ClearTurns do
				if not CameraPlan.cluttered(framed(base + turn, 0), scene, shot, shotView) then
					yaw, clear = base + turn, true
					break
				end
			end
			if clear then
				break
			end
		end
		if not clear then
			tuned.margin = margin
		end
	end
	local pose = framed(yaw, drift * (p - 0.5))
	-- Ember pushes in, others barely: start further out and close in over the shot.
	local push = if o.reduce or shot.kind == "Victory" or shot.kind == "Defeat" then 0 else motion.push
	if push > 0 then
		local k = 1 + push * (1 - p)
		local toCam = CameraFraming.sub(pose.position, pose.lookAt)
		pose.position = CameraFraming.add(pose.lookAt, CameraFraming.mul(toCam, k))
	end
	-- Tracking: the aim follows the spell toward its target.
	if shot.track and scene.cueAt and not o.reduce then
		pose.lookAt = CameraFraming.lerp(pose.lookAt, scene.cueAt, 0.3 * p)
	end
	if pose.position.y < scene.axes.floor + CameraFraming.MinHeight then
		pose.position.y = scene.axes.floor + CameraFraming.MinHeight
	end
	if held then
		pose = CameraFraming.keepIn(pose, scene.axes) -- after the school's motion, which can swing it back out
	end
	if o.mode == "Minimal" then
		-- Stable framing: the overview leans a little toward the caster or target; wide shots stay on the overview.
		if shot.kind == "Manifest" or shot.kind == "Area" or shot.kind == "Status" or shot.kind == "Entry" then
			return o.planning
		end
		return CameraFraming.blend(o.planning, pose, CameraPlan.MinimalPull)
	end
	return pose
end

-- Seconds to blend into a shot (0: a cut). Minimal never cuts and moves gently; reduced motion keeps cuts (no motion)
-- but slows every blend.
function CameraPlan.blendSeconds(shot: Shot?, mode: Mode, reduce: boolean): number
	if mode == "Off" then
		return CameraPlan.ReturnSeconds
	end
	if not shot then
		return CameraPlan.ReturnSeconds -- back to the overview
	end
	local motion = if shot.kind == "Boss" then CameraPlan.BossMotion else CameraPlan.motionOf(shot.school)
	local blend = motion.blend
	if shot.cut and mode == "Full" then
		return 0
	end
	if mode == "Minimal" or reduce then
		blend = math.max(blend, 0.45)
	end
	return blend
end

-- How much of a look's own camera shake to use in a mode (P8e: restrained; none with reduce motion or Off).
function CameraPlan.shakeScale(mode: Mode, reduce: boolean, school: string?): number
	if reduce or mode == "Off" then
		return 0
	end
	local k = CameraPlan.motionOf(school).shake
	return if mode == "Minimal" then k * 0.4 else k
end

-- Bosses (P8e): enemy kinds with phases, stances or a storm.
function CameraPlan.isBoss(enemyKind: string?): boolean
	local kind = enemyKind and BattleRules.Enemies[enemyKind]
	return kind ~= nil and (kind.Phases ~= nil or kind.Stances ~= nil or kind.Storm ~= nil)
end

-- The opening: an establishing shot of the whole arena, then (a boss fight) a low reveal of the boss. Times are from the
-- moment the battle appears; the planning timer runs meanwhile and cards can be picked (picking one ends it).
function CameraPlan.entryShots(snapshot: CombatTypes.BattleSnapshot): { Shot }
	local boss = nil
	for _, p in snapshot.participants do
		if p.team == "Enemies" and CameraPlan.isBoss(p.enemyKind) then
			boss = p.id
			break
		end
	end
	local total = CameraPlan.EntrySeconds
	local list = { makeShot("Entry", 0, if boss then total * 0.55 else total, {}) }
	if boss then
		table.insert(list, makeShot("Boss", total * 0.55, total, { anchor = { boss }, moment = "Reveal", cut = true }))
	end
	return list
end

-- Boss moments at the start of a planning round (P8e): a stance that changed (the Colossus's Guard) or a vulnerable
-- opening. `before` and `after` are the shown snapshots of the last round and this one.
function CameraPlan.bossMoment(before: CombatTypes.BattleSnapshot?, after: CombatTypes.BattleSnapshot): Shot?
	if not before or before.battleId ~= after.battleId or after.round == before.round then
		return nil
	end
	local function statusOf(p: CombatTypes.ParticipantPublic?, kind: string): boolean
		if p then
			for _, s in p.statuses do
				if s.kind == kind then
					return true
				end
			end
		end
		return false
	end
	local old: { [string]: CombatTypes.ParticipantPublic } = {}
	for _, p in before.participants do
		old[p.id] = p
	end
	for _, p in after.participants do
		if p.team == "Enemies" and p.health > 0 and CameraPlan.isBoss(p.enemyKind) then
			local was = old[p.id]
			if statusOf(p, "Vulnerable") and not statusOf(was, "Vulnerable") then
				return makeShot("Boss", 0, CameraPlan.MomentSeconds, { anchor = { p.id }, moment = "Vulnerable" })
			end
			if was and statusOf(p, "Guarded") ~= statusOf(was, "Guarded") then
				return makeShot("Boss", 0, CameraPlan.MomentSeconds, { anchor = { p.id }, moment = "Stance" })
			end
		end
	end
	return nil
end

-- P10j: a rematch restarts the same battle (same battleId) once its outcome has been shown. The camera treats it as a
-- new fight: the outcome shot ends and the opening plays again. (Playtest: after a defeat and a rematch the camera
-- stayed on the defeat shot of the player for the whole new fight.)
function CameraPlan.isRematch(before: CombatTypes.BattleSnapshot?, after: CombatTypes.BattleSnapshot?): boolean
	return before ~= nil
		and after ~= nil
		and before.battleId == after.battleId
		and before.phase == "Finished"
		and after.phase ~= "Finished"
end

-- The outcome: the players from low (won) or from high above (lost), held until the battle closes.
function CameraPlan.outcomeShot(snapshot: CombatTypes.BattleSnapshot): Shot?
	if snapshot.phase ~= "Finished" or not snapshot.outcome then
		return nil
	end
	local players = {}
	for _, p in snapshot.participants do
		if p.team == "Players" then
			table.insert(players, p.id)
		end
	end
	local kind: ShotKind = if snapshot.outcome == "Victory" then "Victory" else "Defeat"
	return makeShot(kind, 0, 4, { anchor = players })
end

return table.freeze(CameraPlan)
