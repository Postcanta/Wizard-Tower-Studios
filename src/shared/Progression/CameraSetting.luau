--!strict
-- The battle camera setting (P8e): Full, Minimal or Off, saved with each player's progress so it follows them. Owner: A.
-- Stored as a Profile.claimed key ("camera:Minimal", "camera:Off"; none = Full), so saves need no new field. It only
-- changes how this player's own camera films a battle: never anyone's timing or the battle itself.

local Profile = require("@game/ReplicatedStorage/Shared/Progression/Profile")

type ProfileData = Profile.ProfileData

local CameraSetting = {}

CameraSetting.Modes = table.freeze({ "Full", "Minimal", "Off" })
CameraSetting.Default = "Full"
CameraSetting.KeyPrefix = "camera:"

function CameraSetting.valid(mode: unknown): boolean
	return type(mode) == "string" and table.find(CameraSetting.Modes, mode) ~= nil
end

function CameraSetting.modeOf(data: ProfileData): string
	for _, mode in CameraSetting.Modes do
		if mode ~= CameraSetting.Default and data.claimed[CameraSetting.KeyPrefix .. mode] then
			return mode
		end
	end
	return CameraSetting.Default
end

-- Saves a mode. Returns false for one that isn't a mode.
function CameraSetting.set(data: ProfileData, mode: string): boolean
	if not CameraSetting.valid(mode) then
		return false
	end
	for _, other in CameraSetting.Modes do
		data.claimed[CameraSetting.KeyPrefix .. other] = nil
	end
	if mode ~= CameraSetting.Default then
		data.claimed[CameraSetting.KeyPrefix .. mode] = true
	end
	return true
end

-- The mode after this one, for a button that steps through them.
function CameraSetting.next(mode: string): string
	local i = table.find(CameraSetting.Modes, mode) or 1
	return CameraSetting.Modes[i % #CameraSetting.Modes + 1]
end

return table.freeze(CameraSetting)
