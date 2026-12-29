class_name RegionMaker
extends RefCounted
## Divides a world into regions ([RegionMap]) the way data/regions.json says.
##
## 1. Centres are chosen: every player's home (not the NPC factions'), then the weightiest sites (towns, castles, villages ...), then empty
##    land, each far enough from the others. Where sites stand close together the centres do too, where there are
##    few they are far apart: small rich regions around the Capitolum, wide empty ones in the wilds.
## 2. All regions grow from their centres at once, over cheap ground first, so they meet at mountains and shores.
##    A lake goes whole to the region that reaches it first, and the shallows go to the land near them.
## 3. The open ocean is divided the same way for itself: no region has both land and ocean ([method _zones]).
## 4. Regions left with little land (or little ocean) join the neighbour they share the longest border with.
## 5. A world beneath the sea is divided another way ([SeabedRegions]).
##
## Uses random numbers of its own, made from the game's seed, so the land is the same with regions as without.

## A tile's cost is its terrain's times this, plus up to [constant WOBBLE] so borders wander.
const COST: int = 4
const WOBBLE: int = 12
## Centres are kept this many times the root of a region's size apart (with random spots packed as close as that
## allows, regions then have about that size).
const SPACING: float = 0.84
## Centres stand closer together where there are many sites and farther apart where there are few, within these.
const CLOSEST: float = 0.65
const FARTHEST: float = 1.45
## Sites are counted in blocks of this many tiles, each with the blocks around it.
const BLOCK: int = 7
## The zones regions never cross ([method _zones]).
const LAND: int = 0
const OCEAN: int = 1
## Regions with less than this share of the size in land join a neighbour; empty land that small is no centre.
const SMALLEST: float = 0.3
## The weight of a player's home among the candidates for centres.
const HOME: int = 1000
## The distance of a tile no region has reached.
const FAR: int = 1 << 30


## The regions of world [param world]; null when data/regions.json does not divide it.
static func make(content: ContentDB, state: GameState, world: int) -> RegionMap:
	var map: WorldMap = state.worlds[world]
	if not content.regions.divisions.has(map.def_id):
		return null
	var division: RegionsDef.Division = content.regions.divisions[map.def_id]
	if content.get_world(map.def_id).sea != null:
		return SeabedRegions.make(content, state, world, division)
	var rng: GameRng = state.rng.derived(["regions", world])
	var land: PackedByteArray = land_of(content, map)
	var centres: Array[Vector2i] = _centres(content, state, world, division, land, rng)
	if centres.is_empty():
		return null
	var lakes: Array[PackedInt32Array] = _lakes(map, land, division.lake)
	var zones: PackedByteArray = _zones(content, state, world, division, land, lakes, centres)
	var of_land: int = centres.size()
	centres.append_array(_ocean_centres(map, division, zones, rng))
	var made: RegionMap = RegionMap.new()
	made.width = map.width
	made.tiles = _grow(content, map, division, lakes, zones, centres, rng.next_seed())
	# What counts of each region: its land, or for the ocean's its water.
	var counted: PackedByteArray = land.duplicate()
	for tile: int in zones.size():
		if zones[tile] == OCEAN:
			counted[tile] = 1 - land[tile]
	var smallest: PackedInt32Array = PackedInt32Array()
	for index: int in centres.size():
		smallest.append(maxi(roundi((division.size if index < of_land else division.ocean) * SMALLEST), 1))
	_join_small(made, counted, zones, centres, smallest, _home_cells(state, world))
	describe(content, made, state, world, counted, zones, centres, rng)
	return made


## Which tiles of [param map] are land (1) rather than water (0).
static func land_of(content: ContentDB, map: WorldMap) -> PackedByteArray:
	var dry: PackedByteArray = PackedByteArray()
	var division: RegionsDef.Division = content.regions.divisions[map.def_id] if content.regions.divisions.has(map.def_id) else null
	for terrain_id: String in map.palette:
		dry.append(0 if division != null and division.water.has(terrain_id) else 1)
	var land: PackedByteArray = PackedByteArray()
	land.resize(map.tiles.size())
	for tile: int in map.tiles.size():
		land[tile] = dry[map.tiles[tile]]
	return land


static func _centres(content: ContentDB, state: GameState, world: int, division: RegionsDef.Division, land: PackedByteArray,
		rng: GameRng) -> Array[Vector2i]:
	var map: WorldMap = state.worlds[world]
	var room: PackedFloat32Array = _room(content, state, world, land)
	var blocks_wide: int = ceili(float(map.width) / BLOCK)
	# Land smaller than a region is an island, and stays one: each has a number and its tiles here.
	var isles: Array[PackedInt32Array] = []
	var big_enough: PackedInt32Array = _big_lands(map, land, maxi(roundi(division.size * SMALLEST), 1), division.size, isles)
	var taken: PackedByteArray = PackedByteArray()
	taken.resize(land.size())
	var centres: Array[Vector2i] = []
	var homes: Dictionary[Vector2i, bool] = _home_cells(state, world)
	# Homes first, however near each other; then sites from the weightiest, those of a weight in random order.
	var by_weight: Dictionary[int, Array] = {}
	for site: SiteState in state.sites_on(world):
		var weight: int = HOME if homes.has(site.pos.cell) else content.regions.weight_of(content.get_site(site.def_id))
		if weight > 0:
			if not by_weight.has(weight):
				by_weight[weight] = []
			by_weight[weight].append(site.pos.cell)
	var weights: Array[int] = by_weight.keys()
	weights.sort()
	weights.reverse()
	var candidates: Array[Vector2i] = []
	var homes_here: int = by_weight[HOME].size() if by_weight.has(HOME) else 0
	for weight: int in weights:
		var cells: Array = by_weight[weight]
		rng.shuffle(cells)
		candidates.append_array(cells)
	var wilds: Array[Vector2i] = []
	for tile: int in land.size():
		if big_enough[tile] > 0:
			wilds.append(Vector2i(tile % map.width, floori(float(tile) / map.width)))
	rng.shuffle(wilds)
	candidates.append_array(wilds)
	for index: int in candidates.size():
		var cell: Vector2i = candidates[index]
		var tile: int = cell.y * map.width + cell.x
		if index >= homes_here and (taken[tile] == 1 or big_enough[tile] == 0):
			continue
		centres.append(cell)
		if big_enough[tile] > 1:
			for other: int in isles[big_enough[tile] - 2]:
				taken[other] = 1
			continue
		var apart: float = SPACING * sqrt(division.size) * room[floori(float(cell.y) / BLOCK) * blocks_wide + floori(float(cell.x) / BLOCK)]
		var reach: int = floori(apart)
		for y: int in range(maxi(cell.y - reach, 0), mini(cell.y + reach + 1, map.height)):
			var half: int = floori(sqrt(maxf(apart * apart - (y - cell.y) * (y - cell.y), 0.0)))
			for x: int in range(maxi(cell.x - half, 0), mini(cell.x + half + 1, map.width)):
				taken[y * map.width + x] = 1
	return centres


## The tiles on world [param world] where players other than NPC factions have their home.
static func _home_cells(state: GameState, world: int) -> Dictionary[Vector2i, bool]:
	var homes: Dictionary[Vector2i, bool] = {}
	for player: PlayerState in state.players:
		var home: SiteState = state.get_site(player.home_site)
		if home != null and home.pos.world == world and not player.npc:
			homes[home.pos.cell] = true
	return homes


## Which part of the world each tile is in: [constant OCEAN] for deep water, but small patches of it and lakes;
## [constant LAND] for land and the shallows. Land the ocean cuts off from every centre gets one of its own (added to
## [param centres]) or, too small for that, counts as ocean, as do shallows without land.
static func _zones(content: ContentDB, state: GameState, world: int, division: RegionsDef.Division, land: PackedByteArray,
		lakes: Array[PackedInt32Array], centres: Array[Vector2i]) -> PackedByteArray:
	var map: WorldMap = state.worlds[world]
	var is_deep: PackedByteArray = PackedByteArray()
	for terrain_id: String in map.palette:
		is_deep.append(1 if division.deep.has(terrain_id) else 0)
	var zones: PackedByteArray = PackedByteArray()
	zones.resize(land.size())
	for tile: int in land.size():
		zones[tile] = OCEAN if is_deep[map.tiles[tile]] == 1 else LAND
	for lake: PackedInt32Array in lakes:
		for tile: int in lake:
			zones[tile] = LAND
	for patch: PackedInt32Array in _pieces(zones, OCEAN, map.width):
		if patch.size() < division.pocket:
			for tile: int in patch:
				zones[tile] = LAND
	var has_centre: Dictionary[int, bool] = {}
	for centre: Vector2i in centres:
		has_centre[centre.y * map.width + centre.x] = true
	var sites: Dictionary[int, int] = {}
	for site: SiteState in state.sites_on(world):
		sites[site.pos.cell.y * map.width + site.pos.cell.x] = content.regions.weight_of(content.get_site(site.def_id))
	for piece: PackedInt32Array in _pieces(zones, LAND, map.width):
		var ground: PackedInt32Array = PackedInt32Array()
		var reached: bool = false
		var sum: Vector2 = Vector2.ZERO
		for tile: int in piece:
			reached = reached or has_centre.has(tile)
			if land[tile] == 1:
				ground.append(tile)
				sum += Vector2(tile % map.width, floorf(float(tile) / map.width))
		if reached:
			continue
		if ground.size() < division.isle:
			for tile: int in piece:
				zones[tile] = OCEAN
			continue
		# The weightiest site, else the tile nearest the isle's middle.
		var best: int = ground[0]
		var best_score: float = -INF
		for tile: int in ground:
			var cell: Vector2 = Vector2(tile % map.width, floorf(float(tile) / map.width))
			var score: float = (sites[tile] if sites.has(tile) else 0) * 10000.0 - cell.distance_to(sum / ground.size())
			if score > best_score:
				best_score = score
				best = tile
		centres.append(Vector2i(best % map.width, floori(float(best) / map.width)))
	return zones


## The connected pieces of the tiles in zone [param zone], each as its tiles.
static func _pieces(zones: PackedByteArray, zone: int, width: int) -> Array[PackedInt32Array]:
	var pieces: Array[PackedInt32Array] = []
	var seen: PackedByteArray = PackedByteArray()
	seen.resize(zones.size())
	var count: int = zones.size()
	for start: int in count:
		if seen[start] == 1 or zones[start] != zone:
			continue
		var piece: PackedInt32Array = PackedInt32Array([start])
		seen[start] = 1
		var at: int = 0
		while at < piece.size():
			var here: int = piece[at]
			at += 1
			var x: int = here % width
			if x > 0 and seen[here - 1] == 0 and zones[here - 1] == zone:
				seen[here - 1] = 1
				piece.append(here - 1)
			if x < width - 1 and seen[here + 1] == 0 and zones[here + 1] == zone:
				seen[here + 1] = 1
				piece.append(here + 1)
			if here >= width and seen[here - width] == 0 and zones[here - width] == zone:
				seen[here - width] = 1
				piece.append(here - width)
			if here + width < count and seen[here + width] == 0 and zones[here + width] == zone:
				seen[here + width] = 1
				piece.append(here + width)
		pieces.append(piece)
	return pieces


## Random spots of the ocean, far enough apart, at least one in each piece of it.
static func _ocean_centres(map: WorldMap, division: RegionsDef.Division, zones: PackedByteArray, rng: GameRng) -> Array[Vector2i]:
	var found: Array[Vector2i] = []
	var apart: float = SPACING * sqrt(division.ocean)
	for piece: PackedInt32Array in _pieces(zones, OCEAN, map.width):
		var spots: Array[int] = []
		spots.assign(piece)
		rng.shuffle(spots)
		var here: Array[Vector2i] = []
		for tile: int in spots:
			var cell: Vector2i = Vector2i(tile % map.width, floori(float(tile) / map.width))
			var free: bool = true
			for other: Vector2i in here:
				if Vector2(other).distance_to(cell) < apart:
					free = false
					break
			if free:
				here.append(cell)
		found.append_array(here)
	return found


## How far apart centres stand in each block of the map, as a share of the usual distance: near where the land has
## more sites than the map's average, far where it has fewer.
static func _room(content: ContentDB, state: GameState, world: int, land: PackedByteArray) -> PackedFloat32Array:
	var map: WorldMap = state.worlds[world]
	var wide: int = ceili(float(map.width) / BLOCK)
	var tall: int = ceili(float(map.height) / BLOCK)
	var sites: PackedInt32Array = PackedInt32Array()
	var ground: PackedInt32Array = PackedInt32Array()
	sites.resize(wide * tall)
	ground.resize(wide * tall)
	var all_sites: int = 0
	var all_ground: int = 0
	for site: SiteState in state.sites_on(world):
		if content.regions.weight_of(content.get_site(site.def_id)) > 0:
			sites[floori(float(site.pos.cell.y) / BLOCK) * wide + floori(float(site.pos.cell.x) / BLOCK)] += 1
			all_sites += 1
	for tile: int in land.size():
		if land[tile] == 1:
			ground[floori(float(tile) / map.width / BLOCK) * wide + floori(float(tile % map.width) / BLOCK)] += 1
			all_ground += 1
	var usual: float = float(all_sites) / maxi(all_ground, 1)
	var room: PackedFloat32Array = PackedFloat32Array()
	for y: int in tall:
		for x: int in wide:
			var here: int = 0
			var around: int = 0
			for by: int in range(maxi(y - 1, 0), mini(y + 2, tall)):
				for bx: int in range(maxi(x - 1, 0), mini(x + 2, wide)):
					here += sites[by * wide + bx]
					around += ground[by * wide + bx]
			var density: float = float(here) / maxi(around, 1)
			room.append(clampf(sqrt(usual / maxf(density, 0.0001)), CLOSEST, FARTHEST))
	return room


## Which land tiles are part of a landmass of at least [param smallest] tiles: 0 for the others, 1, or for one of less than [param region]
## tiles its place in [param isles] and 2 more; [param isles] gets the tiles of each of those.
static func _big_lands(map: WorldMap, land: PackedByteArray, smallest: int, region: int, isles: Array[PackedInt32Array]) -> PackedInt32Array:
	var big: PackedInt32Array = PackedInt32Array()
	big.resize(land.size())
	var seen: PackedByteArray = PackedByteArray()
	seen.resize(land.size())
	var width: int = map.width
	var count: int = land.size()
	for start: int in count:
		if land[start] == 0 or seen[start] == 1:
			continue
		var mass: PackedInt32Array = PackedInt32Array([start])
		seen[start] = 1
		var at: int = 0
		while at < mass.size():
			var here: int = mass[at]
			at += 1
			var x: int = here % width
			if x > 0 and land[here - 1] == 1 and seen[here - 1] == 0:
				seen[here - 1] = 1
				mass.append(here - 1)
			if x < width - 1 and land[here + 1] == 1 and seen[here + 1] == 0:
				seen[here + 1] = 1
				mass.append(here + 1)
			if here >= width and land[here - width] == 1 and seen[here - width] == 0:
				seen[here - width] = 1
				mass.append(here - width)
			if here + width < count and land[here + width] == 1 and seen[here + width] == 0:
				seen[here + width] = 1
				mass.append(here + width)
		if mass.size() >= smallest:
			var number: int = 1
			if mass.size() < region:
				isles.append(mass)
				number = isles.size() + 1
			for tile: int in mass:
				big[tile] = number
	return big


## The waters of at most [param largest] tiles that lie inside the map, each as its tiles.
static func _lakes(map: WorldMap, land: PackedByteArray, largest: int) -> Array[PackedInt32Array]:
	var lakes: Array[PackedInt32Array] = []
	var seen: PackedByteArray = land.duplicate()
	for start: int in land.size():
		if seen[start] == 1:
			continue
		var water: PackedInt32Array = PackedInt32Array([start])
		seen[start] = 1
		var inside: bool = true
		var at: int = 0
		while at < water.size():
			var beside: PackedInt32Array = _beside(water[at], map.width, land.size())
			inside = inside and beside.size() == 4
			for next: int in beside:
				if seen[next] == 0:
					seen[next] = 1
					water.append(next)
			at += 1
		if inside and water.size() <= largest:
			lakes.append(water)
	return lakes


## The tiles left, right, above and below [param tile].
static func _beside(tile: int, width: int, count: int) -> PackedInt32Array:
	var found: PackedInt32Array = PackedInt32Array()
	if tile % width > 0:
		found.append(tile - 1)
	if tile % width < width - 1:
		found.append(tile + 1)
	if tile >= width:
		found.append(tile - width)
	if tile + width < count:
		found.append(tile + width)
	return found


## The centre (its index) whose region reaches each tile first, without crossing into another of [param zones].
static func _grow(content: ContentDB, map: WorldMap, division: RegionsDef.Division, lakes: Array[PackedInt32Array],
		zones: PackedByteArray, centres: Array[Vector2i], noise_seed: int) -> PackedInt32Array:
	var count: int = map.tiles.size()
	var by_terrain: PackedInt32Array = PackedInt32Array()
	for terrain_id: String in map.palette:
		var terrain: TerrainDef = content.get_terrain(terrain_id)
		var crossing: int = division.cross[terrain_id] if division.cross.has(terrain_id) else (terrain.move_cost if terrain != null else 1)
		by_terrain.append(clampi(crossing, 1, RegionsDef.MOST_CROSS) * COST)
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.seed = noise_seed
	noise.frequency = 0.16
	var costs: PackedInt32Array = PackedInt32Array()
	costs.resize(count)
	for tile: int in count:
		var wobble: float = noise.get_noise_2d(tile % map.width, floorf(float(tile) / map.width)) * 0.5 + 0.5
		costs[tile] = by_terrain[map.tiles[tile]] + clampi(floori(wobble * WOBBLE), 0, WOBBLE)
	# The lake each tile is part of (-1: none), and the region each lake belongs to once one has reached it.
	var lake_at: PackedInt32Array = PackedInt32Array()
	lake_at.resize(count)
	lake_at.fill(-1)
	for lake: int in lakes.size():
		for tile: int in lakes[lake]:
			lake_at[tile] = lake
	var lake_of: PackedInt32Array = PackedInt32Array()
	lake_of.resize(lakes.size())
	lake_of.fill(-1)
	# The tiles reached at each distance, in a ring as long as the dearest step.
	var ring_size: int = RegionsDef.MOST_CROSS * COST + WOBBLE + 1
	var ring: Array[PackedInt32Array] = []
	for _slot: int in ring_size:
		ring.append(PackedInt32Array())
	var regions: PackedInt32Array = PackedInt32Array()
	regions.resize(count)
	regions.fill(-1)
	var reached: PackedInt32Array = PackedInt32Array()
	reached.resize(count)
	reached.fill(FAR)
	var waiting: int = centres.size()
	for index: int in centres.size():
		var tile: int = centres[index].y * map.width + centres[index].x
		regions[tile] = index
		reached[tile] = 0
		ring[0].append(tile)
	var width: int = map.width
	var steps: PackedInt32Array = PackedInt32Array([-1, 1, -width, width])
	var distance: int = 0
	while waiting > 0:
		var now: PackedInt32Array = ring[distance % ring_size]
		ring[distance % ring_size] = PackedInt32Array()
		waiting -= now.size()
		for tile: int in now:
			if reached[tile] != distance:
				continue
			var region: int = regions[tile]
			var zone: int = zones[tile]
			var x: int = tile % width
			var here: int = lake_at[tile]
			if here >= 0 and lake_of[here] < 0:
				lake_of[here] = region
				for wet: int in lakes[here]:
					if regions[wet] != region:
						regions[wet] = -1
						reached[wet] = FAR
			for side: int in 4:
				var next: int = tile + steps[side]
				if (side == 0 and x == 0) or (side == 1 and x == width - 1) or next < 0 or next >= count or zones[next] != zone:
					continue
				if lake_at[next] >= 0 and lake_of[lake_at[next]] >= 0 and lake_of[lake_at[next]] != region:
					continue
				var there: int = distance + costs[next]
				if there < reached[next]:
					reached[next] = there
					regions[next] = region
					ring[there % ring_size].append(next)
					waiting += 1
		distance += 1
	return regions


## Joins regions with less than [param smallest] (by region) of the tiles that count ([param land]) to the neighbour
## in their zone with the longest shared border, and numbers those left again; [param centres] keeps only theirs.
## The regions of [param homes], and isles without such a neighbour, always stay.
static func _join_small(made: RegionMap, land: PackedByteArray, zones: PackedByteArray, centres: Array[Vector2i], smallest: PackedInt32Array,
		homes: Dictionary[Vector2i, bool]) -> void:
	var tiles: PackedInt32Array = made.tiles
	var sizes: PackedInt32Array = PackedInt32Array()
	sizes.resize(centres.size())
	for tile: int in tiles.size():
		sizes[tiles[tile]] += land[tile]
	var into: PackedInt32Array = PackedInt32Array(range(centres.size()))
	var count: int = tiles.size()
	for _pass: int in 8:
		var borders: Dictionary[int, Dictionary] = {}
		for tile: int in tiles.size():
			var own: int = tiles[tile]
			for side: int in 2:
				var next: int = tile + (1 if side == 0 else made.width)
				if next >= count or tiles[next] == own or zones[next] != zones[tile] or (side == 0 and next % made.width == 0):
					continue
				for pair: Vector2i in [Vector2i(own, tiles[next]), Vector2i(tiles[next], own)]:
					if sizes[pair.x] >= smallest[pair.x] or homes.has(centres[pair.x]):
						continue
					if not borders.has(pair.x):
						borders[pair.x] = {}
					var known: int = borders[pair.x][pair.y] if borders[pair.x].has(pair.y) else 0
					borders[pair.x][pair.y] = known + 1
		if borders.is_empty():
			break
		var busy: Dictionary[int, bool] = {}
		var small: Array[int] = borders.keys()
		small.sort()
		for region: int in small:
			var best: int = -1
			for other: int in borders[region]:
				if best < 0 or borders[region][other] > borders[region][best] or (borders[region][other] == borders[region][best] and other < best):
					best = other
			if busy.has(region) or busy.has(best):
				continue
			busy[region] = true
			busy[best] = true
			into[region] = best
			sizes[best] += sizes[region]
		for tile: int in tiles.size():
			tiles[tile] = into[tiles[tile]]
	var numbers: Dictionary[int, int] = {}
	var kept: Array[Vector2i] = []
	for index: int in centres.size():
		if into[index] == index:
			numbers[index] = kept.size()
			kept.append(centres[index])
	for tile: int in tiles.size():
		tiles[tile] = numbers[tiles[tile]]
	made.tiles = tiles
	centres.assign(kept)


## Gives every region its centre, middle, main terrain and a name no other has (while names last). [param land]: the
## tiles that count, of the ocean's regions their water.
static func describe(content: ContentDB, made: RegionMap, state: GameState, world: int, land: PackedByteArray, zones: PackedByteArray, centres: Array[Vector2i],
		rng: GameRng) -> void:
	var map: WorldMap = state.worlds[world]
	var sums: PackedVector2Array = PackedVector2Array()
	sums.resize(centres.size())
	# How many tiles each region has, and of each terrain.
	var sizes: PackedInt32Array = PackedInt32Array()
	sizes.resize(centres.size())
	var kinds: int = map.palette.size()
	var ground: PackedInt32Array = PackedInt32Array()
	ground.resize(centres.size() * kinds)
	for centre: Vector2i in centres:
		var region: RegionMap.Region = RegionMap.Region.new()
		region.centre = centre
		region.middle = centre
		region.ocean = zones[centre.y * map.width + centre.x] == OCEAN
		made.list.append(region)
	for tile: int in made.tiles.size():
		if land[tile] == 0:
			continue
		var index: int = made.tiles[tile]
		sizes[index] += 1
		sums[index] += Vector2(tile % map.width, floorf(float(tile) / map.width))
		ground[index * kinds + map.tiles[tile]] += 1
	var middles: PackedVector2Array = PackedVector2Array()
	for index: int in centres.size():
		made.list[index].land = sizes[index]
		middles.append(sums[index] / maxi(sizes[index], 1))
	# A name is about three tiles wide: tiles this near a site are only taken when a region has no others.
	var covered: PackedByteArray = PackedByteArray()
	covered.resize(land.size())
	for site: SiteState in state.sites_on(world):
		for x: int in range(maxi(site.pos.cell.x - 2, 0), mini(site.pos.cell.x + 3, map.width)):
			covered[site.pos.cell.y * map.width + x] = 1
	var nearest: PackedFloat32Array = PackedFloat32Array()
	nearest.resize(centres.size())
	nearest.fill(INF)
	for tile: int in made.tiles.size():
		if land[tile] == 0:
			continue
		var index: int = made.tiles[tile]
		var cell: Vector2 = Vector2(tile % map.width, floorf(float(tile) / map.width))
		var away: float = cell.distance_squared_to(middles[index]) + covered[tile] * 100000.0
		if away < nearest[index]:
			nearest[index] = away
			made.list[index].middle = Vector2i(cell)
	var used: Dictionary[String, bool] = {}
	for index: int in made.list.size():
		var region: RegionMap.Region = made.list[index]
		var most: int = 0
		for kind: int in map.palette.size():
			var tiles_of: int = ground[index * kinds + kind]
			if tiles_of > most:
				most = tiles_of
				region.terrain = map.palette[kind]
		var list: int = content.regions.names_for(region.terrain)
		for _try: int in 40:
			region.words = Vector3i(list, rng.range_int(0, content.regions.names[list].first.size() - 1),
				rng.range_int(0, content.regions.names[list].last.size() - 1))
			if not used.has(content.regions.name_of(region.words)):
				break
		used[content.regions.name_of(region.words)] = true
