class_name SeabedRegions
extends RefCounted
## Divides a world beneath the sea ([SeaDef]) into regions of its own ([RegionMap.seabed]) the way data/regions.json says.
##
## - Every region lies in one biome, about as large as its biome asks for ([member RegionsDef.Division.biomes]). A biome that lies in
##   patches makes one region of each patch.
## - Scraps of a biome too far from the rest of their region join the region around them, and so do regions left very small.
## - The solid rock under the land is a region for itself ([member RegionMap.rock]): nobody has anything there.
## - The main tile is that of the weightiest site, else one in the middle. Nobody lives there for now ([member RegionMap.Region.ocean]).

## Rounds in which the regions of a biome settle into an even shape, and how many tiles of it are looked at for that.
const ROUNDS: int = 6
const LOOKED_AT: int = 1200
## Pieces of a region with fewer tiles than this, apart from the rest of it, join a neighbour.
const SCRAP: int = 14
## So does a region with less than this share of the size its biome asks for.
const SMALLEST: float = 0.3


static func make(content: ContentDB, state: GameState, world: int, division: RegionsDef.Division) -> RegionMap:
	var map: WorldMap = state.worlds[world]
	var sea: SeaDef = content.get_world(map.def_id).sea
	var rng: GameRng = state.rng.derived(["regions", world])
	# The biome of each tile (its place in the list), -1 for rock, and the tiles of each.
	var biome_at: PackedInt32Array = PackedInt32Array()
	var cells: Array[PackedInt32Array] = []
	for _biome: int in sea.biomes.size():
		cells.append(PackedInt32Array())
	var by_terrain: PackedInt32Array = PackedInt32Array()
	for terrain_id: String in map.palette:
		by_terrain.append(sea.biomes.find(sea.biome_of(terrain_id)))
	for tile: int in map.tiles.size():
		var biome: int = by_terrain[map.tiles[tile]]
		biome_at.append(biome)
		if biome >= 0:
			cells[biome].append(tile)
	var tiles: PackedInt32Array = PackedInt32Array()
	tiles.resize(map.tiles.size())
	tiles.fill(-1)
	var wanted: PackedInt32Array = PackedInt32Array()
	for biome: int in sea.biomes.size():
		if cells[biome].is_empty():
			continue
		var size: int = division.biomes[sea.biomes[biome].id] if division.biomes.has(sea.biomes[biome].id) else division.size
		if sea.biomes[biome].place == SeaDef.PATCHES:
			for patch: PackedInt32Array in _pieces(biome_at, biome, map.width):
				for tile: int in patch:
					tiles[tile] = wanted.size()
				wanted.append(size)
			continue
		var middles: PackedVector2Array = _middles(cells[biome], map.width, maxi(roundi(cells[biome].size() / float(size)), 1), rng)
		var nearest: PackedInt32Array = _nearest_of(middles, cells[biome], map.width)
		for index: int in nearest.size():
			tiles[cells[biome][index]] = wanted.size() + nearest[index]
		for _middle: int in middles.size():
			wanted.append(size)
	if wanted.is_empty():
		return null
	_join_scraps(tiles, map.width, wanted.size())
	_join_small(tiles, map.width, wanted)
	return _numbered(content, state, world, tiles, rng)


## [param count] middles spread evenly over the tiles [param cells].
static func _middles(cells: PackedInt32Array, width: int, count: int, rng: GameRng) -> PackedVector2Array:
	var looked_at: PackedVector2Array = PackedVector2Array()
	var step: int = maxi(floori(float(cells.size()) / LOOKED_AT), 1)
	for index: int in range(0, cells.size(), step):
		looked_at.append(Vector2(cells[index] % width, floorf(float(cells[index]) / width)))
	# Each new one as far as can be from those there are.
	var middles: PackedVector2Array = PackedVector2Array([looked_at[rng.range_int(0, looked_at.size() - 1)]])
	var away: PackedFloat32Array = PackedFloat32Array()
	away.resize(looked_at.size())
	away.fill(INF)
	while middles.size() < mini(count, looked_at.size()):
		var farthest: int = 0
		for index: int in looked_at.size():
			away[index] = minf(away[index], looked_at[index].distance_squared_to(middles[-1]))
			if away[index] > away[farthest]:
				farthest = index
		middles.append(looked_at[farthest])
	for _round: int in ROUNDS:
		var sums: PackedVector2Array = PackedVector2Array()
		var counts: PackedInt32Array = PackedInt32Array()
		sums.resize(middles.size())
		counts.resize(middles.size())
		for spot: Vector2 in looked_at:
			var nearest: int = _nearest(middles, spot)
			sums[nearest] += spot
			counts[nearest] += 1
		for index: int in middles.size():
			if counts[index] > 0:
				middles[index] = sums[index] / counts[index]
	return middles


## [method _nearest] for each of the tiles [param cells], worked out on several cores.
static func _nearest_of(middles: PackedVector2Array, cells: PackedInt32Array, width: int) -> PackedInt32Array:
	var parts: Array[PackedInt32Array] = []
	for _part: int in Crew.shares():
		parts.append(PackedInt32Array())
	Crew.share(cells.size(), func(part: int, first: int, last: int) -> void:
		var found: PackedInt32Array = PackedInt32Array()
		for index: int in range(first, last):
			var tile: int = cells[index]
			found.append(_nearest(middles, Vector2(tile % width, floorf(float(tile) / width))))
		parts[part] = found)
	var all: PackedInt32Array = PackedInt32Array()
	for part: PackedInt32Array in parts:
		all.append_array(part)
	return all


static func _nearest(middles: PackedVector2Array, spot: Vector2) -> int:
	var best: int = 0
	var least: float = INF
	for index: int in middles.size():
		var away: float = middles[index].distance_squared_to(spot)
		if away < least:
			least = away
			best = index
	return best


## The connected pieces of the tiles that are [param number] in [param of], also over corners.
static func _pieces(of: PackedInt32Array, number: int, width: int) -> Array[PackedInt32Array]:
	var pieces: Array[PackedInt32Array] = []
	var seen: PackedByteArray = PackedByteArray()
	seen.resize(of.size())
	for start: int in of.size():
		if seen[start] == 0 and of[start] == number:
			pieces.append(_piece(of, start, width, seen))
	return pieces


## The connected tiles with the number of tile [param start] in [param of]; marks them in [param seen].
static func _piece(of: PackedInt32Array, start: int, width: int, seen: PackedByteArray) -> PackedInt32Array:
	var piece: PackedInt32Array = PackedInt32Array([start])
	seen[start] = 1
	var at: int = 0
	var number: int = of[start]
	var count: int = of.size()
	while at < piece.size():
		var here: int = piece[at]
		at += 1
		var x: int = here % width
		for dy: int in range(-width, width + 1, width):
			for dx: int in range(-1 if x > 0 else 0, 2 if x < width - 1 else 1):
				var next: int = here + dy + dx
				if next >= 0 and next < count and seen[next] == 0 and of[next] == number:
					seen[next] = 1
					piece.append(next)
	return piece


## The up to eight tiles around [param tile].
static func _around(tile: int, width: int, count: int) -> PackedInt32Array:
	var found: PackedInt32Array = PackedInt32Array()
	var x: int = tile % width
	for dy: int in range(-1, 2):
		for dx: int in range(-1, 2):
			var next: int = tile + dy * width + dx
			if (dx != 0 or dy != 0) and x + dx >= 0 and x + dx < width and next >= 0 and next < count:
				found.append(next)
	return found


## Small pieces of a region away from its largest one join the region they share the longest border with.
static func _join_scraps(tiles: PackedInt32Array, width: int, count: int) -> void:
	var seen: PackedByteArray = PackedByteArray()
	seen.resize(tiles.size())
	var pieces: Array[PackedInt32Array] = []
	var largest: PackedInt32Array = PackedInt32Array()
	largest.resize(count)
	largest.fill(-1)
	for start: int in tiles.size():
		if seen[start] == 1 or tiles[start] < 0:
			continue
		pieces.append(_piece(tiles, start, width, seen))
		var region: int = tiles[start]
		if largest[region] < 0 or pieces[-1].size() > pieces[largest[region]].size():
			largest[region] = pieces.size() - 1
	for index: int in pieces.size():
		if pieces[index].size() < SCRAP and largest[tiles[pieces[index][0]]] != index:
			_give(tiles, width, pieces[index])


static func _join_small(tiles: PackedInt32Array, width: int, wanted: PackedInt32Array) -> void:
	for region: int in wanted.size():
		var cells: PackedInt32Array = PackedInt32Array()
		var at: int = tiles.find(region)
		while at >= 0:
			cells.append(at)
			at = tiles.find(region, at + 1)
		if not cells.is_empty() and cells.size() < wanted[region] * SMALLEST:
			_give(tiles, width, cells)


## Gives the tiles [param cells] of one region to the one they share the longest border with; they stay when there is none.
static func _give(tiles: PackedInt32Array, width: int, cells: PackedInt32Array) -> void:
	var own: int = tiles[cells[0]]
	var borders: Dictionary[int, int] = {}
	var best: int = -1
	for tile: int in cells:
		for next: int in _around(tile, width, tiles.size()):
			var other: int = tiles[next]
			if other < 0 or other == own:
				continue
			borders[other] = (borders[other] if borders.has(other) else 0) + 1
			if best < 0 or borders[other] > borders[best]:
				best = other
	if best >= 0:
		for tile: int in cells:
			tiles[tile] = best


## The regions of [param tiles], numbered without gaps, the rock last, with their main tiles and names.
static func _numbered(content: ContentDB, state: GameState, world: int, tiles: PackedInt32Array, rng: GameRng) -> RegionMap:
	var map: WorldMap = state.worlds[world]
	var made: RegionMap = RegionMap.new()
	made.width = map.width
	made.seabed = true
	var numbers: Dictionary[int, int] = {}
	var sums: PackedVector2Array = PackedVector2Array()
	var counts: PackedInt32Array = PackedInt32Array()
	var stone: bool = false
	for tile: int in tiles.size():
		if tiles[tile] < 0:
			stone = true
			continue
		if not numbers.has(tiles[tile]):
			numbers[tiles[tile]] = numbers.size()
			sums.append(Vector2.ZERO)
			counts.append(0)
		tiles[tile] = numbers[tiles[tile]]
		sums[tiles[tile]] += Vector2(tile % map.width, floorf(float(tile) / map.width))
		counts[tiles[tile]] += 1
	made.rock = counts.size() if stone else -1
	# The weightiest site of each region, of those of a weight the one nearest its middle.
	var centres: Array[Vector2i] = []
	var best: PackedFloat32Array = PackedFloat32Array()
	best.resize(counts.size())
	best.fill(-INF)
	for _region: int in counts.size():
		centres.append(Vector2i.ZERO)
	for tile: int in tiles.size():
		var region: int = tiles[tile]
		if region < 0:
			continue
		var cell: Vector2 = Vector2(tile % map.width, floorf(float(tile) / map.width))
		var terrain: TerrainDef = content.get_terrain(map.palette[map.tiles[tile]])
		var score: float = -cell.distance_to(sums[region] / counts[region]) - (0.0 if terrain.passable else 1000.0)
		if score > best[region]:
			best[region] = score
			centres[region] = Vector2i(cell)
	for site: SiteState in state.sites_on(world):
		var region: int = tiles[site.pos.cell.y * map.width + site.pos.cell.x]
		var weight: int = content.regions.weight_of(content.get_site(site.def_id))
		if region < 0 or weight <= 0:
			continue
		var score: float = weight * 10000.0 - Vector2(site.pos.cell).distance_to(sums[region] / counts[region])
		if score > best[region]:
			best[region] = score
			centres[region] = site.pos.cell
	var open: PackedByteArray = PackedByteArray()
	var zones: PackedByteArray = PackedByteArray()
	open.resize(tiles.size())
	zones.resize(tiles.size())
	zones.fill(RegionMaker.OCEAN)
	for tile: int in tiles.size():
		open[tile] = 1 if tiles[tile] >= 0 else 0
		if stone and tiles[tile] < 0:
			tiles[tile] = made.rock
			if centres.size() == made.rock:
				centres.append(Vector2i(tile % map.width, floori(float(tile) / map.width)))
	made.tiles = tiles
	RegionMaker.describe(content, made, state, world, open, zones, centres, rng)
	return made
