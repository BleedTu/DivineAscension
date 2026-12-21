class_name RegionGenerator
extends RefCounted
## Makes the terrain of a world with a "regions" generator ([RegionLayoutDef]), as in Hell: the background
## terrain everywhere, each region a ragged blob around its (slightly moved) place, winding passages joining
## the regions, wider patches along the passages, narrow passages through walled regions (a mountain range)
## and a ragged border around the map. Uses only the [GameRng] it is given.
##
## Passages never cover a passable region; through a walled region (one with "passages") they are one tile
## wide, of the region's passage terrain. Every tile is tagged with the region it belongs to
## ([member Made.regions]), so sites can be placed by region.

## How many tiles a passage through a walled region reaches past it, looking for open ground to join.
const REACH_PAST: float = 1.7

## The map made, and the region of each tile ("" for the background, [constant RegionLayoutDef.PASSAGES] for
## passages and patches outside the regions).
class Made:
	var map: WorldMap
	var regions: Dictionary[Vector2i, String] = {}


## Makes [param def]'s world [param map_size] tiles big; [param ratio] times its base size's area (passages
## widen with the square root of the map's side, patches grow in number with its area).
static func make(def: WorldDef, rng: GameRng, map_size: Vector2i, ratio: float = 1.0) -> Made:
	var layout: RegionLayoutDef = def.layout
	var made: Made = Made.new()
	made.map = WorldMap.create(def.id, map_size.x, map_size.y, layout.fill)
	var size: Vector2 = Vector2(map_size)
	var widen: float = pow(ratio, 0.25)
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.seed = rng.next_seed()
	noise.frequency = 0.13
	noise.fractal_octaves = 2
	var margin: int = layout.border_width + layout.border_ragged
	# Each region's centre, moved a little at random.
	var centres: Dictionary[String, Vector2] = {}
	for region: RegionLayoutDef.Region in layout.regions:
		var shift: Vector2 = Vector2(rng.unit_float() * 2.0 - 1.0, rng.unit_float() * 2.0 - 1.0) * layout.jitter
		centres[region.id] = ((region.at + shift) * size).clamp(Vector2.ONE * (margin + 1), size - Vector2.ONE * (margin + 2))
	for region: RegionLayoutDef.Region in layout.regions:
		_paint_region(made, region, centres[region.id], region.size * size, noise, layout.ragged, rng)
	# Passages between regions, then wider patches along them.
	var walls: Dictionary[String, String] = {}
	for region: RegionLayoutDef.Region in layout.regions:
		if region.passage_count > 0:
			walls[region.id] = region.passage_terrain if not region.passage_terrain.is_empty() else layout.link_terrain
	var pairs: Array[PackedStringArray] = layout.link_pairs.duplicate()
	for _extra: int in layout.link_extra:
		if layout.regions.size() < 2:
			break
		var first: int = rng.range_int(0, layout.regions.size() - 1)
		var second: int = (first + rng.range_int(1, layout.regions.size() - 1)) % layout.regions.size()
		pairs.append(PackedStringArray([layout.regions[first].id, layout.regions[second].id]))
	var path_cells: Array[Vector2i] = []
	if not layout.link_terrain.is_empty():
		for pair: PackedStringArray in pairs:
			var width: int = roundi(rng.range_int(layout.link_width.x, layout.link_width.y) * widen)
			for cell: Vector2i in _wander(made.map, centres[pair[0]], centres[pair[1]], layout.link_wander, margin, rng):
				_carve(made, cell, width, layout.link_terrain, walls, path_cells)
	if not layout.patch_terrain.is_empty():
		for _patch: int in WorldDef.scaled(layout.patch_count, WorldDef.AREA, ratio):
			if path_cells.is_empty():
				break
			var at: Vector2i = path_cells[rng.range_int(0, path_cells.size() - 1)]
			var radius: float = float(rng.range_int(layout.patch_size.x, layout.patch_size.y))
			var offset: float = rng.unit_float() * 500.0
			for dy: int in range(-ceili(radius) - 1, ceili(radius) + 2):
				for dx: int in range(-ceili(radius) - 1, ceili(radius) + 2):
					var cell: Vector2i = at + Vector2i(dx, dy)
					var spread: float = Vector2(dx, dy).length() / radius + noise.get_noise_2d(cell.x + offset, cell.y + offset) * 0.4
					if spread < 1.0:
						_carve(made, cell, 1, layout.patch_terrain, {}, [])
	# Narrow passages through walled regions, out to the nearest open ground past them.
	for region: RegionLayoutDef.Region in layout.regions:
		if region.passage_count <= 0:
			continue
		var centre: Vector2 = centres[region.id]
		var radii: Vector2 = region.size * size
		for _passage: int in WorldDef.scaled(region.passage_count, WorldDef.SIDE, ratio):
			var angle: float = rng.unit_float() * TAU
			var aim: Vector2 = centre + Vector2(cos(angle) * radii.x, sin(angle) * radii.y) * REACH_PAST
			var target: Vector2 = Vector2(_open_ground_near(made, region.id, aim, walls)) + Vector2(0.5, 0.5)
			for cell: Vector2i in _wander(made.map, centre, target, layout.link_wander, margin, rng):
				_carve(made, cell, 1, layout.link_terrain, walls, path_cells)
	_paint_border(made, layout, noise)
	return made


## Paints [param region]'s ragged blob of half-sizes [param radii] (tiles) around [param centre].
static func _paint_region(made: Made, region: RegionLayoutDef.Region, centre: Vector2, radii: Vector2, noise: FastNoiseLite,
		ragged: float, rng: GameRng) -> void:
	var offset: float = rng.unit_float() * 1000.0
	var reach: Vector2i = Vector2i(ceili(radii.x * (1.0 + ragged)) + 1, ceili(radii.y * (1.0 + ragged)) + 1)
	var middle: Vector2i = Vector2i(floori(centre.x), floori(centre.y))
	for y: int in range(middle.y - reach.y, middle.y + reach.y + 1):
		for x: int in range(middle.x - reach.x, middle.x + reach.x + 1):
			var cell: Vector2i = Vector2i(x, y)
			if not made.map.in_bounds(cell):
				continue
			var spread: float = Vector2((x + 0.5 - centre.x) / maxf(radii.x, 0.5), (y + 0.5 - centre.y) / maxf(radii.y, 0.5)).length()
			if spread + noise.get_noise_2d(x + offset, y + offset) * ragged < 1.0 or cell == middle:
				made.map.set_terrain(cell, region.terrain)
				made.regions[cell] = region.id


## Carves passage terrain at [param cell], [param width] tiles wide, over the background and other passages.
## Passable regions are left as they are; in a walled region (in [param walls]) only [param cell] itself is
## carved, with that region's passage terrain.
static func _carve(made: Made, cell: Vector2i, width: int, terrain: String, walls: Dictionary[String, String],
		path_cells: Array[Vector2i]) -> void:
	var here: String = made.regions[cell] if made.regions.has(cell) else ""
	if walls.has(here):
		if made.map.in_bounds(cell):
			made.map.set_terrain(cell, walls[here])
		return
	for dy: int in width:
		for dx: int in width:
			var spot: Vector2i = cell + Vector2i(dx, dy)
			if not made.map.in_bounds(spot):
				continue
			var region: String = made.regions[spot] if made.regions.has(spot) else ""
			if region.is_empty() or region == RegionLayoutDef.PASSAGES:
				made.map.set_terrain(spot, terrain)
				made.regions[spot] = RegionLayoutDef.PASSAGES
				path_cells.append(spot)


## The open tile (a passage or another passable region) nearest [param aim], outside [param region_id].
static func _open_ground_near(made: Made, region_id: String, aim: Vector2, walls: Dictionary[String, String]) -> Vector2i:
	var best: Vector2i = Vector2i(floori(aim.x), floori(aim.y))
	var best_distance: float = INF
	# Ring by ring outward from the aim; once one is found, the nearest can still lie up to 1.5 times as far out
	# (a ring's corners are farther than its sides).
	var last_ring: int = maxi(made.map.width, made.map.height)
	var centre: Vector2i = best
	var ring: int = 0
	while ring <= last_ring:
		for cell: Vector2i in _ring_cells(centre, ring):
			if not made.regions.has(cell):
				continue
			var region: String = made.regions[cell]
			if region == region_id or walls.has(region):
				continue
			var distance: float = (Vector2(cell) + Vector2(0.5, 0.5)).distance_squared_to(aim)
			if distance < best_distance or (distance == best_distance and (cell.y < best.y or (cell.y == best.y and cell.x < best.x))):
				if best_distance == INF:
					last_ring = ceili(ring * 1.5) + 1
				best_distance = distance
				best = cell
		ring += 1
	return best


## The tiles [param ring] steps (by the longer side) from [param centre].
static func _ring_cells(centre: Vector2i, ring: int) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	if ring == 0:
		return [centre]
	for d: int in range(-ring, ring + 1):
		cells.append(centre + Vector2i(d, -ring))
		cells.append(centre + Vector2i(d, ring))
	for d: int in range(-ring + 1, ring):
		cells.append(centre + Vector2i(-ring, d))
		cells.append(centre + Vector2i(ring, d))
	return cells


## A winding line of tiles from [param from] to [param to], each step to a side neighbour, kept [param margin]
## tiles inside the map. It heads for waypoints pushed sideways from the straight line by up to
## [param wander] of its length, and now and then steps aside.
static func _wander(map: WorldMap, from: Vector2, to: Vector2, wander: float, margin: int, rng: GameRng) -> Array[Vector2i]:
	var low: Vector2i = Vector2i(margin, margin)
	var high: Vector2i = Vector2i(map.width - 1 - margin, map.height - 1 - margin)
	var length: float = from.distance_to(to)
	var side: Vector2 = (to - from).orthogonal().normalized() if length > 0.0 else Vector2.ZERO
	var waypoints: Array[Vector2] = [from]
	var stops: int = 1 + floori(length / 10.0)
	for index: int in range(1, stops):
		var share: float = float(index) / stops
		waypoints.append(from.lerp(to, share) + side * (rng.unit_float() * 2.0 - 1.0) * wander * length * 0.3)
	waypoints.append(to)
	var cell: Vector2i = Vector2i(floori(from.x), floori(from.y)).clamp(low, high)
	var cells: Array[Vector2i] = [cell]
	var limit: int = 4 * (map.width + map.height)
	for point: Vector2 in waypoints.slice(1):
		var goal: Vector2i = Vector2i(floori(point.x), floori(point.y)).clamp(low, high)
		var steps: int = 0
		while cell != goal and steps < limit:
			steps += 1
			var gap: Vector2i = goal - cell
			var step: Vector2i
			if rng.unit_float() < wander * 0.25:
				# A step aside, across the way it is heading.
				step = Vector2i(0, 1 if rng.unit_float() < 0.5 else -1) if absi(gap.x) >= absi(gap.y) \
					else Vector2i(1 if rng.unit_float() < 0.5 else -1, 0)
			elif rng.range_int(1, absi(gap.x) + absi(gap.y)) <= absi(gap.x):
				step = Vector2i(signi(gap.x), 0)
			else:
				step = Vector2i(0, signi(gap.y))
			cell = (cell + step).clamp(low, high)
			cells.append(cell)
	return cells


static func _paint_border(made: Made, layout: RegionLayoutDef, noise: FastNoiseLite) -> void:
	if layout.border_terrain.is_empty():
		return
	for y: int in made.map.height:
		for x: int in made.map.width:
			var depth: int = mini(mini(x, y), mini(made.map.width - 1 - x, made.map.height - 1 - y))
			# Slow noise along the edge, so the border bulges in and out in waves rather than tile by tile.
			var extra: int = floori((noise.get_noise_2d(x * 0.6 + 300.0, y * 0.6 - 300.0) + 1.0) * 0.5 * (layout.border_ragged + 1))
			if depth < layout.border_width + mini(extra, layout.border_ragged):
				var cell: Vector2i = Vector2i(x, y)
				made.map.set_terrain(cell, layout.border_terrain)
				made.regions.erase(cell)
