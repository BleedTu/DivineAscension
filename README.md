# Divine Ascension

A 2D turn-based fantasy strategy game. The Creator God has vanished, and every faction races to ascend and become the new god. The genre reference is Conquest of Elysium 5 (mechanics only; all names, beings and art are our own).

- Research and roadmap: [Core systems research & engine feasibility](https://claude.ai/artifact/GFYwNhh9mgfCx5Q4LEPJUc)
- Engine: Godot 4.7 (Compatibility renderer), typed GDScript
- Current phase: **Phase 5 · Polish and release** (gate: release build). Phase 0 (save, load, replay), Phase 1 (core loop, battlefields), Phase 2 (many worlds), Phase 3 (rivals, first playable) and Phase 4 (items, random events, the Chaos level) are done. Phase 5 began by reworking how the game is won (see "How the game is won"). The factions, beings, worlds, items, events, secrets and faction ways to win themselves are the creative lead's to write (see "Adding content").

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
"$GODOT" --path . -- --arena=dawn_swordsman*6:militia*8 --zoom=90   # a made-up battle, frozen at the first strike
"$GODOT" --headless --path . -s res://tools/tame_sim.gd -- --seeds=5 --months=120   # balance: months for the bot to tame every world
"$GODOT" --headless --path . -s res://tools/match_sim.gd -- --seeds=10 --months=200 # balance: AI against AI, win rate per faction
"$GODOT" --headless --path . -s res://tools/content_report.gd -- --out=report.md     # check data/ and art; list every faction, item and event
"$GODOT" --headless --path . -s res://tools/make_art_templates.gd                    # rebuild the art guide images in assets/templates/
GODOT=$GODOT tools/run_tests.sh         # all tests, headless
GODOT=$GODOT tools/lint.sh              # fail on any GDScript warning
tools/check.sh quick                    # lint + every test but whole AI games (~30 s); "full" adds them (~2 min)
tools/ai_games.sh 20                    # 20 AI games in parallel, compared with main's results (~2 min)
"$GODOT" --headless --path . -s res://tools/balance.gd -- --unit=dawn_swordsman   # arena: a unit vs every unit at equal price
"$GODOT" --headless --path . -s res://tools/fit_sprite.gd -- --unit=dawn_swordsman # does its art show whole in every card?
```

`CLAUDE.md` says which check to run for which change.

**Debug panel (F12)**, while `debug_tools` is on in `data/rules.json` (turn it off for real games):
- **Cheats:** +100 / +1000 / +10000 of every resource; recruit again this month; for the selected army: add any units, heal, full movement, teleport (click a tile), kill, give any item.
- **Map:** give the clicked site to any player (its guards leave); spawn an independent group on a clicked tile; kill every army on a tile; jump to any world; the tile under the mouse.
- **Time:** end the month now; the AI plays N months for every side, yours too.
- **Battle:** a test battle between any units on any terrain, outside the game (like `--arena`); the last battle again; replay speed x1, x3, x10.
- **Display:** wind, moving water, the tile grid and the frame rate on or off; reload art or `data/*.json` without restarting.

**Sky and light.** Every world has its own look (`look` in `data/worlds.json`, explained in `core/content/world_look.gd`): a sky behind the map with clouds drifting far below it (and embers or dust where a world has them), the map's shadow on the sky, and the light on the map: its tint, brightness, saturation and contrast, shadows of passing clouds, and glows from glowing terrain (`glow` in `data/terrain.json`, lava) and lit sites (`glow` in `data/sites.json`, towns and gates). It is always day; night (moonlight, in which lit sites shine) is ready for rituals to bring later, and can be previewed in the debug panel or with `--night`. Drawn by `game/map/world_light.gd` in two full-screen passes, about 0.1 ms a frame.

Every cheat is a command (`DebugCommand`) like any order, so saves and replays stay true, and the save counts the cheats used. Only human players can cheat. `--debug-panel=Battle` opens it at start on a tab, for screenshots.

Controls: left click selects an army (click its tile again for the next army there), moves it to a highlighted tile, or orders an attack on a tile outlined in red (the path turns red and shows crossed swords); Shift+click adds your armies on a tile to the selection so they move together; right click on the selected army opens its troops on the battlefield (see below); Q / T / I open the selected commander's rituals, troops and stats, elsewhere it moves the selection onto any tile it can reach, your own armies' included, or deselects; the list at the top left shows your armies on the selected tile (click one to select it, Shift+click to add it); R opens the last month's report; clicking your own citadel opens its recruit panel; selecting an army led by a caster opens its ritual panel (bottom right); "New game" lets you pick your faction; the item panel above it puts items on, takes them off or hands them to another of your armies on the tile; L opens the chronicle of what happened to you; Tab picks the next army (and shows its world); PageUp / PageDown or the arrows in the world panel switch worlds; Enter ends the turn; in a battle replay or the troop view, middle-drag or WASD / arrow keys look around the battlefield, the wheel zooms, Space skips, Esc closes and holding Tab shows the ground; WASD, arrow keys or middle-drag pan; mouse wheel zooms; F5 saves; F9 loads; F12 opens the debug panel (see above); F3 shows or hides the frame rate (bottom right: frames per second and the slowest frame of the last half second, amber below 50 fps, red below 30).

## Architecture: own core + Godot

| Folder | What lives there | May use Godot scenes? |
| --- | --- | --- |
| `data/` | Content as JSON: terrain, worlds, units, factions, rules. The creative lead edits these. | No |
| `core/` | The rules engine: game state, commands, map generation, pathfinding, turns, saving. Plain classes. | **No** |
| `ai/` | AI players. They use `GameCore` exactly like a human. `ConquestBot` casts rituals, recruits, picks beatable targets (wild sites, rival sites and armies), defends home, hunts secrets and goes for the Heavenly Throne. | **No** |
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

- **Which worlds:** a game starts on the first world in `data/worlds.json` and is also played on every world joined to it by gates, and on every **sealed** world (`"sealed": true`: no gate leads there, a ritual opens the way) with the worlds joined to it. Today: the Mortal Realm, the Cloud Realm above it, the Underworld, Hell (sealed), the Heavenly Origin (sealed) and the Ascended Realm (all placeholders). A world with `hidden_until` (a secret) is left out of a player's world list until they learn it.
- **World generation:** every world has its own `generator` block in `data/worlds.json`, of one of three types (the third, `clouds`, is below under "The Cloud Realm"). `noise` (the default; the Mortal Realm, Underworld, Heavenly Origin, Ascended Realm): terrain from elevation and moisture noise read through bands, islands of land. `regions` (Hell): a fixed composition whose shapes, passages and sites are random every game (`core/content/region_layout_def.gd`, `core/rules/region_generator.gd`). It has a background terrain, a ragged border, regions placed at given spots of the map (shares of its width and height) as ragged blobs, winding passages joining the regions in given pairs, wider patches along them, and walled regions (impassable terrain) crossed only by one-tile passages. Sites on a regions world can be limited to regions (`"regions": ["core"]`, or `passages`). A new world picks a type and fills in its block; a new kind of composition needs code.
- **Hell** (40x40, `regions`): the Core of Hell in the middle, the Shining Hell top left, the Magic Hell top right, the Ice Hell along the bottom left and a mountain range bottom right that only narrow passages cross, all joined by long passages and wider stretches of red stone. Everything else is lava, and an obsidian wall runs all around. No way leads into Hell: demons will one day swarm any exit they find, so for now only the Debug Hero goes there. The Pit of the First Sinner is in the Core, brimstone mines in the mountain passages, soul pits along the red stone.
- **Burning ground:** terrain with `burn_percent` (lava: 25) cannot be entered, but units that end a month on it lose that share of their maximum hit points.
- **Gates** (`gates` in `data/worlds.json`): pairs of gate sites, one end on each world, placed away from the starts and from each other. A gate end can have its own guard; the Underworld ends start guarded. Gates cannot be captured. A `stacked` gate has both ends on the same tile of two worlds of the same size, the first end on one of its `terrain` (Skyreach Peak: a mountain of the Mortal Realm whose summit stands in the Cloud Realm). An army standing on such a tile gets a button in its top right panel to go through (E). Every tile with a way to another world has a mark in its top left corner (a placeholder star until `assets/ui/portal.png` exists) and the number of the world it leads to.
- **The Cloud Realm** (generator type `clouds`, `core/rules/cloud_generator.gd`): open sky over the Mortal Realm, as big as it, tile over tile. Open sky cannot be walked; islands of **lasting cloud** never move, and the cloud folk's halls, hamlets and temple stand on them, guarded by cloud folk (sentinels, slingers, storm callers). **Drifting clouds** float between the islands: at the end of every month each moves with its wind, `drift_speed` tiles (two in the Cloud Realm), carrying any army on it (`core/rules/cloud_drift.gd`). A cloud bounces off the map's edge, and now and then its wind turns to a random way; it holds still for the month rather than set an army down with someone else's army or on a site it does not hold. An army carried onto lasting cloud stays there when the drifting cloud moves on. The only way up at the start is Skyreach Peak. On screen the Mortal Realm shows far below through the open sky (`below` on a world, veiled by the sky's `haze`), and the clouds are drawn soft and lit from above over it, casting shadows down onto it (`game/map/cloud_layer.gd`); drifting clouds fade into their new places. Terrain with `see_through` draws no ground and terrain with `cloud` is drawn as cloud. The grid shows only on tiles one can stand on. The bot rides too: with nothing to reach on foot, it boards the drifting cloud whose course (followed a year ahead) passes nearest a site it can take, or, stranded on an island, a way back down.
- **Moving between worlds:** the pathfinder (`core/rules/pathfinder.gd`) searches every world at once. A place is a `Vector3i(x, y, world)`, and each gate is an extra step to its other end costing `gate_cost` (`data/rules.json`). A hostile army on the far end blocks the gate, and can be attacked from the near end: the battle is fought on the far side's terrain.
- **Per-world rules** (`rules` on a world): `income_percent` scales what its sites pay, `heal_percent` replaces the monthly healing, and `lair_speed` makes lairs grow faster. `core/rules/world_rules.gd` answers for each world, and the month applies them to every world, shown or not. The Underworld pays less gold and more iron, heals slower, and its lairs grow faster.
- **On screen:** the map shows one world at a time. With an army selected, switching world lights up the tiles it can reach there through a gate, and the path shows where it comes out. A gate shows its mark and the number of the world it leads to; hovering it names the tile at its other end.

## The core loop (Phase 1)

- **Sites** (`data/sites.json`): citadels recruit and pay income; villages, towns and mines pay income; lairs grow beasts every few months and pay a bounty when cleared, then turn into ruins. Unclaimed sites start with an independent guard (`data/independents.json`).
- **Months:** when a month ends, the attacks ordered during it are fought (see "Battles at the end of the month"); then every owner collects income, wounded units heal, and lairs grow.
- **Recruiting:** a citadel recruits a few groups a month. Troops join a commander standing on the site; a recruited commander starts a new army that moves next month.
- **Leadership** (`core/rules/leadership.gd`): every commander has `leadership` points (the Captain 60, the factions' heroes 80, mages 30, others 40 by default) and every other unit takes up `command_points` (1 for most, 2 for a Silver Knight). An army may hold troops worth as many points as its commanders' leadership together, shown in the commander panel ("Leadership 34 / 80"). Recruits, hired mercenaries, summons and transferred troops join only where there is room (recruits go to the first army on the site that has it); troops a world event brings to a full army stay on its tile as leaderless troops. An army over its limit (a second commander in it fell) keeps its troops but takes in no more. The AI recruits or hires a new commander when its commanders on a citadel are full.
- **Battles** are fought on their own battlefield (`core/rules/battlefield.gd`), a grid about 44 × 20 squares built from the overworld tile: the armies start 14 columns apart with 8 columns of open ground behind each (`field_margin` in `data/rules.json`; fleeing units leave the battle when they reach it). Deep armies make the field wider, and big armies make it taller too, so they meet on a broad front instead of a long thin line: `field_tallness` (2) times the square root of the squares the bigger side covers, up to `field_height_max` (120). Armies of up to 100 squares keep the usual 20 rows; 500 a side fight on about 60 × 47 squares, 2,000 a side on about 83 × 91 (46 rounds, about 9 s). The tile's terrain scatters obstacles (trees in forests, rocks in mountains, reeds in swamps). The site adds its layout: houses in villages, a palisade with a gate around towns, stone walls with an iron gate around citadels. Units find their neighbours and the nearest enemies through an index of who stands where (`core/rules/battle_crowd.gd`), so the time a battle takes grows only in step with the number of units (2,000 a side: about 0.2 s a round).
- **Deployment and fighting** (`core/rules/battle.gd`): the attacker deploys on the left, the defender on the right, each unit in its rank (back, mid, front). Each round units step toward the nearest enemy, the attacker first. They strike adjacent enemies, or shoot the nearest one in range (half damage past half range, harder to hit in cover). They break obstacles in their way. Defenders never break their own walls, so attackers must break in. Sides that lose half their units start to flee toward their own edge, except fearless units (morale 99). The defender holds after 60 rounds. A player army whose commander dies scatters.
- **Battle replay** (`game/battle/battle_replay.gd`) only plays the log back, so it can never disagree with the result. It draws the field, then each round's moves and strikes; hold Tab to see the ground.
- **Taming a world:** when no independent guards or lairs are left on a world, the player gets a `world_tamed` event for that world. `tests/slow/test_ai_games.gd` checks that the bot tames every world with every faction, crossing gates to do it; `tests/unit/core/test_worlds.gd` holds the Phase 2 gate (route through a gate and fight on the far side).

## Rivals and victory (Phase 3)

- **Two factions** (`data/factions.json`): you pick one in New game, the AI plays the other. Each faction gathers its own power resource from the sites it holds (`gathers`): the Dawn Covenant gathers radiance from settled land, the Dusk Conclave gathers umbra from mines, ruins and deep halls. Everyone also gains **Divinity**, the shared resource, from **shrines** (holy sites, `"holy": true` in `data/sites.json`), four on the Mortal Realm and two in the Underworld.
- **Rituals** (`data/rituals.json`): selecting your army shows its commander's panel at the top right: Rituals (Q), Transfer units (T) and Stats (I). The ritual menu shows your treasury with its monthly income, the Chaos level, and the rituals the commander may cast, grouped by type, with their cost and movement; greyed-out ones say why in their tooltip. After a summoning the army is shown on its battlefield with the new units fading in, then the menu comes back. The stats window shows a commander's numbers, worn items, weapons, spells (none exist yet) and a description (`description` in `data/units.json`).
- **Ritual types:** every ritual has a type, which decides what happens: `summoning` (units join the army: Sunguard, Lightbearer, Shades, Nightmare, Levies), `healing`, `blessing` (resources gained), `forging` (an item), `opening` (a rift to another world) or `travel` (the army goes to another world). What varies between rituals of one type is data: their effect (which unit, how many, how many by the kind of site) and their conditions (who may cast it, on which sites, after which secret, once only, other requirements). Most commanders need `"caster": true`; a ritual with `"commander": "any"` (Raise Levies) any commander can cast.
- **Fallen commanders:** when an army's commander dies in battle, its surviving troops stay on the tile where they last stood, leaderless. They cannot move or cast, but they defend themselves if attacked, and another of your commanders on that tile can take them in (Transfer units; Shift+click takes them all). Leaderless troops do not count as an army: a player with nothing else left is out. The AI's commanders pick up its leaderless troops.
- **Conquest victory:** a player with no army and no citadel (no way to recruit a commander) is out. The last player left wins. Neutral forces never count. (Ascension and the Divinity it needed are set aside for now; see "How the game is won".)
- **Citadel garrisons:** a citadel has a garrison (`garrison` in `data/sites.json`) that fights for its owner whenever a rival attacks it, beside any army inside, and is whole again for the next battle. An empty rival citadel cannot be walked into; it must be attacked.
- **The end:** when someone wins, the end screen says who and how. The game then refuses every command; you can look at the map or start a new game.
- **The AI** (`ai/conquest_bot.gd`) casts rituals first (opening the way when it knows how, healing when hurt, otherwise its best summon or item), then picks targets: wild sites, units holding a secret, rival sites (citadels, and above all the sites a way to win needs, more so when a rival is counting months toward winning), and rival armies it can beat. It goes home when its citadel is threatened. Once enough of its armies are ordered against a target, the others go elsewhere; around a rival's army they stand on its ways out instead, so it cannot slip away before the attack lands.

## Battles at the end of the month (Phase 5)

- **Attacking is an order.** An army sent against a hostile tile walks next to it, stops for the month and waits; crossed swords mark the tile on the map, and the army's card is shown on that tile, in the battle (it still stands next to it: a beaten attacker falls back there). Armies' cards slide along their path when they move. When the month ends, before income, every order is fought, earliest first (`ConquestRules.resolve_attacks`).
- **Joining a battle:** all of a player's armies ordered against the same tile fight together on one side. To defend, move more of your armies onto the tile under attack: everyone on the tile fights. Your armies can share a tile; the map shows the selected one's card (the others' edges show behind it).
- **The winner is attacked next.** When several players attack the same tile, each later attacker fights whoever holds it after the earlier battle.
- **An army that walks away** before the month ends is not fought: the attackers move onto the tile and take it.
- **Leaving troops behind:** in the troop view, clicking one of the chosen army's troops leaves it on the tile without a commander (Shift+click: all of them); troops left on one tile stay together. They never move on their own, but defend themselves, and any of your commanders there can take them in again. They keep the movement they had left that month, so a commander who takes them in gets no further than they could have. Every unit keeps its square while you swap; only its card changes: solid for the chosen army, faint for your other commanders' troops, fainter for troops without a commander. On the world map troops without a commander have no card: one of them (the most common kind) just stands on the tile. Right click on any unit on a battlefield (the troop view or a battle) shows its stats.
- **Troops and swapping units:** right click on the selected army to see your armies on its tile lined up on the battlefield. Attacking, they stand on the left facing whoever holds the tile they attack (its garrison included); at home they defend on the right (behind the walls of a walled site), facing anyone who has ordered an attack on them. The chosen army's units are on solid cards, the others on faint ones. Click a faint one to take it into the chosen army, a lit one to leave it on the tile without a commander, or another commander to choose that army (`TransferUnitsCommand`). A commander never leaves the army it leads, armies waiting to attack cannot swap, and the army that takes troops keeps only as much movement as the slower of the two.
- **Moving together:** Shift-select several armies and send them with one click (`GroupMoveCommand`). If any of them cannot get there this month, none moves.
- **The report** at the start of each month lists your battles first (View to watch it, Stats for the battle statistics, Go to to see the tile on the map), then everything else that happened to you. The statistics list every kind of unit on each side with how many fought, killed and fell (commanders first, in blue), who won and the spoils of war. R opens the report again.
- **Turns stay in order:** players still move one after another, so a player who moves later in the month sees the earlier players' attack orders and can reinforce.
- **Not yet (roadmap):** allies. Once there is diplomacy, an ally may join its friend's side in a battle instead of fighting the winner.

## Weapons, damage types and battle effects

- **One weapon list.** Every weapon is in `data/weapons.json`; a unit names its weapons by id (`"weapons": ["spear"]`), can change a listed weapon for itself only (`{"id": "pitchfork", "damage": [1, 4]}`), or write a whole weapon in. In melee every melee weapon a unit carries strikes each round.
- **Damage types:** slashing, piercing, blunt, fire, cold, shock, poison, radiant, shadow (`DamageTypes`). Units resist them in percent with `"resist"` in `data/units.json`: 100 is immune, a negative value a weakness (-100 doubles the damage). The stats window lists resistances and weaknesses, and each weapon's type and properties.
- **Weapon properties** (`WeaponDef`): long weapons (`reach` 2) strike past the front rank; ranged weapons have `range` and limited `ammo` (then the unit closes in to fight in melee); `attacks` a round; `armor` piercing (armour counts half) or negating (ignored); `sweep` (damage left after a kill goes on to another enemy), `cleave` (strikes every enemy next to the wielder, 1 less damage for each after the first), `charge` (extra damage the round it comes into melee), `siege` (extra against walls), `drain` (heals the wielder).
- **Area attacks:** `area` burst, line or cone, with a size. They strike everyone in the area, friend or foe, each rolled apart.
- **Exploding dice:** a damage roll at its maximum very rarely (`explode_chance` in `data/rules.json`, 4% of maximum rolls) rolls again and adds the new roll less 1, and may explode again. The replay marks such hits with "!".
- **Lasting effects** (`BattleEffects`), caused by weapon `effects` (chance, power, rounds): burning and poisoned hurt every round; chilled and weakened lower strength (chilled units are also easier to hurt); stunned and asleep units do nothing and are easier to hit (sleepers wake when hurt); held units cannot move and break free with strength; afraid units roll morale or flee. Blessed, shielded and hasted are ready for spells. Stun and hold are resisted with strength, sleep and fear with magic resistance; fire-immune units do not burn, and the fearless are never afraid. Effects show as lettered dots at the bottom of the unit's card in the battle replay.
- **Battle report actions** gained `effect`, `resist`, `tick` (burning or poison damage) and `recover`; strikes carry the damage `type`, `crit`, `area`, `sweep` and `drained`. Kills by burning and poison count for whoever caused them; friends killed by area attacks do not count as kills.

## Battle spells

- **Known spells and spell slots.** Casters know spells (`spells` in `data/units.json`, from `data/spells.json`) and carry some of them into battle: as many as their `spell_slots`. Open a caster's stats window (Stats, or right click on it in the troop view) and click a spell to put it in a slot or take it out (`SetSpellsCommand`, free). Until you choose, the first known spells fill the slots. Unslotted spells are only known.
- **Automatic casting.** In battle a caster casts the first slotted spell that is ready and has a target, instead of attacking, at most one spell a round. Spell strikes never miss and ignore cover and range.
- **Cooldown, fatigue and rest.** `cooldown` is the rounds to wait between casts. Once first cast, a spell can be used for its `fatigue` rounds (each cast still waits out the cooldown); then it rests for `rest` rounds and cannot be cast, after which it can be used again for another window.
- **Targets.** Enemy spells deal damage and effects like weapons. Area spells (burst, line, cone) strike friend and foe, so casters aim them where they hit more enemies than friends (friends count double) and do not cast them when no such target exists. Ally spells heal and bless a friend in range (and the friends around it for a burst) where they help most; self spells work on the caster.
- **The replay** shows each spell's name over its caster with a line to its target, heals as green numbers, and "rests" when fatigue runs out. Report actions: `cast`, `heal`, `fatigue`; spell strikes carry `spell`.
- **Placeholders:** the Dawn Herald and Dusk Seer know five spells each with two slots; the Court Mage knows healing and light spells, the Frost Wizard frost spells (two slots each); the Debug Hero knows every spell with six slots. Spell names, schools and levels are placeholders.
- **Not yet:** learning spells (schools, levels, research) is step 3.

## Levies and mercenaries (Phase 5)

- **Raise Levies** is a ritual every commander can cast (not only casters): 15 gold and the army's whole month of movement (3), standing on a town, village, hamlet or farm you hold. It raises Levies (peasants with pitchforks) into the army: 10 at a town, 6 at a village, 4 at a hamlet or farm. Levies cannot be recruited any other way. Hamlets and farms are new small sites on the Mortal Realm, guarded by a few armed peasants.
- **Mercenaries** (`data/mercenaries.json`): at the start of each month every human player's offers are rolled from their faction's list, each with its own chance. An offer turns up at most once a month and can be hired once; whatever is not hired is gone when the month ends. They are listed under the recruits when you select a citadel of yours, and the month's report names them. Hired troops join your army on that citadel; hiring uses no recruitment slot. The rolls have their own dice, so they never change the rest of the game.
- **Offers for now:** the Dawn Covenant can get Silver Knights, which come only as mercenaries: 1 for 50 gold (20 %), 2 for 90 (10 %), 5 for 200 (4 %); and discounted companies: 15 spearmen for 80 gold and 8 iron (15 %), 12 archers for 90 gold (12 %). The Dusk Conclave can get 15 shades for 90 gold (15 %) or 12 slingers for 70 gold (12 %).
- **Commanders for hire:** the Dawn Covenant recruits no commanders: its Herald is the faction's hero. It hires a Captain (60 gold, 40 % a month), a Court Mage (70 gold, 15 %) or a Frost Wizard (80 gold, 10 %); the Dusk Conclave can hire the Frost Wizard too (10 %). A hired commander leads a new army of its own on the citadel and waits there until next month.
- **The AI** gets offers too and hires a commander when it is short of armies (always when it has none) or when its commanders on a citadel can lead no more troops. It hires no troops yet and does not raise levies. Its armies standing on one tile march together when a target is too strong for one of them alone (one group move, strongest armies first, until together they have the bot's margin).

## How the game is won (Phase 5)

- **Conquest:** be the last player left (above).
- **The Heavenly Throne** (the global way to win, in `data/victory.json`): hold the Heavenly Throne in the Heavenly Origin and all 4 Heavenly Gates in the Ascended Realm at the end of 7 months in a row. Losing any of them starts the count again. A banner shows anyone counting months; the Goals window (G) shows every way to win, what you meet and who is close.
- **The road there is found in play, not told:**
  1. Reach **Hell**. The **First Sinner** waits in his pit, among the damned. (No way into Hell exists yet; see Hell above.)
  2. Beat him in battle and he talks: you learn the secret **the way to the Heavenly Origin** (`data/secrets.json`). Only the victor learns it. His pit can never be taken, and he rises again after 12 months, so others can find him too.
  3. A hidden ritual appears for your casters: **Seek the Heavenly Origin**. It opens a rift from where the caster stands to the Heavenly Origin, once per player. Its conditions are still to be written (`requires` in `data/rituals.json`); for now it costs 150 gold. Anyone can walk through a rift once it is open.
  4. In the Heavenly Origin, the **last guardians** hold the Heavenly Throne. Celestial Stairs lead on to the **Ascended Realm**, birthplace of the angels, where angel hosts guard the 4 **Heavenly Gates**, placed at random.
- **Faction ways to win:** every faction is to have at least one of its own. The system is in (`"faction"` on an entry in `data/victory.json`); the factions' own goals are the creative lead's to write.
- **Requirements** for ways to win and for rituals (`requires`) are data: `hold` a number of sites of a kind, have a `resource` stockpiled, have a number of a `unit`, know a `secret`, or have an army on a `world`.
- **The gate:** `tests/slow/test_ai_games.gd` plays AI against AI until someone wins, then replays the whole game from its command log to the same checksum. `tools/match_sim.gd` reports the same over many seeds.

## Items, events and Chaos (Phase 4)

- **Items** (`data/items.json`): a commander wears one item in each slot (weapon, head, body, hands, feet, misc); the rest ride in the army's baggage. Worn items add to the wearer's battle stats, can speed the whole army (`army_move`) and can pay income. Items come from loot tables: rolled the first time a site with `loot` is taken from the wild (lairs, deep halls, shrines), by events and by item rituals (Forge of Dawn, Shadowforge). The army that destroys another takes everything it carried. **Fragments of the Creator** are unique relics (`"unique": true`) found in shrines' ancient treasure; each appears at most once a game and pays Divinity while worn.
- **The Chaos level** (`chaos` in `data/rules.json`, shown in the world panel): how far the world has come apart since the Creator vanished. It rises every month, when big summons and Seek the Heavenly Origin are cast (`chaos` on a ritual) and when events say so.
- **Random events** (`data/events.json`): each month every player rolls for one, more often as Chaos rises; which events can happen depends on the Chaos level (`min_chaos`, `max_chaos`). Early on: harvests, rich veins, pilgrims, sellswords, buried caches. Later: plague, beasts near your lands, revolts, divine sparks, relics, and rifts of chaos. Each event strikes a player, one of their armies, one of their sites or a tile near their lands, and its effects are data (`resources`, `damage`, `heal`, `units`, `item`, `chaos`, `revolt`, `spawn`). Events can be switched off in New game.
- **Balance tools:** `tools/content_report.gd` checks every reference in `data/` and prints each faction's units (power, power per 100 gold), rituals, items and events. `tools/match_sim.gd` plays every pair of factions against each other on many seeds and prints each faction's win rate.

## Adding content

- **A unit or commander:** add an entry to `data/units.json`.
- **A faction:** add it to `data/factions.json`, naming its commander and starting troops.
- **Terrain:** add it to `data/terrain.json` and use it in a world's bands (or regions, passages, fill or border) in `data/worlds.json`.
- **A site:** add it to `data/sites.json`, then list it in a world's `sites` in `data/worlds.json` with a count and allowed terrain.
- **A world:** add it to `worlds` in `data/worlds.json` with its own `generator` (noise bands, or a regions composition), sites and `rules`, then join it to an existing world with an entry in `gates` (site, the two worlds, count, guards), or make it `sealed`.
- **The Debug Hero** (testing only): while `debug_units` is on in `data/rules.json`, human players can recruit the Debug Hero for free at any citadel. It cannot die, deals 1000 damage, has 999 movement, and casts **Planar Step** for free to go to any world of the game (`travel` ritual type: same spot or the nearest open ground). The AI never gets it. Turn `debug_units` off for real games.
- **Battlefield obstacles and site layouts:** add objects and layouts to `data/battlefield.json`. A terrain lists its obstacles in its `battle` entry (`data/terrain.json`); a site names its layout with `battle_layout` (`data/sites.json`).
- **A ritual:** add it to `data/rituals.json` with its faction (empty for everyone), `type`, cost, movement (`ap`), `chaos` it adds, its `effect` (summoning: `unit`, `count`, optional `counts` by site kind; blessing: `resources`; forging: `item`; opening: `world`, `site`; travel: `world`, or `"any"` to choose when casting) and optional `conditions`: `commander` (`"caster"` or `"any"`), `commanders` (only these unit kinds), `sites` (must be cast on one of these sites the player holds), `secret` (hidden until learned), `once`, `requires`. A new kind of effect needs code (a new type in `core/content/ritual_def.gd` and `core/commands/cast_ritual_command.gd`); a new ritual of an existing type is only data.
- **A mercenary offer:** add it to `data/mercenaries.json` with the faction it is for, the unit, how many, the price and its chance each month. A unit that no faction recruits can still be offered (the Silver Knight).
- **A way to win:** add it to `data/victory.json` with `months` and `requires`; give it a `faction` to make it that faction's own.
- **A secret:** add it to `data/secrets.json` (name, the text told on learning it) and give it to a unit with `"secret"` in `data/units.json`: the player whose army beats that unit learns it.
- **An item:** add it to `items` in `data/items.json` (slot, `bonus` stats, `army_move`, `income`, `unique`), then put it in a loot table (`loot_tables`) or a ritual. A site gives loot with `loot` and `loot_chance` in `data/sites.json`.
- **An event:** add it to `data/events.json` with its Chaos range, weight, target and effects. Its `text` can name `{player}`, `{site}`, `{army}`, `{item}` and `{resources}`.
- **A whole faction:** a commander and recruits in `data/units.json` (a caster commander can cast rituals), the faction in `data/factions.json` (commander, starting troops and resources, recruits, `gathers` for its own resource), and its rituals in `data/rituals.json`. Run `tools/content_report.gd` to check it, then `tools/match_sim.gd` to see how it does against the others.
- **A power resource:** name it in a faction's `start_resources` and `gathers` (site id → amount a month). The top bar lists every resource a player has.
- **An independent group:** add it to `data/independents.json` (units with count ranges) and name it as a site's `guard`.
- **A battle spell:** add it to `data/spells.json` (target, range, damage, type, area, effects, heal, cooldown, fatigue, rest; the file's comment explains each), then list it in a caster's `spells` in `data/units.json` and set its `spell_slots`.
- **A weapon:** add it to `data/weapons.json` (damage, type, and any of reach/range, ammo, attacks, armor, sweep, cleave, charge, siege, drain, area, effects; the file's comment explains each), then name it in a unit's `weapons`.
- **Unit stats used in battle:** rank (front/mid/back), battle_move (squares a round), attack, defense, strength, armor, morale, magic_resistance, weapons (ids from `data/weapons.json`), resist (percent by damage type), cost and recruit_count.

Broken references (a faction naming a unit that doesn't exist, for example) are reported at startup and fail `test_content_db.gd`.

## Replacing placeholder art

Art is found by content id. Drop a PNG at the matching path and it replaces the placeholder with no code change. Sizes follow Conquest of Elysium 5's sprite rules; `assets/README.md` has the details and `assets/templates/` has guide images.

| Art | Path | Size |
| --- | --- | --- |
| Unit | `assets/units/<unit id>.png` | 64 × 64, huge beings 128 × 128; a human is about 34 px tall, 2 px of space under the feet |
| Unit attack pose (optional) | `assets/units/<unit id>_attack.png` | the same size as the unit's sprite |
| Item | `assets/items/<item id>.png` | 32 × 32 or 64 × 64, drawing within the middle 40 × 40 |
| Terrain | `assets/terrain/<terrain id>.png`, or `<terrain id>_1.png`, `_2.png`, ... | 64 × 64, or a 256 × 256 sheet of 16 variants picked by position; numbered: whole-tile pictures (256 × 256) picked by tile |
| Map decoration (groves) | a sheet of 256 × 256 cells, cut by `tools/cut_decor.gd` into `assets/decor/` | one grove a cell, transparent; one per tile of that terrain, reaching over the tile behind, dense forest inside big forests, with ground shadows and wind |
| Site | `assets/sites/<site id>.png` | 56 × 56 |
| Battlefield object | `assets/battle/<object id>.png` | 24 × 24 |

The world map's tiles are 64 px. Each army is a card in its tile, filled with its owner's colour (grey for independents) and showing the site it stands on faintly behind its commander, so armies and their owners read at a glance; the selected army or site gets corner brackets. Battles fill the screen with a clear grid on the tile's ground (its terrain art tiled, or patches of its colour); every unit is a card on its square in its owner's colour with a red health bar down its left edge. Large beings, such as the placeholder dragon, set `size` 2 or 3 in `data/units.json`: their card covers 2 × 2 or 3 × 3 battlefield squares (use a 128 × 128 sprite), but on the world map they are card-sized like everyone else. A unit may also have an attack pose, shown in the battle replay while it strikes; it may reach into the next squares, so a swing or a spell is never cut at the card's edge. A figure too wide for its card (a dragon) is drawn smaller so its standing pose fits. Where two terrains with art meet on the map, their edge is softened: the terrain with the higher `blend` fades half a tile into the other along a ragged line. Draw every unit facing right: in battle each side starts facing the other, and a unit turns toward where it moves and whom it strikes. Terrain, sites and battlefield objects are drawn pixel-sharp at the listed size (other allowed sizes are scaled). `tools/content_report.gd` flags art of the wrong size or with a misspelled name.

First art in: grassland (plains) as a 256 × 256 sheet, forest groves and dense forest, hills and mountains on it (with rare named landmarks among the mountains), swamp as five whole-tile pictures, desert, stony ground (under the mountains too), and sea and deep sea as moving water; the Dawn Covenant's herald, spearman, swordsman and archer, the Captain, Court Mage and Frost Wizard, the Silver Knight and the levy, and the Red and Gold Dragons, most with attack poses. `tools/fit_sprite.gd` checks new art against every card it is drawn in.

Until then, terrain is a coloured tile with a small mark, sites are lettered plaques with an owner-coloured border, and armies without art show a lettered token in their card.

## Commits

Commit messages follow `.gitmessage`: `type(system): what changed`, then a body of `- ` bullet points.
