--!strict
local CombatValidation = require("../src/shared/CombatValidation")
local CombatTypes = require("../src/shared/CombatTypes")

local validate = CombatValidation.validateClientRequest

return function(T)
	local function rejects(payload: unknown, reason: string)
		local request, actual = validate(payload)
		T.equal(request, nil, "request")
		T.equal(actual, reason, "reason")
	end

	local cast = function(): { [string]: any }
		return { kind = "Cast", battleId = "b1", round = 3, cardId = "c1", targetId = "E1" }
	end

	T.test("accepts a valid cast and returns a fresh copy", function()
		local payload = cast()
		local request, reason = validate(payload)
		T.equal(reason, nil, "reason")
		T.truthy(request, "request")
		T.truthy(request ~= payload, "copy")
		local r = request :: any
		T.equal(r.kind, "Cast")
		T.equal(r.cardId, "c1")
		T.equal(r.targetId, "E1")
	end)

	T.test("accepts pass and rematch", function()
		T.truthy(validate({ kind = "Pass", battleId = "b1", round = 1 }), "pass")
		T.truthy(validate({ kind = "Rematch", battleId = "b1" }), "rematch")
		T.truthy(validate({ kind = "Leave", battleId = "b1" }), "leave")
		T.equal(validate({ kind = "Leave", battleId = "b1", round = 1 }), nil, "leave takes no round")
	end)

	T.test("rejects non-tables", function()
		rejects(nil, "NotATable")
		rejects("Cast", "NotATable")
		rejects(42, "NotATable")
	end)

	T.test("rejects bad or unknown kinds", function()
		rejects({ battleId = "b1" }, "BadKind")
		rejects({ kind = 5, battleId = "b1" }, "BadKind")
		rejects({ kind = "Heal", battleId = "b1" }, "UnknownKind")
	end)

	T.test("rejects extra or non-string fields", function()
		local withParticipant = cast()
		withParticipant.participantId = "P2" -- clients may not pick who acts
		rejects(withParticipant, "UnexpectedField")
		local withDamage = cast()
		withDamage.damage = 9999
		rejects(withDamage, "UnexpectedField")
		local withArray = cast()
		withArray[1] = "x"
		rejects(withArray, "UnexpectedField")
		rejects({ kind = "Pass", battleId = "b1", round = 1, cardId = "c1" }, "UnexpectedField")
	end)

	T.test("rejects bad ids", function()
		local long = string.rep("a", CombatTypes.Limits.MaxIdLength + 1)
		rejects({ kind = "Pass", battleId = "", round = 1 }, "BadBattleId")
		rejects({ kind = "Pass", battleId = long, round = 1 }, "BadBattleId")
		rejects({ kind = "Pass", battleId = 1, round = 1 }, "BadBattleId")
		local badCard = cast()
		badCard.cardId = {}
		rejects(badCard, "BadCardId")
		local noTarget = cast()
		noTarget.targetId = nil
		rejects(noTarget, "BadTargetId")
	end)

	T.test("rejects bad rounds", function()
		for _, round in { 0, -1, 1.5, 0 / 0, math.huge, CombatTypes.Limits.MaxRound + 1, "2" } do
			local payload = cast()
			payload.round = round
			rejects(payload, "BadRound")
		end
	end)
end
