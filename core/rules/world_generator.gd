class_name WorldGenerator
extends RefCounted
## Builds a random world map from a [WorldDef] and picks starting tiles for the players.
##
## Every world has its own generator settings in data/worlds.json. Two types: "noise" worlds get terrain from
## two noise layers (elevation and moisture) read through the def's bands; "regions" worlds get a fixed
## composition with random shapes ([RegionGenerator], as in Hell), and their sites can be placed by region;
## "clouds" worlds are open sky with islands of lasting cloud and drifting clouds ([CloudGenerator]), and
## everything is placed on the islands.
##
## Responsible for: the terrain,
## spread-out starting tiles on the largest connected land area, where each site goes, and free tiles for gate
## ends ([method place_gate]). Uses only the [GameRng] it is given, so the same seed always gives the same map.

## How many times a map is rerolled when its largest land area is too small.
const MAX_ATTEMPTS: int = 12

## A site to create: which kind, and where.
class Placement:
	var site: String = ""
	var cell: Vector2i = Vector2i.ZERO

## A generated map, the starting tile of each player (in seat order) and the sites to place.
class Result:
	var map: WorldMap
	var starts: Array[Vector2i] = []
	var placements: Array[Placement] = []
	## The largest connected land area, where everything is placed.
	var land: Array[Vector2i] = []
	## Gate ends placed with [method WorldGenerator.place_gate].
	var gates: Array[Vector2i] = []
	## Regions generator: the region of each tile (see [member RegionGenerator.Made.regions]); empty otherwise.
	var regions: Dictionary[Vector2i, String] = {}


static func generate(content: ContentDB, def: WorldDef, rng: GameRng, start_count: int) -> Result:
	var result: Result = Result.new()
	for attempt: int in MAX_ATTEMPTS:
		var map: WorldMap
		var regions: Dictionary[Vector2i, String] = {}
		if def.clouds != null:
			map = CloudGenerator.make(def, rng)
			result.map = map
			result.land = CloudGenerator.solid_cells(map, def)
			result.starts = _pick_starts(map, result.land, def.start_terrain, start_count, rng)
			result.placements = _place_sites(map, result.land, def, result.starts, regions, rng)
			break
		if def.layout != null:
			var made: RegionGenerator.Made = RegionGenerator.make(def, rng)
			map = made.map
			regions = made.regions
		else:
			map = _make_terrain(def, rng)
		var land: Array[Vector2i] = _largest_area(content, map)
		var enough_land: bool = land.size() >= int(def.min_land_share * map.width * map.height)
		if enough_land or attempt == MAX_ATTEMPTS - 1:
			result.map = map
			result.land = land
			result.regions = regions
			result.starts = _pick_starts(map, land, def.start_terrain, start_count, rng)
			result.placements = _place_sites(map, land, def, result.starts, regions, rng)
			break
	return result


static func _make_terrain(def: WorldDef, rng: GameRng) -> WorldMap:
	var map: WorldMap = WorldMap.create(def.id, def.width, def.height, def.elevation_bands[0].terrain)
	var elevation: FastNoiseLite = _noise(rng, def.noise_frequency)
	var moisture: FastNoiseLite = _noise(rng, def.noise_frequency * 1.3)
	for y: int in def.height:
		for x: int in def.width:
			var height_value: float = (elevation.get_noise_2d(x, y) + 1.0) * 0.5
			if def.edge_sea:
				# 0 in the middle of the map, 1 at the border: push the border down into the sea band.
				var edge: float = maxf(absf(x / (def.width - 1.0) * 2.0 - 1.0), absf(y / (def.height - 1.0) * 2.0 - 1.0))
				height_value *= 1.0 - pow(edge, 6.0)
			var terrain_id: String = _band_terrain(def.elevation_bands, height_value)
			if terrain_id == WorldDef.LOWLAND:
				terrain_id = _band_terrain(def.lowland_bands, (moisture.get_noise_2d(x, y) + 1.0) * 0.5)
			map.set_terrain(Vector2i(x, y), terrain_id)
	return map


static func _noise(rng: GameRng, frequency: float) -> FastNoiseLite:
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.seed = rng.next_seed()
	noise.frequency = frequency
	noise.fractal_octaves = 3
	return noise


static func _band_terrain(bands: Array[WorldDef.Band], value: float) -> String:
	for band: WorldDef.Band in bands:
		if value < band.upper:
			return band.terrain
	return bands[bands.size() - 1].terrain if not bands.is_empty() else ""


## The tiles of the largest connected passable area, in scan order.
static func _largest_area(content: ContentDB, map: WorldMap) -> Array[Vector2i]:
	var seen: Dictionary[Vector2i, bool] = {}
	var best: Array[Vector2i] = []
	for y: int in map.height:
		for x: int in map.width:
			var cell: Vector2i = Vector2i(x, y)
			if seen.has(cell) or not _passable(content, map, cell):
				continue
			var area: Array[Vector2i] = [cell]
			seen[cell] = true
			var index: int = 0
			while index < area.size():
				var current: Vector2i = area[index]
				index += 1
				for direction: Vector2i in Pathfinder.STRAIGHT:
					var next: Vector2i = current + direction
					if map.in_bounds(next) and not seen.has(next) and _passable(content, map, next):
						seen[next] = true
						area.append(next)
			if area.size() > best.size():
				best = area
	best.sort()
	return best


static func _passable(content: ContentDB, map: WorldMap, cell: Vector2i) -> bool:
	var terrain: TerrainDef = content.get_terrain(map.terrain_at(cell))
	return terrain != null and terrain.passable


## Picks [param count] tiles from [param land]: the first at random, each next one as far as possible from
## those already picked. Prefers [param preferred_terrain] and turns the chosen tiles into it.
static func _pick_starts(map: WorldMap, land: Array[Vector2i], preferred_terrain: String, count: int,
		rng: GameRng) -> Array[Vector2i]:
	var starts: Array[Vector2i] = []
	if land.is_empty() or count <= 0:
		return starts
	var candidates: Array[Vector2i] = []
	for cell: Vector2i in land:
		if preferred_terrain.is_empty() or map.terrain_at(cell) == preferred_terrain:
			candidates.append(cell)
	if candidates.is_empty():
		candidates = land
	starts.append(candidates[rng.range_int(0, candidates.size() - 1)])
	while starts.size() < count:
		var best_cell: Vector2i = candidates[0]
		var best_distance: int = -1
		for cell: Vector2i in candidates:
			var nearest: int = 1 << 30
			for start: Vector2i in starts:
				nearest = mini(nearest, maxi(absi(cell.x - start.x), absi(cell.y - start.y)))
			if nearest > best_distance:
				best_distance = nearest
				best_cell = cell
		starts.append(best_cell)
	if not preferred_terrain.is_empty():
		for start: Vector2i in starts:
			map.set_terrain(start, preferred_terrain)
	return starts


## Places each site rule's sites on random land tiles of its terrain (and region, on regions worlds), keeping
## [member WorldDef.site_spacing] tiles between any two sites and from every start. Places fewer when the map
## runs out of room. A rule with a ring ([member WorldDef.SiteRule.ring]) needs all 9 tiles of its block on
## land, and keeps the spacing from the whole block.
static func _place_sites(map: WorldMap, land: Array[Vector2i], def: WorldDef, starts: Array[Vector2i],
		regions: Dictionary[Vector2i, String], rng: GameRng) -> Array[Placement]:
	var placements: Array[Placement] = []
	var taken: Array[Vector2i] = starts.duplicate()
	var on_land: Dictionary[Vector2i, bool] = {}
	for cell: Vector2i in land:
		on_land[cell] = true
	for rule: WorldDef.SiteRule in def.site_rules:
		var reach: int = 1 if not rule.ring.is_empty() else 0
		var anchors: Array[Vector2i] = []
		for placed: Placement in placements:
			if placed.site == rule.near:
				anchors.append(placed.cell)
		for _n: int in rule.count:
			var candidates: Array[Vector2i] = []
			for cell: Vector2i in land:
				if (rule.terrain.is_empty() or rule.terrain.has(map.terrain_at(cell))) \
						and _far_from(cell, taken, def.site_spacing + reach) \
						and (rule.regions.is_empty() or rule.regions.has(regions[cell] if regions.has(cell) else "")) \
						and (reach == 0 or _block_on_land(cell, on_land)) \
						and (anchors.is_empty() or not _far_from(cell, anchors, rule.within)):
					candidates.append(cell)
			if candidates.is_empty():
				break
			var placement: Placement = Placement.new()
			placement.site = rule.site
			placement.cell = candidates[rng.range_int(0, candidates.size() - 1)]
			placements.append(placement)
			taken.append(placement.cell)
			if reach > 0:
				var around_cells: Array[Vector2i] = _ring(placement.cell)
				for index: int in around_cells.size():
					var around: Vector2i = around_cells[index]
					var part: Placement = Placement.new()
					part.site = rule.ring[index % rule.ring.size()]
					part.cell = around
					placements.append(part)
					taken.append(around)
	return placements


## The 8 tiles around [param center], row by row.
static func _ring(center: Vector2i) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for dy: int in range(-1, 2):
		for dx: int in range(-1, 2):
			if dx != 0 or dy != 0:
				cells.append(center + Vector2i(dx, dy))
	return cells


static func _block_on_land(center: Vector2i, on_land: Dictionary[Vector2i, bool]) -> bool:
	for cell: Vector2i in _ring(center):
		if not on_land.has(cell):
			return false
	return true


## Picks a land tile for a gate end on [param result]'s world: away from other sites by the world's
## [member WorldDef.site_spacing], from other gate ends by [param gate_spacing] and from starts by
## [param start_distance]. Gate spacing is relaxed when the map is too crowded. Returns (-1, -1) when no tile fits.
static func place_gate(result: Result, def: WorldDef, gate_spacing: int, start_distance: int, rng: GameRng) -> Vector2i:
	var taken: Array[Vector2i] = result.starts.duplicate()
	for placement: Placement in result.placements:
		taken.append(placement.cell)
	taken.append_array(result.gates)
	var spacing: int = gate_spacing
	while spacing >= 0:
		var candidates: Array[Vector2i] = []
		for cell: Vector2i in result.land:
			if _far_from(cell, taken, def.site_spacing) and _far_from(cell, result.gates, spacing) \
					and _far_from(cell, result.starts, start_distance):
				candidates.append(cell)
		if not candidates.is_empty():
			var cell: Vector2i = candidates[rng.range_int(0, candidates.size() - 1)]
			result.gates.append(cell)
			return cell
		spacing -= 2
	return Vector2i(-1, -1)


## Picks one tile for both ends of a stacked gate ([member GateLinkDef.stacked]): land of [param link]'s terrain
## on [param lower]'s world, free of sites, gate ends and starts there as [method place_gate] keeps them, and away
## from the sites and gate ends on [param upper]'s world too. When no tile of that terrain fits, any land does,
## and it becomes the link's first terrain (a mountain rises there). Returns (-1, -1) when no tile fits at all.
static func place_stacked_gate(lower: Result, lower_def: WorldDef, upper: Result, upper_def: WorldDef, link: GateLinkDef,
		rng: GameRng) -> Vector2i:
	var cell: Vector2i = _stacked_cell(lower, lower_def, upper, upper_def, link, link.terrain, rng)
	if cell == Vector2i(-1, -1) and not link.terrain.is_empty():
		cell = _stacked_cell(lower, lower_def, upper, upper_def, link, PackedStringArray(), rng)
		if cell != Vector2i(-1, -1):
			lower.map.set_terrain(cell, link.terrain[0])
	if cell != Vector2i(-1, -1):
		lower.gates.append(cell)
		upper.gates.append(cell)
	return cell


static func _stacked_cell(lower: Result, lower_def: WorldDef, upper: Result, upper_def: WorldDef, link: GateLinkDef,
		terrain: PackedStringArray, rng: GameRng) -> Vector2i:
	var taken_low: Array[Vector2i] = lower.starts.duplicate()
	for placement: Placement in lower.placements:
		taken_low.append(placement.cell)
	taken_low.append_array(lower.gates)
	var taken_up: Array[Vector2i] = upper.starts.duplicate()
	for placement: Placement in upper.placements:
		taken_up.append(placement.cell)
	var spacing: int = link.spacing
	while spacing >= 0:
		var candidates: Array[Vector2i] = []
		for cell: Vector2i in lower.land:
			if (terrain.is_empty() or terrain.has(lower.map.terrain_at(cell))) \
					and _far_from(cell, taken_low, lower_def.site_spacing) and _far_from(cell, lower.gates, spacing) \
					and _far_from(cell, lower.starts, link.min_start_distance) \
					and _far_from(cell, taken_up, upper_def.site_spacing + 1) and _far_from(cell, upper.gates, spacing):
				candidates.append(cell)
		if not candidates.is_empty():
			return candidates[rng.range_int(0, candidates.size() - 1)]
		spacing -= 2
	return Vector2i(-1, -1)


## Makes sure [param cell] on [param result]'s world can be stood on, for the upper end of a stacked gate: on a
## cloud world an island of lasting cloud rises around it.
static func raise_ground(result: Result, def: WorldDef, cell: Vector2i, rng: GameRng) -> void:
	if def.clouds == null:
		return
	for raised: Vector2i in CloudGenerator.raise_island(result.map, def, cell, rng):
		if not result.land.has(raised):
			result.land.append(raised)


static func _far_from(cell: Vector2i, others: Array[Vector2i], spacing: int) -> bool:
	for other: Vector2i in others:
		if maxi(absi(cell.x - other.x), absi(cell.y - other.y)) <= spacing:
			return false
	return true
