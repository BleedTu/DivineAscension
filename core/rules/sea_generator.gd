class_name SeaGenerator
extends RefCounted
## Makes the world beneath another one's sea ([SeaDef]), tile under tile: rock under land, and under the water the biome the sea above
## calls for: the shelf, warm or cold, that reaches from the shallows out beneath the deep sea, the edge where it drops, the deep itself, and
## in the middle of the deep a few patches of their own (the drowned cities). Then
## the currents: lanes winding from one end of the sea to another ([WorldMap.Current]). Uses only the [GameRng] it is given.

## How fast grounds change from tile to tile, and how far the line between cold and warm wanders (a share of the map's height).
const GROUND_FREQUENCY: float = 0.16
const COLD_FREQUENCY: float = 0.05
const COLD_WANDER: float = 0.12
## How fast the rim of the shelf wanders in and out ([member SeaDef.bend]).
const RIM_FREQUENCY: float = 0.09
## How large the cold biome's groves in the warm shallows are, and how much more of them grow toward the south.
const GROVE_FREQUENCY: float = 0.07
const GROVE_SOUTH: float = 0.5
## Tries to find room for one patch or one current before giving up on it.
const TRIES: int = 40
## A patch that found room for less than this share of its size is laid elsewhere.
const ROOM: float = 0.7
## Settlements keep this many tiles apart, and those that stand alone this many from any other.
const TOWNS_APART: int = 14
const ALONE_APART: int = 9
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
	var out: PackedFloat32Array = _out_at_sea(sea, above, _noise(rng, RIM_FREQUENCY))
	var rims: Vector2 = _rims(sea, wet, out)
	var patchy: PackedByteArray = _patches(sea, above, wet, _depths(wet, out, rims.y), _depths(wet, out, 0.0), rng, side)
	# The deep reaches this far around each patch, whatever else would lie there.
	var from_patch: PackedInt32Array = _steps_to(patchy, above)
	var chill: FastNoiseLite = _noise(rng, COLD_FREQUENCY)
	# A noise of its own for each biome, and the values between which each of its grounds lies, so shares come out as asked.
	var tiles_of: Dictionary[String, Array] = {}
	for y: int in above.height:
		for x: int in above.width:
			var tile: int = y * above.width + x
			if wet[tile] == 0:
				continue
			var biome: SeaDef.Biome = _biome_at(sea, above, Vector2i(x, y), from_patch[tile], chill, out[tile], rims)
			if not tiles_of.has(biome.id):
				tiles_of[biome.id] = []
			tiles_of[biome.id].append(Vector2i(x, y))
	var stray: Array[Vector2i] = _take_strays(sea, tiles_of, above, rng)
	_plant_groves(sea, tiles_of, _noise(rng, GROVE_FREQUENCY), above.height)
	for biome: SeaDef.Biome in sea.biomes:
		var noise: FastNoiseLite = _noise(rng, GROUND_FREQUENCY)
		if not tiles_of.has(biome.id):
			continue
		var cells: Array[Vector2i] = []
		cells.assign(tiles_of[biome.id])
		_lay_ground(map, biome, cells, noise)
	# Mostly the warm biome's first ground (coral): a spot of sand alone would not tell.
	var warm: SeaDef.Biome = sea.at_place(SeaDef.WARM)
	for cell: Vector2i in stray:
		map.set_terrain(cell, warm.ground[0 if rng.range_int(1, 100) <= 70 else rng.range_int(0, warm.ground.size() - 1)])
	for biome: SeaDef.Biome in sea.biomes:
		if biome.settlements != null and tiles_of.has(biome.id):
			var edge: Array[Vector2i] = []
			edge.assign(tiles_of[biome.id])
			_settle(map, biome.settlements, edge, wet, patchy, sea.patch_rim, maxi(roundi(wet.count(1) / (biome.settlements.waters * maxf(side, 0.1))), 1), rng)
	return map


## Which tiles are the deep itself (1): water farther out ([method _out_at_sea]) than [param edge].
static func _depths(wet: PackedByteArray, out: PackedFloat32Array, edge: float) -> PackedByteArray:
	var deep: PackedByteArray = PackedByteArray()
	deep.resize(wet.size())
	for tile: int in wet.size():
		deep[tile] = 1 if wet[tile] == 1 and out[tile] > edge else 0
	return deep


## How far out each tile of [param above] lies beyond the shallows and the land, in tiles (0 there), wandering a little with [param rim].
static func _out_at_sea(sea: SeaDef, above: WorldMap, rim: FastNoiseLite) -> PackedFloat32Array:
	var near: PackedByteArray = PackedByteArray()
	for terrain_id: String in above.palette:
		near.append(0 if sea.deep.has(terrain_id) else 1)
	var steps: PackedInt32Array = _steps_from(near, above)
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(steps.size())
	for tile: int in steps.size():
		if steps[tile] > 0:
			out[tile] = maxf(steps[tile] + rim.get_noise_2d(tile % above.width, floorf(float(tile) / above.width)) * 2.0 * sea.bend, 0.01)
	return out


## How far out ([method _out_at_sea]) the shelf ends (x) and the edge does (y): as [member SeaDef.shelf] and [member SeaDef.slope] say, but
## no more than their share of the deep sea.
static func _rims(sea: SeaDef, wet: PackedByteArray, out: PackedFloat32Array) -> Vector2:
	var deep: PackedFloat32Array = PackedFloat32Array()
	for tile: int in wet.size():
		if wet[tile] == 1 and out[tile] > 0.0:
			deep.append(out[tile])
	if deep.is_empty():
		return Vector2.ZERO
	deep.sort()
	var shelf: float = minf(sea.shelf, deep[mini(floori(deep.size() * sea.shelf_most / 100.0), deep.size() - 1)])
	var most: int = mini(sea.shelf_most + sea.edge_most, 100)
	return Vector2(shelf, minf(shelf + sea.slope, deep[mini(floori(deep.size() * most / 100.0), deep.size() - 1)]))


## How many steps each tile of [param above] is from the nearest one whose terrain is 1 in [param starts] (by its place in the palette).
static func _steps_from(starts: PackedByteArray, above: WorldMap) -> PackedInt32Array:
	var from: PackedByteArray = PackedByteArray()
	from.resize(above.tiles.size())
	for tile: int in above.tiles.size():
		from[tile] = starts[above.tiles[tile]]
	return _steps_to(from, above)


## How many steps each tile of [param above] is from the nearest that is 1 in [param from]; as far as can be when there is none.
static func _steps_to(from: PackedByteArray, above: WorldMap) -> PackedInt32Array:
	var far: PackedInt32Array = PackedInt32Array()
	far.resize(above.tiles.size())
	far.fill(1 << 20)
	var line: PackedInt32Array = PackedInt32Array()
	for tile: int in above.tiles.size():
		if from[tile] == 1:
			far[tile] = 0
			line.append(tile)
	var index: int = 0
	while index < line.size():
		var here: Vector2i = Vector2i(line[index] % above.width, floori(float(line[index]) / above.width))
		for dy: int in range(-1, 2):
			for dx: int in range(-1, 2):
				var next: Vector2i = here + Vector2i(dx, dy)
				var tile: int = next.y * above.width + next.x
				if above.in_bounds(next) and far[tile] > far[line[index]] + 1:
					far[tile] = far[line[index]] + 1
					line.append(tile)
		index += 1
	return far


## A round blob of up to [param size] tiles grown from [param from] over tiles that are 1 in [param open], and takes them (0). Fewer when
## there is no more room.
static func _grow(from: Vector2i, size: int, open: PackedByteArray, map: WorldMap, rng: GameRng) -> Array[Vector2i]:
	var blob: Array[Vector2i] = [from]
	open[from.y * map.width + from.x] = 0
	var stuck: int = 0
	while blob.size() < size and stuck < size * 20:
		# From one of the older tiles more often, so it grows round.
		var here: Vector2i = blob[mini(rng.range_int(0, blob.size() - 1), rng.range_int(0, blob.size() - 1))]
		var next: Vector2i = here + Pathfinder.STRAIGHT[rng.range_int(0, 3)]
		var tile: int = next.y * map.width + next.x
		if not map.in_bounds(next) or open[tile] == 0:
			stuck += 1
			continue
		open[tile] = 0
		blob.append(next)
	return blob


## Takes [member SeaDef.strays] percent of the cold biome's tiles in [param tiles_of] out of it, in small spots, for the warm one.
static func _take_strays(sea: SeaDef, tiles_of: Dictionary[String, Array], above: WorldMap, rng: GameRng) -> Array[Vector2i]:
	var cold: String = sea.at_place(SeaDef.COLD).id
	var taken: Array[Vector2i] = []
	if sea.strays <= 0 or not tiles_of.has(cold):
		return taken
	var cells: Array[Vector2i] = []
	cells.assign(tiles_of[cold])
	var open: PackedByteArray = PackedByteArray()
	open.resize(above.tiles.size())
	for cell: Vector2i in cells:
		open[cell.y * above.width + cell.x] = 1
	var wanted: int = roundi(cells.size() * sea.strays / 100.0)
	for _try: int in wanted * 4:
		if taken.size() >= wanted:
			break
		var from: Vector2i = cells[rng.range_int(0, cells.size() - 1)]
		if open[from.y * above.width + from.x] == 1:
			taken.append_array(_grow(from, mini(rng.range_int(sea.stray_size.x, sea.stray_size.y), wanted - taken.size()), open, above, rng))
	# What is taken is no longer open.
	tiles_of[cold] = cells.filter(func(cell: Vector2i) -> bool: return open[cell.y * above.width + cell.x] == 1)
	return taken


## Lays [param count] of [param towns] on [param map], each around a tile of [param edge] (its biome), over any water but the patches and [param rim]
## tiles around them; then the few tiles that lie alone.
static func _settle(map: WorldMap, towns: SeaDef.Settlements, edge: Array[Vector2i], wet: PackedByteArray, patchy: PackedByteArray, rim: int, count: int,
		rng: GameRng) -> void:
	var open: PackedByteArray = PackedByteArray()
	open.resize(wet.size())
	var from_patch: PackedInt32Array = _steps_to(patchy, map)
	for tile: int in wet.size():
		open[tile] = 1 if wet[tile] == 1 and from_patch[tile] > rim else 0
	var middles: Array[Vector2i] = []
	for _town: int in count:
		var from: Vector2i = _far_spot(edge, middles, TOWNS_APART, open, map, rng)
		if from == WorldGenerator.NONE:
			break
		middles.append(from)
		var halls: int = rng.range_int(towns.size.x, towns.size.y)
		# The first to grow lie in the middle: the halls. Those around them are open ground, so one can walk between.
		var blob: Array[Vector2i] = _grow(from, roundi(halls * 1.8), open, map, rng)
		for index: int in blob.size():
			map.set_terrain(blob[index], towns.ground if index < halls else towns.around)
	for _hall: int in roundi(count * towns.alone / 100.0):
		var from: Vector2i = _far_spot(edge, middles, ALONE_APART, open, map, rng)
		if from == WorldGenerator.NONE:
			break
		middles.append(from)
		map.set_terrain(from, towns.ground)


## A random tile of [param cells] that is still [param open] and at least [param apart] tiles from all [param others]; [constant
## WorldGenerator.NONE] when none was found.
static func _far_spot(cells: Array[Vector2i], others: Array[Vector2i], apart: int, open: PackedByteArray, map: WorldMap, rng: GameRng) -> Vector2i:
	for _try: int in TRIES:
		var spot: Vector2i = cells[rng.range_int(0, cells.size() - 1)]
		if open[spot.y * map.width + spot.x] == 1 and not others.any(func(other: Vector2i) -> bool:
				return maxi(absi(other.x - spot.x), absi(other.y - spot.y)) < apart):
			return spot
	return WorldGenerator.NONE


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


## The biome of [param cell], [param from_patch] steps from the nearest patch (0: in it) and [param out] tiles out at sea.
static func _biome_at(sea: SeaDef, above: WorldMap, cell: Vector2i, from_patch: int, chill: FastNoiseLite, out: float,
		rims: Vector2) -> SeaDef.Biome:
	if from_patch == 0:
		return sea.at_place(SeaDef.PATCHES)
	var terrain_id: String = above.terrain_at(cell)
	if out > rims.y or from_patch <= sea.patch_rim:
		return sea.at_place(SeaDef.DEEP)
	if out > rims.x:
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


## The tiles of the biome that lies in patches (1): blobs in the deep ([param depths]: 1), far from each other and rather in its middle than at its
## edge. Where the deep has no room for one, the last of them start in it and grow on beneath the open sea ([param open_sea]: 1): the deep follows them
## ([method make]).
static func _patches(sea: SeaDef, above: WorldMap, wet: PackedByteArray, depths: PackedByteArray, open_sea: PackedByteArray, rng: GameRng,
		side: float) -> PackedByteArray:
	var taken: PackedByteArray = PackedByteArray()
	taken.resize(wet.size())
	if sea.at_place(SeaDef.PATCHES) == null:
		return taken
	# Water so narrow that it has no deep: anywhere in it.
	var room: PackedByteArray = depths if depths.has(1) else wet
	var outside: PackedByteArray = PackedByteArray()
	outside.resize(wet.size())
	for tile: int in wet.size():
		outside[tile] = 1 - room[tile]
	var inside: PackedInt32Array = _steps_to(outside, above)
	var middles: Array[Vector2i] = []
	var count: int = patch_count(sea, wet.count(1), side)
	var apart: float = maxf(above.width / (count + 1.0), 8.0)
	# From deep inside to its edge, and once more with less room between them and beneath all of the open sea.
	for depth: int in range(sea.patch_rim * 2, -2, -1):
		var last: bool = depth < 0
		var spots: Array[Vector2i] = []
		var open: PackedByteArray = PackedByteArray()
		open.resize(wet.size())
		for tile: int in wet.size():
			if taken[tile] == 1:
				continue
			open[tile] = 1 if room[tile] == 1 or (last and open_sea[tile] == 1) else 0
			if room[tile] == 1 and inside[tile] > depth:
				spots.append(Vector2i(tile % above.width, floori(float(tile) / above.width)))
		for _try: int in TRIES:
			if spots.is_empty() or middles.size() >= count:
				break
			var spot: Vector2i = spots[rng.range_int(0, spots.size() - 1)]
			if open[spot.y * above.width + spot.x] == 0 or middles.any(func(other: Vector2i) -> bool:
					return Vector2(other).distance_to(Vector2(spot)) < (apart / 2.0 if last else apart)):
				continue
			var size: int = rng.range_int(sea.patch_size.x, sea.patch_size.y)
			var blob: Array[Vector2i] = _grow(spot, size, open, above, rng)
			if blob.size() < size * ROOM and not last:
				# Its tiles stay closed: no other patch fits there either.
				continue
			middles.append(spot)
			for cell: Vector2i in blob:
				taken[cell.y * above.width + cell.x] = 1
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
