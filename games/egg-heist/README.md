# 🥚 Egg Heist (Roblox)

Steal dragon and dinosaur eggs from sleeping guardians, run them home past the red line, hatch them,
and put the creatures on your tower to fight off the monster invasion every 3½ minutes.

Status: **v0.1, the basic structure.** All the main mechanics work and the models are simple
part-built ones. Graphics polish comes later.

## Quick start

1. Install [Rojo](https://rojo.space) 7.x (and the Rojo Studio plugin).
2. Build a place file and open it in Roblox Studio:
   ```bash
   rojo build -o EggHeist.rbxlx
   ```
   Or live-sync while editing: `rojo serve`, then click Connect in the Studio plugin.
3. Press Play. For quicker testing, lower `Config.Cycle.OpenSeconds` in `src/shared/Config.luau`.
4. To save player data in Studio: Game Settings → Security → *Enable Studio Access to API Services*
   (without it, data is kept in memory only).

Lint: `selene generate-roblox-std` once, then `selene src`.

## Docs

- [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md): the contract (map names, model API, remotes, state shape)
- [`docs/SYSTEMS.md`](docs/SYSTEMS.md): what each server service does + a Studio test checklist
- [`docs/RESEARCH.md`](docs/RESEARCH.md): research on the current top Roblox games and recommendations
- [`docs/UI_SPEC.md`](docs/UI_SPEC.md): interface spec
- `src/shared/Config.luau`: **every balance number and content id**. Tune the game here.

## Layout

```
src/shared/   → ReplicatedStorage.Shared      (Config, Remotes, Models, Animation)
src/server/   → ServerScriptService.Server    (Main + Services + World builder)
src/client/   → StarterPlayerScripts.Client   (Controllers + UI)
```
