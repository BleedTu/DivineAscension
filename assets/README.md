# Art assets

Final art goes here as PNG files named by content id. Until a file exists, the game draws a placeholder. All
sprites are square with a transparent background. Unit and item sizes follow Conquest of Elysium 5's sprite
rules (CoE5 modding manual).

| Folder | File name | Example | Size (width × height) |
| --- | --- | --- | --- |
| `units/` | `<unit id>.png` from `data/units.json` | `units/dawn_herald.png` | **64 × 64**; a being of 2 × 2 squares **128 × 128**; one of 4 × 4 **256 × 256** |
| `items/` | `<item id>.png` from `data/items.json` | `items/iron_helm.png` | **32 × 32** or **64 × 64** |
| `terrain/` | `<terrain id>.png` from `data/terrain.json` | `terrain/forest.png` | **64 × 64** (or 32 × 32, 96 × 96); or a sheet of 4 × 4 tiles, **256 × 256** (or **512 × 512**, finer and smoothed; set mipmaps on in its `.import`) |
| `decor/` | made by `tools/cut_decor.gd` from a sheet of **256 × 256** cells | `decor/forest_1.png` | one tile a cell; dense: a strip of cells. `<terrain id>_steam.json`: where steam rises from the pictures of a terrain with `"motion": "steam"` ("mouths": for each picture up to 5 of [x, y, breadth], as shares of the picture) |
| `sites/` | `<site id>.png` from `data/sites.json` | `sites/citadel.png` | **56 × 56** (or 28 × 28, 84 × 84) |
| `battle/` | `<object id>.png` from `data/battlefield.json` | `battle/tree.png` | **24 × 24** (or 48 × 48, 72 × 72) |
| `ui/` | `portal.png`: the mark in the top left corner of a tile with a way to another world | `ui/portal.png` | **20 × 20** (or 40 × 40) |
| `ui/` | the status bar's symbols: `crown`, `castle`, `swords`, `flag`, `boot`, `soldier`, `up`, `down`, `ocean`, `unknown` | `ui/crown.png` | **64 × 64**, light on transparent (`crown` and `soldier` are tinted in the owner's colour) |
| `factions/` | `<faction id>.png` from `data/factions.json`: the faction's symbol in the control bar | `factions/empire.png` | **64 × 64**, light with a dark outline |
| `placeholders/` | `<kind>/<id>.svg`: simple drawings shown until the picture above exists | `placeholders/sites/village.svg` | any square |

## Units

- A normal unit is drawn on a 64 × 64 canvas. A human is about **34 px tall**, with **2 px of free space**
  between the feet and the bottom edge. Centre the figure left to right.
- A huge being (a dragon, a titan) uses a 128 × 128 canvas and is drawn twice as big, from the same feet.
  The biggest (size 3 and 4) may use a **256 × 256** canvas for finer detail when the battle is zoomed in.

## Large beings

As in Conquest of Elysium 5, a large being is big on the battlefield and normal-sized on the world map.

- Give the unit a `size` in `data/units.json`: `1` (one square, the default), `2` (covers 2 × 2 battlefield
  squares, like an ogre), `3` (covers 3 × 3, like a dragon) or `4` (covers 4 × 4, an enormous being: a titan,
  a leviathan). **The picture sets the least size:** a square is 64 px of art, so 128 × 128 is at least size 2 and
  256 × 256 size 4; a flying unit that fills its picture to the top (less than 12% free above it) gets one more,
  because it is lifted off the ground (the 128 px angel is 3) (`tools/fit_sprite.gd --fix` writes it, a test checks it); an entry may ask for more (the dragons, 128 px, are 3);
  `templates/unit_256.png` is the guide.
- **Battlefield:** its card covers its whole block and its sprite fills the card, so a size 3 dragon is three
  times as wide as a soldier and a size 4 titan four times. Several enemies can attack it at once from all sides, and ranged attackers hit
  it even behind cover.
- **World map:** the map's tiles are 64 px. An army is a 56 px card in its tile, filled with its owner's
  colour (grey for independents), with the site it stands on shown faintly behind the commander.
- **Battlefield:** the battle fills the screen with a clear grid. Every unit is a card on its square in its
  owner's colour, with its health as a red bar down the card's left edge.
- **In a card** (map and battlefield) the sprite's canvas is drawn 1.4 times the card's width, its feet on the
  card's bottom, so a human fills most of the card; anything reaching past the card's edge (a raised spear)
  is cut off. Every sprite is fitted to its card, so on the map a dragon's army looks like any other army. If
  one looks too small or too big on the map, set `draw_size` (percent, default 100). Units are scaled
  smoothly, so the art does not need to be pixel-exact.
- The same image is used on the map (for an army's commander) and on the battlefield. The card's colour shows
  whose unit it is, so the sprite itself needs no team colour.
- Keep the figure readable at a glance: a clear silhouette and the weapon or tool that tells what it is.
- **Draw every unit facing right.** On the battlefield each side starts facing the other (the defenders are
  mirrored), and a unit turns toward where it moves and whom it strikes.
- **Attack pose (optional):** `units/<unit id>_attack.png`, the same size as the standing sprite, with the feet
  in the same place. The battle replay shows it while the unit strikes, then the standing sprite again. A
  unit without one keeps standing.
- **Attack animation (optional), from a GIF:** an animated GIF of the attack or cast, as large as the standing
  sprite, starting from the standing pose. `tools/cut_animation.gd --gif=<file> --unit=<id>` turns it into
  `units/<id>_attack_anim.png` (the frames side by side) and `.json` (each frame's time and the release
  frame), and saves the release frame as `<id>_attack.png`. The release frame is when the blow lands or the
  spell leaves the hand: the frame held longest after the first, or `--release=N`. In battle every
  animation lands its release when the hit shows, a quarter of a second into the strike: the standing
  hold is skipped and a longer wind-up plays faster. A long cast (a wind-up drawn longer than 1 second) gets
  its time instead: it plays twice as fast as drawn, and the round waits for it while it is on screen and not
  zoomed far out. A strip wider than 16384 px keeps only every second frame
  (or third, ...). Then `tools/fit_sprite.gd --unit=<id> --fix` moves
  every frame with the sprite. Map cards stay still.
- **Frames larger than the sprite (optional):** a long thrust or a swinging tail is cut at the sprite's edge. With a second GIF
  that has room around it (`--extended=<file> --offset=<x>,<y>`: where the sprite's own canvas begins in it) the attack is
  drawn beyond the card. The standing picture and the still pose stay as they are.
- **A cast of its own (optional):** a unit that moves differently when it casts a spell has
  `units/<id>_cast_anim.png` and `.json` too (`--cast`). With only that one it stands still in melee.
- **Shots and splashes:** `effects/<id>.png` (square frames side by side) and `.json` for what flies from a weapon
  or a spell and bursts where it lands (`shot` and `splash` in `data/weapons.json` and `data/spells.json`). Make
  them with `tools/cut_animation.gd --effect=<id> --gif=<file>` (or `--png=`), `--squares=<n>` for how wide it is on
  the battlefield, `--stretch` to show all frames in one flight. What flies points to the right (`--flip`).
  A ray (`--beam`) reaches from the one to the other; `--crop` and `--frames` take a part of a GIF. The sparks of electric
  blows are made by `tools/spark_art.gd`.
- Keep the feet line: the lowest solid pixel 2 px above the bottom edge (row 61 of 64), in both poses. A
  sprite whose feet sit higher floats above its base.
- Make the body fully opaque; keep partial transparency for soft edges only.

## Items

- Centre the drawing. In a 64 × 64 image, keep it inside the middle **40 × 40** pixels.
- Shown at 32 × 32 in the item panel.

## Terrain, sites and battlefield objects

- These fill their square and are drawn pixel-sharp. Draw them at the size listed: terrain fills its 64 px
  tile and a site the 56 px inside it, so at those sizes every pixel shows at normal zoom (the map zooms up to
  2×). The templates in `templates/` are half size (terrain 32, site 28): draw at twice their size.
- Whole-tile pictures: `terrain/<terrain id>_1.png`, `_2.png`, ... (up to 16), each one tile drawn at 4 × size
  (256 × 256), smoothly scaled. Every tile of that terrain shows one of them, picked by the tile, never the same
  as the tile to its left or above. They must all join seamlessly with each other (the swamp's share one base,
  with ponds, streams and mushrooms painted in the middle); don't mirror them. Battles show them on blocks of
  2 × 2 squares. Set mipmaps on in their `.import` (`mipmaps/generate=true`).
- Where two terrains with art meet, the map softens the edge: the one with the higher `blend` in
  data/terrain.json (plains 4, desert and stone 3, swamp 2, sea 1, deep sea 0; forests and hills count as
  their grass, mountains as their stone) continues half a tile into the other and fades out along a ragged
  line. No edge art is needed; give a new terrain a `blend` to say which side creeps over (land over water).
- Water (`"water": "shallow"` or `"deep"` in data/terrain.json: sea and deep sea) is a seamless 256 × 256 sheet
  like the grass, drawn moving by `game/map/water.gdshader`: two copies drifting over each other so the ripples
  change shape, a slow swell, the shallow and deep water mixing along a ragged line, lighter water and a faint
  surf near land, and rare glints. Its uniforms set how strong each is (`drift`, `swell`, `surf`, `glints`,
  `light`, ...). Set mipmaps on in the sheets' `.import`.
- A terrain picture four tiles wide and high (256 × 256) named `<terrain id>.png` is a sheet of 16 variants: map tile (x, y) shows piece
  (x mod 4, y mod 4), so neighbouring tiles show neighbouring parts of the picture. Make the picture tile
  seamlessly (its right edge continues its left, its bottom its top) and the map has no seams, repeating only
  every 4 tiles. Battlefields tile the whole sheet.

## Decorations (groves of trees, hills, mountains)

- Draw groves on a sheet of 256 × 256 cells (a cell is one map tile at 4 × size), the trees standing in the
  lower part of their cell, nothing crossing a cell's edge; a row of the sheet may be dense forest that repeats
  seamlessly left to right and top to bottom. `tools/cut_decor.gd` turns the sheet into the files:
  `decor/<terrain id>_1.png`, `_2.png`, ... (each grove, then each mirrored) and `<terrain id>_dense.png`
  (`--dense=<row>`). Then set mipmaps on in the new files' `.import` (`mipmaps/generate=true`) and import.
- The tool sets each grove on the ground: a soft shadow where its trees meet the ground, falling to the lower
  right (mirrored groves too), and the trees a little darker towards their feet. It gives each grove free space
  around its cell, so the map can draw it 1.3 × its tile, standing in the tile's lower part, its crowns
  reaching over the tile behind. Groves are drawn back to front, so nearer trees cover farther ones.
- Dense forest is drawn on tiles with the same terrain on all four sides, piece x mod 4 of the strip. Where it
  meets a tile that is not dense, the strip fades out and a grove stands across the edge, so forests end in
  whole trees.
- The wind sways the crowns, and the trees take on a little of the grass's warm light (`light` in
  `game/map/decor_wind.gdshader`).
- Hills come the same way, without the tree treatment: their pieces float in the middle of their cells and are
  shaded already, so they are cut with `--feet=236 --no-mirror --no-shadow` (moved down onto one foot line, not
  mirrored so the light stays on one side, no baked shadow). In data/terrain.json, `wind` (forest only) makes
  decorations sway and take on the warm light, and `decor_scale` sets how large they are drawn (forest 1.3,
  hills 1.6, mountains 1.9, so neighbouring hills and mountains merge into ranges). `decor_light` darkens or
  brightens them (mountains 0.82), and `decor_front` draws them over the decorations they overlap, also those a
  row nearer (mountains over hills, so hill texture never shows on their rock).
- Mountains come as single pictures, one per piece: `--files=a.png,b.png,...` instead of `--sheet`. The
  ordinary peaks are numbered (`mountains_1.png` ... `_9.png`) and fill most mountain tiles.
- Landmarks are rare, named shapes (a crater, a ring of peaks): cut with `--names=crater,ring,...` into
  `decor/<terrain id>_<landmark id>.png`. data/terrain.json lists each terrain's `landmarks` (an id and lists of
  name parts) and `landmark_percent` (mountains 10): that share of its tiles shows a landmark instead of an
  ordinary piece, never two side by side, picked by the tile. Its name, one entry from each list ("The Ashen" +
  "Maw"), floats faintly above it over the tiles and trees around, under sites and armies (`NAME_*` in
  `game/map/map_view.gd`). The names are placeholders.
- **Art still to draw for the three biomes** (now other terrain's pictures in new colours, made by
  `tools/recolour_art.gd`; a file saved under the same name replaces them): ground sheets `terrain/weald.png`,
  `weald_clearing.png`, `badlands.png`, `ash_flat.png`, `tundra.png`, `glacier.png`, `fjord_ice.png` (shows the glacier now); decorations `weald` (old, huge
  trees), `snow_pine` (snowy pines), `canyon_wall` (red cliffs), `glacier` (ice ridges).
- A terrain without art of its own shows its `ground` terrain's art (data/terrain.json: forests, hills and
  mountains stand on the plains' grass). Once a terrain has decorations, its placeholder mark (the triangle on forests) is not drawn.

## Templates and checks

- `templates/` holds guide images for each size: `unit_64.png`, `unit_128.png` and `unit_256.png` (green feet line, red line
  at a human's head height, blue centre line), `item_64.png` (the 40 × 40 area), `terrain_32.png`,
  `site_28.png` and `battle_24.png`. Draw on a copy, remove the guide lines, save it under the content id.
  Rebuild them with `tools/make_art_templates.gd`.
- `tools/content_report.gd` lists which content has art yet and flags any file of the wrong size, any file
  that is not square, any file whose name matches no content id (a typo), and any attack pose without a
  standing sprite or of a different size.
