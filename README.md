# Divine Ascension

A 2D turn-based fantasy strategy game. The Creator God has vanished, and every faction races to ascend and become the new god. The genre reference is Conquest of Elysium 5 (mechanics only; all names, beings and art are our own).

- Research and roadmap: [Core systems research & engine feasibility](https://claude.ai/artifact/GFYwNhh9mgfCx5Q4LEPJUc)
- Engine: Godot 4.7 (Compatibility renderer), typed GDScript
- Current phase: **Phase 0 · Foundation** (gate: save, load, replay)

## Running

Open the folder in Godot 4.7 and press Play, or from Git Bash:

```bash
GODOT=/c/Users/Anwender/Desktop/Godot_v4.7.2-stable_win64.exe
"$GODOT" --path .                       # play
"$GODOT" --path . -- --seed=4242        # play a specific map
GODOT=$GODOT tools/run_tests.sh         # all tests, headless
GODOT=$GODOT tools/lint.sh              # fail on any GDScript warning
```

Controls: left click selects an army or moves it to a highlighted tile; right click deselects; Tab picks the next army; Enter ends the turn; WASD, arrow keys or middle-drag pan; mouse wheel zooms; F5 saves; F9 loads.

## Architecture: own core + Godot

| Folder | What lives there | May use Godot scenes? |
| --- | --- | --- |
| `data/` | Content as JSON: terrain, worlds, units, factions, rules. The creative lead edits these. | No |
| `core/` | The rules engine: game state, commands, map generation, pathfinding, turns, saving. Plain classes. | **No** |
| `ai/` | AI players. They use `GameCore` exactly like a human. | **No** |
| `game/` | Godot side: the `Game` autoload, map view, camera, HUD, placeholder art. | Yes |
| `tests/` | GUT tests, run headless. | Test only |

The rules that hold it together (`tests/unit/test_architecture.gd` checks the first two):

1. `core/` and `ai/` never refer to `game/`, nodes, input or the scene tree.
2. `core/` uses only `GameRng` for randomness, never `randi()`/`randf()`.
3. The game state only changes through **commands** (`core/commands/`). `GameCore.submit()` checks each one and logs it if accepted.
4. Same setup and same commands always give the same game. That is how saves, replays and future multiplayer work.

### One click, end to end

1. `MapView` turns a click into `MoveCommand.create(player, army, WorldPos)` and passes it to `Game.submit()`.
2. `GameCore.submit()` validates it (whose turn, enough movement points, passable path) and applies it.
3. The core returns `GameEvent`s (`army_moved`, `month_started`...). `Game` runs AI turns, then emits `events_happened`.
4. The map and HUD redraw from the new state.

### Multiple worlds

Every position is a `WorldPos` (world index + tile). `GameState.worlds` holds one `WorldMap` per world, and the turn resolver processes all of them each month. Phase 0 generates one world; gates between worlds arrive in Phase 2.

## Adding content

- **A unit or commander:** add an entry to `data/units.json`.
- **A faction:** add it to `data/factions.json`, naming its commander and starting troops.
- **Terrain:** add it to `data/terrain.json` and use it in a world's bands in `data/worlds.json`.

Broken references (a faction naming a unit that doesn't exist, for example) are reported at startup and fail `test_content_db.gd`.

## Replacing placeholder art

Art is found by content id. Drop a PNG at the matching path and it replaces the placeholder with no code change:

- `assets/terrain/<terrain id>.png`, e.g. `assets/terrain/forest.png` (drawn at 32×32)
- `assets/units/<unit id>.png`, e.g. `assets/units/dawn_herald.png` (the army's commander, drawn at 26×26)

Until then, terrain is a coloured tile with a small mark, and armies are lettered tokens in the faction colour.

## Commits

Commit messages follow `.gitmessage`: `type(system): what changed`, then a body of `- ` bullet points.
