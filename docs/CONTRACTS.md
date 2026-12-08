# Combat contracts and team rules (T01)

Owner: T. Changing anything here needs T review. A breaking change to a contract bumps `ProtocolVersion` in `src/shared/CombatTypes.luau`.

## Contract files
| File | What it is |
|---|---|
| `src/shared/CombatTypes.luau` | Typed contracts: client requests, public battle snapshot, private hand snapshot, presentation events, remote names, limits. |
| `src/shared/CombatValidation.luau` | `validateClientRequest(payload)`: shape check for every client request. Returns a fresh copy or a reject reason. |
| `src/shared/CombatFixtures.luau` | Mock snapshots, hand, resolve events and valid requests for UI/VFX work before integration. Placeholder numbers, not balance. |
| `src/shared/ProgressTypes.luau` | Progress contracts (T20): client requests (pick school, set deck, equip, unequip, accept and turn in quests, refresh), the owner-only progress view and update (with NPC dialogue), the world tags for NPCs and zones, remote names, limits, and `validateRequest`. |

## Data flow
- All RemoteEvents live in `ReplicatedStorage.Remotes`, created by the server at startup (`src/server/CombatServer.server.luau`), never by Rojo or Studio. Clients wait for them.
- Client → server: one RemoteEvent `Combat_Request` carrying a `ClientRequest` (`Cast`, `Pass`, `Rematch` or `Leave`; Leave only once the fight is over).
  - The server works out who is acting from the `Player`. Clients never send a participant id.
  - Shape check first (`CombatValidation`), then battle checks in `src/server/Combat/Battle.luau` (T10): right battle, phase, round, not defeated, one accepted action per player per round, card in hand, energy and target (via the rules, G10), and a rate limit. Refusals go back on `Combat_Rejected` (`RejectionNotice`) to that player only.
- Server → all participants: `Combat_Snapshot` (`BattleSnapshot`, public info only; each enemy has an `enemyKind` from G24, which the client uses to pick its figure and nothing else) and `Combat_Presentation` (`PresentationBatch`, events in resolution order). G29 added the `Healed` event and the `Freeze`, `Charm` and `Weakness` statuses without a protocol bump, because clients ignore what they don't know. A `StatusApplied` Freeze with `turns` 0 means it was resisted; a `StatusTick` Freeze means that participant lost the turn. G35 added the `Dispelled` event (`shield` and `charm` removed; both 0 means there was nothing to break). G36 added the `Mark` status (a trap: `amount` percent): `StatusApplied` when placed, `StatusTick` when it goes off, sent right before the `Damage` event it made bigger. G37 added the `Taunt` status (`amount` 0, `turnsLeft` rounds; shown on the row as "Taunting"). There is no redirect event: the `SpellCast`'s `targetId` already names the taunter. G38 added the `Reflect` status (`amount`: points it can still send back). `StatusTick` Reflect (amount sent back) is followed by a `Damage` event to the attacker with `sourceId` = the reflector and no `spellId`. A `Damage` event with neither is a burn. G39 added the `EnergyGained` event (`amount` actually gained after the cap; 0 = already full). The snapshot after the round carries the new energy as usual. G40 added the `Reaction` event (`reaction`: `ThermalShatter`; P7 added `Overcharge`, `Stormguard` (on the caster, before its spell's damage) and `LivingBastion` (followed by a `ShieldGained` on that ally); on `Overcharge` the client takes a turn off the target's burns) and an optional `reaction` on `Damage` (that damage has no `spellId`; the log reads it as "(Thermal Shatter)"). The client drops the target's burns when the reaction lands. G41 added the `Regen` status (`amount` per round, `turnsLeft`). At the end of a round, a `StatusTick` Regen is followed by a `Healed` event with no `spellId` (after that participant's burns). G43 added the `Interrupt` status: `StatusApplied` (turns 1, or 0 when shrugged off) and `StatusTick` (that action fizzled; no card or energy spent). It never appears in snapshots, because it only lasts within the round. G44 added the `FallenAlly` targeting (a fallen teammate who is still connected and not revived before), the `Revived` event (`health` they come back with; the client clears their statuses), and an optional `revived` on each participant in the snapshot. P5 added the `Bond` status (Life Bond: applied with the percent shared and turns; a `StatusTick` Bond on the ally gives the damage shared, followed by a `Damage` event on the caster with no `spellId`) and the `Vitality` status (Verdant charges: `StatusApplied` amount is the charges now, a `StatusTick` on the caster is all of them spent). P9 added the `Cleansed` event (`burns` removed, `weakness` percent removed, `freeze` true if a coming freeze was lifted; all empty means there was nothing to cleanse). The client drops those statuses when it lands. P9 added telegraphs: during Planning each enemy participant carries `intents` (its planned actions this round: `spellId`, `targetId`, and `charged` for a charged spell going off), and any participant may carry `charging` (`spellId`, `targetId`, `landsRound`). It also added the `ChargeStarted` event (paid and winding up; it lands later as a normal `SpellCast`) and `ChargeBroken` (`reason` Freeze or Interrupt; the spell is lost). P9 added bosses: the `BossPhase` event (`phase`, `name`) and the `Summoned` event (`participantId` of an enemy that joins mid-battle, `sourceId` the summoner, `enemyKind`). A summoned enemy is in the snapshots from then on (clients add its figure when the screen reaches that round) and falls with its summoner; a rematch starts without it. U23: each batch is sent before the snapshot it leads to, and the planning `deadline` (and the rematch window) includes the time clients take to show the batches before it (`EffectPlan.playbackSeconds`).
- Server → one player: `Combat_PrivateHand` (`PrivateHandSnapshot`). Never sent to anyone else.
- Every message has `seq`. Clients ignore anything older than what they already have.
- Progress (T20): client → server `Progress_Request` (a `ProgressTypes.Request`), server → that player only `Progress_Update` (their full view, plus a reward summary or a refusal reason). Rewards are paid only from server events (`BattleHub` `onFinished`, once per player per fight, connected players only, keyed by the encounter id: `ProgressionConfig.BattleRewards`), never from a request. Battles read each player's deck, equipment bonuses and level growth (G26: `ProgressionConfig.Growth`) from their profile when they start; the view's `battleStats` shows the totals. Quests (T20 part 2): using an NPC's prompt is talking (server event; it moves TalkTo steps on and sends that player a `dialogue` with the update); `AcceptQuest` and `TurnIn` requests count only within 120 s of talking to the right NPC, so the prompt distance is the proximity check; the server checks which zone each character is in every 0.5 s and entering one moves Visit steps on. Quest rewards are paid only by `TurnIn` at the turn-in NPC, once. Level rewards (G27) are paid when the XP comes in; a save that loads past a reward level it never got is paid then, once (G28).
- `CardInstanceId`s are random per battle so they can't reveal deck order. Decks, RNG and spell rules stay on the server.
- Presentation (UI, VFX, audio) only displays state. It never decides outcomes. Timing comes from `phaseDeadline` (server time).

## Module ownership
Folders get created when the first file needs them.

| Path | Owner |
|---|---|
| `src/shared/Combat*.luau` (contracts, validation, fixtures) | T |
| `src/server/Combat/` (battle state machine, hub, lobby), `src/server/CombatServer.server.luau` (Roblox wiring) | T |
| `src/shared/ProgressTypes.luau`, `src/server/Progress/` (rewards, progress requests, NPC and zone hooks) | T |
| `src/shared/Spells/` (spell config), `src/server/Gameplay/` (deck, energy, effects, AI) | G |
| `src/shared/Progression/` (levels, unlocks, deck rules, currency, profile format), `src/server/Data/` and `src/server/DataServer.server.luau` (saves) | G |
| `src/client/Presentation/` (VFX/audio playback), `src/shared/Art/` (palette, layout, arena blueprint, effect plan, asset registry), `tools/studio/` (Studio build scripts) | A |
| `src/client/UI/` (HUD, hand, targeting, progress screens: school picker, progress badge, spellbook), `src/client/ProgressClient.client.luau` | U |
| `tests/` | whoever owns the code under test |

## Studio / Rojo boundary
- **Rojo owns** (code, in Git): `ReplicatedStorage.Shared` ← `src/shared`, `ServerScriptService.Server` ← `src/server`, `StarterPlayerScripts.Client` ← `src/client`. Anything made in Studio inside these is replaced on the next sync. Never edit there in Studio.
- **Studio owns** (built and saved in the place, not in Git): `Workspace` (arena, spawn markers, battle start points: any ProximityPrompt tagged `ArcaneBattleStart`, with an optional `EncounterId` attribute naming a `BattleRules.Encounters` id (G24; none: the Hollow Sentinel), NPCs: a ProximityPrompt tagged `ArcaneNpc` with a `NpcId` attribute, zones: BaseParts tagged `ArcaneZone` with a `ZoneId` attribute; ids from `QuestConfig`; the A20 world in `Workspace/World`, built from `WorldBlueprint` by `tools/studio`, see docs/WORLD.md), `ReplicatedStorage.Assets` (models, VFX templates, sounds), `ServerStorage.Assets`, `Lighting`. Owner: A.
- Code finds Studio assets by path or by asset ID through one asset registry module (A00). Asset IDs are only ever copied from Roblox, never invented.
- The place file is saved/published from Studio, not committed.

## Player saves (G20)
- One DataStore, `ArcaneProfiles`, key `player_<UserId>`. Each record is `{ data, session }`: `data` is a versioned `ProfileData` (`src/shared/Progression/Profile.luau`), `session` is the lock of the server that has the player.
- Only the server changes profiles, through `Profile` functions, on the session from `PlayerData.get(player)`. Saves happen every 60 seconds, when the player leaves and when the server shuts down.
- A profile is open on one server at a time. Another server waits for the lock and only takes it over after 10 minutes without a save. A server that has lost the lock stops saving. Rewards given once (quests, first clears) are recorded with `Profile.claim`.
- What a profile holds (version 2): school, level and XP, Glimmer, deck, inventory and equipment, active quests, battle stats, and claimed one-time rewards (a finished quest is claimed as `quest:<id>`). Rules: `Inventory`, `Quests` and `Rewards` in `src/shared/Progression/`; content: `ItemConfig` and `QuestConfig`.
- Changing the save format: bump `Profile.Version` and teach `Profile.migrate` the old shape, with a test. Saves from a newer version are never overwritten.
- Studio: real saves need Game Settings > Security > Enable Studio Access to API Services. Without it, saves last for the playtest only.

## Branches and pull requests
- One issue per short-lived branch: `<role>/<issue>-<short-name>`, e.g. `t/T10-battle-state`, `g/G10-deck`. Use a worktree per active issue.
- Before a PR, all four checks pass (see README): format, lint, tests, Rojo build. Bugs get a regression test.
- PR description: issue ID, what changed, checks run and their results, Studio playtest notes if gameplay changed.
- A person reviews every PR. Contract changes also need T review. No force-push to the main branch, and nobody merges or publishes without approval.
- Update the issue's status in `BACKLOG.md` in the same PR.
