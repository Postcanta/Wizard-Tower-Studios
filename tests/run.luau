--!strict
-- Runs all unit tests: `lune run tests/run`. Add new spec files to the list below.

local process = require("@lune/process")
local TestKit = require("./lib/TestKit")

require("./CombatValidation.spec")(TestKit)
require("./CombatFixtures.spec")(TestKit)
require("./SpellConfig.spec")(TestKit)
require("./Art.spec")(TestKit)
require("./HudLayout.spec")(TestKit)

process.exit(if TestKit.report() > 0 then 1 else 0)
