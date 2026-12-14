--!strict
-- Round and balance rules for the prototype battle (G00). Owner: G. Tunable numbers only.
-- How they apply (T10/G10 implement this):
--   Round start: every participant gains Energy.PerRound (round 1 starts at Energy.Start), capped at Energy.Max,
--     and players draw back up to HandSize. An empty deck reshuffles the discard pile into the deck.
--   Planning: each participant picks one card and a target, or passes. Planning ends at PlanningSeconds or when
--     everyone has acted. No choice = pass. Unspent energy carries over.
--   Resolve: players in slot order, then enemies in slot order. A participant defeated earlier in the round does
--     not act. Casting spends the cost and discards the card. Damage hits shield first, then health.
--     Shields stack up to ShieldCap. Each Burn is tracked separately, up to MaxBurnsPerTarget per caster on a target
--     (G25; a new one past the limit replaces that caster's burn with the fewest turns left).
--   EndRound: burns tick in the order they were applied, then lose a turn. If every enemy is at 0 health: Victory.
--     If every player is at 0: Defeat. If MaxRounds has passed: Defeat.
-- Defeated players stay in the battle at 0 health and can't act; teammates can still win.
-- Disconnected players can't be attacked: enemies pick only connected players, spells aimed at them find another
--   target, and their burns pause until they return. If no connected player is left standing, it's a Defeat.

local ReactionConfig = require("./ReactionConfig")
local SpellExperiments = require("./SpellExperiments") -- P16: sims only

local BattleRules = {}

BattleRules.Player = table.freeze({
	MaxHealth = 700,
	HandSize = 5,
	CopiesPerSpell = 2, -- prototype deck: 2 of each of the six spells = 12 cards
	-- The prototype deck's spells (players with no school yet). Fixed at the G00 six, so new spells (G27) don't grow it.
	PrototypeSpells = table.freeze({
		"ember_cinder_bolt",
		"ember_flame_serpent",
		"glacier_frost_lance",
		"glacier_crystal_barrier",
		"tempest_static_strike",
		"tempest_thunder_drake",
	}),
})

BattleRules.Energy = table.freeze({
	Start = 2,
	PerRound = 2,
	Max = 8,
})

-- G29 mechanics:
--   Heal: health back up to max; a fallen participant can't be healed (not a valid target).
--   Charm / Weaken: the target's next spell that deals damage (direct or burn) deals Charm% more / Weaken% less; used
--     up by that spell. A new one replaces a weaker one of the same kind (they don't add up).
--   Freeze: the target loses its turn next round (all its actions; its cards and energy stay). After a freeze it
--     can't be frozen again for FreezeResistRounds rounds, so two players can't keep an enemy frozen.
--   Mark (trap, G36): the next spell damage the target takes, from anyone, is Mark% bigger; used up by that hit (only
--     the first hit of a spell). Burn ticks don't set it off. A new mark replaces a weaker one (they don't add up).
--     It lasts until it goes off; a dispel doesn't remove it.
--   Taunt (G37): for the rest of the round and Taunt.rounds more, single-target spells aimed at the taunter's side
--     must hit it (enemies plan for it, and a spell that lands while it holds is redirected). Spells that hit every
--     foe aren't affected. With two taunters the first in turn order draws them. A new taunt only extends it.
--   Reflect (G38): ReflectPercent of each spell hit the target takes from a foe (shield and health together, after
--     every bonus) goes straight back to that caster, until the pool (Reflect.amount) is spent. Burn ticks don't
--     trigger it, reflected damage is never reflected again, and a new pool replaces a smaller one. A dispel
--     doesn't remove it (no enemy has one yet).
--   Energy (G39): the target gains energy at once, up to its usual max (Energy.Max). One action a round, so it can't
--     chain: the energy is for a bigger spell next round (or an ally's spell this round, if they act later).
--   Thermal Shatter (G40, elemental; P10p: works alone too, and enemies can set it off on players): a Glacier spell's
--     direct hit on a burning target ends all its burns (anyone's, the caster's own included)
--     and deals ThermalShatterPercent of the burn damage they had left at once. It ignores boosts, marks and school
--     strengths (the burns already had them). Burn ticks and Glacier spells that deal no damage don't set it off.
--   Regen (G41): heals at the end of each round, after burns, up to max health; one at a time (a new one replaces it
--     only if it heals more in all). Paused while a player is away; a fallen participant isn't healed (or targeted).
--   Interrupt (G43): the target's next action this round fizzles; only one per round. P14: the fizzled spell spends
--     its card and energy (BattleRules.Interrupt.SpendsAction; G43 kept them), and does nothing else. Players' interrupts
--     land first because enemies act after players; an enemy interrupt (Static Snap) is quick enough to come before
--     players' ordinary spells (BattleRules.Interrupt). Freezes and interrupts share one rest: after either costs it
--     an action, it can't lose another to either for FreezeResistRounds rounds, so no one can be kept from acting.
--     Only interrupt effects interrupt: ordinary damage never does.
--   Revive (G44, FallenAlly spells): a fallen teammate who is still here comes back with Revive.percent of max health
--     and a clean slate (no shield, burns or other effects), once per battle. They act again from the next round.
--   Afflicted bonus (P3, Damage.afflictedBonus): that percent is added to the damage modifier if the target is
--     burning, marked, frozen (now or next round), stunned this round or weakened when the hit lands. It is checked
--     before the hit sets off a mark, so a marked target gets both.
--   Life Bond (P5, Bond): while it holds, Bond.percent of each spell hit on the ally (after marks and school strengths)
--     goes to the caster instead, through the caster's own shield. Only enemy spells; not burns, reflected damage or
--     reactions. It does nothing on the caster, and stops while the caster is down or away. One at a time (the newest).
--   Vitality (P5, Verdant's resource): see BattleRules.Vitality. Regeneration doesn't give charges (only spell heals),
--     so a heal that lands on full health gives nothing. An empowered spell adds empower x charges percent to its
--     damage (like a boost) and to its heals.
--   Cleanse (P9, G34): removes every burn on the target (anyone's), its weakness and a freeze that hasn't cost it a
--     turn yet. Boosts, shields and other good effects stay. It works on a target with nothing to remove (shown as
--     nothing cleansed), and the spell's other effects still land.
--   Team-up reactions (P7, ReactionConfig; P10p corrected this note): a spell meets what a spell of another school,
--     cast by someone else, left behind (the caster's own burns, shields and Delays never count). Schools are the
--     spells' schools, not the players'. Each goes off on one hit or heal, and its own damage or shield never sets off
--     another. Only player spells set them off, except Overcharge, which an enemy's spell can set off on a player
--     burning from another enemy (an enemy reaction).
--     Overcharge: a Tempest spell's direct hit on a target takes one turn off each burn another caster put on it
--       (ending those on their last turn) and deals ReactionConfig percent of those ticks at once, like Thermal
--       Shatter's burst.
--     Stormguard: a damaging Tempest spell from a player whose shield came from someone else's Glacier spell gets
--       ReactionConfig percent added to its damage modifier (the shield isn't spent). A shield remembers the school
--       and caster of the last spell that added to it, and forgets them when it breaks.
--     Living Bastion: a Verdant heal on a target whose shield came from someone else's Glacier spell adds
--       ReactionConfig percent of the heal (before the health cap) to that shield, up to ShieldCap.
--     Wildfire (P7b): a player's Zephyr spell's direct hit on a target raises each burn another caster put on it by
--       ReactionConfig percent per turn for the rest of that burn. A burn is fanned once.
--     Thunderstorm (P7b): a single-target Tempest hit from a player on a target holding a Delay another caster put on
--       it (active or starting next round) deals ReactionConfig percent of that hit (shield included) to every other
--       living foe at once. Those arcs ignore boosts and school strengths and set off nothing.
--     Second Wind (P7b): a player's Verdant Heal or Regen on another player holding Momentum heals ReactionConfig
--       percent more (Regen: per turn).
--   School strengths: each enemy kind takes more or less damage from some schools (EnemyKind.SchoolDamage).
-- Damage order: roll, caster's power (gear/kind), the caster's charm and weaken plus the target's mark and any
-- afflicted bonus, then the target's school strength.
BattleRules.FreezeResistRounds = 1
BattleRules.ReflectPercent = 50 -- G38
BattleRules.ThermalShatterPercent = ReactionConfig.ById.ThermalShatter.percent -- G40 (125)
-- P5: Verdant charges. A Verdant spell's healing gives one charge per HealPerCharge it actually restores (overhealing
-- gives none), up to Max. Spells with `empower` spend them all.
BattleRules.Vitality = table.freeze({ Max = 3, HealPerCharge = 60 })
-- P6: Zephyr charges. A Zephyr spell with `momentum` gives that many when it lands, up to Max; spells with `empower`
-- spend them all. While held, each charge takes Guard percent off enemy spell damage to the Zephyr (riding the wind),
-- and PriorityAt or more adds Priority to its initiative (initiative battles only).
BattleRules.Momentum = table.freeze({ Max = 3, Guard = 5, PriorityAt = 2, Priority = 1 })
-- P6: after a Wind Veil or Deflection takes a hit, that participant can't be warded again for this many rounds after
-- (a new ward cast then is shrugged off), so one card can't cancel every enemy turn.
BattleRules.WardRestRounds = 1

-- P9: telegraphs and charged attacks.
--   Telegraphs: enemies choose this round's actions when planning starts, and the snapshot shows them (spell and
--     target) while players plan. A target can still change when the spell lands (the target fell, or a taunt).
--   Charged attacks (Spell.charge): cast like any spell (paid, telegraphed, card spent) but they only wind up; they go
--     off `charge` rounds later as that enemy's first action, at the target they were aimed at (re-checked then). A
--     freeze or interrupt that would cost the enemy that action breaks the charge instead, and the spell is lost.
--     Players act first, so an interrupt in the landing round (or a freeze the round before) is always in time.
-- Initiative (P9, G42): the long-term order rules (Initiative.luau). Enabled false keeps the legacy player-first order
-- live until boss playtests, regression and the comparison sims are done and it is approved. Until then the
-- development flag turns it on: in Studio only, the DevAttribute attribute (true) on ServerScriptService orders every
-- new battle by initiative. Quick: priority of defensive spells and interrupts. Slow: priority of spells costing
-- SlowCost or more and of charged attacks. PlayerBonus: added to every player's score, to keep most of the old
-- player advantage (ties still go to players).
-- P14: interrupts (enemy interrupts are telegraphed during Planning like every enemy action).
--   SpendsAction: a fizzled spell spends its card and energy (false: G43, both stay).
--   PlayerShieldBlocks: when a shield soaks every point of an interrupting spell's damage to a player, the interrupt
--     doesn't take (shown as shrugged off). Enemies' shields don't block players' interrupts.
--   Priority: the casting priority an enemy kind gives its interrupt (EnemyKind.Priorities). With initiative, that ties
--     players' quick spells (Quick + PlayerBonus; ties go to players) and beats their ordinary ones. In the legacy order
--     (initiative off), an enemy action with this priority or more is moved to right after players' quick spells
--     (shields, wards, taunts, interrupts), so the same counterplay works either way.
BattleRules.Interrupt = table.freeze({
	SpendsAction = true,
	PlayerShieldBlocks = true,
	Priority = 2,
})

BattleRules.Initiative = table.freeze({
	Enabled = false,
	DevAttribute = "InitiativeDev",
	Quick = 1,
	Slow = -1,
	SlowCost = 4,
	PlayerBonus = 1,
})

BattleRules.PlanningSeconds = 30
BattleRules.MaxRounds = 20

-- P15 (experimental, off): finite decks. A player's draw pile never refills: cast, fizzled and discarded cards are
-- gone for the rest of the fight (enemies still reshuffle). Hands still draw back up to Player.HandSize each round and
-- unplayed cards stay. Players may discard cards from their hand while planning (free, it isn't their action). The
-- round limit stops deciding fights: a player with no cards left in hand or deck passes on their own; once every
-- connected, living player is out at a round's start, the fight is lost at the end of the ExhaustedGraceRounds-th
-- such round (nil: fight on until the party falls). SafetyRounds is a server-only backstop against endless fights
-- (Defeat). The deck is rebuilt from the player's saved deck every fight and rematch.
-- On: Enabled, or (in Studio only) the DevAttribute attribute (true) on ServerScriptService.
-- DeckCapacity is the proposed deck size; the deck editor and saves still use ProgressionConfig.Deck (6-16 cards,
-- 3 copies) until a change is approved. The sims use it (tests/balance).
-- P17: the wand, a basic attack every player always has (no card used, no energy, no team-up, no charm, weakness or
-- mark). Off: a development flag (Studio only, the DevAttribute on ServerScriptService) or a battle's config. With
-- finite decks a player out of cards keeps fighting with it, so running out no longer ends the battle (the 50-round
-- safety stays). Cast as the card `CardId`, which is never in the hand and never used up.
BattleRules.Wand = table.freeze({
	Enabled = false,
	DevAttribute = "WandDev",
	CardId = "wand", -- the attack itself (damage, look) comes from the player's wand: Equipment
})

BattleRules.FiniteDeck = table.freeze({
	Enabled = false,
	DevAttribute = "FiniteDeckDev",
	DeckCapacity = 20,
	SafetyRounds = 50,
	ExhaustedGraceRounds = 1 :: number?,
})
BattleRules.ShieldCap = 300
BattleRules.MaxBurnsPerTarget = 3 -- per caster (G25)
BattleRules.MaxPlayers = 4 -- P11: was 2 (ArenaLayout.ActiveSeals, enemy health past two players)

-- P9: a boss phase. It starts at the start of the first round the boss is below `below` percent of its health (phases
-- go in order; a big hit can start two at once). `summon`: an enemy kind it calls in, `summonPerPlayer` of them per
-- player (only while there are free enemy slots; they fall with the boss). `energyBonus`: more energy each round (times
-- its actions). `addCards`: copies shuffled into its deck (times its actions). `toHand`: one of that spell straight
-- into its hand, so the phase shows at once.
export type BossPhase = {
	below: number,
	name: string,
	summon: string?,
	summonPerPlayer: number?,
	energyBonus: number?,
	addCards: { [string]: number }?,
	toHand: string?,
}

-- P9: the Stormbound Colossus's storm. `perRound` charge at each round's start (+`guardBonus` in a Guard round); at
-- `max` it empties into `spell` (a charged attack, straight into its hand). Once that goes off (or is broken), the
-- Colossus is Vulnerable for `vulnerableRounds` rounds: it takes `vulnerablePercent` more damage and doesn't act.
export type Storm = {
	max: number,
	perRound: number,
	guardBonus: number,
	spell: string,
	vulnerableRounds: number,
	vulnerablePercent: number,
}

export type EnemyKind = {
	Id: string,
	DisplayName: string,
	BaseHealth: number,
	HealthPerExtraPlayer: number, -- the second player
	-- P11: each player past two (the third and fourth); nil: HealthPerExtraPlayer. A party of N deals about N players'
	-- damage, so this is about half its two-player health to keep 3-4 player fights as long as duos.
	HealthPerPlayerPastTwo: number?,
	HandSize: number,
	Deck: { [string]: number }, -- spell id -> copies (times the player count when ScalesWithPlayers)
	-- true: one action per player each round, with energy, hand and deck multiplied by the player count.
	-- false: one action a round however many players there are (packs of small enemies).
	ScalesWithPlayers: boolean,
	Power: number, -- percent added to (negative: taken off) the damage of its spells
	Model: string, -- AssetRegistry key of its figure in the arena
	SchoolDamage: { [string]: number }?, -- G29: school -> percent more (negative: less) damage it takes from that school
	Phases: { BossPhase }?, -- P9: bosses only
	-- P9: stances: it alternates Offense (odd rounds) and Guard (even rounds). In Guard it takes guardPercent less spell
	-- damage and only shields (or unleashes its storm).
	Stances: { guardPercent: number }?,
	Storm: Storm?, -- P9
	Initiative: number?, -- G42: its character initiative modifier (only in battles ordered by initiative); nil: 0
	-- G42: its own casting priority for some spells (replacing SpellSpeed.of for them), e.g. a quick strike.
	Priorities: { [string]: number }?,
	-- P14: rounds before it can plan that spell again (planned in round r: next in round r + n).
	Cooldowns: { [string]: number }?,
	-- P10c: a scripted enemy (the guided first battle): the spell it casts each round, in order ("" for none; past the
	-- end it repeats the last). It holds only that spell, with the energy for it, whatever its deck.
	Script: { string }?,
}

export type Encounter = {
	Id: string, -- also the enemy kind passed to rewards and quests (ProgressionConfig.BattleRewards, Defeat steps)
	DisplayName: string,
	Enemies: { string }, -- EnemyKind ids, in arena slot order
	EnemiesPerExtraPlayer: { string }?, -- added for each player after the first (up to MaxEnemies)
}

-- The Hollow Sentinel: one big enemy that scales with the number of players at battle start: more health, and one
-- action per player each round. Its energy gain, energy cap and hand size are multiplied by the player count too.
-- The enemy picks its targets each action, so it can spread or focus attacks (G10's AI decides).
BattleRules.Enemy = table.freeze({
	Id = "hollow_sentinel",
	DisplayName = "Hollow Sentinel",
	BaseHealth = 850,
	HealthPerExtraPlayer = 250,
	HealthPerPlayerPastTwo = 650, -- P11
	HandSize = 4,
	-- Enemy deck: spell id -> copies per player in the battle. Enemies use their own spells (SpellConfig.Enemy, G33).
	Deck = table.freeze({
		enemy_cinder_bolt = 2, -- P9: one became a Hollow Curse
		enemy_static_strike = 3,
		enemy_frost_lance = 2,
		enemy_crystal_barrier = 2,
		enemy_hollow_curse = 2, -- P9
	}),
	ScalesWithPlayers = true,
	Power = 0,
	Model = "HollowSentinel",
	SchoolDamage = table.freeze({ Glacier = 10, Tempest = 10 }), -- G29: frost and lightning crack stone
} :: EnemyKind)

-- Thornlings (G24): small bramble creatures that come in packs (two, plus one per extra player). Each acts once a
-- round and hits a quarter softer than a player, so a pack rewards spells that strike every enemy (Thunder Drake)
-- and shields for the team (Crystal Barrier).
local THORNLING: EnemyKind = table.freeze({
	Id = "thornling",
	DisplayName = "Thornling",
	BaseHealth = 400,
	HealthPerExtraPlayer = 250,
	HandSize = 3,
	Deck = table.freeze({
		enemy_cinder_bolt = 3,
		enemy_static_strike = 1,
		enemy_smoldering_thorns = 2, -- P9
	}),
	ScalesWithPlayers = false,
	Power = -25,
	Model = "Thornling",
	SchoolDamage = table.freeze({ Ember = 10 }), -- G29: brambles burn
	-- G42: thorn whips lash out quickly: ahead of players' slow spells (still after their ordinary ones).
	Priorities = table.freeze({ enemy_static_strike = 1 }),
} :: EnemyKind)

-- P9: what the Sentinel boss calls in: small thornlings, weaker than a pack's (a boss's helpers, not a second fight).
local BRAMBLE_SPROUT: EnemyKind = table.freeze({
	Id = "bramble_sprout",
	DisplayName = "Bramble Sprout",
	BaseHealth = 180,
	HealthPerExtraPlayer = 0,
	HandSize = 2,
	Deck = table.freeze({ enemy_cinder_bolt = 2 }),
	ScalesWithPlayers = false,
	Power = -50,
	Model = "Thornling",
	SchoolDamage = table.freeze({ Ember = 10 }),
} :: EnemyKind)

-- P9: the Hollow Sentinel as a boss (its own start point; the plain Sentinel stays the first fight). Three phases:
-- standard attacks and shields; then it calls Bramble Sprouts; then it winds up Hollow Slams, which a
-- shield, healing, a taunt, an interrupt or a freeze can answer (all telegraphed a round ahead).
local SENTINEL_BOSS: EnemyKind = table.freeze({
	Id = "hollow_sentinel_boss",
	DisplayName = "Hollow Sentinel",
	BaseHealth = 900,
	HealthPerExtraPlayer = 300,
	HealthPerPlayerPastTwo = 650, -- P11
	HandSize = 4,
	Deck = table.freeze({
		enemy_cinder_bolt = 2,
		enemy_static_strike = 3,
		enemy_frost_lance = 2,
		enemy_crystal_barrier = 2,
		enemy_hollow_curse = 2,
	}),
	ScalesWithPlayers = true,
	Power = 0,
	Model = "HollowSentinel",
	SchoolDamage = table.freeze({ Glacier = 10, Tempest = 10 }),
	Phases = table.freeze({
		table.freeze({ below = 67, name = "The Thicket Wakes", summon = "bramble_sprout", summonPerPlayer = 1 }),
		table.freeze({
			below = 34,
			name = "Hollow Fury",
			energyBonus = 1,
			addCards = table.freeze({ enemy_hollow_slam = 1 }),
			toHand = "enemy_hollow_slam",
		}),
	}),
} :: EnemyKind)

-- P9: the Stormbound Colossus: a second boss with its own rhythm. It alternates attacking and guarding (both shown
-- on its row), builds a storm a little faster while guarding, and when the storm is full it winds up Stormbreak
-- against every player (telegraphed). After Stormbreak (or if a freeze or interrupt breaks it) it is Vulnerable for a
-- round: it takes half again as much damage and can't act.
local COLOSSUS: EnemyKind = table.freeze({
	Id = "stormbound_colossus",
	DisplayName = "Stormbound Colossus",
	BaseHealth = 1150, -- P10b: was 1250 (fights ran into the round limit)
	HealthPerExtraPlayer = 350,
	HealthPerPlayerPastTwo = 700, -- P11
	HandSize = 4,
	Deck = table.freeze({
		enemy_static_strike = 3,
		enemy_frost_lance = 2,
		enemy_cinder_bolt = 2,
		enemy_crystal_barrier = 3,
		enemy_static_snap = 1, -- P14
	}),
	ScalesWithPlayers = true,
	Power = 10, -- it attacks only every other round, so it hits harder
	Model = "HollowSentinel", -- its own figure is an art item (AssetRegistry); the Sentinel's stands in
	SchoolDamage = table.freeze({ Ember = -10, Glacier = 10, Tempest = 10 }), -- storm-soaked: fire gutters, frost and lightning bite
	Stances = table.freeze({ guardPercent = 30 }), -- P10b: was 40
	Storm = table.freeze({
		max = 6,
		perRound = 1,
		guardBonus = 1,
		spell = "enemy_stormbreak",
		vulnerableRounds = 1,
		vulnerablePercent = 50,
	}),
	-- P14: Static Snap goes before players' ordinary spells, once every three rounds at most.
	Priorities = table.freeze({ enemy_static_snap = 2 }),
	Cooldowns = table.freeze({ enemy_static_snap = 3 }),
} :: EnemyKind)

-- P10c: the guided first battle's enemy: a new player's first solo fight at the Battle Gate or the Sentinel Stone
-- (GuideConfig). Its script shows each basic in turn: a light hit, a shield, then a charged blow telegraphed a round
-- ahead (released in round 4), then light hits. Low health: about 4-6 rounds, hard to lose.
local TRAINING: EnemyKind = table.freeze({
	Id = "training_sentinel",
	DisplayName = "Training Sentinel",
	BaseHealth = 450,
	HealthPerExtraPlayer = 0,
	HandSize = 1,
	Deck = table.freeze({ training_spark = 1 }),
	ScalesWithPlayers = false,
	Power = 0,
	Model = "HollowSentinel",
	Script = table.freeze({ "training_spark", "training_ward", "training_slam", "", "training_spark" }),
} :: EnemyKind)

-- P9: "Offense" or "Guard" this round for a kind with stances (nil: none).
function BattleRules.stanceOf(kind: EnemyKind?, round: number): string?
	if not kind or not kind.Stances then
		return nil
	end
	return if round % 2 == 0 then "Guard" else "Offense"
end

BattleRules.Enemies = table.freeze({
	hollow_sentinel = BattleRules.Enemy,
	thornling = THORNLING,
	hollow_sentinel_boss = SENTINEL_BOSS, -- P9
	bramble_sprout = BRAMBLE_SPROUT, -- P9: only summoned
	stormbound_colossus = COLOSSUS, -- P9
	training_sentinel = TRAINING, -- P10c
} :: { [string]: EnemyKind })

BattleRules.MaxEnemies = 4 -- enemy slots in the arena (ArenaLayout)

-- What a battle start point can start (its prompt's EncounterId attribute; none: the Hollow Sentinel).
BattleRules.Encounters = table.freeze({
	hollow_sentinel = table.freeze({
		Id = "hollow_sentinel",
		DisplayName = "Hollow Sentinel",
		Enemies = table.freeze({ "hollow_sentinel" }),
	}),
	hollow_sentinel_boss = table.freeze({ -- P9: the Hollow Altar, past the Sentinel Stone
		Id = "hollow_sentinel_boss",
		DisplayName = "Hollow Sentinel (Boss)",
		Enemies = table.freeze({ "hollow_sentinel_boss" }),
	}),
	stormbound_colossus = table.freeze({ -- P9: the Storm Spire, south-east in the wood
		Id = "stormbound_colossus",
		DisplayName = "Stormbound Colossus (Boss)",
		Enemies = table.freeze({ "stormbound_colossus" }),
	}),
	-- P10c: the guided first battle. No start point names it: the server picks it for a new player (GuideConfig).
	training_sentinel = table.freeze({
		Id = "training_sentinel",
		DisplayName = "Training Sentinel",
		Enemies = table.freeze({ "training_sentinel" }),
	}),
	thornling_thicket = table.freeze({
		Id = "thornling_thicket",
		DisplayName = "Thornling Thicket",
		Enemies = table.freeze({ "thornling", "thornling" }),
		EnemiesPerExtraPlayer = table.freeze({ "thornling" }),
	}),
} :: { [string]: Encounter })

BattleRules.DefaultEncounter = "hollow_sentinel"

-- G29: how much of `amount` (school damage) an enemy kind takes; players and kinds without strengths take it all.
function BattleRules.schoolDamage(kind: EnemyKind?, school: string?, amount: number): number
	local percent = kind and kind.SchoolDamage and school and kind.SchoolDamage[school] or 0
	return if percent ~= 0 then math.max(0, math.floor(amount * (1 + percent / 100))) else amount
end

function BattleRules.enemyHealth(playerCount: number, kind: EnemyKind?): number
	local k = kind or BattleRules.Enemy
	local second = math.clamp(playerCount - 1, 0, 1)
	local pastTwo = math.max(0, playerCount - 2)
	local health = k.BaseHealth
		+ second * k.HealthPerExtraPlayer
		+ pastTwo * (k.HealthPerPlayerPastTwo or k.HealthPerExtraPlayer)
	local scale = SpellExperiments.enemyHealthScale((k :: any).Id) -- P16: 1 unless a sim prototype is on
	return if scale == 1 then health else math.round(health * scale)
end

-- Number of spells an enemy may cast per round (and the multiplier for its energy, hand and deck).
function BattleRules.enemyActions(playerCount: number, kind: EnemyKind?): number
	if kind and not kind.ScalesWithPlayers then
		return 1
	end
	return math.max(1, playerCount)
end

return table.freeze(BattleRules)
