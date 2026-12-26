class_name Landmass
extends RefCounted
## Which tiles of a world can be reached from one another at all by those who can walk on the same ground: two places with the same number are
## on the same land. Worked out once for each kind of walker and kept with the map until its terrain changes, so asking costs nothing. (How
## far the way is, only the [Pathfinder] knows.)


## Whether one can get from [param from] to [param to] on world [param map] with the walking [param costs] (by terrain id; 0 or less: no way).
static func joined(content: ContentDB, map: WorldMap, costs: Dictionary[String, int], from: Vector2i, to: Vector2i) -> bool:
	if not map.in_bounds(from) or not map.in_bounds(to):
		return false
	var lands: PackedInt32Array = of(content, map, costs)
	var there: int = lands[to.y * map.width + to.x]
	return there > 0 and there == lands[from.y * map.width + from.x]


## The number of the land each tile belongs to, row by row; 0 for tiles nobody with these [param costs] can enter.
static func of(content: ContentDB, map: WorldMap, costs: Dictionary[String, int]) -> PackedInt32Array:
	var open: PackedByteArray = PackedByteArray()
	for terrain_id: String in map.palette:
		open.append(1 if costs.has(terrain_id) and costs[terrain_id] > 0 else 0)
	var key: String = open.hex_encode()
	if not map.lands.has(key):
		map.lands[key] = _number(map, open, content.diagonal_movement)
	return map.lands[key]


static func _number(map: WorldMap, open: PackedByteArray, diagonal: bool) -> PackedInt32Array:
	var lands: PackedInt32Array = PackedInt32Array()
	lands.resize(map.tiles.size())
	var wide: int = map.width
	var next: int = 0
	var waiting: PackedInt32Array = PackedInt32Array()
	for start: int in map.tiles.size():
		if lands[start] != 0 or open[map.tiles[start]] == 0:
			continue
		next += 1
		lands[start] = next
		waiting.append(start)
		while not waiting.is_empty():
			var tile: int = waiting[waiting.size() - 1]
			waiting.resize(waiting.size() - 1)
			var x: int = tile % wide
			var y: int = floori(tile / float(wide))
			for near_y: int in range(maxi(y - 1, 0), mini(y + 2, map.height)):
				for near_x: int in range(maxi(x - 1, 0), mini(x + 2, wide)):
					var near: int = near_y * wide + near_x
					if lands[near] == 0 and open[map.tiles[near]] == 1 and (diagonal or near_x == x or near_y == y):
						lands[near] = next
						waiting.append(near)
	return lands
