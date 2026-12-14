class_name WorldMap
extends RefCounted
## One world's tile grid: its size and the terrain of every tile.
##
## Responsible for: answering "what is at this tile" for one world. Tiles are stored as indexes into a
## [member palette] of terrain ids, so saves stay small and survive reordering of data/terrain.json.
## Must never: know about armies or players. Those live in [GameState] and refer to tiles by [WorldPos].

## Which entry of [code]data/worlds.json[/code] this world was made from.
var def_id: String = ""
var width: int = 0
var height: int = 0
## Terrain ids used on this map; tiles store indexes into it.
var palette: PackedStringArray = PackedStringArray()
## Palette index per tile, row by row.
var tiles: PackedByteArray = PackedByteArray()


static func create(world_def_id: String, map_width: int, map_height: int, fill_terrain: String) -> WorldMap:
	var map: WorldMap = WorldMap.new()
	map.def_id = world_def_id
	map.width = map_width
	map.height = map_height
	map.palette.append(fill_terrain)
	map.tiles.resize(map_width * map_height)
	map.tiles.fill(0)
	return map


func in_bounds(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < width and cell.y < height


func terrain_at(cell: Vector2i) -> String:
	return palette[tiles[cell.y * width + cell.x]]


func set_terrain(cell: Vector2i, terrain_id: String) -> void:
	var index: int = palette.find(terrain_id)
	if index == -1:
		palette.append(terrain_id)
		index = palette.size() - 1
	tiles[cell.y * width + cell.x] = index


func to_dict() -> Dictionary:
	return {
		"def": def_id,
		"width": width,
		"height": height,
		"palette": Array(palette),
		"tiles": Marshalls.raw_to_base64(tiles),
	}


static func from_dict(data: Dictionary) -> WorldMap:
	var map: WorldMap = WorldMap.new()
	map.def_id = DictRead.get_string(data, "def")
	map.width = DictRead.get_int(data, "width")
	map.height = DictRead.get_int(data, "height")
	map.palette = DictRead.get_string_array(data, "palette")
	map.tiles = Marshalls.base64_to_raw(DictRead.get_string(data, "tiles"))
	return map


## True when the data could describe a usable map: the tile count matches and every index is in the palette.
func is_valid() -> bool:
	if width <= 0 or height <= 0 or tiles.size() != width * height or palette.is_empty():
		return false
	for index: int in tiles:
		if index >= palette.size():
			return false
	return true
