--[[
	State (client): shared runtime state plus a tiny event bus between client modules.
]]

local State = {
	Loadout = nil, -- latest server snapshot (see Loadout.snapshot on the server)
	Squads = nil, -- latest squad roster
	MenuOpen = true,
	Alive = false,
	Downed = false,
	Mounted = nil, -- emplacement model while manning a gun

	Sprinting = false,
	Crouching = false,
	Aiming = false,
	Moving = false,
	HoldingBreath = false,
	Breath = 1, -- 0..1 remaining steady-aim breath
	Stamina = 100,
	Suppression = 0, -- 0..1
	Bipod = false,
}

local handlers = {}

function State.on(name: string, fn)
	handlers[name] = handlers[name] or {}
	table.insert(handlers[name], fn)
end

function State.emit(name: string, ...)
	local list = handlers[name]
	if list then
		for _, fn in ipairs(list) do
			task.spawn(fn, ...)
		end
	end
end

return State
