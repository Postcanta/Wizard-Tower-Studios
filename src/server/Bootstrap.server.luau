--!strict
-- Sync smoke check: proves Rojo placed the server and shared code. Combat server entry point arrives in T10.
local CombatTypes = require("@game/ReplicatedStorage/Shared/CombatTypes")

print(`[ArcaneAcademy] server loaded, combat protocol v{CombatTypes.ProtocolVersion}`)
