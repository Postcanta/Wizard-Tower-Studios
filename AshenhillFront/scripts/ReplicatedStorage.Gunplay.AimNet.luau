--[[
	AimNet (shared): how aim (pitch, lean, mounted-gun yaw) travels.

	Client -> server: Remotes.Look (UnreliableRemoteEvent), AimNet.send(pitch, lean, yaw)
	  at up to 20 Hz. Each update carries a sequence number; the server drops any
	  that arrive after a newer one (unreliable events can arrive out of order).
	Server -> clients: Remotes.AimState (UnreliableRemoteEvent), one packed buffer
	  of every on-foot player's aim, broadcast at RATE Hz. Losing one is harmless:
	  the next carries the full state. Players are named by a small slot number
	  (player attribute "AimSlot") to keep the packet tiny.

	Packet: u16 tick, u8 count, then per player: u8 slot, i16 pitch, i8 lean
	(3 + 4 bytes per player: 203 bytes for 50 players).

	Lean is -1 (full left) .. 1 (full right); 0 until Phase B adds leaning.
]]

local RS = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local AimNet = {}

AimNet.RATE = 15 -- server broadcasts per second
AimNet.SEND_RATE = 15 -- on-foot client updates per second
AimNet.MAX_PITCH = 1.45 -- radians either way
local PITCH_SCALE = 20000 -- i16: 1.45 rad -> 29000
local LEAN_SCALE = 127

local function remotes()
	return RS:WaitForChild("Gunplay"):WaitForChild("Remotes")
end

-- Is sequence number `a` newer than `b` (16-bit, wrapping)?
function AimNet.newer(a: number, b: number?): boolean
	if b == nil then
		return true
	end
	local d = (a - b) % 65536
	return d > 0 and d < 32768
end

function AimNet.clampPitch(p: number): number
	return math.clamp(p, -AimNet.MAX_PITCH, AimNet.MAX_PITCH)
end

function AimNet.clampLean(l: number): number
	return math.clamp(l, -1, 1)
end

---------------------------------------------------------------- packing (server)
-- entries: { { Slot = n, Pitch = rad, Lean = -1..1 }, ... }
function AimNet.encode(tick: number, entries): buffer
	local n = math.min(#entries, 255)
	local b = buffer.create(3 + 4 * n)
	buffer.writeu16(b, 0, tick % 65536)
	buffer.writeu8(b, 2, n)
	for i = 1, n do
		local e = entries[i]
		local o = 3 + (i - 1) * 4
		buffer.writeu8(b, o, e.Slot)
		buffer.writei16(b, o + 1, math.round(AimNet.clampPitch(e.Pitch) * PITCH_SCALE))
		buffer.writei8(b, o + 3, math.round(AimNet.clampLean(e.Lean) * LEAN_SCALE))
	end
	return b
end

-- returns tick, { [slot] = { Pitch, Lean } }, or nil for a malformed packet
function AimNet.decode(b: buffer)
	if typeof(b) ~= "buffer" or buffer.len(b) < 3 then
		return nil
	end
	local tick = buffer.readu16(b, 0)
	local n = buffer.readu8(b, 2)
	if buffer.len(b) < 3 + 4 * n then
		return nil
	end
	local out = {}
	for i = 1, n do
		local o = 3 + (i - 1) * 4
		out[buffer.readu8(b, o)] = {
			Pitch = buffer.readi16(b, o + 1) / PITCH_SCALE,
			Lean = buffer.readi8(b, o + 3) / LEAN_SCALE,
		}
	end
	return tick, out
end

---------------------------------------------------------------- client side
local seq = 0

-- Send our aim to the server. yaw only while manning a mounted gun.
function AimNet.send(pitch: number, lean: number?, yaw: number?)
	seq = (seq + 1) % 65536
	remotes().Look:FireServer(seq, pitch, lean or 0, yaw)
end

local aims = {} -- [Player] = { Pitch, Lean, At }
local lastTick = nil
local listening = false

-- Start receiving other players' aim (call once on the client).
function AimNet.listen()
	if listening then
		return
	end
	listening = true
	local slotOf = {} -- [slot] = Player
	local function index(p: Player)
		local s = p:GetAttribute("AimSlot")
		for k, v in pairs(slotOf) do
			if v == p then
				slotOf[k] = nil
			end
		end
		if typeof(s) == "number" then
			slotOf[s] = p
		end
	end
	local function watch(p: Player)
		index(p)
		p:GetAttributeChangedSignal("AimSlot"):Connect(function()
			index(p)
		end)
	end
	Players.PlayerAdded:Connect(watch)
	for _, p in ipairs(Players:GetPlayers()) do
		watch(p)
	end
	Players.PlayerRemoving:Connect(function(p)
		aims[p] = nil
		for k, v in pairs(slotOf) do
			if v == p then
				slotOf[k] = nil
			end
		end
	end)
	remotes():WaitForChild("AimState").OnClientEvent:Connect(function(b)
		local tick, list = AimNet.decode(b)
		if not tick or not AimNet.newer(tick, lastTick) then
			return -- malformed, or older than one we already used
		end
		lastTick = tick
		local now = os.clock()
		for slot, a in pairs(list) do
			local p = slotOf[slot]
			if p then
				local cur = aims[p]
				if cur then
					cur.Pitch, cur.Lean, cur.At = a.Pitch, a.Lean, now
				else
					aims[p] = { Pitch = a.Pitch, Lean = a.Lean, At = now }
				end
			end
		end
	end)
end

-- Latest known aim of another player: pitch, lean (0, 0 if unknown).
function AimNet.get(p: Player): (number, number)
	local a = aims[p]
	if not a then
		return 0, 0
	end
	return a.Pitch, a.Lean
end

return AimNet
