class_name WorldGenerator
extends RefCounted
## Builds a random world map from a [WorldDef] and picks starting tiles for the players.
##
## Every world has its own generator settings in data/worlds.json. Two types: "noise" worlds get terrain from
## two noise layers (elevation and moisture) read through the def's bands; "regions" worlds get a fixed
## composition with random shapes ([RegionGenerator], as in Hell), and their sites can be placed by region;
## "clouds" worlds are open sky with islands of lasting cloud and drifting clouds ([CloudGenerator]), and
## everything is placed on the islands; "sea" worlds lie beneath the sea of their parent ([SeaGenerator]).
##
## Responsible for: the terrain,
## spread-out starting tiles on the largest connected land area, where each site goes, and free tiles for gate
## ends ([method place_gate]). Uses only the [GameRng] it is given, so the same seed always gives the same map.

## How many times a map is rerolled when its largest land area is too small.
const MAX_ATTEMPTS: int = 12
## Steps, in tiles, in which a distance a site rule asks for gives way when the map has no room.
const WIDEN: int = 2
## No tile found.
const NONE: Vector2i = Vector2i(-1, -1)
## On a map bigger than its base size, how much of a tile's height comes from the continents (the base map's
## shape stretched over the whole map) rather than the local hills and valleys.
const CONTINENTS: float = 0.6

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
	## Every tile with a start, site or gate end on it, for keeping things apart.
	var taken: Dictionary[Vector2i, bool] = {}
	## How many times the base size's area the map has: what the world's counts grow by.
	var ratio: float = 1.0
	## The content, when the world will be divided into regions with a population; else null.
	var peopled: ContentDB = null
	## The game is played with regions.
	var regions_on: bool = false


## Makes [param def]'s world for a game of [param map_size] (0: its base size; see [method ContentDB.world_size]).
## [param regions_on]: the game is played with regions; a world divided into them gets fewer of the sites players can
## build themselves or do without ([member WorldDef.SiteRule.regions_percent]), and those stand on the ground they are built on.
## [param above]: for a sea world its parent's map (without one, one is made). [param type]: the kind of world a noise world becomes.
static func generate(content: ContentDB, def: WorldDef, rng: GameRng, start_count: int, map_size: int = 0, regions_on: bool = false,
		above: WorldMap = null, type: WorldTypeDef = null) -> Result:
	var result: Result = Result.new()
	result.regions_on = regions_on
	if regions_on and content.regions.divisions.has(def.id):
		result.peopled = content
	var size: Vector2i = content.world_size(def.id, map_size)
	var base: WorldDef = content.get_world(content.parent_of(def.id))
	result.ratio = content.area_ratio(def.id, map_size)
	if def.sea != null:
		if above == null:
			above = generate(content, base, rng, 0, map_size, regions_on).map
		result.map = SeaGenerator.make(def, above, rng, sqrt(result.ratio))
		result.land = SeaGenerator.open_cells(content, result.map)
		result.placements = _place_sites(result.map, result, def, {}, rng)
		SeaGenerator.lay_currents(content, def, result.map, result.taken, rng, sqrt(result.ratio))
		return result
	for attempt: int in MAX_ATTEMPTS:
		var map: WorldMap
		var regions: Dictionary[Vector2i, String] = {}
		if def.clouds != null:
			map = CloudGenerator.make(def, rng, size, result.ratio)
			result.map = map
			result.land = CloudGenerator.solid_cells(map, def)
			result.starts = _pick_starts(map, result.land, def.start_terrain, start_count, rng)
			result.placements = _place_sites(map, result, def, regions, rng)
			break
		if def.layout != null:
			var made: RegionGenerator.Made = RegionGenerator.make(def, rng, size, result.ratio)
			map = made.map
			regions = made.regions
		else:
			map = _make_terrain(content, def, rng, size, base.width, type)
		var land: Array[Vector2i] = _largest_area(content, map)
		var enough_land: bool = land.size() >= int(def.min_land_share * map.width * map.height)
		if enough_land or attempt == MAX_ATTEMPTS - 1:
			result.map = map
			result.land = land
			result.regions = regions
			result.starts = _pick_starts(map, land, def.start_terrain, start_count, rng)
			result.placements = _place_sites(map, result, def, regions, rng)
			break
	return result


## Terrain from noise. On a map wider than [param base_width] a third, slower layer gives it continents: the base
## map's shape stretched over the whole map, with hills, forests and valleys as big as on the base map. [param type] bends the
## land ([LandShape]) or lays other terrain on its heights.
static func _make_terrain(content: ContentDB, def: WorldDef, rng: GameRng, size: Vector2i, base_width: int, type: WorldTypeDef = null) -> WorldMap:
	var map: WorldMap = WorldMap.create(def.id, size.x, size.y, def.elevation_bands[0].terrain)
	var elevation: FastNoiseLite = _noise(rng, def.noise_frequency)
	var moisture: FastNoiseLite = _noise(rng, def.noise_frequency * 1.3)
	var stretch: float = float(size.x) / maxf(base_width, 1.0)
	var continents: FastNoiseLite = _noise(rng, def.noise_frequency / stretch) if stretch > 1.01 else null
	var shape: LandShape = LandShape.roll(type, size, rng) if type != null and type.bends() else null
	var bands: Array[WorldDef.Band] = def.elevation_bands if type == null or type.elevation_bands.is_empty() else type.elevation_bands
	# Two layers mixed vary less than one: spread the mix back out so the bands keep their shares.
	var spread: float = 1.0 / sqrt(CONTINENTS * CONTINENTS + (1.0 - CONTINENTS) * (1.0 - CONTINENTS))
	for y: int in size.y:
		for x: int in size.x:
			var height_value: float = (elevation.get_noise_2d(x, y) + 1.0) * 0.5
			if continents != null:
				var mixed: float = CONTINENTS * continents.get_noise_2d(x, y) + (1.0 - CONTINENTS) * elevation.get_noise_2d(x, y)
				height_value = clampf((mixed * spread + 1.0) * 0.5, 0.0, 1.0)
			if def.edge_sea:
				# 0 in the middle of the map, 1 at the border: push the border down into the sea band.
				var edge: float = maxf(absf(x / (size.x - 1.0) * 2.0 - 1.0), absf(y / (size.y - 1.0) * 2.0 - 1.0))
				height_value *= 1.0 - pow(edge, 6.0)
			if shape != null:
				height_value = shape.at(x, y, height_value)
			var terrain_id: String = _band_terrain(bands, height_value)
			if terrain_id == WorldDef.LOWLAND:
				var wet: float = (moisture.get_noise_2d(x, y) + 1.0) * 0.5
				if def.climate != null:
					wet -= def.climate.drying * maxf(y / (size.y - 1.0) - 0.5, 0.0)
				terrain_id = _band_terrain(def.lowland_bands, wet)
			map.set_terrain(Vector2i(x, y), terrain_id)
	if def.climate != null:
		_apply_climate(map, def, rng, stretch)
	if shape != null and not type.ford.is_empty():
		shape.lay_fords(content, map, _water_of(def))
	return map


## The terrain of [param def]'s water: what is laid on heights below its land, and what the climate makes of it.
static func _water_of(def: WorldDef) -> PackedStringArray:
	var wet: PackedStringArray = PackedStringArray()
	for band: WorldDef.Band in def.elevation_bands:
		if band.terrain == WorldDef.LOWLAND:
			break
		wet.append(band.terrain)
	if def.climate != null:
		for biome: ClimateDef.Biome in def.climate.biomes:
			for terrain_id: String in wet.duplicate():
				if biome.turns.has(terrain_id) and not wet.has(biome.turns[terrain_id]):
					wet.append(biome.turns[terrain_id])
	return wet


## Turns parts of [param map] into its climate's biomes ([ClimateDef]). Every tile has a heat: 0 at the northern
## edge, 1 at the southern, pushed up or down by noise as strong as the climate allows there. A biome takes its
## share of the land in its heat band, in a few big patches, and changes each terrain into its own kind.
static func _apply_climate(map: WorldMap, def: WorldDef, rng: GameRng, stretch: float) -> void:
	var climate: ClimateDef = def.climate
	var frequency: float = def.noise_frequency / maxf(stretch, 1.0)
	var weather: FastNoiseLite = _noise(rng, frequency)
	var taken: Dictionary[Vector2i, bool] = {}
	for biome: ClimateDef.Biome in climate.biomes:
		var patches: FastNoiseLite = _noise(rng, frequency)
		var fitting: Array[Vector2i] = []
		var rank: Dictionary[Vector2i, float] = {}
		for y: int in map.height:
			for x: int in map.width:
				var cell: Vector2i = Vector2i(x, y)
				if taken.has(cell) or not biome.turns.has(map.terrain_at(cell)):
					continue
				var heat: float = climate.heat_at(y / maxf(map.height - 1.0, 1.0), weather.get_noise_2d(x, y))
				if heat >= biome.coldest and heat < biome.hottest:
					fitting.append(cell)
					rank[cell] = patches.get_noise_2d(x, y)
		fitting.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
			return rank[a] > rank[b] or (rank[a] == rank[b] and a < b))
		for cell: Vector2i in fitting.slice(0, ceili(fitting.size() * biome.share)):
			taken[cell] = true
			map.set_terrain(cell, biome.turns[map.terrain_at(cell)])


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


## Places each site rule's sites (as many as its count grows to on this map, see [method WorldDef.site_count]) on
## random land tiles of its terrain (and region, on regions worlds), keeping [member WorldDef.site_spacing] tiles
## between any two sites and from every start. Places fewer when the map runs out of room. A rule with a ring
## ([member WorldDef.SiteRule.ring]) needs all 9 tiles of its block on land, and keeps the spacing from the whole
## block. Every fitting tile is as likely.
static func _place_sites(map: WorldMap, result: Result, def: WorldDef, regions: Dictionary[Vector2i, String],
		rng: GameRng) -> Array[Placement]:
	var placements: Array[Placement] = []
	result.taken.clear()
	for start: Vector2i in result.starts:
		result.taken[start] = true
	var on_land: Dictionary[Vector2i, bool] = {}
	var by_terrain: Dictionary[String, Array] = {}
	for cell: Vector2i in result.land:
		on_land[cell] = true
		var terrain_id: String = map.terrain_at(cell)
		if not by_terrain.has(terrain_id):
			by_terrain[terrain_id] = []
		by_terrain[terrain_id].append(cell)
	for rule: WorldDef.SiteRule in def.site_rules:
		var reach: int = 1 if not rule.ring.is_empty() else 0
		var anchors: Array[Vector2i] = []
		for placed: Placement in placements:
			if placed.site == rule.near:
				anchors.append(placed.cell)
		var pool: Array[Vector2i] = []
		var ground: PackedStringArray = rule.terrain
		var count: int = def.site_count(rule, result.ratio, result.regions_on)
		if result.peopled != null:
			count = roundi(count * rule.regions_percent / 100.0)
			var site_def: SiteDef = result.peopled.get_site(rule.site)
			if site_def != null and site_def.build != null:
				ground = site_def.build.terrain
		for terrain_id: String in by_terrain:
			if not ground.is_empty() and not ground.has(terrain_id):
				continue
			for cell: Vector2i in by_terrain[terrain_id]:
				if (rule.regions.is_empty() or rule.regions.has(regions[cell] if regions.has(cell) else "")) \
						and (reach == 0 or _block_on_land(cell, on_land)) \
						and (rule.beside.is_empty() or not _terrain_clear(map, cell, rule.beside, 1)):
					pool.append(cell)
		pool.sort()
		if not rule.clear_of.is_empty():
			var roomy: Array[Vector2i] = pool.filter(func(at: Vector2i) -> bool:
				return _clear(result.taken, at, def.site_spacing + reach))
			pool = _clearest(map, roomy, rule)
		if not rule.amid.is_empty():
			pool = _amid(map, pool, rule)
		if rule.from_starts > 0:
			pool = _away_from_starts(pool, result.starts, rule.from_starts)
		if rule.scale == WorldDef.EACH:
			for stretch: Array[Vector2i] in _stretches(pool):
				for _n: int in count:
					var spot: Vector2i = _draw(stretch, func(at: Vector2i) -> bool: return _clear(result.taken, at, def.site_spacing + reach), rng)
					if spot != NONE:
						result.taken[spot] = true
						var one: Placement = Placement.new()
						one.site = rule.site
						one.cell = spot
						placements.append(one)
			continue
		if rule.chain:
			placements.append_array(_chain(map, result, rule, pool, anchors, count, def.site_spacing, rng))
			continue
		var everywhere: Array[Vector2i] = pool
		var within: int = rule.within
		if not anchors.is_empty():
			pool = _near(everywhere, anchors, within)
		for _n: int in count:
			var cell: Vector2i = _draw(pool, func(at: Vector2i) -> bool: return _clear(result.taken, at, def.site_spacing + reach), rng)
			while cell == NONE and not anchors.is_empty() and within < maxi(map.width, map.height):
				# No room left that near: a little farther.
				within += WIDEN
				pool = _near(everywhere, anchors, within)
				cell = _draw(pool, func(at: Vector2i) -> bool: return _clear(result.taken, at, def.site_spacing + reach), rng)
			if cell == NONE:
				break
			var placement: Placement = Placement.new()
			placement.site = rule.site
			placement.cell = cell
			placements.append(placement)
			result.taken[cell] = true
			if reach > 0:
				var around_cells: Array[Vector2i] = _ring(cell)
				for index: int in around_cells.size():
					var part: Placement = Placement.new()
					part.site = rule.ring[index % rule.ring.size()]
					part.cell = around_cells[index]
					placements.append(part)
					result.taken[part.cell] = true
	return placements


## The separate stretches of [param cells] (at most a tile lies between those that belong together), of [constant WorldDef.STRETCH] tiles or
## more, in the order of their first tiles.
static func _stretches(cells: Array[Vector2i]) -> Array[Array]:
	var left: Dictionary[Vector2i, bool] = {}
	for cell: Vector2i in cells:
		left[cell] = true
	var found: Array[Array] = []
	for first: Vector2i in cells:
		if not left.has(first):
			continue
		var stretch: Array[Vector2i] = [first]
		left.erase(first)
		var index: int = 0
		while index < stretch.size():
			for dy: int in range(-2, 3):
				for dx: int in range(-2, 3):
					var near: Vector2i = stretch[index] + Vector2i(dx, dy)
					if left.has(near):
						left.erase(near)
						stretch.append(near)
			index += 1
		if stretch.size() >= WorldDef.STRETCH:
			found.append(stretch)
	return found


## Those of [param pool] with enough of the terrains [param rule] wants to stand amid ([member WorldDef.SiteRule.amid]).
static func _amid(map: WorldMap, pool: Array[Vector2i], rule: WorldDef.SiteRule) -> Array[Vector2i]:
	# How many such tiles lie above and to the left of each corner, so any square is counted at once.
	var row: int = map.width + 1
	var sums: PackedInt32Array = PackedInt32Array()
	sums.resize(row * (map.height + 1))
	for y: int in map.height:
		for x: int in map.width:
			sums[(y + 1) * row + x + 1] = sums[y * row + x + 1] + sums[(y + 1) * row + x] - sums[y * row + x] + int(rule.amid.has(map.terrain_at(Vector2i(x, y))))
	var count: Dictionary[Vector2i, int] = {}
	for cell: Vector2i in pool:
		var low: Vector2i = (cell - Vector2i.ONE * rule.amid_within).max(Vector2i.ZERO)
		var high: Vector2i = (cell + Vector2i.ONE * (rule.amid_within + 1)).min(Vector2i(map.width, map.height))
		count[cell] = sums[high.y * row + high.x] - sums[low.y * row + high.x] - sums[high.y * row + low.x] + sums[low.y * row + low.x]
	var enough: Array[Vector2i] = pool.filter(func(cell: Vector2i) -> bool: return count[cell] >= rule.amid_least)
	if not enough.is_empty():
		return enough
	var best: Array[Vector2i] = pool.duplicate()
	best.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return count[a] > count[b] or (count[a] == count[b] and a < b))
	best = best.slice(0, ceili(best.size() / 4.0))
	best.sort()
	return best


## A random tile of [param pool] that [param fits] (a Callable taking the tile, giving a bool), dropping those that
## do not on the way: what is placed only grows, so they never fit again. Each fitting tile is as likely; [constant
## NONE] when none is left.
static func _draw(pool: Array[Vector2i], fits: Callable, rng: GameRng) -> Vector2i:
	while not pool.is_empty():
		var index: int = rng.range_int(0, pool.size() - 1)
		var cell: Vector2i = pool[index]
		if fits.call(cell) == true:
			return cell
		pool[index] = pool[pool.size() - 1]
		pool.pop_back()
	return NONE


## Places [param count] sites of [param rule] ([member WorldDef.SiteRule.chain]) on [param pool]: one near each of [param anchors], then on from those;
## on the first terrain of the rule where there is room, else on any of them.
static func _chain(map: WorldMap, result: Result, rule: WorldDef.SiteRule, pool: Array[Vector2i], anchors: Array[Vector2i], count: int, spacing: int, rng: GameRng) -> Array[Placement]:
	var placed: Array[Placement] = []
	var links: Array[Vector2i] = []
	for index: int in maxi(count, anchors.size()):
		var from: Array[Vector2i] = links
		if index < anchors.size():
			from = [anchors[index]]
			if not _far_from(anchors[index], links, rule.within):
				# One stands near enough already.
				continue
		var free: Callable = func(at: Vector2i) -> bool:
			return _clear(result.taken, at, spacing) and (links.is_empty() or _far_from(at, links, rule.apart))
		var near: Array[Vector2i] = _near(pool, from, rule.within)
		var cell: Vector2i = NONE
		if not rule.terrain.is_empty():
			cell = _draw(near.filter(func(at: Vector2i) -> bool: return map.terrain_at(at) == rule.terrain[0]), free, rng)
		if cell == NONE:
			cell = _draw(near, free, rng)
		if cell == NONE:
			continue
		var one: Placement = Placement.new()
		one.site = rule.site
		one.cell = cell
		placed.append(one)
		links.append(cell)
		result.taken[cell] = true
	return placed


## Whether nothing in [param taken] is within [param spacing] tiles of [param cell].
static func _clear(taken: Dictionary[Vector2i, bool], cell: Vector2i, spacing: int) -> bool:
	for dy: int in range(-spacing, spacing + 1):
		for dx: int in range(-spacing, spacing + 1):
			if taken.has(cell + Vector2i(dx, dy)):
				return false
	return true


## The tiles of [param pool] within [param within] tiles of one of [param anchors].
static func _near(pool: Array[Vector2i], anchors: Array[Vector2i], within: int) -> Array[Vector2i]:
	return pool.filter(func(at: Vector2i) -> bool: return not _far_from(at, anchors, within))


## The tiles of [param pool] at least [param distance] tiles from every start, or as far as some of them are.
static func _away_from_starts(pool: Array[Vector2i], starts: Array[Vector2i], distance: int) -> Array[Vector2i]:
	for far: int in range(distance, 0, -WIDEN):
		var away: Array[Vector2i] = pool.filter(func(at: Vector2i) -> bool: return _far_from(at, starts, far))
		if not away.is_empty():
			return away
	return pool


## The tiles of [param pool] that keep [param rule]'s distance from the terrain it stays clear of; where none
## does, those that keep the greatest distance any tile can.
static func _clearest(map: WorldMap, pool: Array[Vector2i], rule: WorldDef.SiteRule) -> Array[Vector2i]:
	for distance: int in range(rule.clear, 0, -1):
		var clear_pool: Array[Vector2i] = pool.filter(func(at: Vector2i) -> bool:
			return _terrain_clear(map, at, rule.clear_of, distance))
		if not clear_pool.is_empty():
			return clear_pool
	return pool


## Whether none of the terrains [param avoided] lies within [param distance] tiles of [param cell].
static func _terrain_clear(map: WorldMap, cell: Vector2i, avoided: PackedStringArray, distance: int) -> bool:
	for dy: int in range(-distance, distance + 1):
		for dx: int in range(-distance, distance + 1):
			var near: Vector2i = cell + Vector2i(dx, dy)
			if map.in_bounds(near) and avoided.has(map.terrain_at(near)):
				return false
	return true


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
## [param start_distance]. Gate spacing is relaxed when the map is too crowded, then the room to other sites. Returns [constant NONE] when no
## tile fits.
static func place_gate(result: Result, def: WorldDef, gate_spacing: int, start_distance: int, rng: GameRng) -> Vector2i:
	for room: int in range(def.site_spacing, -1, -1):
		var spacing: int = gate_spacing
		while spacing >= 0:
			var pool: Array[Vector2i] = result.land.duplicate()
			var cell: Vector2i = _draw(pool, func(at: Vector2i) -> bool:
				return _clear(result.taken, at, room) and _far_from(at, result.gates, spacing) \
					and _far_from(at, result.starts, start_distance), rng)
			if cell != NONE:
				result.gates.append(cell)
				result.taken[cell] = true
				return cell
			spacing -= 2
	return NONE


## Picks one tile for both ends of a stacked gate ([member GateLinkDef.stacked]): land of [param link]'s terrain
## on [param lower]'s world, free of sites, gate ends and starts there as [method place_gate] keeps them, and away
## from the sites and gate ends on [param upper]'s world too, on its land unless it is a cloud world (where ground
## is raised, [method raise_ground]). When no tile of that terrain fits, any land does, and it becomes the link's
## first terrain (a mountain rises there). Returns [constant NONE] when no tile fits at all.
static func place_stacked_gate(lower: Result, lower_def: WorldDef, upper: Result, upper_def: WorldDef, link: GateLinkDef,
		rng: GameRng) -> Vector2i:
	var cell: Vector2i = _stacked_cell(lower, lower_def, upper, upper_def, link, link.terrain, rng)
	if cell == NONE and not link.terrain.is_empty():
		cell = _stacked_cell(lower, lower_def, upper, upper_def, link, PackedStringArray(), rng)
		if cell != NONE:
			lower.map.set_terrain(cell, link.terrain[0])
	if cell != NONE:
		lower.gates.append(cell)
		upper.gates.append(cell)
		lower.taken[cell] = true
		upper.taken[cell] = true
	return cell


static func _stacked_cell(lower: Result, lower_def: WorldDef, upper: Result, upper_def: WorldDef, link: GateLinkDef,
		terrain: PackedStringArray, rng: GameRng) -> Vector2i:
	var upper_land: Dictionary[Vector2i, bool] = {}
	if upper_def.clouds == null:
		for cell: Vector2i in upper.land:
			upper_land[cell] = true
	# On a crowded map closer to other sites too.
	for room: int in range(maxi(lower_def.site_spacing, upper_def.site_spacing), -1, -1):
		var spacing: int = link.spacing
		while spacing >= 0:
			var pool: Array[Vector2i] = []
			for cell: Vector2i in lower.land:
				if (terrain.is_empty() or terrain.has(lower.map.terrain_at(cell))) \
						and (upper_def.clouds != null or upper_land.has(cell)) \
						and _far_from(cell, lower.starts, link.min_start_distance):
					pool.append(cell)
			var cell: Vector2i = _draw(pool, func(at: Vector2i) -> bool:
				return _clear(lower.taken, at, mini(room, lower_def.site_spacing)) and _far_from(at, lower.gates, spacing) \
					and _clear(upper.taken, at, mini(room, upper_def.site_spacing) + 1) and _far_from(at, upper.gates, spacing), rng)
			if cell != NONE:
				return cell
			spacing -= 2
	return NONE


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
