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
## Clouds that drift across this world every month ([CloudDrift]); empty on most worlds.
var drifts: Array[Drift] = []
## For a world beneath the sea ([SeaDef]): which world lies above it, tile over tile, whose regions are its own too ([method
## RegionControl.ground_of]); -1 for every other.
var above: int = -1
## The currents beneath the sea ([Depths]); empty on other worlds.
var currents: Array[Current] = []
## Its regions and who controls them ([RegionMap]); null for none.
var regions: RegionMap = null
## Nothing wild was left here once ([constant GameEvent.WORLD_TAMED]): said only the first time, for camps fill again.
var tamed: bool = false
## Which tiles are on the same land, by kind of walker ([Landmass]); worked out when asked, never saved.
var lands: Dictionary[String, PackedInt32Array] = {}


## A lane of water flowing over the sea floor.
class Current:
	## The middle of its way, tile by tile from where it comes to where it goes.
	var cells: Array[Vector2i] = []
	## Where it is broader than one tile: the tiles that flow along with it, and which of [member cells] each lies beside.
	var beside: Dictionary[Vector2i, int] = {}


	## How far along the current [param cell] lies (which of [member cells]); -1 when it does not flow there.
	func along(cell: Vector2i) -> int:
		return beside[cell] if beside.has(cell) else cells.find(cell)

## A drifting cloud: the tiles it covers and where the wind takes it next month (one tile a month).
class Drift:
	var cells: Array[Vector2i] = []
	var heading: Vector2i = Vector2i.RIGHT

	func to_dict() -> Dictionary:
		var flat: Array[int] = []
		for cell: Vector2i in cells:
			flat.append_array([cell.x, cell.y])
		return {"cells": flat, "heading": [heading.x, heading.y]}

	static func from_dict(data: Dictionary) -> Drift:
		var drift: Drift = Drift.new()
		var flat: Array = DictRead.get_array(data, "cells")
		for i: int in range(0, flat.size() - 1, 2):
			drift.cells.append(Vector2i(roundi(DictRead.to_float(flat[i])), roundi(DictRead.to_float(flat[i + 1]))))
		var way: Array = DictRead.get_array(data, "heading")
		if way.size() == 2:
			drift.heading = Vector2i(roundi(DictRead.to_float(way[0])), roundi(DictRead.to_float(way[1])))
		return drift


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
	lands.clear()
	var index: int = palette.find(terrain_id)
	if index == -1:
		palette.append(terrain_id)
		index = palette.size() - 1
	tiles[cell.y * width + cell.x] = index


func to_dict() -> Dictionary:
	var data: Dictionary = {
		"def": def_id,
		"width": width,
		"height": height,
		"palette": Array(palette),
		"tiles": Marshalls.raw_to_base64(tiles),
	}
	if not drifts.is_empty():
		var drift_list: Array[Dictionary] = []
		for drift: Drift in drifts:
			drift_list.append(drift.to_dict())
		data["drifts"] = drift_list
	if above >= 0:
		data["above"] = above
	if not currents.is_empty():
		var lanes: Array[Array] = []
		var sides: Array[Array] = []
		for lane: Current in currents:
			var flat: Array[int] = []
			for cell: Vector2i in lane.cells:
				flat.append_array([cell.x, cell.y])
			lanes.append(flat)
			var side: Array[int] = []
			for cell: Vector2i in lane.beside:
				side.append_array([cell.x, cell.y, lane.beside[cell]])
			sides.append(side)
		data["currents"] = lanes
		data["current_sides"] = sides
	if regions != null:
		data["regions"] = regions.to_dict()
	if tamed:
		data["tamed"] = true
	return data


static func from_dict(data: Dictionary) -> WorldMap:
	var map: WorldMap = WorldMap.new()
	map.def_id = DictRead.get_string(data, "def")
	map.width = DictRead.get_int(data, "width")
	map.height = DictRead.get_int(data, "height")
	map.palette = DictRead.get_string_array(data, "palette")
	map.tiles = Marshalls.base64_to_raw(DictRead.get_string(data, "tiles"))
	for entry: Dictionary in DictRead.get_dict_array(data, "drifts"):
		map.drifts.append(Drift.from_dict(entry))
	map.above = DictRead.get_int(data, "above", -1)
	for entry: Variant in DictRead.get_array(data, "currents"):
		var flat: Array = entry if entry is Array else []
		var lane: Current = Current.new()
		for i: int in range(0, flat.size() - 1, 2):
			lane.cells.append(Vector2i(roundi(DictRead.to_float(flat[i])), roundi(DictRead.to_float(flat[i + 1]))))
		map.currents.append(lane)
	var sides: Array = DictRead.get_array(data, "current_sides")
	for index: int in mini(sides.size(), map.currents.size()):
		var side: Array = sides[index] if sides[index] is Array else []
		for i: int in range(0, side.size() - 2, 3):
			var cell: Vector2i = Vector2i(roundi(DictRead.to_float(side[i])), roundi(DictRead.to_float(side[i + 1])))
			map.currents[index].beside[cell] = roundi(DictRead.to_float(side[i + 2]))
	if data.has("regions"):
		map.regions = RegionMap.from_dict(DictRead.get_dict(data, "regions"), map.tiles.size())
	map.tamed = data.has("tamed")
	return map


## True when the data could describe a usable map: the tile count matches and every index is in the palette.
func is_valid() -> bool:
	if width <= 0 or height <= 0 or tiles.size() != width * height or palette.is_empty():
		return false
	for index: int in tiles:
		if index >= palette.size():
			return false
	return true
