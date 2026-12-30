class_name IslandMaker
extends RefCounted
## Raises the islands of a world ([IslandsDef]) out of the ocean around its land, and says where their sites stand.
##
## An island is one piece of land with a little shallow water around it and a ring of deep sea around that: the ring keeps it a region of its
## own ([RegionMaker]). Where the ocean is too narrow for it, the coast of the land gives way. Everything uses the [GameRng] it is given, one of
## its own, so the land is the same with islands as without but for its coasts.

## The rings around an island, in tiles: shallow water, then deep sea; where the land would begin behind that, one more of shallow water.
const SHALLOWS: int = 1
const DEEP: int = 4
const DEEP_SMALL: int = 3
## Maps smaller than this have the narrow ring.
const SMALL: int = 128
## No map smaller than this has islands.
const LEAST_SIDE: int = 64
## A region of its own needs so many tiles of land (data/regions.json "isle").
const LEAST_LAND: int = 14
## How many places are looked at for each island, and how much of the square around one may be land.
const TRIES: int = 90
const BITE: float = 0.42
## An island stays this share of the map's side away from the others, where it can.
const APART: float = 0.3
## How far its coast wanders from an oval, and how long that is (1: a circle).
const RAGGED: float = 0.55
const LONG: float = 1.45
## Tiles between two sites on an island, and of the border of the map that stay sea.
const SPACING: int = 1
const BORDER: int = 3

## One island.
class Island:
	## Which kind ([member IslandsDef.Kind.id]).
	var kind: String = ""
	var middle: Vector2i = Vector2i.ZERO
	## Its land.
	var tiles: Array[Vector2i] = []
	## Half its breadth, about, with the water that belongs to it.
	var reach: int = 0


## Raises islands on [param map], once it has its terrain but before its climate. [param bands]: the terrain by height; [param lowland]: the lowland's
## terrain by wetness ([param moisture]). [param asked]: how many, least and most, instead of the usual number ((0, 0): that).
static func raise(def: IslandsDef, map: WorldMap, bands: Array[WorldDef.Band], lowland: Array[WorldDef.Band], moisture: FastNoiseLite,
		asked: Vector2i, rng: GameRng) -> Array[Island]:
	var made: Array[Island] = []
	var side: int = mini(map.width, map.height)
	if side < LEAST_SIDE or bands.size() < 3:
		return made
	var share: float = minf(float(side) / def.full, 1.0)
	var numbers: Vector2i = asked if asked.y > 0 else def.count
	var count: int = maxi(roundi(rng.range_int(numbers.x, numbers.y) * sqrt(share)), 1)
	var coast: FastNoiseLite = _noise(rng, 0.17)
	var hills: FastNoiseLite = _noise(rng, 0.13)
	for kind: IslandsDef.Kind in _kinds(def, count, rng):
		var size: int = maxi(roundi(rng.range_int(kind.size.x, kind.size.y) * lerpf(share, 1.0, 0.25)), LEAST_LAND)
		var island: Island = null
		for shrink: float in [1.0, 0.7, 0.45] as Array[float]:
			island = _raise_one(map, bands, lowland, moisture, coast, hills, maxi(roundi(size * shrink), LEAST_LAND), made, rng)
			if island != null:
				break
		if island != null:
			island.kind = kind.id
			made.append(island)
	return made


## Which kinds of island there are, [param count] in all, the largest first: they find the least room.
static func _kinds(def: IslandsDef, count: int, rng: GameRng) -> Array[IslandsDef.Kind]:
	var picked: Array[IslandsDef.Kind] = []
	var number: Dictionary[String, int] = {}
	for kind: IslandsDef.Kind in def.kinds:
		number[kind.id] = 0
	for pass_of: int in 99:
		for kind: IslandsDef.Kind in def.kinds:
			if pass_of < kind.least and picked.size() < count:
				picked.append(kind)
				number[kind.id] += 1
	while picked.size() < count:
		var weights: int = 0
		for kind: IslandsDef.Kind in def.kinds:
			weights += kind.weight if number[kind.id] < kind.most else 0
		if weights <= 0:
			break
		var drawn: int = rng.range_int(1, weights)
		for kind: IslandsDef.Kind in def.kinds:
			drawn -= kind.weight if number[kind.id] < kind.most else 0
			if drawn <= 0:
				picked.append(kind)
				number[kind.id] += 1
				break
	var order: Array[IslandsDef.Kind] = []
	for kind: IslandsDef.Kind in def.kinds:
		for one: IslandsDef.Kind in picked:
			if one == kind:
				order.append(one)
	order.sort_custom(func(a: IslandsDef.Kind, b: IslandsDef.Kind) -> bool:
		return a.size.y > b.size.y or (a.size.y == b.size.y and def.kinds.find(a) < def.kinds.find(b)))
	return order


## Raises an island of about [param size] tiles where it takes the least from the land; null when there is no room for it.
static func _raise_one(map: WorldMap, bands: Array[WorldDef.Band], lowland: Array[WorldDef.Band], moisture: FastNoiseLite, coast: FastNoiseLite,
		hills: FastNoiseLite, size: int, others: Array[Island], rng: GameRng) -> Island:
	var side: int = mini(map.width, map.height)
	var ring: int = SHALLOWS + (DEEP if side >= SMALL else DEEP_SMALL)
	var long: float = lerpf(1.0, LONG, rng.range_int(0, 100) / 100.0)
	var turn: float = rng.range_int(0, 179) * PI / 180.0
	# What a wandering coast adds and takes about evens out.
	var half: Vector2 = Vector2(long, 1.0 / long) * sqrt(size / PI)
	var broad: int = ceili(maxf(half.x, half.y) * 1.25)
	var reach: int = broad + ring
	var middle: Vector2i = _room(map, bands, broad, reach, others, rng)
	if middle.x < 0:
		return null
	# How deep inside the island each tile lies: 1 in its middle, 0 at its coast.
	var inside: Dictionary[Vector2i, float] = {}
	for y: int in range(middle.y - broad, middle.y + broad + 1):
		for x: int in range(middle.x - broad, middle.x + broad + 1):
			var away: float = (Vector2(x - middle.x, y - middle.y).rotated(turn) / half).length()
			away += coast.get_noise_2d(x, y) * RAGGED * minf(away, 1.0)
			if away < 1.0:
				inside[Vector2i(x, y)] = 1.0 - away
	var tiles: Array[Vector2i] = _joined(inside, middle)
	if tiles.size() < LEAST_LAND:
		return null
	var island: Island = Island.new()
	island.middle = middle
	island.tiles = tiles
	island.reach = reach
	_lay_water(map, bands, tiles, ring)
	var low: int = _lowest_land(bands)
	var bottom: float = bands[low - 1].upper
	var top: float = bands[bands.size() - 2].upper
	for cell: Vector2i in tiles:
		# Hills and a mountain in the middle of the larger ones.
		var rise: float = inside[cell] * (0.75 + hills.get_noise_2d(cell.x, cell.y)) * clampf(size / 90.0, 0.45, 1.05)
		var terrain: String = _of(bands, clampf(lerpf(bottom, top, rise), bottom + 0.001, top + 0.01))
		if terrain == WorldDef.LOWLAND:
			terrain = _of(lowland, (moisture.get_noise_2d(cell.x, cell.y) + 1.0) * 0.5)
		map.set_terrain(cell, terrain)
	return island


## The middle for an island [param broad] tiles from its middle to its coast, [param reach] with the sea around it: open sea lies all the way
## to the border of the map, and of many such places it is one that takes little from the land and lies away from [param others]. (-1, -1) for none.
static func _room(map: WorldMap, bands: Array[WorldDef.Band], broad: int, reach: int, others: Array[Island], rng: GameRng) -> Vector2i:
	var wet: PackedByteArray = map.flags_of(PackedStringArray([bands[0].terrain, bands[1].terrain]))
	var near: int = broad + BORDER
	if near * 2 >= mini(map.width, map.height):
		return Vector2i(-1, -1)
	var best: Vector2i = Vector2i(-1, -1)
	var least: float = INF
	for _try: int in TRIES:
		var cell: Vector2i = Vector2i(rng.range_int(near, map.width - 1 - near), rng.range_int(near, map.height - 1 - near))
		# Rather near the border, where the ocean is: half of all places are pulled there.
		if _try % 2 == 0:
			var along: int = rng.range_int(0, 3)
			var off: int = near + rng.range_int(0, 5)
			cell = [Vector2i(cell.x, off), Vector2i(cell.x, map.height - 1 - off), Vector2i(off, cell.y), Vector2i(map.width - 1 - off, cell.y)][along]
		var apart: float = INF
		for other: Island in others:
			var between: Vector2i = (cell - other.middle).abs()
			apart = minf(apart, maxi(between.x, between.y) - other.reach - reach + 0.0)
		if apart < 0.0 or not _open_to_the_border(map, wet, cell, reach):
			continue
		var land: int = 0
		var seen: int = 0
		for y: int in range(maxi(cell.y - reach, 0), mini(cell.y + reach + 1, map.height), 2):
			for x: int in range(maxi(cell.x - reach, 0), mini(cell.x + reach + 1, map.width), 2):
				seen += 1
				land += 1 - wet[map.tiles[y * map.width + x]]
		var bite: float = land / maxf(seen, 1.0)
		var wide: float = APART * mini(map.width, map.height)
		var score: float = bite + 0.5 * maxf(1.0 - apart / wide, 0.0)
		if bite <= BITE and score < least:
			least = score
			best = cell
	return best


## Whether nothing but water lies between the sea around [param cell] and the nearest border of the map.
static func _open_to_the_border(map: WorldMap, wet: PackedByteArray, cell: Vector2i, reach: int) -> bool:
	var steps: Array[Vector2i] = [Vector2i.LEFT, Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN]
	var away: Array[int] = [cell.x, cell.y, map.width - 1 - cell.x, map.height - 1 - cell.y]
	var least: int = away.find(away.min())
	for tiles: int in range(mini(reach, away[least]), away[least] + 1):
		var here: Vector2i = cell + steps[least] * tiles
		if wet[map.tiles[here.y * map.width + here.x]] == 0:
			return false
	return true


## Those of [param inside] joined to [param middle], sorted, so an island is one piece of land.
static func _joined(inside: Dictionary[Vector2i, float], middle: Vector2i) -> Array[Vector2i]:
	var found: Array[Vector2i] = []
	if not inside.has(middle):
		return found
	var seen: Dictionary[Vector2i, bool] = {middle: true}
	found.append(middle)
	var index: int = 0
	while index < found.size():
		for step: Vector2i in Pathfinder.STRAIGHT:
			var next: Vector2i = found[index] + step
			if inside.has(next) and not seen.has(next):
				seen[next] = true
				found.append(next)
		index += 1
	found.sort()
	return found


## The sea around an island on [param tiles]: shallow beside it, then deep, [param ring] tiles in all; land right behind that gets shallows.
static func _lay_water(map: WorldMap, bands: Array[WorldDef.Band], tiles: Array[Vector2i], ring: int) -> void:
	var steps: Dictionary[Vector2i, int] = {}
	for cell: Vector2i in tiles:
		steps[cell] = 0
	var edge: Array[Vector2i] = tiles
	for far: int in range(1, ring + 2):
		var next: Array[Vector2i] = []
		for cell: Vector2i in edge:
			# Straight and slanting steps by turns: round, not square.
			for step: Vector2i in Pathfinder.STRAIGHT if far % 2 == 0 else Pathfinder.STRAIGHT + Pathfinder.DIAGONAL:
				var at: Vector2i = cell + step
				if not steps.has(at) and map.in_bounds(at):
					steps[at] = far
					next.append(at)
		for cell: Vector2i in next:
			if far <= ring:
				map.set_terrain(cell, bands[1].terrain if far <= SHALLOWS else bands[0].terrain)
			elif map.terrain_at(cell) != bands[0].terrain:
				map.set_terrain(cell, bands[1].terrain)
		edge = next


## The place of the first of [param bands] that is no water: the first below which there are two.
static func _lowest_land(bands: Array[WorldDef.Band]) -> int:
	for index: int in bands.size():
		if bands[index].terrain == WorldDef.LOWLAND:
			return maxi(index, 1)
	return mini(2, bands.size() - 1)


static func _of(bands: Array[WorldDef.Band], value: float) -> String:
	for band: WorldDef.Band in bands:
		if value < band.upper:
			return band.terrain
	return bands[bands.size() - 1].terrain


## Where what [param def] names stands on [param islands]: the first of each kind as near its island's middle as it gets, or at the coast. [param taken] gets
## their tiles.
static func settle(content: ContentDB, def: IslandsDef, map: WorldMap, islands: Array[Island], taken: Dictionary[Vector2i, bool],
		rng: GameRng) -> Array[WorldGenerator.Placement]:
	var placed: Array[WorldGenerator.Placement] = []
	for island: Island in islands:
		var ground: Array[Vector2i] = island.tiles.filter(func(cell: Vector2i) -> bool: return content.get_terrain(map.terrain_at(cell)).passable)
		for place: IslandsDef.Place in def.get_kind(island.kind).places:
			if place.chance < 100 and rng.range_int(1, 100) > place.chance:
				continue
			for _n: int in rng.range_int(place.count.x, place.count.y):
				var spots: Array[Vector2i] = ground.filter(func(cell: Vector2i) -> bool:
					return WorldGenerator.clear(taken, cell, SPACING) and (not place.coast or _at_the_sea(content, map, cell)))
				if spots.is_empty():
					break
				var kinds: Array = Array(place.sites)
				rng.shuffle(kinds)
				for kind: String in kinds:
					# What players build stands on the ground it is built on, here too.
					var build: SiteDef.Build = content.get_site(kind).build
					var fitting: Array[Vector2i] = spots.filter(func(cell: Vector2i) -> bool: return build == null or build.terrain.has(map.terrain_at(cell)))
					if fitting.is_empty():
						continue
					var one: WorldGenerator.Placement = WorldGenerator.Placement.new()
					one.site = kind
					one.cell = fitting[rng.range_int(0, fitting.size() - 1)]
					taken[one.cell] = true
					placed.append(one)
					break
	return placed


static func _at_the_sea(content: ContentDB, map: WorldMap, cell: Vector2i) -> bool:
	for step: Vector2i in Pathfinder.STRAIGHT:
		if map.in_bounds(cell + step) and not content.get_terrain(map.terrain_at(cell + step)).water.is_empty():
			return true
	return false


static func _noise(rng: GameRng, frequency: float) -> FastNoiseLite:
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.seed = rng.next_seed()
	noise.frequency = frequency
	noise.fractal_octaves = 2
	return noise
