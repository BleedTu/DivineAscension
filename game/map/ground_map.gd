class_name GroundMap
extends RefCounted
## What every tile of one world shows as its ground ([TerrainGround]), worked out row by row ([method fill_row])
## so a big map can be prepared a little at a time. Whole-tile pictures are picked so that no tile shows the same
## one as the tile to its left or above.

var world: int = 0
var map: WorldMap
## Rows worked out so far, from the top.
var rows_done: int = 0
## Each tile's ground, by index into [member grounds].
var tile_ground: PackedInt32Array = PackedInt32Array()
## Each tile's picked picture among its ground's variants; -1 when it has none.
var tile_variant: PackedInt32Array = PackedInt32Array()
## The grounds of the terrains on the map, by palette index.
var grounds: Array[TerrainGround] = []
var _above: PackedInt32Array = PackedInt32Array()


static func of(content: ContentDB, the_map: WorldMap, world_index: int) -> GroundMap:
	var made: GroundMap = GroundMap.new()
	made.world = world_index
	made.map = the_map
	made.tile_ground.resize(the_map.width * the_map.height)
	made.tile_variant.resize(the_map.width * the_map.height)
	made._above.resize(the_map.width)
	made._above.fill(-1)
	for terrain_id: String in the_map.palette:
		made.grounds.append(TerrainGround.of_terrain(content, terrain_id))
	return made


## The whole map at once (tests and small maps).
static func of_map(content: ContentDB, the_map: WorldMap, world_index: int) -> GroundMap:
	var made: GroundMap = of(content, the_map, world_index)
	while made.rows_done < the_map.height:
		made.fill_row()
	return made


## Works out the next row.
func fill_row() -> void:
	var y: int = rows_done
	var left: int = -1
	for x: int in map.width:
		var index: int = y * map.width + x
		var palette_index: int = map.tiles[index]
		var ground: TerrainGround = grounds[palette_index]
		tile_ground[index] = palette_index
		if ground.variants.is_empty():
			tile_variant[index] = -1
			left = -1
			_above[x] = -1
			continue
		var choice: int = PlaceholderArt.pick_variant(ground.variants.size(), [world, x, y, map.palette[palette_index]], left,
			_above[x])
		tile_variant[index] = choice
		left = choice
		_above[x] = choice
	rows_done += 1


func ground_at(cell: Vector2i) -> TerrainGround:
	return grounds[tile_ground[cell.y * map.width + cell.x]]


## The picture [param cell] shows (null for none: open sky), and the part of it in [method region_at].
func art_at(cell: Vector2i) -> Texture2D:
	var index: int = cell.y * map.width + cell.x
	var ground: TerrainGround = grounds[tile_ground[index]]
	if tile_variant[index] >= 0:
		return ground.variants[tile_variant[index]]
	if ground.art != null:
		return ground.art
	return ground.plain


func region_at(cell: Vector2i) -> Rect2:
	var index: int = cell.y * map.width + cell.x
	var ground: TerrainGround = grounds[tile_ground[index]]
	if tile_variant[index] >= 0:
		return Rect2(Vector2.ZERO, ground.variants[tile_variant[index]].get_size())
	if ground.art != null:
		return ground.region_at(cell)
	return Rect2(Vector2.ZERO, ground.plain.get_size()) if ground.plain != null else Rect2()
