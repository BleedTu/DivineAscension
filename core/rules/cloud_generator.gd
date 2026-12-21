class_name CloudGenerator
extends RefCounted
## Makes a cloud world ([constant WorldDef.CLOUDS] generator): open sky everywhere, a few islands of lasting
## cloud spread apart (where the cloud folk build), and small drifting clouds in between that the wind moves
## every month ([CloudDrift]). Uses only the [GameRng] it is given.

## Tiles kept free along the map's edge when islands and clouds are first placed.
const MARGIN: int = 1
## Tries to find a spot for one island or cloud before giving up on it.
const TRIES: int = 60


## Makes [param def]'s world [param size] tiles big; [param ratio] times its base size's area, so as many times
## the islands and drifting clouds.
static func make(def: WorldDef, rng: GameRng, size: Vector2i, ratio: float = 1.0) -> WorldMap:
	var clouds: WorldDef.Clouds = def.clouds
	var map: WorldMap = WorldMap.create(def.id, size.x, size.y, clouds.open)
	var seeds: Array[Vector2i] = []
	for _island: int in WorldDef.scaled(clouds.islands, WorldDef.AREA, ratio):
		for _try: int in TRIES:
			var spot: Vector2i = _random_cell(map, MARGIN + 1, rng)
			if _far_from(spot, seeds, clouds.island_spacing):
				seeds.append(spot)
				break
	for spot: Vector2i in seeds:
		_grow(map, spot, rng.range_int(clouds.island_size.x, clouds.island_size.y), clouds.solid, clouds.open, rng)
	for _cloud: int in WorldDef.scaled(clouds.drifts, WorldDef.AREA, ratio):
		for _try: int in TRIES:
			var spot: Vector2i = _random_cell(map, MARGIN, rng)
			if not _clear_around(map, spot, clouds.open, 1):
				continue
			var drift: WorldMap.Drift = WorldMap.Drift.new()
			drift.cells = _grow(map, spot, rng.range_int(clouds.drift_size.x, clouds.drift_size.y), clouds.drifting,
				clouds.open, rng)
			drift.heading = headings()[rng.range_int(0, 7)]
			map.drifts.append(drift)
			break
	return map


## Every tile of lasting cloud, in reading order: the land sites and gate ends are placed on.
static func solid_cells(map: WorldMap, def: WorldDef) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for y: int in map.height:
		for x: int in map.width:
			if map.terrain_at(Vector2i(x, y)) == def.clouds.solid:
				cells.append(Vector2i(x, y))
	return cells


## Raises an island of lasting cloud around [param cell] (which it always covers), over open sky and drifting
## cloud. Returns its tiles.
static func raise_island(map: WorldMap, def: WorldDef, cell: Vector2i, rng: GameRng) -> Array[Vector2i]:
	var clouds: WorldDef.Clouds = def.clouds
	map.set_terrain(cell, clouds.solid)
	var grown: Array[Vector2i] = _grow(map, cell, rng.range_int(clouds.island_size.x, clouds.island_size.y), clouds.solid,
		clouds.drifting, rng, clouds.open)
	if not grown.has(cell):
		grown.push_front(cell)
	return grown


## The eight ways the wind can blow, straight ones first.
static func headings() -> Array[Vector2i]:
	var all: Array[Vector2i] = []
	all.append_array(Pathfinder.STRAIGHT)
	all.append_array(Pathfinder.DIAGONAL)
	return all


## Grows a blob of up to [param size] tiles of [param terrain] from [param start] over tiles of [param over] (or
## [param also_over]), one random free neighbour of a random tile at a time, keeping off the map's edge.
static func _grow(map: WorldMap, start: Vector2i, size: int, terrain: String, over: String, rng: GameRng,
		also_over: String = "") -> Array[Vector2i]:
	var blob: Array[Vector2i] = [start]
	map.set_terrain(start, terrain)
	var stuck: int = 0
	while blob.size() < size and stuck < size * 12:
		var from: Vector2i = blob[rng.range_int(0, blob.size() - 1)]
		var next: Vector2i = from + Pathfinder.STRAIGHT[rng.range_int(0, 3)]
		var inside: bool = next.x >= MARGIN and next.y >= MARGIN and next.x < map.width - MARGIN and next.y < map.height - MARGIN
		if not inside or blob.has(next) or not map.terrain_at(next) in [over, also_over]:
			stuck += 1
			continue
		map.set_terrain(next, terrain)
		blob.append(next)
	return blob


static func _random_cell(map: WorldMap, margin: int, rng: GameRng) -> Vector2i:
	return Vector2i(rng.range_int(margin, map.width - 1 - margin), rng.range_int(margin, map.height - 1 - margin))


## Whether every tile within [param distance] of [param cell] is open sky.
static func _clear_around(map: WorldMap, cell: Vector2i, open: String, distance: int) -> bool:
	for dy: int in range(-distance, distance + 1):
		for dx: int in range(-distance, distance + 1):
			var at: Vector2i = cell + Vector2i(dx, dy)
			if map.in_bounds(at) and map.terrain_at(at) != open:
				return false
	return true


static func _far_from(cell: Vector2i, others: Array[Vector2i], spacing: int) -> bool:
	for other: Vector2i in others:
		if maxi(absi(cell.x - other.x), absi(cell.y - other.y)) < spacing:
			return false
	return true
