# Divine Ascension

A 2D turn-based fantasy strategy game. The Creator God has vanished, and every faction races to ascend and become the new god. The genre reference is Conquest of Elysium 5 (mechanics only; all names, beings and art are our own).

- Research and roadmap: [Core systems research & engine feasibility](https://claude.ai/artifact/GFYwNhh9mgfCx5Q4LEPJUc)
- Engine: Godot 4.7 (Compatibility renderer), typed GDScript
- Current phase: **Phase 3 · Rivals** (gate: a full game against the AI, from setup to victory). Phase 0 (save, load, replay), Phase 1 (core loop, battlefields) and Phase 2 (many worlds) are done.

## Running

Open the folder in Godot 4.7 and press Play, or from Git Bash:

```bash
GODOT=/c/Users/Anwender/Desktop/Godot_v4.7.2-stable_win64.exe
"$GODOT" --path .                       # play
"$GODOT" --path . -- --seed=4242        # play a specific map
"$GODOT" --path . -- --seed=4242 --demo-battle   # bot plays until the first battle, then shows its replay
"$GODOT" --path . -- --seed=4242 --world=2       # start looking at the second world
"$GODOT" --path . -- --faction=dusk_conclave     # play the second faction
"$GODOT" --path . -- --seed=8 --autoplay=200     # the AI plays your side for 200 months (or to the end)
"$GODOT" --headless --path . -s res://tools/tame_sim.gd -- --seeds=5 --months=120   # balance: months for the bot to tame every world
"$GODOT" --headless --path . -s res://tools/match_sim.gd -- --seeds=10 --months=200 # balance: AI against AI, who wins, how and when
GODOT=$GODOT tools/run_tests.sh         # all tests, headless
GODOT=$GODOT tools/lint.sh              # fail on any GDScript warning
```

Controls: left click selects an army, moves it to a highlighted tile, or attacks a tile outlined in red (the path turns red and shows crossed swords); clicking your own citadel opens its recruit panel; selecting an army led by a caster opens its ritual panel (bottom right); "New game" lets you pick your faction; right click deselects; Tab picks the next army (and shows its world); PageUp / PageDown or the arrows in the world panel switch worlds; Enter ends the turn; in a battle replay Space skips, Esc closes and holding Tab shows the ground; WASD, arrow keys or middle-drag pan; mouse wheel zooms; F5 saves; F9 loads.

## Architecture: own core + Godot

| Folder | What lives there | May use Godot scenes? |
| --- | --- | --- |
| `data/` | Content as JSON: terrain, worlds, units, factions, rules. The creative lead edits these. | No |
| `core/` | The rules engine: game state, commands, map generation, pathfinding, turns, saving. Plain classes. | **No** |
| `ai/` | AI players. They use `GameCore` exactly like a human. `ConquestBot` casts rituals, recruits, picks beatable targets (wild sites, rival sites and armies), defends home and races for ascension. | **No** |
| `game/` | Godot side: the `Game` autoload, map view, camera, HUD, battle replay, placeholder art. | Yes |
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

Every position is a `WorldPos` (world index + tile). `GameState.worlds` holds one `WorldMap` per world, and the turn resolver processes all of them each month.

- **Which worlds:** a game starts on the first world in `data/worlds.json` and is also played on every world joined to it by gates. Today that is the Mortal Realm and the Underworld (both placeholders).
- **Gates** (`gates` in `data/worlds.json`): pairs of gate sites, one end on each world, placed away from the starts and from each other. A gate end can have its own guard; the Underworld ends start guarded. Gates cannot be captured.
- **Moving between worlds:** the pathfinder (`core/rules/pathfinder.gd`) searches every world at once. A place is a `Vector3i(x, y, world)`, and each gate is an extra step to its other end costing `gate_cost` (`data/rules.json`). A hostile army on the far end blocks the gate, and can be attacked from the near end: the battle is fought on the far side's terrain.
- **Per-world rules** (`rules` on a world): `income_percent` scales what its sites pay, `heal_percent` replaces the monthly healing, and `lair_speed` makes lairs grow faster. `core/rules/world_rules.gd` answers for each world, and the month applies them to every world, shown or not. The Underworld pays less gold and more iron, heals slower, and its lairs grow faster.
- **On screen:** the map shows one world at a time. With an army selected, switching world lights up the tiles it can reach there through a gate, and the path shows where it comes out. A gate shows a ring and the number of the world it leads to; hovering it names the tile at its other end.

## The core loop (Phase 1)

- **Sites** (`data/sites.json`): citadels recruit and pay income; villages, towns and mines pay income; lairs grow beasts every few months and pay a bounty when cleared, then turn into ruins. Unclaimed sites start with an independent guard (`data/independents.json`).
- **Months:** at the start of each month every owner collects income, wounded units heal, and lairs grow.
- **Recruiting:** a citadel recruits a few groups a month. Troops join a commander standing on the site; a recruited commander starts a new army that moves next month.
- **Battles** are fought on their own battlefield (`core/rules/battlefield.gd`), a grid about 28 × 20 squares built from the overworld tile. The tile's terrain scatters obstacles (trees in forests, rocks in mountains, reeds in swamps). The site adds its layout: houses in villages, a palisade with a gate around towns, stone walls with an iron gate around citadels. Big armies widen the field.
- **Deployment and fighting** (`core/rules/battle.gd`): the attacker deploys on the left, the defender on the right, each unit in its rank (back, mid, front). Each round units step toward the nearest enemy, the attacker first. They strike adjacent enemies, or shoot the nearest one in range (half damage past half range, harder to hit in cover). They break obstacles in their way. Defenders never break their own walls, so attackers must break in. Sides that lose half their units start to flee toward their own edge, except fearless units (morale 99). The defender holds after 60 rounds. A player army whose commander dies scatters.
- **Battle replay** (`game/battle/battle_replay.gd`) only plays the log back, so it can never disagree with the result. It draws the field, then each round's moves and strikes; hold Tab to see the ground.
- **Taming a world:** when no independent guards or lairs are left on a world, the player gets a `world_tamed` event for that world. `tests/unit/ai/test_tame_gate.gd` checks that the bot tames every world with every faction, crossing gates to do it; `tests/unit/core/test_worlds.gd` holds the Phase 2 gate (route through a gate and fight on the far side).

## Rivals and victory (Phase 3)

- **Two factions** (`data/factions.json`): you pick one in New game, the AI plays the other. Each faction gathers its own power resource from the sites it holds (`gathers`): the Dawn Covenant gathers radiance from settled land, the Dusk Conclave gathers umbra from mines, ruins and deep halls. Everyone also gains **Divinity**, the shared resource, from **shrines** (holy sites, `"holy": true` in `data/sites.json`), four on the Mortal Realm and two in the Underworld.
- **Rituals** (`data/rituals.json`): an army whose commander is a caster (`"caster": true` in `data/units.json`) can cast its faction's rituals from the ritual panel. Each costs resources and movement. A faction has one of each kind: `summon` (troops join the army: Sunguard, Lightbearer, Shades, Nightmare), `heal` (the army back to full health) and `gain` (turn the faction resource into Divinity).
- **Ascension victory:** the shared Rite of Ascension costs 150 Divinity and 3 movement. It is cast in a citadel you hold while holding 3 holy sites. It then runs for 6 months, shown in a banner at the top. If you hold fewer than 3 holy sites at any month start the rite breaks and the Divinity is lost; at 0 you win.
- **Conquest victory:** a player with no army and no citadel (no way to recruit a commander) is out. The last player left wins.
- **Citadel garrisons:** a citadel has a garrison (`garrison` in `data/sites.json`) that fights for its owner whenever a rival attacks it, beside any army inside, and is whole again for the next battle. An empty rival citadel cannot be walked into; it must be attacked.
- **The end:** when someone wins, the end screen says who and how. The game then refuses every command; you can look at the map or start a new game.
- **The AI** (`ai/conquest_bot.gd`) casts rituals first (the rite when it can, healing when hurt, prayers when close to the rite, otherwise its strongest summon), then picks targets: wild sites, rival sites (citadels, shrines, and above all the shrines of a rival who is running the rite), and rival armies it can beat. It goes home when its citadel is threatened or its rite is ready.
- **The gate:** `tests/unit/ai/test_match_gate.gd` plays AI against AI until someone wins, then replays the whole game from its command log to the same checksum. `tools/match_sim.gd` reports the same over many seeds.

## Adding content

- **A unit or commander:** add an entry to `data/units.json`.
- **A faction:** add it to `data/factions.json`, naming its commander and starting troops.
- **Terrain:** add it to `data/terrain.json` and use it in a world's bands in `data/worlds.json`.
- **A site:** add it to `data/sites.json`, then list it in a world's `sites` in `data/worlds.json` with a count and allowed terrain.
- **A world:** add it to `worlds` in `data/worlds.json` with its generator bands, sites and `rules`, then join it to an existing world with an entry in `gates` (site, the two worlds, count, guards).
- **Battlefield obstacles and site layouts:** add objects and layouts to `data/battlefield.json`. A terrain lists its obstacles in its `battle` entry (`data/terrain.json`); a site names its layout with `battle_layout` (`data/sites.json`).
- **A ritual:** add it to `data/rituals.json` with its faction (empty for everyone), cost, movement (`ap`) and kind: `summon` (`unit`, `count`), `heal`, `gain` (`gain`: resources) or `ascension` (`months`, `shrines`).
- **A power resource:** name it in a faction's `start_resources` and `gathers` (site id → amount a month). The top bar lists every resource a player has.
- **An independent group:** add it to `data/independents.json` (units with count ranges) and name it as a site's `guard`.
- **Unit stats used in battle:** rank (front/mid/back), battle_move (squares a round), attack, defense, strength, armor, morale, weapons (damage range, ranged or not, range in squares), cost and recruit_count.

Broken references (a faction naming a unit that doesn't exist, for example) are reported at startup and fail `test_content_db.gd`.

## Replacing placeholder art

Art is found by content id. Drop a PNG at the matching path and it replaces the placeholder with no code change:

- `assets/terrain/<terrain id>.png`, e.g. `assets/terrain/forest.png` (drawn at 32×32)
- `assets/units/<unit id>.png`, e.g. `assets/units/dawn_herald.png` (the army's commander, drawn at 26×26)
- `assets/sites/<site id>.png`, e.g. `assets/sites/citadel.png` (drawn at 28×28 under the armies)
- `assets/battle/<object id>.png`, e.g. `assets/battle/tree.png` (one battlefield square; units on the battlefield use their `assets/units/` art)

Until then, terrain is a coloured tile with a small mark, sites are lettered plaques with an owner-coloured border, and armies are lettered tokens in the faction colour (grey for independents).

## Commits

Commit messages follow `.gitmessage`: `type(system): what changed`, then a body of `- ` bullet points.
