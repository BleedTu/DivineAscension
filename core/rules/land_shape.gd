class_name LandShape
extends RefCounted
## Bends the heights of a world's land into the shape its type asks for ([WorldTypeDef]), before terrain is laid on them: a sea in the
## middle with channels to the ocean, arms of the sea winding into the land, a strait with one bridge, or a broader ocean. Heights run from 0 (the
## deepest sea) to 1 (the highest peaks). Uses only the [GameRng] it is given.

## Heights: the middle of a sea, its shallows, land just above the water, and the highest a bridge of land rises.
const DEEP: float = 0.08
const SHALLOW: float = 0.24
const SHORE: float = 0.345
const BRIDGE_TOP: float = 0.58
## How far coasts wander from a smooth line, as a share of the sea's breadth, and how far a channel and a strait wind, as a share of the
## map's side.
const RAGGED: float = 0.42
const WINDING: float = 0.10
## The land ends a little inside the line where the ocean's drop begins; this makes up for it.
const COAST: float = 1.045
## How far an arm of the sea winds, as a share of its length.
const ARM_WINDING: float = 0.16
## Beyond this share of the way from the middle of the map to its border no coast is raised: the ocean is there.
const OCEAN: float = 0.84
## A ford is this many tiles longer (along the channel) than the channel is broad.
const FORD_LONG: float = 1.0
## Pieces of land smaller than this share of all of it are not worth a ford.
const LARGE: float = 0.05

var _type: WorldTypeDef
var _size: Vector2i
## Wander of the coasts, and of the lines that the arms, the channel and the strait follow.
var _coast: FastNoiseLite
var _lines: FastNoiseLite
var _middle: Vector2 = Vector2.ZERO
var _reach: Vector2 = Vector2.ONE
## The tiles of the channels and of the sea's arms (1).
var _dug: PackedByteArray = PackedByteArray()
## The ways of the channels, a point every half tile.
var _ways: Array[PackedVector2Array] = []
var _strait_half: float = 0.0
var _bridge_at: float = 0.0


## The shape of one world of [param size] tiles.
static func roll(type: WorldTypeDef, size: Vector2i, rng: GameRng) -> LandShape:
	var shape: LandShape = LandShape.new()
	shape._type = type
	shape._size = size
	var side: float = minf(size.x, size.y)
	shape._coast = _noise(rng, 7.0 / side)
	shape._lines = _noise(rng, 3.2 / side)
	shape._middle = Vector2(size) * Vector2(0.5 + rng.range_int(-7, 7) / 100.0, 0.5 + rng.range_int(-7, 7) / 100.0)
	if type.inland_sea.y > 0.0:
		shape._reach = Vector2(size) * Vector2(_between(type.inland_sea, rng), _between(type.inland_sea, rng))
		var toward: float = rng.range_int(0, 359)
		for index: int in type.channels:
			# Around the sea, but not evenly.
			var turn: float = toward + (index * 360.0 + (rng.range_int(-60, 60) if index > 0 else 0)) / type.channels
			shape._ways.append(shape._dig_channel(Vector2.from_angle(deg_to_rad(turn)), 777.0 + index * 90.0, rng))
	if type.inlets > 0:
		shape._dig_inlets(rng)
	if type.strait.y > 0.0:
		shape._strait_half = size.x * _between(type.strait, rng) * 0.5
		shape._bridge_at = size.y * rng.range_int(30, 70) / 100.0
	return shape


## The height at tile ([param x], [param y]), where it would be [param height].
func at(x: int, y: int, height: float) -> float:
	var bent: float = height
	if _type.land < 1.0:
		# The ocean's border drop ([WorldGenerator]) again, nearer the middle.
		var out: float = maxf(absf(x / (_size.x - 1.0) * 2.0 - 1.0), absf(y / (_size.y - 1.0) * 2.0 - 1.0)) / (sqrt(_type.land) * COAST)
		bent *= maxf(1.0 - pow(out, 7.0), 0.0)
	if _type.strait.y > 0.0:
		bent = _with_strait(x, y, bent)
	if _type.inland_sea.y > 0.0:
		var away: float = ((Vector2(x, y) - _middle) / _reach).length() + _coast.get_noise_2d(x, y) * RAGGED
		bent = _with_sea(away, bent, 1.45)
	return minf(bent, SHALLOW) if not _dug.is_empty() and _dug[y * _size.x + x] == 1 else bent


## [param height] near a sea whose coast is where [param away] is 1 (0 in its middle): deep in the middle, shallow at the coast, and land
## all around it, up to where [param away] is [param rim].
static func _with_sea(away: float, height: float, rim: float) -> float:
	if away < 1.0:
		return minf(height, lerpf(DEEP, 0.295, pow(clampf(away, 0.0, 1.0), 1.6)))
	return maxf(height, SHORE) if away < rim else height


func _with_strait(x: int, y: int, height: float) -> float:
	var line: float = _middle.x + _lines.get_noise_2d(y * 0.75, 311.0) * WINDING * 2.4 * _size.x
	var away: float = absf(x - line) / _strait_half + _coast.get_noise_2d(x, y) * RAGGED
	var over: float = absf(y - _bridge_at - _coast.get_noise_2d(x * 0.8, 97.0) * 6.0)
	if over < _type.bridge * 0.5 and absf(x - line) < _strait_half * 2.0:
		return clampf(height, SHORE + 0.02, BRIDGE_TOP)
	return _with_sea(away, height, 1.4 if absf(y / (_size.y - 1.0) * 2.0 - 1.0) < OCEAN else 0.0)


## Digs a channel from the inland sea to the border of the map, winding [param toward] there; [param own] tells its bends from others'.
## Returns its way.
func _dig_channel(toward: Vector2, own: float, rng: GameRng) -> PackedVector2Array:
	var way: PackedVector2Array = PackedVector2Array()
	var gone: float = 0.0
	var broad: float = _type.channel.x
	var last: Vector2 = _middle
	while true:
		# It starts inside the sea and ends far out in the ocean, and winds most in between.
		var here: Vector2 = _middle + toward * gone + _bend(toward, gone, own) * WINDING * minf(_size.x, _size.y) * smoothstep(0.0, _reach.length(), gone)
		if not Rect2(Vector2.ZERO, _size).has_point(here):
			break
		if fmod(gone, 6.0) < 0.5:
			broad = rng.range_int(_type.channel.x, _type.channel.y)
		_dig(last, here, broad)
		way.append(here)
		last = here
		gone += 0.5
	return way


## Joins the pieces of land the channels part, on [param map] once it has its terrain: a ford across each channel but the first where it
## joins two of them, as near the middle of its way as possible; across the first too when the land is in pieces even so. [param wet]:
## the terrain that is water.
func lay_fords(content: ContentDB, map: WorldMap, wet: PackedStringArray) -> void:
	for index: int in range(1, _ways.size()):
		_lay_ford(content, map, wet, _ways[index])
	if not _ways.is_empty():
		_lay_ford(content, map, wet, _ways[0])


## One ford across [param way], where it joins two large pieces of land; none when there is no such place.
func _lay_ford(content: ContentDB, map: WorldMap, wet: PackedStringArray, way: PackedVector2Array) -> void:
	var sizes: PackedInt32Array = PackedInt32Array()
	var pieces: PackedInt32Array = _pieces(content, map, sizes)
	var land: int = 0
	for size: int in sizes:
		land += size
	var fitting: PackedInt32Array = PackedInt32Array()
	for index: int in range(1, way.size() - 1):
		var aside: Vector2 = (way[index + 1] - way[index - 1]).normalized().orthogonal()
		var left: int = _bank(map, pieces, way[index], aside)
		var right: int = _bank(map, pieces, way[index], -aside)
		if left >= 0 and right >= 0 and left != right and mini(sizes[left], sizes[right]) >= land * LARGE:
			fitting.append(index)
	if fitting.is_empty():
		return
	var spot: Vector2 = way[fitting[floori(fitting.size() * 0.5)]]
	var half: float = (_type.channel.y + FORD_LONG) * 0.5 + 0.6
	for y: int in range(floori(spot.y - half), ceili(spot.y + half) + 1):
		for x: int in range(floori(spot.x - half), ceili(spot.x + half) + 1):
			var cell: Vector2i = Vector2i(x, y)
			if map.in_bounds(cell) and wet.has(map.terrain_at(cell)) and Vector2(x + 0.5, y + 0.5).distance_to(spot) <= half:
				map.set_terrain(cell, _type.ford)


## Which piece of land lies on the side [param aside] of a channel at [param here], where a ford there would reach it; -1 for none.
func _bank(map: WorldMap, pieces: PackedInt32Array, here: Vector2, aside: Vector2) -> int:
	for off: float in [_type.channel.y * 0.5 + 0.6, _type.channel.y * 0.5 + 1.1] as Array[float]:
		var cell: Vector2i = Vector2i((here + aside * off).floor())
		if map.in_bounds(cell) and pieces[cell.y * map.width + cell.x] >= 0:
			return pieces[cell.y * map.width + cell.x]
	return -1


## The pieces of land armies can walk about in on [param map]: which one each tile belongs to (-1 for none); [param sizes] gets their tiles.
static func _pieces(content: ContentDB, map: WorldMap, sizes: PackedInt32Array) -> PackedInt32Array:
	var walkable: PackedByteArray = PackedByteArray()
	for terrain_id: String in map.palette:
		walkable.append(1 if content.get_terrain(terrain_id).passable else 0)
	var found: PackedInt32Array = PackedInt32Array()
	found.resize(map.tiles.size())
	found.fill(-1)
	for first: int in map.tiles.size():
		if found[first] >= 0 or walkable[map.tiles[first]] == 0:
			continue
		var piece: PackedInt32Array = PackedInt32Array([first])
		found[first] = sizes.size()
		var index: int = 0
		while index < piece.size():
			var here: Vector2i = Vector2i(piece[index] % map.width, floori(float(piece[index]) / map.width))
			index += 1
			for step: Vector2i in Pathfinder.STRAIGHT:
				var next: Vector2i = here + step
				var tile: int = next.y * map.width + next.x
				if map.in_bounds(next) and found[tile] < 0 and walkable[map.tiles[tile]] == 1:
					found[tile] = sizes.size()
					piece.append(tile)
		sizes.append(piece.size())
	return found


## The sea's arms: spread around the map, each from the border inward, winding and ever narrower.
func _dig_inlets(rng: GameRng) -> void:
	var turn: float = rng.range_int(0, 359) * PI / 180.0
	for arm: int in _type.inlets:
		var angle: float = turn + (arm + rng.range_int(-25, 25) / 100.0) * TAU / _type.inlets
		var toward: Vector2 = -Vector2.from_angle(angle)
		# From the border of the map, a rectangle, not of a circle.
		var from: Vector2 = Vector2(_size) * 0.5
		var out: float = minf(from.x / maxf(absf(toward.x), 0.001), from.y / maxf(absf(toward.y), 0.001))
		var long: float = out * _between(_type.inlet_reach, rng)
		var gone: float = 0.0
		var last: Vector2 = from - toward * out
		while gone < long:
			var here: Vector2 = from + toward * (gone - out) + _bend(toward, gone, 100.0 + arm * 60.0) * ARM_WINDING * long * smoothstep(0.0, long * 0.5, gone)
			_dig(last, here, lerpf(_type.inlet_width.y, _type.inlet_width.x, sqrt(gone / long)))
			last = here
			gone += 0.5


## To which side of a line [param toward] somewhere its way bends after [param gone] tiles, and how much (about -2 to 2); [param own]
## tells lines apart.
func _bend(toward: Vector2, gone: float, own: float) -> Vector2:
	return toward.orthogonal() * _lines.get_noise_2d(gone * 1.7, own) * 2.4


## Digs from [param last] to [param here], [param broad] tiles across, without a gap.
func _dig(last: Vector2, here: Vector2, broad: float) -> void:
	var steps: int = maxi(ceili(last.distance_to(here) * 2.0), 1)
	for step: int in steps:
		_dig_hole(last.lerp(here, (step + 1.0) / steps), broad)


func _dig_hole(here: Vector2, broad: float) -> void:
	if _dug.is_empty():
		_dug.resize(_size.x * _size.y)
	var half: float = maxf(broad * 0.5, 0.75)
	for y: int in range(maxi(floori(here.y - half), 0), mini(ceili(here.y + half) + 1, _size.y)):
		for x: int in range(maxi(floori(here.x - half), 0), mini(ceili(here.x + half) + 1, _size.x)):
			if Vector2(x + 0.5, y + 0.5).distance_to(here) <= half:
				_dug[y * _size.x + x] = 1


static func _between(span: Vector2, rng: GameRng) -> float:
	return lerpf(span.x, span.y, rng.range_int(0, 100) / 100.0)


static func _noise(rng: GameRng, frequency: float) -> FastNoiseLite:
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.seed = rng.next_seed()
	noise.frequency = frequency
	noise.fractal_octaves = 2
	return noise
