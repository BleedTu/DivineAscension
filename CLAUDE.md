# Working on Divine Ascension

Godot 4.7.2, typed GDScript. Game rules live in `core/` (no Godot nodes), screens in `game/`, content in `data/*.json`. The README explains the systems; this file is how to check a change quickly.

Godot: `G=/c/Users/Anwender/Desktop/Godot_v4.7.2-stable_win64.exe` (the scripts use it by default). Run tools from Git Bash in the repo root.

## Checks: which one when

| Change | Run | Time |
| --- | --- | --- |
| Any change, while working | `tools/check.sh quick` (import if needed, lint, every test but whole AI games) | ~30 s |
| One system | `tools/check.sh spells` (lint + test files whose name contains "spells") | ~10 s |
| Before every commit | `tools/check.sh full` (also whole AI games, `tests/slow/`); run it in the background | ~2 min |
| A unit's stats, weapons or spells | `tools/balance.gd --unit=<id>` (a sanity check, not a target) | ~15 s |
| AI, economy or battle rules | `tools/ai_games.sh` (20 games in parallel; shows what changed from main, for finding bugs, not for evening out factions) | ~2 min |
| Unit art | `tools/fit_sprite.gd --unit=<id>` (`--fix` to move it into place) | ~2 s |
| An attack GIF | `"$G" --headless --path . -s res://tools/cut_animation.gd -- --gif=<file> --unit=<id>` (`--idle=<png>` brings the standing picture too, `--flip` mirrors art that faces left, `--release=<n>` the frame of the hit, `--every=2` for half the frames of a big one, `--cast` for a spell's own animation, `--extended=<gif> --offset=x,y` for frames with room around the sprite, `--effect=<id>` for what flies or bursts), then fit_sprite `--fix`; check frames with the arena and `--anim-time=0.1` / `0.25` / `0.5` | ~2 s |
| How something looks in battle | `"$G" --path . -- --arena=<unit>*6:militia*8 --zoom=90 --screenshot=<file>.png` | ~4 s |
| How map art looks (terrain, trees) | `"$G" --path . -- --seed=7 --fog=off --map-size=64 --map-zoom=2 --map-focus=30,20 --screenshot=<file>.png` (games are 256 x 256 unless `--map-size` says otherwise; 64 starts fastest) | ~4 s |
| A change in play (any cheat: resources, units, teleport, sites, test battles) | F12 in the game (the debug panel); `--debug-panel=<tab>` with `--screenshot` | — |
| How a world's sky and light look | `"$G" --path . -- --seed=7 --fog=off --world=<n> --map-zoom=0.45 --screenshot=<file>.png` (add `--night` for the night light; `--world=2` is the Cloud Realm, with the Mortal Realm below) | ~4 s |
| How fast the map draws (after changing map drawing, shaders or layers) | `"$G" --path . -- --seed=7 --fog=off --benchmark` (without `--fog=off` hidden armies and sites are not drawn, so it runs faster; first how long until every world is drawn and the slowest frame meanwhile; then fps, slowest frame, GPU time and draw calls in 3 views: still, mouse moving, no wind, no moving water) | ~20 s |
| How long a month takes (after changing AI, battles or month-end rules) | `"$G" --headless --path . -s res://tools/month_benchmark.gd -- --players=8` (crowded game: AI turns and the month's end by step, against a 100 ms budget; `--players=2 --armies=0 --groups=0` for an ordinary game; `--map-size=256` for a big map, which takes longer) | ~60 s |
| Whether new content makes the game slow (after adding units, bands, sites or monthly rules) | `"$G" --headless --path . -s res://tools/crowded_world.gd` (six factions, 327,000 soldiers on 256 x 256: new game, month, AI, save, load and memory against `tools/crowded_baseline.json`; warns from 15 percent on, also right on a busy computer; `-- --save` on main after a merge that changes it on purpose) | ~15 s |
| How long a new game takes, and whether worlds are still the same (after changing world creation) | `"$G" --headless --path . -s res://tools/world_benchmark.gd > <file>` on main and on the branch (19 worlds of all types and sizes with checksum and time; `-- 256:7 64:3:inland_sea` for some: size, seed, type) | ~25 s |
| How fast the battle screen draws (after changing battle drawing) | `"$G" --path . -- --arena=<armies> --benchmark` (3 zooms; "/" splits a side into armies, e.g. `captain,militia*900/captain,archer*900:...`; `--banners=off --numbers=off --overview=off` to see what each costs) | ~15 s |
| Placeholder art for a new terrain (another terrain's pictures in new colours) | `"$G" --headless --path . -s res://tools/recolour_art.gd -- --ground=<from>:<to> --dark=<hex> --light=<hex>` (`--decor=` for its trees or rocks), then `--import` | ~5 s |
| **Map art in the lit style** (ruins, vents, corals, Naga halls, kelp, paving): new pictures, or polishing flat ones | `tools/lit_art.sh <name>` (e.g. `coral_reef`), look at `build/lit_art/sheet.png`, then again with `--install`. The process, step by step: `tools/lit_art/README.md` | ~10 s |
| Map decoration art (a sheet of 256 px cells) | `"$G" --headless --path . -s res://tools/cut_decor.gd -- --sheet=<png> --terrain=<id> --dense=<row>` (single pictures: `--files=a.png,b.png`; landmarks: `--names=`) | ~2 s |

Every script prints a short summary and only the failures. Read a log file in full only when a summary says something failed.

```bash
"$G" --headless --path . -s res://tools/balance.gd -- --unit=dawn_swordsman      # arena: win % and efficiency vs every unit at equal price
"$G" --headless --path . -s res://tools/fit_sprite.gd -- --unit=dawn_swordsman --sheet=sheet.png   # art verdict (+ contact sheet)
tools/ai_games.sh 20          # whole AI games; tools/ai_games.sh --save on main after a merge that changes results
```

## Adding a unit (target: 5 minutes)

1. Sprites to `assets/units/<id>.png` and `<id>_attack.png` (64 x 64, facing right; 128 x 128 makes a unit of 2 x 2 squares, 256 x 256 one of 4 x 4). `tools/fit_sprite.gd --unit=<id> --fix` puts the feet on row 61, centres both poses and sets the unit's size by its picture; then `"$G" --headless --path . --import`.
2. Weapon in `data/weapons.json` if new; the unit in `data/units.json`; add it to its faction's `recruits` in `data/factions.json`.
3. `tools/check.sh quick`, then `tools/balance.gd --unit=<id>` as a loose check: change stats only if the unit is absurd for its price and role. Flags against other units are information, not something to fix.
4. See that it works (a screenshot or the arena). Then `tools/check.sh full`, commit.

Look at a screenshot only when fit_sprite flags a cut or the arena view is needed for a new effect.

## Rules

- The game is unbalanced by design: hard, brutal and meant to make the player adapt. Factions, deities and NPC factions are never tuned against each other or toward equal win rates. Units get a loose check only. Run long balance comparisons only when asked; say so when a change swings results a lot, but leave it.

- Lint treats every warning as an error (shadowing, untyped Variant into typed code, integer division, unsafe casts). Use `d[k] if d.has(k) else x`, not `dict.get` into typed variables.
- A headless script (`-s`) that hits a runtime error before `quit()` hangs: always run tools with `timeout`, and write output to a file, not a pipe, when debugging (Windows buffers piped output).
- `QuickStart` stays the first autoload and uses none of our classes: it saves 4 seconds at every start.
- Headless scripts cannot load `game/` screens that use the `Game` autoload; shared numbers (card sizes) live in `PlaceholderArt`.
- When map decorations are polished or made new, use the lit style (`tools/lit_art/README.md`), the look the creative lead chose, not flat drawings with outlines. Save new models and layouts there, so every picture can be made again.
- Every text the player sees goes through `Lang.t("...")` (`Lang.n` for counts), never built from pieces of English; check with a `--lang=pseudo` screenshot (untranslated text is the unmarked text). Content names are translated when content loads. Error messages for content writers and the debug panel stay English.
- Battles and games are deterministic by seed. A speed-up must leave results identical: compare `Battle.Report.to_dict()` before and after.
- Never commit `Lore - Factions - Worlds.txt` or the changed `assets/templates/*.import` files.
- `UserAssets/` is the user's own drop folder for sprites, animations and projectiles. It is not part of the project: Git ignores it, its `.gdignore` keeps Godot from importing it, and nothing in the game, the data or the tools may load from it. Never change, rename or delete anything in it. Take art from it only for a unit that is in the game or is being made right now, and only when the design or the file name fits that unit: copy it to `assets/units/` and fit the copy (`tools/fit_sprite.gd`, `tools/cut_animation.gd`). Sprites without a unit are designs the user has not presented yet: make no units for them.
- Branches come from `origin/main` after `git fetch`; commit messages follow `.gitmessage`.
