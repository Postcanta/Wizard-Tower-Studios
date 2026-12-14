--!strict
-- Shape validation for client requests (T01). Owner: T.
-- Checks only what a payload looks like. The server's battle logic (T10) still checks phase, round,
-- ownership, energy, targets, rate and duplicates against its own state.

local CombatTypes = require("./CombatTypes")

type ClientRequest = CombatTypes.ClientRequest
type RejectReason = CombatTypes.RejectReason

local Limits = CombatTypes.Limits

local ALLOWED_FIELDS: { [string]: { [string]: boolean } } = {
	Cast = { kind = true, battleId = true, round = true, cardId = true, targetId = true },
	Pass = { kind = true, battleId = true, round = true },
	Rematch = { kind = true, battleId = true },
	Leave = { kind = true, battleId = true },
	Discard = { kind = true, battleId = true, round = true, cardId = true }, -- P15
}

local function isId(value: unknown): boolean
	return type(value) == "string" and #value >= 1 and #value <= Limits.MaxIdLength
end

local function isRound(value: unknown): boolean
	return type(value) == "number"
		and value == value -- rejects NaN
		and math.floor(value) == value
		and value >= 1
		and value <= Limits.MaxRound
end

local CombatValidation = {}

-- Returns a fresh, validated copy of the request, or nil and a reason. Never reuse the client's table.
function CombatValidation.validateClientRequest(payload: unknown): (ClientRequest?, RejectReason?)
	if type(payload) ~= "table" then
		return nil, "NotATable"
	end
	local fields = payload :: { [unknown]: unknown }

	local kind = fields.kind
	if type(kind) ~= "string" then
		return nil, "BadKind"
	end
	local allowed = ALLOWED_FIELDS[kind]
	if not allowed then
		return nil, "UnknownKind"
	end

	local count = 0
	for key in pairs(fields) do
		count += 1
		if count > Limits.MaxRequestFields or type(key) ~= "string" or not allowed[key] then
			return nil, "UnexpectedField"
		end
	end

	local battleId = fields.battleId
	if not isId(battleId) then
		return nil, "BadBattleId"
	end
	if kind == "Rematch" or kind == "Leave" then
		return { kind = kind :: any, battleId = battleId :: string }, nil
	end

	local round = fields.round
	if not isRound(round) then
		return nil, "BadRound"
	end
	if kind == "Pass" then
		return { kind = "Pass", battleId = battleId :: string, round = round :: number }, nil
	end

	local cardId = fields.cardId
	if not isId(cardId) then
		return nil, "BadCardId"
	end
	if kind == "Discard" then
		return { kind = "Discard", battleId = battleId :: string, round = round :: number, cardId = cardId :: string },
			nil
	end
	local targetId = fields.targetId
	if not isId(targetId) then
		return nil, "BadTargetId"
	end
	return {
		kind = "Cast",
		battleId = battleId :: string,
		round = round :: number,
		cardId = cardId :: string,
		targetId = targetId :: string,
	},
		nil
end

return table.freeze(CombatValidation)
