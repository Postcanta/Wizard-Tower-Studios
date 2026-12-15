--!strict
-- Runs all unit tests from the repo root: `lune run tests/run`. Add new spec files to the list below.

local process = require("@lune/process")
local GameShim = require("./lib/GameShim")
local TestKit = require("./lib/TestKit")

GameShim.build()

require("./CombatValidation.spec")(TestKit)
require("./CombatFixtures.spec")(TestKit)
require("./SpellConfig.spec")(TestKit)
require("./SpellDetails.spec")(TestKit) -- P8a
require("./StatusChips.spec")(TestKit) -- P8b
require("./SchoolConfig.spec")(TestKit)
require("./SchoolSelect.spec")(TestKit) -- P10k
require("./Art.spec")(TestKit)
require("./HudLayout.spec")(TestKit)
require("./Battle.spec")(TestKit)
require("./CombatRules.spec")(TestKit)
require("./BattleHub.spec")(TestKit)
require("./BattleState.spec")(TestKit)
require("./RoundFlow.spec")(TestKit)
require("./TapTargeting.spec")(TestKit)
require("./Arena.spec")(TestKit)
require("./StatusArt.spec")(TestKit) -- A batch 6
require("./TelegraphArt.spec")(TestKit) -- A batch 7
require("./Profile.spec")(TestKit)
require("./ProfileStore.spec")(TestKit)
require("./Inventory.spec")(TestKit)
require("./Quests.spec")(TestKit)
require("./ProgressHub.spec")(TestKit)
require("./ProgressState.spec")(TestKit)
require("./World.spec")(TestKit)
require("./Playthrough.spec")(TestKit)
require("./Soak.spec")(TestKit) -- P10a
require("./Guide.spec")(TestKit) -- P10c
require("./Camera.spec")(TestKit) -- P8e
require("./QuestNav.spec")(TestKit) -- P10l
require("./DevTools.spec")(TestKit) -- P10m
require("./Reactions.spec")(TestKit) -- P10p
require("./OpenWorld.spec")(TestKit) -- P12
require("./Fizzle.spec")(TestKit) -- P13
require("./StaticSnap.spec")(TestKit) -- P14
require("./FiniteDeck.spec")(TestKit) -- P15
require("./Wand.spec")(TestKit) -- P17

process.exit(if TestKit.report() > 0 then 1 else 0)
