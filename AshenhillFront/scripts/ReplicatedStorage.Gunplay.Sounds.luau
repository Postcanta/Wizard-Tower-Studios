--[[
	Sounds: every audio id in one place. All are free ProSoundEffects assets from the
	Creator Store (licensed by Roblox). Region trims a multi-shot file to its first shot.
	Swap ids here to change the audio everywhere.
]]

local SoundService = game:GetService("SoundService")
local Debris = game:GetService("Debris")

local Sounds = {}

local function s(id, volume, speed, region)
	return { Id = "rbxassetid://" .. id, Volume = volume or 1, Speed = speed or 1, Region = region }
end

Sounds.Shot = {
	Rifle = s(9118173739, 1.4, 1.18, { 0, 0.9 }),
	MG = s(9118174272, 1.3, 1.25, { 0, 0.75 }),
	HMG = s(9118173999, 1.6, 0.95, { 0, 1.0 }),
	Pistol = s(9117396996, 1.1, 1.15, { 0, 0.8 }),
	Revolver = s(9117397321, 1.3, 0.95, { 0, 0.9 }),
	Suppressed = s(9117399569, 1.0, 1.0, { 0, 0.6 }),
	Shotgun = s(9117397321, 1.6, 0.72, { 0, 1.0 }), -- 8 gauge launcher shell
}

Sounds.Whiz = {
	s(9118168273, 1.0),
	s(9118168585, 1.0),
	s(9118168320, 1.0),
	s(9118168291, 1.0),
}

Sounds.Impact = {
	Hard = { s(9113632382, 0.7), s(9113632114, 0.7), s(9113632257, 0.7) },
	Wood = { s(9120962232, 0.8), s(9120962381, 0.8) },
	Flesh = { s(9113632257, 0.6, 1.4) },
}

-- Placeholder mechanical sounds (one handling clip at different pitches).
Sounds.Mech = {
	BoltBack = s(9116362330, 0.6, 1.35, { 0, 0.35 }),
	BoltForward = s(9116362330, 0.6, 1.1, { 0.35, 0.7 }),
	MagOut = s(9116362330, 0.5, 1.5, { 0, 0.3 }),
	MagIn = s(9116362330, 0.6, 1.25, { 0.4, 0.75 }),
	Hammer = s(9116362330, 0.45, 1.8, { 0, 0.2 }),
	DryFire = s(9116362330, 0.4, 2.0, { 0, 0.15 }),
	Selector = s(9116362330, 0.35, 2.0, { 0.2, 0.35 }),
	Round = s(9116362330, 0.4, 1.7, { 0.5, 0.7 }),
	Draw = s(9116362330, 0.4, 1.0, { 0, 0.5 }),
}

local function apply(snd: Sound, def)
	snd.SoundId = def.Id
	snd.Volume = def.Volume
	snd.PlaybackSpeed = def.Speed
	if def.Region then
		snd.PlaybackRegionsEnabled = true
		snd.PlaybackRegion = NumberRange.new(def.Region[1], def.Region[2])
	end
end

function Sounds.pick(list)
	return list[math.random(1, #list)]
end

-- Non-positional (the local player's own gun / UI).
function Sounds.play2D(def, volumeMult: number?, speedMult: number?)
	if not def then
		return
	end
	local snd = Instance.new("Sound")
	apply(snd, def)
	snd.Volume *= volumeMult or 1
	snd.PlaybackSpeed *= speedMult or 1
	snd.Parent = SoundService
	snd:Play()
	Debris:AddItem(snd, 4)
	return snd
end

-- Positional. parent may be an Attachment/BasePart; otherwise a temp attachment at pos.
function Sounds.play3D(def, where: Instance | Vector3, opts)
	if not def then
		return
	end
	opts = opts or {}
	local parent: Instance
	if typeof(where) == "Vector3" then
		local a = Instance.new("Attachment")
		a.WorldPosition = where
		a.Parent = workspace.Terrain
		Debris:AddItem(a, 5)
		parent = a
	else
		parent = where :: Instance
	end
	local snd = Instance.new("Sound")
	apply(snd, def)
	snd.Volume *= opts.Volume or 1
	snd.PlaybackSpeed *= opts.Speed or 1
	snd.RollOffMode = Enum.RollOffMode.InverseTapered
	snd.RollOffMinDistance = opts.Min or 10
	snd.RollOffMaxDistance = opts.Max or 600
	if opts.Muffle then
		local eq = Instance.new("EqualizerSoundEffect")
		eq.HighGain = -30
		eq.MidGain = -8
		eq.LowGain = 2
		eq.Parent = snd
	end
	snd.Parent = parent
	snd:Play()
	Debris:AddItem(snd, 4)
	return snd
end

return Sounds
