--!strict
local ArenaBlueprint = require("../src/shared/Art/ArenaBlueprint")
local ArenaLayout = require("../src/shared/Art/ArenaLayout")
local AssetRegistry = require("../src/shared/Art/AssetRegistry")
local BattleRules = require("@game/ReplicatedStorage/Shared/Spells/BattleRules")
local DuelCircle = require("../src/shared/Art/DuelCircle")
local SchoolConfig = require("../src/shared/Spells/SchoolConfig")
local CombatFixtures = require("@game/ReplicatedStorage/Shared/CombatFixtures")
local EffectPlan = require("../src/shared/Art/EffectPlan")
local HudLayout = require("../src/client/UI/HudLayout")
local Palette = require("../src/shared/Art/Palette")
local Glyphs = require("../src/shared/Art/Glyphs")
local SpellConfig = require("../src/shared/Spells/SpellConfig")

type Piece = ArenaBlueprint.Piece

local function find(pieces: { Piece }, name: string): Piece?
	for _, piece in pieces do
		if piece.name == name then
			return piece
		end
	end
	return nil
end

local function flatDistance(a: { x: number, z: number }, b: { x: number, z: number }): number
	return math.sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2)
end

-- Horizontal footprint radius of a piece (cylinders by radius, blocks by half-diagonal).
local function footprint(piece: Piece): number
	if piece.shape == "Cylinder" then
		return piece.radius :: number
	end
	local size = piece.size :: ArenaBlueprint.Vec
	return math.sqrt((size.x / 2) ^ 2 + (size.z / 2) ^ 2)
end

return function(T)
	local pieceSets =
		{ arena = ArenaBlueprint.Arena, enemy = ArenaBlueprint.Enemy, thornling = ArenaBlueprint.Thornling }

	T.test("A10: arena and enemy pieces are well formed", function()
		local materials = {}
		for _, name in ArenaBlueprint.Materials do
			materials[name] = true
		end
		for setName, pieces in pieceSets do
			local names = {}
			for _, piece in pieces do
				local label = `{setName}.{piece.name}`
				T.truthy(not names[piece.name], `{label} name is unique`)
				names[piece.name] = true
				T.truthy(Palette.Hex[piece.color] ~= nil, `{label} color {piece.color} is in the palette`)
				T.truthy(materials[piece.material], `{label} material {piece.material} is allowed`)
				if piece.shape == "Cylinder" then
					T.truthy((piece.radius or 0) > 0 and (piece.height or 0) > 0, `{label} has radius and height`)
				else
					local size = piece.size
					T.truthy(size ~= nil and size.x > 0 and size.y > 0 and size.z > 0, `{label} has a size`)
				end
				if piece.light then
					T.truthy(Palette.Hex[piece.light.color] ~= nil, `{label} light color is in the palette`)
				end
			end
		end
		T.truthy(find(ArenaBlueprint.Enemy, ArenaBlueprint.EnemyRoot) ~= nil, "enemy has its root part")
		T.truthy(find(ArenaBlueprint.Thornling, ArenaBlueprint.EnemyRoot) ~= nil, "Thornling has its root part")
	end)

	T.test("A10: arena stays inside the performance budget", function()
		local budget = ArenaBlueprint.Budget
		local lights = 0
		for _, piece in ArenaBlueprint.Arena do
			if piece.light then
				lights += 1
			end
		end
		T.truthy(#ArenaBlueprint.Arena <= budget.MaxArenaParts, `{#ArenaBlueprint.Arena} arena parts`)
		T.truthy(lights <= budget.MaxArenaLights, `{lights} arena lights`)
		T.truthy(#ArenaBlueprint.Enemy <= budget.MaxEnemyParts, `{#ArenaBlueprint.Enemy} enemy parts`)
		T.truthy(#ArenaBlueprint.Thornling <= budget.MaxEnemyParts, `{#ArenaBlueprint.Thornling} Thornling parts`)
	end)

	T.test("P10h: eight seals on one ring, evenly spaced, mirrored, clear of the center and of each other", function()
		T.equal(#ArenaLayout.Seals, 8, "eight combatant seals")
		local angles = {}
		local perTeam = { Players = 0, Enemies = 0 }
		for _, seal in ArenaLayout.Seals do
			local p = seal.position
			local key = `{seal.team} {seal.slot}`
			perTeam[seal.team] += 1
			local r = flatDistance(p, { x = 0, z = 0 })
			T.truthy(math.abs(r - ArenaLayout.SealRingRadius) < 0.02, `{key} on the seal ring ({r})`)
			T.truthy(r - ArenaLayout.SealRadius > ArenaLayout.RuneCircleRadius, `{key} clear of the star's ring`)
			T.truthy(r + DuelCircle.SealHalf < ArenaLayout.FloorRadius, `{key} on the floor`)
			T.truthy(if seal.team == "Players" then p.z < 0 else p.z > 0, `{key} on its team's half`)
			-- Evenly spaced: every seal 22.5 degrees off a multiple of 45, so 45 degrees from its neighbours.
			local off = (seal.angle - 22.5) % 45
			T.truthy(math.min(off, 45 - off) < 0.01, `{key} at {seal.angle} degrees`)
			table.insert(angles, math.floor((seal.angle % 360) + 0.5))
			-- Mirrored: the other half has a seal at the same x across the line through the center.
			local mirrored = false
			for _, other in ArenaLayout.Seals do
				if other.team ~= seal.team and other.position.x == p.x and other.position.z == -p.z then
					mirrored = true
				end
			end
			T.truthy(mirrored, `{key} has a mirror image on the other half`)
		end
		T.equal(perTeam.Players, 4, "four player seals")
		T.equal(perTeam.Enemies, 4, "four enemy seals")
		table.sort(angles)
		for i = 2, #angles do
			T.equal(angles[i] - angles[i - 1], 45, "45 degrees between neighbouring seals")
		end
		-- Neighbours' art (thorns and glow included) doesn't touch.
		local chord = 2 * ArenaLayout.SealRingRadius * math.sin(math.rad(22.5))
		T.truthy(chord > 2 * DuelCircle.SealHalf + 2, `room between seals ({chord})`)
		T.truthy(DuelCircle.ArtHalf < ArenaLayout.FloorRadius, "the floor art fits on the floor")
		T.truthy(
			math.abs(DuelCircle.ArtHalf - 21.75 * ArenaLayout.SealRingRadius / 15) < 0.05,
			"the floor art is scaled to the ring (build_circle.py)"
		)
	end)

	T.test("P10h: battles stand on seals; every seal has a marker on the floor, and there are no other pads", function()
		for _, slot in ArenaLayout.Slots do
			local seal = ArenaLayout.seal(slot.team, slot.slot)
			T.truthy(seal ~= nil, `{slot.team} {slot.slot} has a seal`)
			if seal then
				T.equal(slot.position.x, seal.position.x, "slot x on its seal")
				T.equal(slot.position.z, seal.position.z, "slot z on its seal")
			end
		end
		T.equal(ArenaLayout.ActiveSeals.Players, BattleRules.MaxPlayers, "player seals in use match the party limit")
		T.equal(ArenaLayout.ActiveSeals.Enemies, BattleRules.MaxEnemies, "enemy seals in use match the enemy limit")
		for _, seal in ArenaLayout.Seals do
			local marker = find(ArenaBlueprint.Arena, ArenaBlueprint.slotMarkerName(seal.team, seal.slot))
			T.truthy(marker ~= nil, `{seal.team} {seal.slot} has a marker`)
			if marker then
				T.equal(marker.position.x, seal.position.x, "marker x")
				T.equal(marker.position.z, seal.position.z, "marker z")
				T.equal(marker.position.y, 0, "marker on the floor (flat seals, no dais)")
				T.truthy(not marker.collide and marker.transparency == 1, "marker is invisible and not solid")
			end
		end
		-- Nothing else lies flat on the floor that could pass for a place to stand (no school pads, no daises).
		for _, piece in ArenaBlueprint.Arena do
			if piece.shape == "Cylinder" then
				T.truthy(piece.name == "Floor" or piece.name == "FloorRim", `{piece.name}: no discs but the floor`)
			end
		end
	end)

	T.test("P10h: seals light for who stands on them; enemies are hostile, empty seals dim", function()
		local empty = DuelCircle.look("Players", nil, nil)
		T.truthy(empty.alpha < 0.5 and empty.glow < 0.3, "an empty seal is dimmed")
		local enemy = DuelCircle.look("Enemies", { fallen = false }, nil)
		T.equal(enemy.ring, "Enemy", "enemies stand on the thorned ring")
		T.equal(DuelCircle.look("Enemies", nil, nil).ring, "Enemy", "an empty enemy seal keeps its ring")
		T.truthy(enemy.alpha == 1 and enemy.glow > empty.glow, "an enemy's seal is lit")
		for _, school in SchoolConfig.All do
			local look = DuelCircle.look("Players", { school = school.id, fallen = false }, nil)
			T.equal(look.ring, "Player", `{school.id} stands on the player ring`)
			T.equal(look.color, school.color, `{school.id}'s seal is its color`)
			T.truthy(look.color ~= enemy.color, `{school.id} doesn't share the hostile color`)
		end
		T.equal(
			DuelCircle.look("Players", { fallen = false }, nil).color,
			DuelCircle.Colors.ally,
			"unknown school: gold"
		)
		local fallen = DuelCircle.look("Players", { school = "Ember", fallen = true }, { target = true, cast = 1 })
		T.truthy(fallen.alpha < 1 and fallen.glow < 0.3 and fallen.pulse == 0, "a fallen fighter's seal fades")
		local aimed = DuelCircle.look("Enemies", { fallen = false }, { target = true })
		T.truthy(aimed.pulse > enemy.pulse and aimed.pulseRate > enemy.pulseRate, "a valid target pulses")
		local pointed = DuelCircle.look("Enemies", { fallen = false }, { target = true, hover = true })
		T.truthy(pointed.glow > aimed.glow and pointed.scale > 1, "the one pointed at brightens")
		local casting = DuelCircle.look("Players", { school = "Glacier", fallen = false }, { cast = 1 })
		T.truthy(casting.glow > 0.75 and math.abs(casting.spin) > 9, "a caster's seal flares and spins up")
		-- The casting glow: rises, holds while drawing, flashes at release, then dies away.
		T.equal(DuelCircle.castGlow(-0.1, 2.5), 0, "nothing before the cast")
		T.equal(DuelCircle.castGlow(1, 2.5), 1, "held while drawing")
		T.truthy(DuelCircle.castGlow(2.5, 2.5) > 1.5, "a flash as the spell goes off")
		T.equal(DuelCircle.castGlow(3.2, 2.5), 0, "gone after")
		T.equal(DuelCircle.mix("#000000", "#FFFFFF", 0.5), "#808080", "colors mix")
		for _, key in DuelCircle.Textures do
			local entry = AssetRegistry.get(key)
			T.truthy(entry ~= nil and entry.kind == "Image", `{key} is a registered image`)
		end
	end)

	T.test("A10: the Battle Gate is a tagged start point that blocks nothing", function()
		local gate = find(ArenaBlueprint.Arena, "BattleGate")
		T.truthy(gate ~= nil and gate.prompt ~= nil, "gate has a prompt")
		if not (gate and gate.prompt) then
			return
		end
		T.equal(gate.prompt.tag, "ArcaneBattleStart", "tag matches CombatServer")
		local d = flatDistance(gate.position, { x = 0, z = 0 })
		T.truthy(d > ArenaLayout.RuneCircleRadius, "gate is outside the rune circle")
		T.truthy(d + footprint(gate) < ArenaLayout.FloorRadius, "gate is on the floor")
		-- Nothing solid near the gate or a dais except the floor: players can reach the prompt and stand freely.
		local keepClear = { gate }
		for _, piece in ArenaBlueprint.Arena do
			if string.sub(piece.name, 1, 5) == "Dais_" then
				table.insert(keepClear, piece)
			end
		end
		for _, clear in keepClear do
			for _, piece in ArenaBlueprint.Arena do
				local same = piece == clear or piece.name == "Floor" or piece.name == "FloorRim"
				if not same and piece.collide then
					local gap = flatDistance(piece.position, clear.position) - footprint(piece) - footprint(clear)
					T.truthy(gap >= 2, `{piece.name} is at least 2 studs from {clear.name} ({gap})`)
				end
			end
		end
	end)

	T.test("A10: nothing tall stands between the battle camera and the fight", function()
		-- Horizontal angle from the camera's view direction. The daises and enemy sit within about 17 degrees, so
		-- anything taller than a dais that is nearer than the enemy must stay out past 24. Behind the enemy is scenery.
		local cam = ArenaLayout.Camera
		local look = { x = cam.lookAt.x - cam.position.x, z = cam.lookAt.z - cam.position.z }
		local function angleTo(p: ArenaBlueprint.Vec): number
			local d = { x = p.x - cam.position.x, z = p.z - cam.position.z }
			local dot = look.x * d.x + look.z * d.z
			local len = math.sqrt(look.x ^ 2 + look.z ^ 2) * math.sqrt(d.x ^ 2 + d.z ^ 2)
			return math.deg(math.acos(math.clamp(dot / len, -1, 1)))
		end
		-- P11: 22 (was 20): the outer player seals (3 and 4) sit 21.3 degrees off; the screen test below checks they
		-- are on screen and clear of the HUD panels.
		for _, slot in ArenaLayout.Slots do
			T.truthy(angleTo(slot.position) < 22, `{slot.team} {slot.slot} is in view`)
		end
		for _, piece in ArenaBlueprint.Arena do
			local top = piece.position.y + (if piece.size then piece.size.y / 2 else (piece.height or 0) / 2)
			local nearer = piece.position.z < (ArenaLayout.slot("Enemies", 1) :: any).position.z
			if top > 2 and piece.transparency ~= 1 and nearer then
				T.truthy(angleTo(piece.position) > 24, `{piece.name} is out of the camera's way`)
			end
		end
	end)

	T.test("A10 playtest: players stand above the cards and the enemy below the top bar", function()
		-- Pinhole projection of the battle camera, compared with HudLayout on the HUD test screens. Found in the
		-- first Studio playtest: the hand of cards covered the players.
		local cam = ArenaLayout.Camera
		local function v(p: { x: number, y: number, z: number }): { number }
			return { p.x, p.y, p.z }
		end
		local function sub(a: { number }, b: { number }): { number }
			return { a[1] - b[1], a[2] - b[2], a[3] - b[3] }
		end
		local function dot(a: { number }, b: { number }): number
			return a[1] * b[1] + a[2] * b[2] + a[3] * b[3]
		end
		local function cross(a: { number }, b: { number }): { number }
			return { a[2] * b[3] - a[3] * b[2], a[3] * b[1] - a[1] * b[3], a[1] * b[2] - a[2] * b[1] }
		end
		local function unit(a: { number }): { number }
			local l = math.sqrt(dot(a, a))
			return { a[1] / l, a[2] / l, a[3] / l }
		end
		local from = v(cam.position)
		local forward = unit(sub(v(cam.lookAt), from))
		local right = unit(cross(forward, { 0, 1, 0 }))
		local up = cross(right, forward)
		local function screenY(point: { number }, h: number): number
			local d = sub(point, from)
			return h / 2 - dot(d, up) / dot(d, forward) / math.tan(math.rad(cam.fieldOfView / 2)) * h / 2
		end

		local enemy = (ArenaLayout.slot("Enemies", 1) :: any).position
		for _, screen in { { 667, 375 }, { 844, 390 }, { 1024, 768 }, { 1280, 720 }, { 1920, 1080 }, { 1171, 576 } } do
			local w, h = screen[1], screen[2]
			local layout = HudLayout.compute(w, h, { left = 0, top = 58, right = 0, bottom = 0 }, 2, 1)
			for _, slot in ArenaLayout.Slots do
				if slot.team == "Players" then
					local feet = screenY({ slot.position.x, ArenaBlueprint.DaisHeight, slot.position.z }, h)
					T.truthy(feet < layout.hand.y - 6, `{w}x{h}: player {slot.slot} feet ({feet}) above the cards`)
				end
			end
			-- Enemy's head, with room under the top bar for the battle log.
			local head = screenY({ enemy.x, 9, enemy.z }, h)
			local limit = layout.topBar.y + layout.topBar.h + 0.08 * h
			T.truthy(head > limit, `{w}x{h}: enemy head ({head}) below the top bar and log`)
		end

		-- G24: a pack of enemies. Each one's body is on screen and not under the party or enemy panels, on every test
		-- screen. P11: with a full party and a full pack (four rows each), and the players too.
		local function screenX(point: { number }, w: number, h: number): number
			local d = sub(point, from)
			local halfWidth = math.tan(math.rad(cam.fieldOfView / 2)) * w / h
			return w / 2 + dot(d, right) / dot(d, forward) / halfWidth * w / 2
		end
		local function inside(x: number, y: number, r: any): boolean
			return x >= r.x and x <= r.x + r.w and y >= r.y and y <= r.y + r.h
		end
		for _, screen in { { 667, 375 }, { 844, 390 }, { 1024, 768 }, { 1280, 720 }, { 1920, 1080 }, { 1171, 576 } } do
			local w, h = screen[1], screen[2]
			local layout = HudLayout.compute(
				w,
				h,
				{ left = 0, top = 58, right = 0, bottom = 0 },
				BattleRules.MaxPlayers,
				BattleRules.MaxEnemies
			)
			for _, slot in ArenaLayout.Slots do
				local body = { slot.position.x, ArenaBlueprint.DaisHeight + 2.8, slot.position.z }
				local x, y = screenX(body, w, h), screenY(body, h)
				local label = `{w}x{h}: {slot.team} {slot.slot} at ({math.floor(x)}, {math.floor(y)})`
				T.truthy(x > 0 and x < w and y > 0 and y < layout.hand.y, `{label} is on screen above the cards`)
				T.truthy(not inside(x, y, layout.enemy), `{label} is not under the enemy panel`)
				T.truthy(not inside(x, y, layout.party), `{label} is not under the party panel`)
			end
		end
	end)

	T.test("A10: every spell has a visual whose template is in the asset registry", function()
		for _, spell in SpellConfig.All do
			local visual = EffectPlan.Visuals[spell.id]
			T.truthy(visual ~= nil, `{spell.id} has a visual`)
			if visual then
				T.truthy(AssetRegistry.get(visual.template) ~= nil, `{visual.template} is registered`)
				T.truthy(AssetRegistry.get(visual.sound) ~= nil, `{visual.sound} is registered`)
			end
		end
		for _, key in { "VfxImpact", "VfxBurn", "VfxGlacierShield" } do
			T.truthy(AssetRegistry.get(key) ~= nil, `{key} is registered`)
		end
	end)

	T.test("A10: a resolve round plays in order, every hit gets an impact", function()
		local events = CombatFixtures.resolveBatch().events
		local cues, finish = EffectPlan.plan(events)
		local last = -1
		for _, cue in cues do
			T.truthy(cue.at >= last, "cues are in time order")
			last = cue.at
			T.truthy(Palette.Hex[cue.color] ~= nil, `cue color {cue.color} is in the palette`)
			if cue.template then
				T.truthy(AssetRegistry.get(cue.template) ~= nil, `{cue.template} is registered`)
			end
			if cue.sound then
				T.truthy(AssetRegistry.get(cue.sound) ~= nil, `{cue.sound} is registered`)
			end
		end
		local damage, impacts = 0, 0
		for _, event in events do
			if event.kind == "Damage" then
				damage += 1
			end
		end
		for _, cue in cues do
			if cue.effect == "Impact" then
				impacts += 1
			end
		end
		T.equal(impacts, damage, "one impact per damage event")
		T.truthy(finish > 0 and finish < 15, `round plays in {finish}s`) -- P10g: 2.5 s casts (was under 10)

		-- The bolt lands before its impact; the static strike falls from the sky onto P1.
		local bolt, boltImpact, strike
		for _, cue in cues do
			if cue.effect == "Projectile" and cue.fromId == "P1" then
				bolt = cue
			elseif cue.effect == "Impact" and cue.toId == "E1" and cue.color == "Ember" then
				boltImpact = cue
			elseif cue.effect == "Strike" then
				strike = cue
			end
		end
		T.truthy(bolt and boltImpact and boltImpact.at >= bolt.at + bolt.duration, "bolt lands, then impact")
		T.truthy(strike and strike.toId == "P1" and strike.color == "Tempest", "static strike hits P1")
	end)

	T.test("A10: an all-enemy spell strikes each target and huge batches are capped", function()
		local events: { any } = {
			{ kind = "SpellCast", casterId = "P1", spellId = "tempest_thunder_drake", targetId = "E1" },
			{
				kind = "Damage",
				sourceId = "P1",
				targetId = "E1",
				amount = 300,
				absorbed = 0,
				spellId = "tempest_thunder_drake",
			},
			{
				kind = "Damage",
				sourceId = "P1",
				targetId = "E2",
				amount = 280,
				absorbed = 0,
				spellId = "tempest_thunder_drake",
			},
		}
		local cues = EffectPlan.plan(events)
		local struck = {}
		for _, cue in cues do
			if cue.effect == "Strike" then
				struck[cue.toId] = cue.scale
			end
		end
		T.truthy(struck.E1 and struck.E2, "both enemies struck")
		T.truthy(struck.E1 > 1, "drake strikes are bigger")

		local flood: { any } = {}
		for i = 1, 100 do
			table.insert(flood, { kind = "Passed", participantId = `P{i}` })
		end
		T.equal(#EffectPlan.plan(flood), EffectPlan.MaxCues, "cue count capped")
		T.equal(#EffectPlan.plan({}), 0, "nothing to play")
	end)

	T.test("A10: built assets say where they are and where they came from", function()
		for _, entry in AssetRegistry.All do
			if entry.status ~= "Needed" then
				T.truthy(entry.path ~= nil or entry.assetId ~= nil, `{entry.key} has a path or asset id`)
				T.truthy(entry.source ~= nil, `{entry.key} names its source`)
			end
		end
		for _, key in { "Arena", "HollowSentinelPlaceholder", "VfxEmberProjectile", "VfxImpact" } do
			T.equal((AssetRegistry.get(key) :: any).status, "Placeholder", `{key} is a placeholder now`)
		end
	end)

	T.test("A22: every enemy figure is registered and falls back to a built block placeholder", function()
		for id, kind in BattleRules.Enemies do
			local key = (kind :: any).Model
			local entry = AssetRegistry.get(key)
			T.truthy(entry ~= nil, `{id} figure {key} is registered`)
			local seen = {}
			while entry and entry.status ~= "Placeholder" and not seen[entry.key] do
				seen[entry.key] = true
				entry = if entry.fallback then AssetRegistry.get(entry.fallback) else nil
			end
			local path = entry and entry.path or ""
			T.truthy(string.find(path, "Assets/Enemies/", 1, true) ~= nil, `{key} falls back to a built placeholder`)
		end
		for _, entry in AssetRegistry.All do
			if entry.fallback then
				T.truthy(AssetRegistry.get(entry.fallback) ~= nil, `{entry.key} fallback {entry.fallback} exists`)
			end
		end
	end)

	T.test("P10f: every school has a glyph of smooth strokes, and a route the wand follows in order", function()
		local schools = {}
		for _, spell in SpellConfig.All do
			schools[spell.school] = true
		end
		for school in schools do
			local g = (Glyphs.BySchool :: any)[school] :: Glyphs.Glyph
			T.truthy(g ~= nil, `{school} has a glyph`)
			if not g then
				continue
			end
			for s, stroke in g.strokes do
				T.truthy(stroke.length > 0.4, `{g.name} stroke {s} is a real stroke`)
				for i, p in stroke.points do
					T.truthy(math.abs(p.x) <= 1.05 and math.abs(p.y) <= 1.05, `{g.name} stays inside its square`)
					if i > 1 then
						local q = stroke.points[i - 1]
						local d = math.sqrt((p.x - q.x) ^ 2 + (p.y - q.y) ^ 2)
						T.truthy(d <= Glyphs.Spacing * 1.05, `{g.name} stroke {s}: evenly sampled ({d})`)
					end
				end
			end
			for tier = 1, 4 do
				local phases = Glyphs.phases(school, tier)
				T.truthy(phases.trace >= 1.3 and phases.trace <= 2.2, `{g.name} traces in 1.3-2.2 s ({phases.trace})`)
				T.truthy(math.abs(phases.draw - phases.anticipation - phases.trace - phases.completion) < 1e-9, "draw")
				local route = Glyphs.route(g, phases.trace)
				local last = route[#route]
				T.truthy(
					math.abs(last.start + last.seconds - phases.trace) < 1e-6,
					`{g.name}: the route fills the trace`
				)
				local first = Glyphs.tipAt(g, route, 0)
				T.truthy(first.stroke == 1 and first.drawn < 1e-6, `{g.name} starts at its first stroke`)
				local final = Glyphs.tipAt(g, route, phases.trace + 1)
				T.truthy(final.stroke == #g.strokes and not final.lifting, `{g.name} ends on its last stroke`)
				local stroke, drawn, lifts = 1, 0, 0
				for step = 1, 200 do
					local tip = Glyphs.tipAt(g, route, phases.trace * step / 200)
					T.truthy(
						tip.stroke > stroke or (tip.stroke == stroke and tip.drawn >= drawn - 1e-9),
						`{g.name}: the wand only moves forward`
					)
					if tip.lifting and tip.stroke ~= stroke then
						lifts += 1
					end
					stroke, drawn = tip.stroke, tip.drawn
				end
				T.truthy(lifts <= #g.strokes - 1, `{g.name}: lifts only between strokes`)
			end
			if school == "Glacier" then
				T.truthy(#g.strokes >= 2, "Glacier lifts the wand between strokes")
			end
		end
		T.equal(Glyphs.tierOf("ember_cinder_bolt"), 1, "a basic spell")
		T.equal(Glyphs.tierOf("ember_inferno_wyrm"), 4, "a 4-cost summon")
		T.equal(Glyphs.tierOf("enemy_stormbreak"), 4, "a charged boss attack")
		T.truthy(Glyphs.phases("Ember", 4).draw > Glyphs.phases("Ember", 1).draw, "stronger spells take longer")
		for _, school in { "Ember", "Glacier", "Tempest", "Verdant", "Zephyr" } do
			local basic = Glyphs.phases(school, 1)
			T.truthy(
				math.abs(basic.draw - 2.5) < 1e-9,
				`a basic {school} cast goes off at 2.5 s (P10g: the user's pace)`
			)
			T.truthy(basic.anticipation >= 0.25 and basic.completion >= 0.25, `{school} still raises and finishes`)
		end
	end)

	T.test("A29: every cast draws its school's rune first; reduce motion shows it at once", function()
		local events = CombatFixtures.resolveBatch().events
		local casts = {}
		for _, event in events do
			if event.kind == "SpellCast" then
				table.insert(casts, event)
			end
		end
		local cues = EffectPlan.plan(events)
		local runes = {}
		for _, cue in cues do
			if cue.effect == "Rune" then
				table.insert(runes, cue)
			end
		end
		T.equal(#runes, #casts, "one rune per cast")
		for i, cast in casts do
			local rune = runes[i]
			local school = SpellConfig.ById[cast.spellId].school
			T.truthy(
				rune and rune.fromId == cast.casterId and rune.rune == school,
				`{cast.casterId} draws the {school} rune`
			)
			T.truthy(rune and rune.color == school, "in the school's color")
			local draw = Glyphs.phases(school, Glyphs.tierOf(cast.spellId)).draw
			T.truthy(rune and rune.drawSeconds == draw, "drawn over its school's and tier's time")
			T.truthy(rune and rune.tier == Glyphs.tierOf(cast.spellId), "with its power tier")
		end
		-- The bolt leaves once its rune is drawn.
		for _, cue in cues do
			if cue.effect == "Projectile" and cue.fromId == "P1" then
				T.truthy(cue.at >= runes[1].at + (runes[1].drawSeconds :: number), "bolt flies after the rune")
			end
		end

		local quick, quickFinish = EffectPlan.plan(events, { reduceMotion = true })
		local _, finish = EffectPlan.plan(events)
		for _, cue in quick do
			if cue.effect == "Rune" then
				T.equal(cue.drawSeconds, 0, "reduce motion: the rune isn't drawn stroke by stroke")
			end
		end
		T.truthy(quickFinish < finish, "reduce motion: the round plays faster")
	end)

	T.test("A31: heals and the G29 statuses get their own looks; a charm is not a burn", function()
		local events: { any } = {
			{ kind = "SpellCast", casterId = "P1", spellId = "ember_hearthfire", targetId = "P2" },
			{ kind = "Healed", sourceId = "P1", targetId = "P2", amount = 180, spellId = "ember_hearthfire" },
			{ kind = "SpellCast", casterId = "P1", spellId = "ember_stoke", targetId = "P2" },
			{ kind = "StatusApplied", targetId = "P2", status = "Charm", amount = 40 },
			{ kind = "StatusApplied", targetId = "E1", status = "Weakness", amount = 40 },
			{ kind = "StatusApplied", targetId = "E1", status = "Freeze", amount = 0, turns = 1 },
			{ kind = "StatusApplied", targetId = "E2", status = "Freeze", amount = 0, turns = 0 },
			{ kind = "StatusTick", targetId = "E1", status = "Freeze", amount = 0 },
		}
		local cues = EffectPlan.plan(events)
		local heals, statuses = {}, {}
		for _, cue in cues do
			T.truthy(Palette.Hex[cue.color] ~= nil, `{cue.effect} uses a palette color`)
			if cue.effect == "Heal" then
				table.insert(heals, cue)
			elseif cue.effect == "Status" then
				table.insert(statuses, cue)
			elseif cue.effect == "Projectile" then
				T.equal(cue.toId, "P2", "the buff's spark flies to the ally")
			end
		end
		T.equal(#heals, 1, "one heal look")
		T.equal(heals[1].toId, "P2")
		T.equal(#statuses, 5, "a look per status landing, and one for the lost turn")
		T.equal(statuses[1].status, "Charm")
		T.equal(statuses[1].color, "Ember")
		T.equal(statuses[2].status, "Weakness")
		T.equal(statuses[2].color, "Tempest")
		T.truthy(statuses[3].status == "Freeze" and not statuses[3].resisted, "the freeze takes")
		T.truthy(statuses[4].resisted == true and statuses[4].color == "Mist", "a resisted freeze cracks in grey")
		T.truthy(statuses[4].duration < statuses[3].duration, "and is over quicker")
		T.truthy(statuses[5].pulse == true and statuses[5].toId == "E1", "the frozen enemy's ice shivers")
		for i = 2, #statuses do
			T.truthy(statuses[i].at > statuses[i - 1].at, "looks play one after another")
		end

		-- Lasting looks (A batch 6: StatusFx, tested in StatusArt.spec): the cues about a status on someone say so.
		T.truthy(statuses[1].aura and statuses[3].aura and statuses[5].aura, "status cues play on their auras")
		-- G39: a charge is a small strike, then the spiral; a charge that gave nothing shows nothing.
		local charge = EffectPlan.plan({ { kind = "EnergyGained", targetId = "P2", amount = 3 } } :: { any })
		T.equal(#charge, 2)
		T.equal(charge[1].effect, "Strike")
		T.truthy(charge[2].effect == "Status" and charge[2].status == "Energy" and charge[2].at > charge[1].at)
		T.equal(#EffectPlan.plan({ { kind = "EnergyGained", targetId = "P2", amount = 0 } } :: { any }), 0)
		-- G40: a shatter is a Status cue; its damage lands a beat later as an ordinary impact.
		local shatter = EffectPlan.plan({
			{ kind = "Reaction", reaction = "ThermalShatter", sourceId = "P1", targetId = "E1" },
			{
				kind = "Damage",
				sourceId = "P1",
				targetId = "E1",
				amount = 212,
				absorbed = 0,
				reaction = "ThermalShatter",
			},
		} :: { any })
		T.truthy(shatter[1].effect == "Status" and shatter[1].status == "Shatter")
		T.truthy(shatter[2].effect == "Impact" and shatter[2].at > shatter[1].at)
		-- G43: a stun that took, one shrugged off (grey, like a resisted freeze), and the fizzle.
		local stun = EffectPlan.plan({
			{ kind = "StatusApplied", targetId = "E1", status = "Interrupt", amount = 0, turns = 1 },
			{ kind = "StatusApplied", targetId = "E1", status = "Interrupt", amount = 0, turns = 0 },
			{ kind = "StatusTick", targetId = "E1", status = "Interrupt", amount = 0 },
		} :: { any })
		T.truthy(stun[1].status == "Interrupt" and not stun[1].resisted and stun[1].color == "Tempest")
		T.truthy(stun[2].resisted and stun[2].color == "Mist")
		T.truthy(stun[3].status == "Interrupt" and stun[3].pulse)
		T.truthy(stun[2].aura and stun[3].aura, "a stun shrugged off and a fizzle play on the stun's aura")
		local burn = EffectPlan.plan({
			{ kind = "StatusApplied", targetId = "E1", status = "Burn", amount = 20, turns = 2 },
			{ kind = "StatusTick", targetId = "E1", status = "Burn", amount = 20 },
		} :: { any })
		T.truthy(burn[1].aura and not burn[1].pulse, "a burn landing forms its flames")
		T.truthy(burn[2].aura and burn[2].pulse, "a burn burning flares them")
		local reaction = EffectPlan.plan({
			{ kind = "Reaction", reaction = "LivingBastion", sourceId = "P1", targetId = "P2" },
		} :: { any })
		T.truthy(reaction[1] and not reaction[1].aura, "a reaction's one-off look is not a lasting status")
	end)
	T.test("A VFX: signature spells carry their look and cost on every beat, and no beat moves", function()
		local D = EffectPlan.Timing
		local cases = {
			{ spell = "ember_cinder_bolt", look = "CinderBolt", power = 1 },
			{ spell = "glacier_frost_lance", look = "FrostLance", power = 2 },
			{ spell = "tempest_static_strike", look = "StaticStrike", power = 2 },
			{ spell = "zephyr_wind_blade", look = "WindBlade", power = 2 },
			{ spell = "enemy_cinder_bolt", look = "CinderBolt", power = 1 },
			-- A batch 1: Ember's damage spells (Inferno Wyrm strikes each enemy; Smoldering Thorns is Kindle's enemy copy).
			{ spell = "ember_flame_serpent", look = "FlameSerpent", power = 3 },
			{ spell = "ember_inferno_wyrm", look = "InfernoWyrm", power = 4 },
			{ spell = "ember_wildfire_mark", look = "WildfireMark", power = 1 },
			{ spell = "enemy_smoldering_thorns", look = "Kindle", power = 2 },
			-- A batch 2: Glacier's damage spells (Hailstorm strikes each enemy; Rime Shackle's freeze keeps its own look).
			{ spell = "glacier_hailstorm", look = "Hailstorm", power = 3 },
			{ spell = "glacier_rime_shackle", look = "RimeShackle", power = 3 },
			{ spell = "enemy_frost_lance", look = "FrostLance", power = 2 },
			-- A batch 3: Tempest's damage spells (Thunder Drake dives on each enemy; Ball Lightning now drifts over as an
			-- orb). The enemy copies keep their looks; the Colossus's storm breaks in its own.
			{ spell = "tempest_thunder_drake", look = "ThunderDrake", power = 4 },
			{ spell = "tempest_ball_lightning", look = "BallLightning", power = 1 },
			{ spell = "tempest_spellbreaker", look = "Spellbreaker", power = 2 },
			{ spell = "tempest_thunderclap", look = "Thunderclap", power = 3 },
			{ spell = "tempest_chain_surge", look = "ChainSurge", power = 2 },
			{ spell = "enemy_static_strike", look = "StaticStrike", power = 2 },
			{ spell = "enemy_hollow_slam", look = "ThunderDrake", power = 3 },
			{ spell = "enemy_hollow_curse", look = "StaticHex", power = 1 },
			{ spell = "enemy_stormbreak", look = "Stormbreak", power = 1 },
			-- A batch 4: Verdant's blows (the Ancient Guardian's fist comes down as a strike).
			{ spell = "verdant_natures_touch", look = "NaturesTouch", power = 2 },
			{ spell = "verdant_ancient_guardian", look = "AncientGuardian", power = 4 },
			-- A batch 5: Zephyr's blows (Cyclone strikes each enemy; the Sky Sovereign throws its spear as a flight).
			{ spell = "zephyr_cyclone", look = "Cyclone", power = 3 },
			{ spell = "zephyr_gale_force", look = "GaleForce", power = 2 },
			{ spell = "zephyr_sky_sovereign", look = "SkySovereign", power = 4 },
		}
		for _, case in cases do
			local visual = EffectPlan.visualOf(case.spell) :: EffectPlan.Visual
			T.truthy(AssetRegistry.contentId(visual.sound) ~= nil, `{case.spell}'s launch sound has a real asset id`)
			local cues, _, landsAt = EffectPlan.plan({
				{ kind = "SpellCast", casterId = "P1", spellId = case.spell, targetId = "E1" },
				{ kind = "Damage", sourceId = "P1", targetId = "E1", amount = 120, absorbed = 0, spellId = case.spell },
			})
			local travel = if visual.effect == "Strike" then D.StrikeSeconds else visual.travel
			local hit = Glyphs.phases(SpellConfig.ById[case.spell].school, Glyphs.tierOf(case.spell)).draw + travel
			for _, cue in cues do
				T.equal(cue.look, case.look, `{case.spell} {cue.effect} beat has its look`)
				T.equal(cue.power, case.power, `{case.spell} {cue.effect} beat has its cost`)
				if cue.effect == "Impact" then
					T.truthy(math.abs(cue.at - hit) < 1e-6, `{case.spell} hits after the rune and the flight`)
				end
			end
			T.truthy(math.abs(landsAt[2] - hit) < 1e-6, `{case.spell}'s damage lands on its impact`)
		end
		local bloom = EffectPlan.plan({
			{ kind = "SpellCast", casterId = "P1", spellId = "verdant_bloom", targetId = "P2" },
			{ kind = "Healed", sourceId = "P1", targetId = "P2", amount = 140, spellId = "verdant_bloom" },
			{ kind = "Healed", targetId = "P2", amount = 30 },
		})
		T.equal(bloom[#bloom].effect, "Heal", "a regen tick still heals")
		T.equal(bloom[#bloom].look, nil, "a regen tick has no Bloom flower")
		T.equal(bloom[#bloom - 1].look, "Bloom", "Bloom's heal is the flower")
		local plain = EffectPlan.plan({
			{ kind = "Damage", sourceId = "E1", targetId = "P1", amount = 40, absorbed = 0 },
		})
		T.equal(#plain, 1, "a hit from no spell still lands")
		T.equal(plain[1].look, nil, "a hit from no spell (a reaction's) keeps the plain effect")
		-- A batches 1-5: every player spell has a look and a real launch sound. Support spells carry it on the cast and
		-- the flight (Hearthfire on its heal too); the status that lands after keeps its own look, and so does a burn tick.
		for _, spell in SpellConfig.All do
			if not spell.id:match("^enemy_") then
				local visual = EffectPlan.visualOf(spell.id) :: EffectPlan.Visual
				T.truthy(visual.look, `{spell.id} has a signature look`)
				T.truthy(AssetRegistry.contentId(visual.sound) ~= nil, `{spell.id}'s launch sound has a real asset id`)
			end
		end
		local support = {
			{
				spell = "ember_stoke",
				look = "Stoke",
				landing = { kind = "StatusApplied", targetId = "P2", status = "Charm", turns = 1 },
			},
			{
				spell = "ember_kindled_heart",
				look = "KindledHeart",
				landing = { kind = "StatusApplied", targetId = "P2", status = "Regen", turns = 3 },
			},
			{
				spell = "ember_phoenix_rite",
				look = "PhoenixRite",
				landing = { kind = "Revived", targetId = "P2", health = 210 },
			},
			{
				spell = "ember_kindle",
				look = "Kindle",
				target = "E1",
				landing = { kind = "StatusApplied", targetId = "E1", status = "Burn", turns = 3 },
			},
			{
				spell = "ember_hearthfire",
				look = "Hearthfire",
				landing = {
					kind = "Healed",
					sourceId = "P1",
					targetId = "P2",
					amount = 160,
					spellId = "ember_hearthfire",
				},
			},
		}
		for _, case in support do
			local cues = EffectPlan.plan({
				{ kind = "SpellCast", casterId = "P1", spellId = case.spell, targetId = case.target or "P2" },
				case.landing :: any,
				{ kind = "Healed", targetId = "P2", amount = 30 },
			})
			for _, cue in cues do
				local signed = cue.effect == "Rune"
					or cue.effect == "Projectile"
					or (cue.effect == "Heal" and cue.fromId ~= nil)
				T.equal(cue.look, if signed then case.look else nil, `{case.spell} {cue.effect}`)
			end
		end
		-- A batch 2: Glacier's shields form in their look, sent from the caster with the spell's sound; the taunt and the
		-- mirror that land after keep their own looks. Winter's Grace quenches burns in its own look; a shield a reaction
		-- adds (Living Bastion) and a shield spell without a look stay plain.
		local shields = {
			{ spell = "glacier_crystal_barrier", look = "CrystalBarrier", power = 1 },
			{ spell = "glacier_frozen_guard", look = "FrozenGuard", power = 2, after = "Taunt" },
			{ spell = "glacier_mirror_ice", look = "MirrorIce", power = 2, after = "Reflect" },
			{ spell = "glacier_glacial_bastion", look = "GlacialBastion", power = 2, everyone = true },
			{ spell = "glacier_winters_grace", look = "WintersGrace", power = 2, cleanse = true },
		}
		for _, case in shields do
			local events: { any } = {
				{ kind = "SpellCast", casterId = "P1", spellId = case.spell, targetId = "P2" },
			}
			if case.cleanse then
				table.insert(events, {
					kind = "Cleansed",
					sourceId = "P1",
					targetId = "P2",
					burns = 1,
					weakness = 0,
					freeze = false,
				})
			end
			table.insert(events, { kind = "ShieldGained", targetId = "P2", amount = 100 })
			if case.everyone then
				table.insert(events, { kind = "ShieldGained", targetId = "P1", amount = 100 })
			end
			if case.after then
				table.insert(
					events,
					{ kind = "StatusApplied", targetId = "P2", status = case.after, amount = 1, turns = 1 }
				)
			end
			local cues, _, landsAt = EffectPlan.plan(events)
			local shown = 0
			for i, cue in cues do
				if cue.effect == "Shield" then
					shown += 1
					T.equal(cue.look, case.look, `{case.spell}'s shield forms in its look`)
					T.equal(cue.power, case.power, `{case.spell}'s shield has its cost`)
					T.equal(cue.fromId, "P1", `{case.spell}'s shield comes from its caster`)
					T.truthy(
						AssetRegistry.contentId(cue.sound :: string) ~= nil,
						`{case.spell}'s shield has a real sound`
					)
				elseif cue.effect == "Status" and cue.status == "Regen" then
					T.equal(cue.look, case.look, `{case.spell}'s cleanse is in its look`)
				elseif cue.effect == "Status" then
					T.equal(cue.look, nil, `{case.spell}'s {cue.status} keeps its own look`)
				else
					T.equal(cue.effect, "Rune", `{case.spell} has a rune, then its shield ({i})`)
					T.equal(cue.look, case.look, `{case.spell}'s rune has its look`)
				end
			end
			T.equal(shown, if case.everyone then 2 else 1, `{case.spell} forms a shield on each ally`)
			T.truthy(landsAt[#landsAt] > 0, `{case.spell} lands after its rune`)
		end
		local bastion = EffectPlan.plan({
			{ kind = "SpellCast", casterId = "P1", spellId = "verdant_natures_touch", targetId = "P2" },
			{ kind = "Healed", sourceId = "P1", targetId = "P2", amount = 100, spellId = "verdant_natures_touch" },
			{ kind = "Reaction", reaction = "LivingBastion", sourceId = "P1", targetId = "P2" },
			{ kind = "ShieldGained", targetId = "P2", amount = 30 },
		})
		local reactionShield = bastion[#bastion]
		T.equal(reactionShield.effect, "Shield", "Living Bastion thickens the shield")
		T.equal(reactionShield.look, nil, "a reaction's shield is plain")
		T.equal(reactionShield.fromId, nil, "a reaction's shield is not sent from anyone")
		-- A batch 5: Zephyr's boost, hex, stun and wards land in the spell's look from the caster; the Momentum the spell
		-- builds keeps its own look. A ward that takes a hit plays in its spell's look; Momentum spent stays plain.
		local zephyr = {
			{ spell = "zephyr_tailwind", look = "Tailwind", power = 1, target = "P2", status = "Charm" },
			{ spell = "zephyr_headwind", look = "Headwind", power = 1, target = "E1", status = "Weakness" },
			{ spell = "zephyr_gale_force", look = "GaleForce", power = 2, target = "E1", status = "Interrupt" },
			{ spell = "zephyr_wind_veil", look = "WindVeil", power = 1, target = "P2", status = "Evade" },
			{ spell = "zephyr_deflection", look = "Deflection", power = 2, target = "P2", status = "Deflect" },
		}
		for _, case in zephyr do
			local cues = EffectPlan.plan({
				{ kind = "SpellCast", casterId = "P1", spellId = case.spell, targetId = case.target },
				{ kind = "StatusApplied", targetId = case.target, status = case.status, amount = 20, turns = 1 },
				{ kind = "StatusApplied", targetId = "P1", status = "Momentum", amount = 1 },
			} :: { any })
			local landed = false
			for _, cue in cues do
				if cue.status == "Momentum" then
					T.equal(cue.look, nil, `{case.spell}'s Momentum keeps its own look`)
				else
					T.equal(cue.look, case.look, `{case.spell} {cue.effect} beat has its look`)
					T.equal(cue.power, case.power, `{case.spell} {cue.effect} beat has its cost`)
				end
				if cue.effect == "Status" and cue.status == case.status then
					landed = true
					T.equal(cue.fromId, "P1", `{case.spell}'s {case.status} comes from its caster`)
				end
			end
			T.truthy(landed, `{case.spell} lands its {case.status}`)
		end
		local wards = {
			{ status = "Evade", look = "WindVeil", power = 1 },
			{ status = "Deflect", look = "Deflection", power = 2 },
		}
		for _, ward in wards do
			local cues = EffectPlan.plan({
				{ kind = "StatusTick", targetId = "P2", status = ward.status, amount = 0 },
				{ kind = "SpellCast", casterId = "E1", spellId = "enemy_cinder_bolt", targetId = "E2" },
			} :: { any })
			T.equal(cues[1].look, ward.look, `a {ward.status} ward takes the hit in its spell's look`)
			T.equal(cues[1].power, ward.power, `a {ward.status} ward plays at its spell's cost`)
			T.equal(cues[1].pulse, true, `a {ward.status} ward taking a hit is a pulse`)
			T.equal(cues[#cues].look, "CinderBolt", `the spell a {ward.status} ward turns keeps its own look`)
		end
		local spent = EffectPlan.plan({
			{ kind = "StatusTick", targetId = "P1", status = "Momentum", amount = 2 },
		} :: { any })
		T.equal(spent[1].look, nil, "Momentum spent stays plain")
		-- A batch 4: Renewal's regrowth, Life Bond's bond and Rebirth's revive land in the spell's look, grown from the
		-- caster (Kindled Heart's regrowth and Phoenix Rite's rebirth keep their own looks: see the support cases); a
		-- status a reaction adds keeps its own.
		local owned = {
			{
				spell = "verdant_renewal",
				look = "Renewal",
				power = 2,
				landing = { kind = "StatusApplied", targetId = "P2", status = "Regen", turns = 3 },
			},
			{
				spell = "verdant_life_bond",
				look = "LifeBond",
				power = 2,
				shield = true,
				landing = { kind = "StatusApplied", targetId = "P2", status = "Bond", turns = 2 },
			},
			{
				spell = "verdant_rebirth",
				look = "Rebirth",
				power = 4,
				landing = { kind = "Revived", sourceId = "P1", targetId = "P2", health = 280 },
			},
		}
		for _, case in owned do
			local events: { any } = {
				{ kind = "SpellCast", casterId = "P1", spellId = case.spell, targetId = "P2" },
			}
			if case.shield then
				table.insert(events, { kind = "ShieldGained", targetId = "P2", amount = 140 })
			end
			table.insert(events, case.landing)
			local cues, _, landsAt = EffectPlan.plan(events)
			for _, cue in cues do
				T.equal(cue.look, case.look, `{case.spell} {cue.effect} beat has its look`)
				T.equal(cue.power, case.power, `{case.spell} {cue.effect} beat has its cost`)
			end
			local landing = cues[#cues]
			T.equal(landing.effect, "Status", `{case.spell} lands its status last`)
			T.equal(landing.fromId, "P1", `{case.spell}'s {landing.status} grows from its caster`)
			T.truthy(
				math.abs(landsAt[#events] - landing.at) < 1e-6,
				`{case.spell}'s {landing.status} lands in its look`
			)
		end
		local reacted = EffectPlan.plan({
			{ kind = "SpellCast", casterId = "P1", spellId = "verdant_renewal", targetId = "P2" },
			{ kind = "Reaction", reaction = "LivingBastion", sourceId = "P1", targetId = "P2" },
			{ kind = "StatusApplied", targetId = "P2", status = "Regen", turns = 3 },
		})
		T.equal(reacted[#reacted].status, "Regen", "a reaction's regrowth still lands")
		T.equal(reacted[#reacted].look, nil, "a status a reaction adds keeps its own look")
		T.equal(reacted[#reacted].fromId, nil, "a reaction's status is not sent from anyone")
		-- A batch 4: Sanctuary flies nothing: its light falls on each ally in its look as the rune ends. Purify washes the
		-- ally clean in its look, then heals them in it.
		local sanctuary = EffectPlan.plan({
			{ kind = "SpellCast", casterId = "P1", spellId = "verdant_sanctuary", targetId = "P1" },
			{ kind = "Healed", sourceId = "P1", targetId = "P1", amount = 110, spellId = "verdant_sanctuary" },
			{ kind = "Healed", sourceId = "P1", targetId = "P2", amount = 110, spellId = "verdant_sanctuary" },
		})
		local beats = {}
		for _, cue in sanctuary do
			table.insert(beats, cue.effect)
			T.equal(cue.look, "Sanctuary", `Sanctuary's {cue.effect} has its look`)
			T.equal(cue.power, 3, `Sanctuary's {cue.effect} has its cost`)
		end
		T.equal(table.concat(beats, " "), "Rune Heal Heal", "Sanctuary heals each ally with nothing in flight")
		T.truthy(
			math.abs(sanctuary[2].at - Glyphs.phases("Verdant", 3).draw) < 1e-6,
			"Sanctuary's first heal lands as its rune ends"
		)
		local purified = EffectPlan.plan({
			{ kind = "SpellCast", casterId = "P1", spellId = "verdant_purify", targetId = "P2" },
			{ kind = "Cleansed", sourceId = "P1", targetId = "P2", burns = 2, weakness = 1, freeze = false },
			{ kind = "Healed", sourceId = "P1", targetId = "P2", amount = 60, spellId = "verdant_purify" },
		})
		table.clear(beats)
		for _, cue in purified do
			table.insert(beats, cue.effect)
			T.equal(cue.look, "Purify", `Purify's {cue.effect} has its look`)
			T.equal(cue.power, 1, `Purify's {cue.effect} has its cost`)
		end
		T.equal(table.concat(beats, " "), "Rune Projectile Status Heal", "Purify flies, washes, then heals")
		-- A batch 3: Storm Charge's charge leaps from its caster in its look (the motes after keep theirs); Spellbreaker's
		-- lance cracks the ward it dispels; Conductive Mark deals no damage, so it strikes each enemy it marks, and a
		-- status from a damage spell (Thunderclap's stun) or from a dart (Wildfire Mark) adds no strike of its own.
		for _, target in { "P2", "P1" } do
			local charged = EffectPlan.plan({
				{ kind = "SpellCast", casterId = "P1", spellId = "tempest_storm_charge", targetId = target },
				{ kind = "EnergyGained", targetId = target, amount = 3 },
			})
			T.equal(charged[2].effect, "Strike", `the charge strikes {target}`)
			T.equal(charged[2].look, "StormCharge", "in Storm Charge's look")
			T.equal(charged[2].fromId, "P1", "from its caster")
			T.truthy(AssetRegistry.contentId(charged[2].sound :: string) ~= nil, "with a real sound")
			T.equal(charged[3].status, "Energy", "the motes spiral in after")
			T.equal(charged[3].look, nil, "the motes keep their own look")
		end
		local broken = EffectPlan.plan({
			{ kind = "SpellCast", casterId = "P1", spellId = "tempest_spellbreaker", targetId = "E1" },
			{ kind = "Dispelled", targetId = "E1", shield = 120, charm = 0 },
			{
				kind = "Damage",
				sourceId = "P1",
				targetId = "E1",
				amount = 90,
				absorbed = 0,
				spellId = "tempest_spellbreaker",
			},
		})
		local order = {}
		for _, cue in broken do
			table.insert(order, cue.effect)
			T.equal(cue.look, "Spellbreaker", `Spellbreaker's {cue.effect} has its look`)
		end
		T.equal(table.concat(order, " "), "Rune Status Strike Impact", "the ward breaks, then the lance strikes")
		T.equal(broken[2].fromId, "P1", "the ward is cracked from the caster")
		local marked = EffectPlan.plan({
			{ kind = "SpellCast", casterId = "P1", spellId = "tempest_conductive_mark", targetId = "E1" },
			{ kind = "StatusApplied", targetId = "E1", status = "Mark", amount = 40 },
			{ kind = "StatusApplied", targetId = "E2", status = "Mark", amount = 40 },
			{ kind = "StatusApplied", targetId = "E3", status = "Mark", amount = 40 },
		})
		local struck, marks = {}, {}
		for _, cue in marked do
			if cue.effect == "Strike" then
				T.equal(cue.look, "ConductiveMark", "each enemy is struck in the mark's look")
				T.equal(cue.fromId, "P1", "from its caster")
				T.equal(cue.power, 2, "with its cost")
				struck[cue.toId :: string] = cue.at
			elseif cue.effect == "Status" then
				T.equal(cue.look, nil, "the mark's brackets keep their own look")
				marks[cue.toId :: string] = cue.at
			end
		end
		for _, id in { "E1", "E2", "E3" } do
			T.truthy(struck[id] and marks[id] and marks[id] > struck[id], `{id} is struck, then marked`)
		end
		local clapped = EffectPlan.plan({
			{ kind = "SpellCast", casterId = "P1", spellId = "tempest_thunderclap", targetId = "E1" },
			{
				kind = "Damage",
				sourceId = "P1",
				targetId = "E1",
				amount = 45,
				absorbed = 0,
				spellId = "tempest_thunderclap",
			},
			{ kind = "StatusApplied", targetId = "E1", status = "Interrupt", amount = 1, turns = 1 },
		})
		local branded = EffectPlan.plan({
			{ kind = "SpellCast", casterId = "P1", spellId = "ember_wildfire_mark", targetId = "E1" },
			{
				kind = "Damage",
				sourceId = "P1",
				targetId = "E1",
				amount = 35,
				absorbed = 0,
				spellId = "ember_wildfire_mark",
			},
			{ kind = "StatusApplied", targetId = "E1", status = "Mark", amount = 50 },
		})
		for name, cues in { Thunderclap = clapped, ["Wildfire Mark"] = branded } do
			local strikes = 0
			for _, cue in cues do
				if cue.effect == "Strike" then
					strikes += 1
				end
			end
			T.equal(strikes, if name == "Thunderclap" then 1 else 0, `{name}'s status adds no strike`)
		end
		for key, size in { "Ring", "Slash", "Shard", "Lance", "Petal", "Flame" } do
			T.truthy(AssetRegistry.get("VfxMesh" .. size) ~= nil, `mesh {key} is registered`)
		end
	end)
end
