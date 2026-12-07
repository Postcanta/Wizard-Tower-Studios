--!strict
local Profile = require("@game/ReplicatedStorage/Shared/Progression/Profile")
local ProfileStore = require("@game/ServerScriptService/Server/Data/ProfileStore")

type Clock = { now: number }

local function server(store: ProfileStore.Store, jobId: string, clock: Clock): (ProfileStore.ProfileStore, { number })
	local waits = {}
	local ps = ProfileStore.new({
		store = store,
		jobId = jobId,
		clock = function()
			return clock.now
		end,
		wait = function(seconds: number)
			table.insert(waits, seconds)
			clock.now += seconds
		end,
		attempts = 3,
		retryDelay = 5,
		lockTimeout = 600,
	})
	return ps, waits
end

return function(T)
	T.test("new player: loads a fresh profile and locks it to this server", function()
		local store = ProfileStore.memoryStore()
		local ps = server(store, "A", { now = 100 })
		local session = ProfileStore.load(ps, 7)
		T.truthy(session, "loaded")
		T.equal((session :: any).data.level, 1, "fresh")
		local record = store.records[ProfileStore.key(7)]
		T.equal(record.session.jobId, "A", "locked")
		T.equal((ProfileStore.load(ps, 7)), session, "second load reuses the session")
	end)

	T.test("progress survives leaving and joining another server", function()
		local store = ProfileStore.memoryStore()
		local clock = { now = 100 }
		local a = server(store, "A", clock)
		local session = ProfileStore.load(a, 7) :: ProfileStore.Session
		Profile.chooseSchool(session.data, "Glacier")
		Profile.addXp(session.data, 120)
		Profile.addCurrency(session.data, 40)
		T.truthy(ProfileStore.release(a, 7), "saved on leave")
		T.equal(store.records[ProfileStore.key(7)].session, nil, "lock released")

		local b = server(store, "B", clock)
		local again = ProfileStore.load(b, 7) :: ProfileStore.Session
		T.equal(again.data.school, "Glacier", "school")
		T.equal(again.data.level, 2, "level")
		T.equal(again.data.xp, 20, "xp")
		T.equal(again.data.currency, 40, "currency")
	end)

	T.test("a save open on another server is not loaded until that server lets go", function()
		local store = ProfileStore.memoryStore()
		local clock = { now = 100 }
		local a = server(store, "A", clock)
		ProfileStore.load(a, 7)
		local b, waits = server(store, "B", clock)
		local session, failure = ProfileStore.load(b, 7)
		T.equal(session, nil, "not loaded")
		T.equal(failure, "Locked", "reason")
		T.equal(#waits, 2, "retried between tries")
		T.equal(store.records[ProfileStore.key(7)].session.jobId, "A", "A still owns it")
	end)

	T.test("a dead server's lock is taken over after the timeout, and the old server stops saving", function()
		local store = ProfileStore.memoryStore()
		local clock = { now = 100 }
		local a = server(store, "A", clock)
		local old = ProfileStore.load(a, 7) :: ProfileStore.Session
		Profile.chooseSchool(old.data, "Ember")
		ProfileStore.saveAll(a)
		clock.now += 601 -- A stopped saving (crashed or hung)

		local b = server(store, "B", clock)
		local session = ProfileStore.load(b, 7) :: ProfileStore.Session
		T.truthy(session, "B took over")
		T.equal(session.data.school, "Ember", "B has the last save")
		Profile.addCurrency(session.data, 500)
		ProfileStore.saveAll(b)

		-- A wakes up and tries to save its stale copy: refused, and it stops trying.
		Profile.addCurrency(old.data, 999)
		T.equal(ProfileStore.save(a, old), false, "A refused")
		T.truthy(old.lost, "A marked lost")
		T.equal(ProfileStore.release(a, 7), false, "A's release writes nothing")
		local stored = store.records[ProfileStore.key(7)]
		T.equal(stored.data.currency, 500, "B's copy kept")
		T.equal(stored.session.jobId, "B", "B still owns it")
	end)

	T.test("a save from a newer version is never overwritten", function()
		local store = ProfileStore.memoryStore()
		local key = ProfileStore.key(7)
		store.records[key] = { data = { version = Profile.Version + 1, level = 9 } }
		local ps = server(store, "A", { now = 100 })
		local session, failure = ProfileStore.load(ps, 7)
		T.equal(session, nil, "not loaded")
		T.equal(failure, "NewerVersion", "reason")
		T.equal(store.records[key].data.level, 9, "save untouched")
		T.equal(store.records[key].session, nil, "not locked")
	end)

	T.test("store outages are retried, then reported", function()
		local store = ProfileStore.memoryStore()
		local ps = server(store, "A", { now = 100 })
		store.fail = 2
		T.truthy((ProfileStore.load(ps, 7)), "third try works")
		local store2 = ProfileStore.memoryStore()
		local ps2 = server(store2, "A", { now = 100 })
		store2.fail = 10
		local session, failure = ProfileStore.load(ps2, 8)
		T.equal(session, nil, "gave up")
		T.equal(failure, "StoreError", "reason")
	end)

	T.test("a failed save keeps the session, and the next save writes it", function()
		local store = ProfileStore.memoryStore()
		local ps = server(store, "A", { now = 100 })
		local session = ProfileStore.load(ps, 7) :: ProfileStore.Session
		Profile.addCurrency(session.data, 25)
		store.fail = 1
		T.equal(ProfileStore.save(ps, session), false, "outage")
		T.truthy(not session.lost, "not lost")
		T.truthy(ProfileStore.save(ps, session), "next save")
		T.equal(store.records[ProfileStore.key(7)].data.currency, 25, "written")
	end)

	T.test("server shutdown saves and releases everyone", function()
		local store = ProfileStore.memoryStore()
		local ps = server(store, "A", { now = 100 })
		ProfileStore.load(ps, 1)
		ProfileStore.load(ps, 2)
		ProfileStore.releaseAll(ps)
		T.equal(store.records[ProfileStore.key(1)].session, nil, "1 released")
		T.equal(store.records[ProfileStore.key(2)].session, nil, "2 released")
		T.equal(ProfileStore.get(ps, 1), nil, "dropped")
	end)
end
