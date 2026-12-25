# The lit style: how map art is made

The creative lead likes this look for the map's decorations (2026-12-25): small scenes modelled in 3D, weathered and lit from the upper
left, instead of flat drawings with outlines. It fits the painted trees and mountains. This folder makes them. Everything here is a tool:
the game only uses the finished pictures in `assets/`.

**Made so far:** collapsed halls (10), wrong stone (4), vent fields (6), corals (8), Naga halls (6), kelp (6, painted), and the ground of the
drowned streets, the vents and the ford. **Still flat drawings:** seagrass, and the simple symbols of sites and battle objects.

## Make or change pictures

```bash
tools/lit_art.sh coral_reef              # renders to build/lit_art/, about 5 s for a group
#   look at build/lit_art/sheet.png, change, repeat
tools/lit_art.sh coral_reef --install    # copies them into assets/ and imports them
"$G" --path . -- --seed=7 --fog=off --world=7 --map-zoom=1.5 --map-focus=X,Y --screenshot=file.png   # how they look on the map
```

It needs a graphics card, and Python with numpy and scipy. The same numbers always give the same picture.

| File | What it does |
| --- | --- |
| `pictures.py` | what stands in each picture: a list of things with place, size, turn and a number for their shape. **Start here** |
| `lit_art.gdshader` | the models (distance functions), materials, light, shadow and ground, one `kind` for each group |
| `render.gd` | renders every picture three times too large (1056 px) |
| `finish.py` | shrinks to 352 px, sharpens a little, makes the contact sheet |
| `kelp.py` | paints kelp as ribbons: thin leaves cannot be modelled this way, they break up |
| `ground.py` | the seamless ground pictures (512 px for 4 x 4 tiles), from the older ones in `base/` |

## The recipe

1. **Decide on 6 to 10 pictures** with different outlines: something tall, something broad, something low. Two or three large things and a few
   small ones each. More than that turns to noise: a tile is only 64 px on the map.
2. **Lay them out** in `pictures.py`. Use the models there are (columns, halls, towers, domes, arches, rocks, chimneys, six corals, pillars, gates).
   For a new thing add a type to the shader: simple shapes joined, then noise on the surface, then what makes it old: broken edges,
   joints, grooves.
3. **Give the material four layers:** a colour that varies slowly, one that varies finely, dirt or moss in hollows and on top, and one
   accent that glows or shines (green cracks, embers, gold, pearls). Pale rims and tips make shapes readable when small.
4. **Look at the sheet.** Usual faults: surfaces eaten away (too much noise on thin things), things standing in the air, too even or too
   shiny (looks like plastic: add dirt, less colour), a colour that is another material's number.
5. **Look at the map** at zoom 0.5, 1 and 2, in its own light: beneath the sea everything turns greener and darker.
6. **Make it sit in its ground.** `decor_scale` (size), `decor_lift` (how far up in its tile it stands, so its ground shows on all sides) and
   `blend` (a higher number lets its ground spread over its neighbours') in `data/terrain.json`. The ground picture must have the colours
   of what stands on it.
7. **Let it live** where it would: `motion` in `data/terrain.json` (`surge` for long plants, `steam` for vents, whose mouths `pictures.py`
   works out) or a glow. Movement belongs to `game/map/decor_wind.gdshader`, never to the pictures.
8. **Check:** `tools/check.sh quick`, and the frame benchmark (CLAUDE.md) when a shader changed.
