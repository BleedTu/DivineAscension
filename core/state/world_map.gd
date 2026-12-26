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
## RegionControl.joined_to]); -1 for every other.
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


## For each terrain of the [member palette] whether it is one of [param terrains] (1): for looking at many tiles by their number instead of their name.
func flags_of(terrains: PackedStringArray) -> PackedByteArray:
	var flags: PackedByteArray = PackedByteArray()
	for terrain_id: String in palette:
		flags.append(1 if terrains.has(terrain_id) else 0)
	return flags


## Which tiles have one of the terrains [param flags] says ([method flags_of]): 1, all others 0.
func mask_of(flags: PackedByteArray) -> PackedByteArray:
	var mask: PackedByteArray = PackedByteArray()
	mask.resize(tiles.size())
	for tile: int in tiles.size():
		if flags[tiles[tile]] == 1:
			mask[tile] = 1
	return mask


## How many steps (the diagonal ones too) each tile of a map [param wide] tiles wide is from the nearest that is 1 in [param from]; [constant FAR] when there
## is none. Two sweeps over the map are enough: what is nearest comes from above and the left, or from below and the right.
static func steps_to(from: PackedByteArray, wide: int) -> PackedInt32Array:
	var steps: PackedInt32Array = PackedInt32Array()
	steps.resize(from.size())
	steps.fill(FAR)
	if wide <= 0:
		return steps
	var last: int = wide - 1
	var tile: int = 0
	for y: int in floori(from.size() / float(wide)):
		for x: int in wide:
			if from[tile] == 1:
				steps[tile] = 0
			else:
				var least: int = steps[tile - 1] if x > 0 else FAR
				if y > 0:
					var up: int = tile - wide
					least = mini(least, steps[up])
					if x > 0:
						least = mini(least, steps[up - 1])
					if x < last:
						least = mini(least, steps[up + 1])
				if least < FAR:
					steps[tile] = least + 1
			tile += 1
	var tall: int = floori(from.size() / float(wide))
	for y: int in range(tall - 1, -1, -1):
		for x: int in range(last, -1, -1):
			tile -= 1
			var now: int = steps[tile]
			if now == 0:
				continue
			var least: int = steps[tile + 1] if x < last else FAR
			if y < tall - 1:
				var down: int = tile + wide
				least = mini(least, steps[down])
				if x > 0:
					least = mini(least, steps[down - 1])
				if x < last:
					least = mini(least, steps[down + 1])
			if least + 1 < now:
				steps[tile] = least + 1
	return steps


## Farther than any map is wide.
const FAR: int = 1 << 20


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
