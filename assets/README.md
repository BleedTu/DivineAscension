# Art assets

Final art goes here as PNG files named by content id. Until a file exists, the game draws a placeholder. All
sprites are square with a transparent background. Unit and item sizes follow Conquest of Elysium 5's sprite
rules (CoE5 modding manual).

| Folder | File name | Example | Size (width × height) |
| --- | --- | --- | --- |
| `units/` | `<unit id>.png` from `data/units.json` | `units/dawn_herald.png` | **64 × 64**; huge beings **128 × 128** |
| `items/` | `<item id>.png` from `data/items.json` | `items/iron_helm.png` | **32 × 32** or **64 × 64** |
| `terrain/` | `<terrain id>.png` from `data/terrain.json` | `terrain/forest.png` | **64 × 64** (or 32 × 32, 96 × 96) |
| `sites/` | `<site id>.png` from `data/sites.json` | `sites/citadel.png` | **56 × 56** (or 28 × 28, 84 × 84) |
| `battle/` | `<object id>.png` from `data/battlefield.json` | `battle/tree.png` | **24 × 24** (or 48 × 48, 72 × 72) |

## Units

- A normal unit is drawn on a 64 × 64 canvas. A human is about **34 px tall**, with **2 px of free space**
  between the feet and the bottom edge. Centre the figure left to right.
- A huge being (a dragon, a titan) uses a 128 × 128 canvas and is drawn twice as big, from the same feet.

## Large beings

As in Conquest of Elysium 5, a large being is big on the battlefield and normal-sized on the world map.

- Give the unit a `size` in `data/units.json`: `1` (one square, the default), `2` (covers 2 × 2 battlefield
  squares, like an ogre) or `3` (covers 3 × 3, like a dragon). Draw size 2 and 3 units on a 128 × 128 canvas.
- **Battlefield:** its card covers its whole block and its sprite fills the card, so a size 3 dragon is three
  times as wide as a soldier. Several enemies can attack it at once from all sides, and ranged attackers hit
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

## Templates and checks

- `templates/` holds guide images for each size: `unit_64.png` and `unit_128.png` (green feet line, red line
  at a human's head height, blue centre line), `item_64.png` (the 40 × 40 area), `terrain_32.png`,
  `site_28.png` and `battle_24.png`. Draw on a copy, remove the guide lines, save it under the content id.
  Rebuild them with `tools/make_art_templates.gd`.
- `tools/content_report.gd` lists which content has art yet and flags any file of the wrong size, any file
  that is not square, any file whose name matches no content id (a typo), and any attack pose without a
  standing sprite or of a different size.
