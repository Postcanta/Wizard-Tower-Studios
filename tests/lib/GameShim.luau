--!strict
-- Lets tests run code that requires "@game/ReplicatedStorage/Shared/..." (the only way Roblox server code can
-- reach shared modules). Builds .lune-game/, a stand-in for the game tree, where each module is a one-line file
-- that requires the real source file. The .luaurc alias "game" points there. Generated on every test run.

local fs = require("@lune/fs")

local ROOT = ".lune-game"
local MAP = {
	{ source = "src/shared", game = "ReplicatedStorage/Shared" },
	{ source = "src/server", game = "ServerScriptService/Server" },
}

local function walk(sourceDir: string, gameDir: string)
	for _, name in fs.readDir(sourceDir) do
		local sourcePath = `{sourceDir}/{name}`
		if fs.isDir(sourcePath) then
			walk(sourcePath, `{gameDir}/{name}`)
		elseif string.match(name, "%.luau$") and not string.match(name, "%.%a+%.luau$") then
			local dir = `{ROOT}/{gameDir}`
			fs.writeDir(dir)
			local _, slashes = string.gsub(dir, "/", "")
			local up = string.rep("../", slashes + 1)
			local moduleName = string.gsub(name, "%.luau$", "")
			local target = string.gsub(sourcePath, "%.luau$", "")
			fs.writeFile(`{dir}/{moduleName}.luau`, `return require("{up}{target}")\n`)
		end
	end
end

local GameShim = {}

function GameShim.build()
	if fs.isDir(ROOT) then
		fs.removeDir(ROOT)
	end
	for _, entry in MAP do
		walk(entry.source, entry.game)
	end
end

return GameShim
