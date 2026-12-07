--!strict
-- Sync smoke check: proves Rojo placed the client and shared code. Combat client entry point arrives in U10/T11.
local CombatTypes = require("@game/ReplicatedStorage/Shared/CombatTypes")

print(`[ArcaneAcademy] client loaded, combat protocol v{CombatTypes.ProtocolVersion}`)
