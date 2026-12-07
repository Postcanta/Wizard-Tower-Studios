# Arcane Academy

Original Roblox wizard game with turn-based spell-card combat. Project rules: `CLAUDE.md`. Tasks: `BACKLOG.md`. Combat contracts, ownership and branch rules: `docs/CONTRACTS.md`.

## Setup (Windows)
1. Install [Rokit](https://github.com/rojo-rbx/rokit) (manages the tool versions pinned in `rokit.toml`), then open a new terminal.
2. In the repo folder, install the pinned tools (Rojo, Selene, StyLua, Lune):
   ```powershell
   rokit install
   ```
   On first use Rokit asks you to trust each tool.
3. Install the Rojo plugin into Roblox Studio (once):
   ```powershell
   rojo plugin install
   ```

## Work in Studio
1. Start the sync server:
   ```powershell
   rojo serve
   ```
2. In Studio, open the game's place, then **Plugins → Rojo → Connect**.
3. Code from `src/` appears in Studio and updates when you save. Press Play: the Output window shows `[ArcaneAcademy] combat server ready` and `[ArcaneAcademy] client loaded`.

What Rojo controls and what stays in Studio: see `docs/CONTRACTS.md`.

## Checks (run before every PR; CI runs the same)
```powershell
stylua --check src tests tools
```
```powershell
selene src tests tools
```
```powershell
lune run tests/run
```
```powershell
New-Item -ItemType Directory -Force build | Out-Null; rojo build default.project.json -o build/ArcaneAcademy.rbxlx
```
`stylua src tests tools` (without `--check`) fixes formatting. To see balance estimates after changing spells or battle rules: `lune run tests/balance/report`.

## Layout
- `src/shared` → ReplicatedStorage.Shared (contracts and code both sides use)
- `src/server` → ServerScriptService.Server
- `src/client` → StarterPlayer.StarterPlayerScripts.Client
- `tests/` → unit tests run by Lune outside Studio (pure Luau modules only)
- `tools/studio/` → scripts that build Studio-owned parts (arena, world, placeholder models, effects); see `docs/ARENA.md` and `docs/WORLD.md`
- `tests/balance/` → battle simulator and balance report; `tests/Playthrough.spec.luau` plays the whole adventure per school (see `docs/PLAYTHROUGH.md`)

Server code reaches shared modules with `require("@game/ReplicatedStorage/Shared/...")`. Inside one folder, use `"./Name"`. For tests, `tests/run` builds `.lune-game/`, a stand-in for the game tree that the `.luaurc` alias `game` points to.
