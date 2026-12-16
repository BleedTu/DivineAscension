class_name TerrainGround
extends RefCounted
## What one map tile shows as its ground: its terrain's art (a sheet piece or a whole-tile picture), its ground
## terrain's art (forests and hills stand on the plains' grass), or its placeholder colour. Shared by the map's
## ground and the blending of terrain edges ([BlendLayer]), which must agree on what each tile shows.

## The terrain whose art is shown (forest tiles show "plains"); two tiles with the same key need no blending.
var key: String = ""
## Null for a placeholder colour.
var art: Texture2D
## The part of [member art] on this tile, in its pixels.
var region: Rect2 = Rect2()
## A sheet of 4 x 4 pieces picked by position: a neighbour's piece is taken from the same sheet.
var sheet: bool = false
## Which of two tiles fades over the other's edge: the higher (data/terrain.json "blend", then file order).
var rank: int = 0
## Water ([WaterLayer] draws it moving).
var water: bool = false


## The ground of every tile of [param map] (world [param world]), row by row. Whole-tile pictures are picked so
## that no tile shows the same one as the tile to its left or above.
static func of_map(content: ContentDB, map: WorldMap, world: int) -> Array[TerrainGround]:
	var grounds: Array[TerrainGround] = []
	var above: PackedInt32Array = PackedInt32Array()
	above.resize(map.width)
	above.fill(-1)
	for y: int in map.height:
		var left: int = -1
		for x: int in map.width:
			var cell: Vector2i = Vector2i(x, y)
			var terrain_id: String = map.terrain_at(cell)
			var ground: TerrainGround = TerrainGround.new()
			ground.key = terrain_id
			var variants: Array[CanvasTexture] = PlaceholderArt.terrain_variants(terrain_id)
			if not variants.is_empty():
				var choice: int = PlaceholderArt.pick_variant(variants.size(), [world, x, y, terrain_id], left, above[x])
				ground.art = variants[choice]
				ground.region = Rect2(Vector2.ZERO, ground.art.get_size())
				left = choice
				above[x] = choice
			else:
				left = -1
				above[x] = -1
				var terrain: TerrainDef = content.get_terrain(terrain_id)
				ground.art = PlaceholderArt.texture("terrain", terrain_id)
				if ground.art == null and terrain != null and not terrain.ground.is_empty():
					ground.key = terrain.ground
					ground.art = PlaceholderArt.terrain_variants(terrain.ground)[0] if not PlaceholderArt.terrain_variants(terrain.ground).is_empty() \
						else PlaceholderArt.texture("terrain", terrain.ground)
				if ground.art != null:
					ground.region = PlaceholderArt.terrain_region(ground.art, cell)
					ground.sheet = ground.region.size.x < ground.art.get_width()
			var shown: TerrainDef = content.get_terrain(ground.key)
			ground.water = shown != null and not shown.water.is_empty()
			ground.rank = (shown.blend if shown != null else 0) * 1000 + content.terrain_order.find(ground.key)
			grounds.append(ground)
	return grounds


## The part of this ground's art to show on [param cell]: a sheet's piece for that tile, else the whole picture.
func region_at(cell: Vector2i) -> Rect2:
	return PlaceholderArt.terrain_region(art, cell) if sheet else region
