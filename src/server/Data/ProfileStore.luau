--!strict
-- Loads and saves player profiles with a session lock (G20). Owner: G.
--
-- Each save record is { data = ProfileData, session = { jobId, time }? }. A server that loads a profile writes its
-- own JobId into `session`, refreshes it on every save, and clears it when the player leaves. Another server
-- (the player rejoined somewhere else) waits for the lock, and only takes it over once it is older than
-- LockTimeout, which means the first server died without releasing it. A server that finds someone else's lock
-- when saving stops saving for that player (`lost`), so two servers never write over each other. This is what
-- keeps rewards from being duplicated by hopping servers.
--
-- The DataStore is passed in (`Store`), so tests use the in-memory store and Roblox uses `dataStore(...)`.

local Profile = require("@game/ReplicatedStorage/Shared/Progression/Profile")

type ProfileData = Profile.ProfileData

-- Same contract as GlobalDataStore:UpdateAsync: `transform` gets the stored value and returns the new value, or
-- nil to leave it unchanged. May error (DataStore outage, no Studio API access).
export type Store = {
	update: (key: string, transform: (old: any) -> any) -> any,
}

export type Options = {
	store: Store,
	jobId: string,
	clock: () -> number, -- os.time in Roblox
	wait: (seconds: number) -> (), -- task.wait in Roblox
	lockTimeout: number?, -- seconds; default 600
	attempts: number?, -- tries before giving up on a load; default 5
	retryDelay: number?, -- seconds between tries; default 3
	-- Locks this server may take over at once even if they are recent. PlayerData uses it in Studio, where a lock
	-- left by an earlier playtest server is always dead.
	canTakeOver: ((lock: { jobId: string, time: number }) -> boolean)?,
	closeTimeout: number?, -- seconds releaseAll waits for saves already under way; default 25
}

export type Session = {
	userId: number,
	data: ProfileData,
	lost: boolean, -- another server took the save over: stop saving
	released: boolean,
}

export type ProfileStore = {
	store: Store,
	jobId: string,
	clock: () -> number,
	wait: (seconds: number) -> (),
	lockTimeout: number,
	attempts: number,
	retryDelay: number,
	canTakeOver: ((lock: { jobId: string, time: number }) -> boolean)?,
	closeTimeout: number,
	sessions: { [number]: Session },
	saving: { [number]: boolean }, -- releases whose final save is still running
}

export type LoadError = "Locked" | "NewerVersion" | "Corrupt" | "StoreError"

local ProfileStore = {}

function ProfileStore.key(userId: number): string
	return `player_{userId}`
end

function ProfileStore.new(options: Options): ProfileStore
	return {
		store = options.store,
		jobId = options.jobId,
		clock = options.clock,
		wait = options.wait,
		lockTimeout = options.lockTimeout or 600,
		attempts = options.attempts or 5,
		retryDelay = options.retryDelay or 3,
		canTakeOver = options.canTakeOver,
		closeTimeout = options.closeTimeout or 25,
		sessions = {},
		saving = {},
	}
end

local function lockedByOther(ps: ProfileStore, record: any): boolean
	local session = type(record) == "table" and record.session
	return type(session) == "table"
		and session.jobId ~= ps.jobId
		and type(session.time) == "number"
		and ps.clock() - session.time < ps.lockTimeout
		and not (ps.canTakeOver and ps.canTakeOver(session))
end

-- Loads a profile and takes its lock. Returns the session, or nil and why it could not load.
-- Already loaded on this server: returns the same session.
function ProfileStore.load(ps: ProfileStore, userId: number): (Session?, LoadError?, string?)
	local existing = ps.sessions[userId]
	if existing and not existing.released then
		return existing, nil, nil
	end
	local lastError: LoadError = "StoreError"
	local detail: string? = nil
	for attempt = 1, ps.attempts do
		local loaded: ProfileData? = nil
		local failure: LoadError? = nil
		local ok, err = pcall(ps.store.update, ProfileStore.key(userId), function(old: any): any
			loaded, failure, detail = nil, nil, nil
			if lockedByOther(ps, old) then
				failure = "Locked"
				return nil
			end
			local data, reason = Profile.migrate(if type(old) == "table" then old.data else old, ps.clock())
			if not data then
				failure = if reason and string.find(reason, "newer") then "NewerVersion" else "Corrupt"
				detail = reason
				return nil -- never overwrite a save we can't read
			end
			loaded = data
			return { data = data, session = { jobId = ps.jobId, time = ps.clock() } }
		end)
		if ok and loaded then
			local session: Session = { userId = userId, data = loaded, lost = false, released = false }
			ps.sessions[userId] = session
			return session, nil, nil
		end
		if ok and (failure == "NewerVersion" or failure == "Corrupt") then
			return nil, failure, detail -- retrying won't change it
		end
		lastError = if ok then (failure or "StoreError") :: LoadError else "StoreError"
		detail = if ok then detail else tostring(err)
		if attempt < ps.attempts then
			ps.wait(ps.retryDelay)
		end
	end
	return nil, lastError, detail
end

-- Writes the session's data. With `release`, also clears the lock (player left). Returns whether it was written.
function ProfileStore.save(ps: ProfileStore, session: Session, release: boolean?): boolean
	if session.lost or session.released then
		return false
	end
	local stolen = false
	local ok = pcall(ps.store.update, ProfileStore.key(session.userId), function(old: any): any
		stolen = false
		local owner = type(old) == "table" and type(old.session) == "table" and old.session.jobId
		if owner and owner ~= ps.jobId then
			stolen = true -- another server took over after our lock timed out: its copy wins
			return nil
		end
		return {
			data = session.data,
			session = if release then nil else { jobId = ps.jobId, time = ps.clock() },
		}
	end)
	if ok and stolen then
		session.lost = true
	end
	return ok and not stolen
end

-- Player left: final save, lock released, session dropped from this server.
function ProfileStore.release(ps: ProfileStore, userId: number): boolean
	local session = ps.sessions[userId]
	if not session then
		return false
	end
	ps.sessions[userId] = nil
	ps.saving[userId] = true
	local saved = ProfileStore.save(ps, session, true)
	ps.saving[userId] = nil
	session.released = true
	return saved
end

-- Periodic save for everyone on this server (keeps their locks fresh).
function ProfileStore.saveAll(ps: ProfileStore)
	for _, session in table.clone(ps.sessions) do
		ProfileStore.save(ps, session, false)
	end
end

-- Server shutting down. Saves everyone still here, then waits (up to closeTimeout) for saves already under way:
-- players who left just before shutdown are released on their own threads, and the server must not close
-- before those finish, or their lock stays behind and blocks their next join (found in the G20 playtest).
function ProfileStore.releaseAll(ps: ProfileStore)
	for userId in table.clone(ps.sessions) do
		ProfileStore.release(ps, userId)
	end
	local waited = 0
	while next(ps.saving) ~= nil and waited < ps.closeTimeout do
		ps.wait(0.1)
		waited += 0.1
	end
end

function ProfileStore.get(ps: ProfileStore, userId: number): Session?
	return ps.sessions[userId]
end

-- A store kept in memory: for tests, and for Studio when the place has no API access (nothing is kept after the
-- session ends). `fail` makes the next n calls error, to test outages.
function ProfileStore.memoryStore(): Store & { records: { [string]: any }, fail: number }
	local memory = { records = {}, fail = 0 } :: any
	memory.update = function(key: string, transform: (old: any) -> any): any
		if memory.fail > 0 then
			memory.fail -= 1
			error("memory store: simulated outage")
		end
		local new = transform(memory.records[key])
		if new ~= nil then
			memory.records[key] = new
		end
		return memory.records[key]
	end
	return memory
end

-- Wraps a Roblox DataStore (DataStoreService:GetDataStore(name)).
function ProfileStore.dataStore(dataStore: any): Store
	return {
		update = function(key: string, transform: (old: any) -> any): any
			return dataStore:UpdateAsync(key, transform)
		end,
	}
end

return table.freeze(ProfileStore)
