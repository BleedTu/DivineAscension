class_name SeaGenerator
extends RefCounted
## Makes the world beneath another one's sea ([SeaDef]), tile under tile: rock under land, and under the water the biome the sea above
## calls for: warm and cold shallows, the edge where they drop into the deep, the deep itself, and a few patches of their own. Then
## the currents: lanes winding from one end of the sea to another ([WorldMap.Current]). Uses only the [GameRng] it is given.

## How fast grounds change from tile to tile, and how far the line between cold and warm wanders (a share of the map's height).
const GROUND_FREQUENCY: float = 0.16
const COLD_FREQUENCY: float = 0.05
const COLD_WANDER: float = 0.12
## How large the cold biome's groves in the warm shallows are, and how much more of them grow toward the south.
const GROVE_FREQUENCY: float = 0.07
const GROVE_SOUTH: float = 0.5
## Tries to find room for one patch or one current before giving up on it.
const TRIES: int = 40
## A current's way costs up to this much more on some tiles than on others, so it winds.
const WINDING: int = 9
## Currents keep this many tiles apart where they start.
const LANE_GAP: int = 6
## A current keeps its breadth for this many tiles, and this many at each end stay narrow.
const STRETCH: Vector2i = Vector2i(5, 10)
const NARROW_ENDS: int = 2


## The world beneath [param above], a map of the base size or [param side] times as wide.
static func make(def: WorldDef, above: WorldMap, rng: GameRng, side: float = 1.0) -> WorldMap:
	var sea: SeaDef = def.sea
	var map: WorldMap = WorldMap.create(def.id, above.width, above.height, sea.rock)
	var wet: PackedByteArray = _waters(sea, above)
	var patchy: PackedByteArray = _patches(sea, above, wet, rng, side)
	var chill: FastNoiseLite = _noise(rng, COLD_FREQUENCY)
	# A noise of its own for each biome, and the values between which each of its grounds lies, so shares come out as asked.
	var tiles_of: Dictionary[String, Array] = {}
	for y: int in above.height:
		for x: int in above.width:
			var tile: int = y * above.width + x
			if wet[tile] == 0:
				continue
			var biome: SeaDef.Biome = _biome_at(sea, above, Vector2i(x, y), patchy[tile] == 1, chill)
			if not tiles_of.has(biome.id):
				tiles_of[biome.id] = []
			tiles_of[biome.id].append(Vector2i(x, y))
	_plant_groves(sea, tiles_of, _noise(rng, GROVE_FREQUENCY), above.height)
	for biome: SeaDef.Biome in sea.biomes:
		var noise: FastNoiseLite = _noise(rng, GROUND_FREQUENCY)
		if not tiles_of.has(biome.id):
			continue
		var cells: Array[Vector2i] = []
		cells.assign(tiles_of[biome.id])
		_lay_ground(map, biome, cells, noise)
	return map


## Gives [member SeaDef.groves] percent of the warm biome's tiles in [param tiles_of] to the cold one: where [param noise] is highest,
## rather in the south, so they are groves.
static func _plant_groves(sea: SeaDef, tiles_of: Dictionary[String, Array], noise: FastNoiseLite, height: int) -> void:
	var warm: String = sea.at_place(SeaDef.WARM).id
	var cold: String = sea.at_place(SeaDef.COLD).id
	if sea.groves <= 0 or not tiles_of.has(warm):
		return
	var cells: Array[Vector2i] = []
	cells.assign(tiles_of[warm])
	var rank: Dictionary[Vector2i, float] = {}
	for cell: Vector2i in cells:
		rank[cell] = noise.get_noise_2d(cell.x, cell.y) + GROVE_SOUTH * cell.y / height
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return rank[a] > rank[b] or (rank[a] == rank[b] and a < b))
	var grown: int = roundi(cells.size() * sea.groves / 100.0)
	if not tiles_of.has(cold):
		tiles_of[cold] = []
	tiles_of[cold].append_array(cells.slice(0, grown))
	tiles_of[warm] = cells.slice(grown)


## Lays [param biome]'s grounds on [param cells]: ranked by the noise, each ground takes its share of them, so tiles of one lie together.
static func _lay_ground(map: WorldMap, biome: SeaDef.Biome, cells: Array[Vector2i], noise: FastNoiseLite) -> void:
	var rank: Dictionary[Vector2i, float] = {}
	for cell: Vector2i in cells:
		rank[cell] = noise.get_noise_2d(cell.x, cell.y)
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return rank[a] < rank[b] or (rank[a] == rank[b] and a < b))
	var all: int = 0
	for share: int in biome.shares:
		all += share
	var from: int = 0
	var laid: int = 0
	for index: int in biome.ground.size():
		laid += biome.shares[index]
		var to: int = roundi(cells.size() * laid / float(all))
		for at: int in range(from, to):
			map.set_terrain(cells[at], biome.ground[index])
		from = to


static func _biome_at(sea: SeaDef, above: WorldMap, cell: Vector2i, patchy: bool, chill: FastNoiseLite) -> SeaDef.Biome:
	if patchy:
		return sea.at_place(SeaDef.PATCHES)
	var terrain_id: String = above.terrain_at(cell)
	if sea.deep.has(terrain_id):
		return sea.at_place(SeaDef.DEEP)
	for direction: Vector2i in Pathfinder.STRAIGHT:
		if above.in_bounds(cell + direction) and sea.deep.has(above.terrain_at(cell + direction)):
			return sea.at_place(SeaDef.EDGE)
	var down: float = cell.y / maxf(above.height - 1.0, 1.0) + chill.get_noise_2d(cell.x, cell.y) * COLD_WANDER
	return sea.at_place(SeaDef.COLD if down < sea.north or sea.cold.has(terrain_id) else SeaDef.WARM)


## Which tiles have water above that is big enough to dive into (1).
static func _waters(sea: SeaDef, above: WorldMap) -> PackedByteArray:
	var wet: PackedByteArray = PackedByteArray()
	wet.resize(above.tiles.size())
	for tile: int in above.tiles.size():
		wet[tile] = 1 if sea.is_sea(above.palette[above.tiles[tile]]) else 0
	var seen: PackedByteArray = PackedByteArray()
	seen.resize(wet.size())
	for first: int in wet.size():
		if wet[first] == 0 or seen[first] == 1:
			continue
		var body: PackedInt32Array = PackedInt32Array([first])
		seen[first] = 1
		var index: int = 0
		while index < body.size():
			var cell: Vector2i = Vector2i(body[index] % above.width, floori(float(body[index]) / above.width))
			index += 1
			for direction: Vector2i in Pathfinder.STRAIGHT:
				var next: Vector2i = cell + direction
				var tile: int = next.y * above.width + next.x
				if above.in_bounds(next) and wet[tile] == 1 and seen[tile] == 0:
					seen[tile] = 1
					body.append(tile)
		if body.size() < sea.smallest:
			for tile: int in body:
				wet[tile] = 0
	return wet


## How many patches a sea of [param wet] tiles has ([member SeaDef.patch_waters]) on a map [param side] times as wide as the base size.
static func patch_count(sea: SeaDef, wet: int, side: float) -> int:
	return maxi(roundi(wet / (sea.patch_waters * maxf(side, 0.1))), 1)


## The tiles of the biome that lies in patches (1): blobs grown from spots in the deep near its edge, far from each other.
static func _patches(sea: SeaDef, above: WorldMap, wet: PackedByteArray, rng: GameRng, side: float) -> PackedByteArray:
	var taken: PackedByteArray = PackedByteArray()
	taken.resize(wet.size())
	if sea.at_place(SeaDef.PATCHES) == null:
		return taken
	var spots: Array[Vector2i] = []
	for tile: int in wet.size():
		if wet[tile] == 1 and sea.deep.has(above.palette[above.tiles[tile]]):
			spots.append(Vector2i(tile % above.width, floori(float(tile) / above.width)))
	var middles: Array[Vector2i] = []
	var count: int = patch_count(sea, wet.count(1), side)
	var apart: float = maxf(above.width / (count + 1.0), 8.0)
	for _patch: int in count:
		for _try: int in TRIES:
			if spots.is_empty():
				break
			var spot: Vector2i = spots[rng.range_int(0, spots.size() - 1)]
			if middles.any(func(other: Vector2i) -> bool: return Vector2(other).distance_to(Vector2(spot)) < apart):
				continue
			middles.append(spot)
			var blob: Array[Vector2i] = [spot]
			taken[spot.y * above.width + spot.x] = 1
			var size: int = rng.range_int(sea.patch_size.x, sea.patch_size.y)
			var stuck: int = 0
			while blob.size() < size and stuck < size * 20:
				# From one of the older tiles more often, so it grows round.
				var from: Vector2i = blob[mini(rng.range_int(0, blob.size() - 1), rng.range_int(0, blob.size() - 1))]
				var next: Vector2i = from + Pathfinder.STRAIGHT[rng.range_int(0, 3)]
				var tile: int = next.y * above.width + next.x
				if not above.in_bounds(next) or wet[tile] == 0 or taken[tile] == 1:
					stuck += 1
					continue
				taken[tile] = 1
				blob.append(next)
			break
	return taken


## Every tile of [param map] one can stand on, in reading order.
static func open_cells(content: ContentDB, map: WorldMap) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for tile: int in map.tiles.size():
		var cell: Vector2i = Vector2i(tile % map.width, floori(float(tile) / map.width))
		var terrain: TerrainDef = content.get_terrain(map.terrain_at(cell))
		if terrain != null and terrain.passable:
			cells.append(cell)
	return cells


## Lays the currents on [param map]: from a random tile a winding way of the length asked for to one far off, over open ground and
## around [param taken] tiles (sites) and other currents.
static func lay_currents(content: ContentDB, def: WorldDef, map: WorldMap, taken: Dictionary[Vector2i, bool], rng: GameRng, side: float = 1.0) -> void:
	var sea: SeaDef = def.sea
	map.currents.clear()
	var open: Dictionary[Vector2i, int] = {}
	for cell: Vector2i in open_cells(content, map):
		if not taken.has(cell):
			open[cell] = rng.range_int(1, WINDING)
	var starts: Array[Vector2i] = open.keys()
	if starts.is_empty():
		return
	for _lane: int in roundi(sea.currents * side):
		for _try: int in TRIES:
			var start: Vector2i = starts[rng.range_int(0, starts.size() - 1)]
			if not open.has(start) or _near_current(map, start):
				continue
			var way: Array[Vector2i] = _winding(open, start, rng.range_int(sea.current_length.x, sea.current_length.y))
			if way.size() < sea.current_length.x:
				continue
			var lane: WorldMap.Current = WorldMap.Current.new()
			lane.cells = way
			map.currents.append(lane)
			for cell: Vector2i in way:
				open.erase(cell)
			_broaden(lane, open, sea.current_widths, rng)
			break


## Makes [param lane] two or three tiles broad on stretches of its way, as much of it as [param widths] say, where there is [param open]
## ground beside it. Takes that ground.
static func _broaden(lane: WorldMap.Current, open: Dictionary[Vector2i, int], widths: PackedInt32Array, rng: GameRng) -> void:
	var from: int = NARROW_ENDS
	while from < lane.cells.size() - NARROW_ENDS:
		var to: int = mini(from + rng.range_int(STRETCH.x, STRETCH.y), lane.cells.size() - NARROW_ENDS)
		var roll: int = rng.range_int(1, widths[0] + widths[1] + widths[2])
		var sides: Array[int] = []
		if roll > widths[0] + widths[1]:
			sides = [-1, 1]
		elif roll > widths[0]:
			sides = [-1 if rng.range_int(0, 1) == 0 else 1]
		for index: int in range(from, to):
			# Both before and after a bend, so its outside is covered too.
			for step: Vector2i in [lane.cells[index] - lane.cells[index - 1], lane.cells[index + 1] - lane.cells[index]] as Array[Vector2i]:
				for side: int in sides:
					var cell: Vector2i = lane.cells[index] + Vector2i(-step.y, step.x) * side
					if open.has(cell):
						lane.beside[cell] = index
						open.erase(cell)
		from = to


static func _near_current(map: WorldMap, cell: Vector2i) -> bool:
	for lane: WorldMap.Current in map.currents:
		for at: Vector2i in lane.cells:
			if maxi(absi(at.x - cell.x), absi(at.y - cell.y)) < LANE_GAP:
				return true
	return false


## The cheapest way over [param open] (tile -> cost) from [param start] to the first tile found that is [param length] tiles off as the crow
## flies, or the farthest there is; cut to [param length] tiles.
static func _winding(open: Dictionary[Vector2i, int], start: Vector2i, length: int) -> Array[Vector2i]:
	var cost: Dictionary[Vector2i, int] = {start: 0}
	var from: Dictionary[Vector2i, Vector2i] = {}
	var buckets: Array[Array] = [[start]]
	var goal: Vector2i = start
	var farthest: int = 0
	var at_cost: int = 0
	while at_cost < buckets.size() and farthest < length:
		var index: int = 0
		while index < buckets[at_cost].size():
			var here: Vector2i = buckets[at_cost][index]
			index += 1
			if cost[here] != at_cost:
				continue
			var away: int = maxi(absi(here.x - start.x), absi(here.y - start.y))
			if away > farthest:
				farthest = away
				goal = here
			for direction: Vector2i in Pathfinder.STRAIGHT:
				var next: Vector2i = here + direction
				if not open.has(next):
					continue
				var total: int = at_cost + open[next]
				if cost.has(next) and cost[next] <= total:
					continue
				cost[next] = total
				from[next] = here
				while buckets.size() <= total:
					buckets.append([])
				buckets[total].append(next)
		at_cost += 1
	var way: Array[Vector2i] = [goal]
	while way[-1] != start:
		way.append(from[way[-1]])
	way.reverse()
	return way.slice(0, length)


static func _noise(rng: GameRng, frequency: float) -> FastNoiseLite:
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.seed = rng.next_seed()
	noise.frequency = frequency
	noise.fractal_octaves = 2
	return noise
