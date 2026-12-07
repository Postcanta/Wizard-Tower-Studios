--!strict
-- Encounter lobby (T11). Owner: T. Players start a battle by using a battle start point (a ProximityPrompt in
-- the arena). The first player opens a short window for a friend to join; the battle starts when the group is
-- full or the window closes. Pure logic: time comes from the caller.

local BattleRules = require("@game/ReplicatedStorage/Shared/Spells/BattleRules")

export type PlayerRef = { UserId: number, DisplayName: string }

export type Lobby = {
	waiting: { PlayerRef },
	deadline: number?,
	waitSeconds: number,
	maxPlayers: number,
	start: (players: { PlayerRef }) -> (),
}

local Lobby = {}

Lobby.DefaultWaitSeconds = 8

function Lobby.new(start: (players: { PlayerRef }) -> (), waitSeconds: number?, maxPlayers: number?): Lobby
	return {
		waiting = {},
		deadline = nil,
		waitSeconds = waitSeconds or Lobby.DefaultWaitSeconds,
		maxPlayers = maxPlayers or BattleRules.MaxPlayers,
		start = start,
	}
end

local function launch(lobby: Lobby)
	local group = lobby.waiting
	lobby.waiting = {}
	lobby.deadline = nil
	if #group > 0 then
		lobby.start(group)
	end
end

-- Returns false if the player was already waiting.
function Lobby.join(lobby: Lobby, player: PlayerRef, now: number): boolean
	for _, waiting in lobby.waiting do
		if waiting.UserId == player.UserId then
			return false
		end
	end
	table.insert(lobby.waiting, player)
	if #lobby.waiting == 1 then
		lobby.deadline = now + lobby.waitSeconds
	end
	if #lobby.waiting >= lobby.maxPlayers then
		launch(lobby)
	end
	return true
end

function Lobby.leave(lobby: Lobby, player: PlayerRef)
	for index, waiting in lobby.waiting do
		if waiting.UserId == player.UserId then
			table.remove(lobby.waiting, index)
			break
		end
	end
	if #lobby.waiting == 0 then
		lobby.deadline = nil
	end
end

function Lobby.tick(lobby: Lobby, now: number)
	local deadline = lobby.deadline
	if deadline and now >= deadline then
		launch(lobby)
	end
end

-- Seconds left in the join window, or nil if nobody is waiting.
function Lobby.secondsLeft(lobby: Lobby, now: number): number?
	local deadline = lobby.deadline
	return if deadline then math.max(0, deadline - now) else nil
end

return table.freeze(Lobby)
