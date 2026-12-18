class_name Battlefield
extends RefCounted
## The grid one battle is fought on, built from the overworld tile: its size, the obstacles standing on it and
## where every unit deploys. It also tells moving units how far the nearest enemy is (see [method distances]).
##
## Columns run from the attacker's edge (x = 0) to the defender's edge (x = width - 1). Each side deploys its
## ranks from its own edge inward: back, then mid, then front, with an empty column between ranks. A rank
## with more units than the field is tall takes more columns, and the field grows wider to fit; big armies also
## make it taller ([member ContentDB.field_tallness]), so they meet on a broad front.
## Large beings ([member UnitDef.size] 2 or 3) take a block of size x size squares; in each rank the biggest
## stand nearest the enemy, in strips as wide as they are. A unit's deployment square is its top-left square.
## Terrain obstacles are scattered over the middle; a site's layout adds objects in the defender's half and
## may raise a wall line with a gate two columns in front of the defender.

## Distance for a square that cannot be reached.
const BLOCKED: int = 1 << 29
## Movement cost of a square with a unit on it: others prefer to go around.
const CROWD_COST: int = 2
## Hit points of an obstacle per extra square of detour it is worth, when deciding to break through it.
const HP_PER_STEP: float = 5.0
const NEIGHBOURS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]
## [constant NEIGHBOURS] as separate x and y steps, for the fast distance map.
const STEP_X: PackedInt32Array = [1, -1, 0, 0, 1, 1, -1, -1]
const STEP_Y: PackedInt32Array = [0, 0, 1, -1, 1, -1, 1, -1]

## One object standing on a square.
class Obstacle:
	var id: int = 0
	var def: BattleObjectDef
	var cell: Vector2i = Vector2i.ZERO
	var hp: int = 1

	func to_dict() -> Dictionary:
		return {"oid": id, "def": def.id, "x": cell.x, "y": cell.y, "hp": hp}

var width: int = 28
var height: int = 20
var terrain_id: String = ""
var layout_id: String = ""
## Obstacles by square.
var obstacles: Dictionary[Vector2i, Obstacle] = {}
## Column of the wall line, or -1 when there is none.
var wall_x: int = -1
## Open columns behind each army: fleeing units leave the battle when they reach them.
var margin: int = 0
## Starting square of each unit (its top-left square), by unit id.
var deployment: Dictionary[int, Vector2i] = {}
## Footprint of each unit wider than one square, by unit id (missing = 1).
var sizes: Dictionary[int, int] = {}


## Builds the field for a battle on [param on_terrain] with the site layout [param with_layout] ("" for none).
## [param attacker_ranks] and [param defender_ranks] map a rank to the unit ids standing in it, in placing order.
## [param unit_sizes] gives the footprint of units bigger than one square, by unit id.
static func build(content: ContentDB, rng: GameRng, on_terrain: String, with_layout: String,
		attacker_ranks: Dictionary[String, PackedInt32Array], defender_ranks: Dictionary[String, PackedInt32Array],
		unit_sizes: Dictionary[int, int] = {}) -> Battlefield:
	var field: Battlefield = Battlefield.new()
	field.sizes = unit_sizes
	field.terrain_id = on_terrain
	field.layout_id = with_layout
	# Taller for big armies, growing with the square root of the squares the bigger side covers, so a big army
	# stands on a broad front instead of a long thin line.
	var biggest: int = maxi(field._squares(attacker_ranks), field._squares(defender_ranks))
	field.height = clampi(ceili(content.field_tallness * sqrt(float(biggest))), content.field_height, content.field_height_max)
	field.margin = content.field_margin
	var depth: int = field._depth(attacker_ranks) + field._depth(defender_ranks)
	field.width = maxi(content.min_field_width, depth + content.middle_gap + 2) + field.margin * 2
	var attacker_front: int = field._deploy(attacker_ranks, 1 + field.margin, 1)
	var defender_front: int = field._deploy(defender_ranks, field.width - 2 - field.margin, -1)
	var layout: BattleLayoutDef = content.get_battle_layout(with_layout)
	var right_edge: int = defender_front - 2
	if layout != null and not layout.wall.is_empty():
		field.wall_x = defender_front - 2
		right_edge = field.wall_x - 1
		var gate_start: int = floori((field.height - layout.gate_size) / 2.0)
		for y: int in field.height:
			var is_gate: bool = y >= gate_start and y < gate_start + layout.gate_size
			field._add_obstacle(content.get_battle_object(layout.gate if is_gate else layout.wall), Vector2i(field.wall_x, y))
	var terrain: TerrainDef = content.get_terrain(on_terrain)
	var left_edge: int = attacker_front + 2
	if terrain != null:
		for scatter: BattleLayoutDef.Scatter in terrain.battle:
			field._scatter(content, rng, scatter, left_edge, right_edge)
			# The open ground behind the armies looks like the rest of the tile.
			field._scatter(content, rng, scatter, 0, field.margin - 1)
			field._scatter(content, rng, scatter, field.width - field.margin, field.width - 1)
	if layout != null:
		for scatter: BattleLayoutDef.Scatter in layout.scatter:
			field._scatter(content, rng, scatter, maxi(left_edge, floori(field.width / 2.0)), right_edge)
	return field


## Squares a side's units cover (a 3x3 being counts 9).
func _squares(ranks: Dictionary[String, PackedInt32Array]) -> int:
	var total: int = 0
	for rank: String in ranks:
		for unit_id: int in ranks[rank]:
			total += size_of(unit_id) * size_of(unit_id)
	return total


## Whether a unit at column [param x] has fled off [param side]'s end of the battle.
func escaped(x: int, side: int) -> bool:
	return x < margin if side == Battle.ATTACKER else x >= width - margin


func in_bounds(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < width and cell.y < height


func obstacle_at(cell: Vector2i) -> Obstacle:
	if not obstacles.has(cell):
		return null
	return obstacles[cell]


## Can a unit of [param side] break [param obstacle]? Defenders never break their own walls.
static func can_break(obstacle: Obstacle, side: int) -> bool:
	return not (obstacle.def.wall and side == Battle.DEFENDER)


## True when an obstacle with cover stands next to [param cell] on the side facing [param shooter].
func has_cover(cell: Vector2i, shooter: Vector2i) -> bool:
	var toward: int = signi(shooter.x - cell.x)
	if toward == 0:
		return false
	for dy: int in [-1, 0, 1]:
		var obstacle: Obstacle = obstacle_at(cell + Vector2i(toward, dy))
		if obstacle != null and obstacle.def.cover:
			return true
	return false


## For every square, the cost for a unit of [param side] to reach the nearest square in [param targets]
## (index y * width + x; [constant BLOCKED] when unreachable). Moving one square, diagonals included, costs 1;
## a square with a unit on it (a key of [param occupied]) costs more, and one with an obstacle costs its hit
## points' worth, since the unit must break it first. Walls are impassable for the defender.
func distances(targets: Array[Vector2i], side: int, occupied: Dictionary) -> PackedInt32Array:
	# Plain integer arrays instead of Vector2i lookups: this runs twice every battle round and was most of a
	# battle's cost.
	var costs: PackedInt32Array = _step_costs(side, occupied)
	var dist: PackedInt32Array = PackedInt32Array()
	dist.resize(width * height)
	dist.fill(BLOCKED)
	var buckets: Array[PackedInt32Array] = [PackedInt32Array()]
	for target: Vector2i in targets:
		var index: int = target.y * width + target.x
		if dist[index] != 0:
			dist[index] = 0
			buckets[0].append(index)
	var current: int = 0
	while current < buckets.size():
		var bucket: PackedInt32Array = buckets[current]
		var i: int = 0
		while i < bucket.size():
			var index: int = bucket[i]
			i += 1
			if dist[index] != current:
				continue
			var x: int = index % width
			@warning_ignore("integer_division")
			var y: int = (index - x) / width
			for step: int in 8:
				var next_x: int = x + STEP_X[step]
				var next_y: int = y + STEP_Y[step]
				if next_x < 0 or next_y < 0 or next_x >= width or next_y >= height:
					continue
				var next_index: int = next_y * width + next_x
				var cost: int = costs[next_index]
				if cost >= BLOCKED:
					continue
				var total: int = current + cost
				if total < dist[next_index]:
					dist[next_index] = total
					while buckets.size() <= total:
						buckets.append(PackedInt32Array())
					buckets[total].append(next_index)
		buckets[current] = PackedInt32Array()
		current += 1
	return dist


## What entering each square costs a unit of [param side] ([method _entry_cost] for the whole field at once).
func _step_costs(side: int, occupied: Dictionary) -> PackedInt32Array:
	var costs: PackedInt32Array = PackedInt32Array()
	costs.resize(width * height)
	costs.fill(1)
	for cell: Vector2i in occupied:
		if in_bounds(cell):
			costs[cell.y * width + cell.x] = 1 + CROWD_COST
	for cell: Vector2i in obstacles:
		if in_bounds(cell):
			costs[cell.y * width + cell.x] = _entry_cost(cell, side, occupied)
	return costs


func to_dict() -> Dictionary:
	var objects: Array[Dictionary] = []
	var cells: Array[Vector2i] = []
	cells.assign(obstacles.keys())
	cells.sort()
	for cell: Vector2i in cells:
		objects.append(obstacles[cell].to_dict())
	return {"width": width, "height": height, "terrain": terrain_id, "layout": layout_id, "wall_x": wall_x, "margin": margin,
		"objects": objects}


func _entry_cost(cell: Vector2i, side: int, occupied: Dictionary) -> int:
	var obstacle: Obstacle = obstacle_at(cell)
	if obstacle != null:
		if not can_break(obstacle, side):
			return BLOCKED
		return 1 + ceili(obstacle.hp / HP_PER_STEP)
	return 1 + (CROWD_COST if occupied.has(cell) else 0)


func size_of(unit_id: int) -> int:
	return sizes[unit_id] if sizes.has(unit_id) else 1


## Columns a side needs: the strips of each rank in use, and an empty column between ranks.
func _depth(ranks: Dictionary[String, PackedInt32Array]) -> int:
	var columns: int = 0
	var used: int = 0
	for rank: String in UnitDef.RANKS:
		var ids: PackedInt32Array = ranks[rank] if ranks.has(rank) else PackedInt32Array()
		if ids.is_empty():
			continue
		for strip: PackedInt32Array in _strips(ids):
			columns += size_of(strip[0])
		used += 1
	return columns + maxi(used - 1, 0)


## A rank's units split into strips, the one nearest the enemy first: units of one size per strip (the biggest
## first), as many as fit in the field's height.
func _strips(ids: PackedInt32Array) -> Array[PackedInt32Array]:
	var strips: Array[PackedInt32Array] = []
	for footprint: int in range(UnitDef.MAX_SIZE, 0, -1):
		var per_strip: int = maxi(floori(float(height) / footprint), 1)
		var strip: PackedInt32Array = PackedInt32Array()
		for unit_id: int in ids:
			if size_of(unit_id) != footprint:
				continue
			strip.append(unit_id)
			if strip.size() == per_strip:
				strips.append(strip)
				strip = PackedInt32Array()
		if not strip.is_empty():
			strips.append(strip)
	return strips


## Places a side's units, rank by rank, starting at column [param edge] and moving [param direction] toward the
## enemy. Returns the column of the side's front-most units.
func _deploy(ranks: Dictionary[String, PackedInt32Array], edge: int, direction: int) -> int:
	var x: int = edge
	var front: int = edge
	for rank: String in UnitDef.RANKS:
		var ids: PackedInt32Array = ranks[rank] if ranks.has(rank) else PackedInt32Array()
		if ids.is_empty():
			continue
		var strips: Array[PackedInt32Array] = _strips(ids)
		var width_used: int = 0
		for strip: PackedInt32Array in strips:
			width_used += size_of(strip[0])
		# Strips fill from the side nearest the enemy; offsets count from the rank's edge-side column.
		var offset: int = width_used
		for strip: PackedInt32Array in strips:
			var footprint: int = size_of(strip[0])
			offset -= footprint
			var left: int = x + offset if direction > 0 else x - offset - footprint + 1
			var top_row: int = floori((height - strip.size() * footprint) / 2.0)
			for index: int in strip.size():
				deployment[strip[index]] = Vector2i(left, maxi(top_row, 0) + index * footprint)
		front = x + (width_used - 1) * direction
		x += (width_used + 1) * direction
	return front


func _scatter(content: ContentDB, rng: GameRng, scatter: BattleLayoutDef.Scatter, x_from: int, x_to: int) -> void:
	var def: BattleObjectDef = content.get_battle_object(scatter.object)
	if def == null or x_to < x_from:
		return
	var count: int = scatter.count + roundi(scatter.density * (x_to - x_from + 1) * height)
	for _attempt: int in count * 4:
		if count <= 0:
			return
		var cell: Vector2i = Vector2i(rng.range_int(x_from, x_to), rng.range_int(0, height - 1))
		if obstacles.has(cell):
			continue
		_add_obstacle(def, cell)
		count -= 1


func _add_obstacle(def: BattleObjectDef, cell: Vector2i) -> void:
	var obstacle: Obstacle = Obstacle.new()
	obstacle.id = obstacles.size() + 1
	obstacle.def = def
	obstacle.cell = cell
	obstacle.hp = def.hp
	obstacles[cell] = obstacle
