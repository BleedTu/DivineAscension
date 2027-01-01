class_name Battlefield
extends RefCounted
## The grid one battle is fought on, built from the overworld tile: its size, the obstacles standing on it and
## where every unit deploys. It also tells moving units how far the nearest enemy is (see [method distances]).
##
## Columns run from the attacker's edge (x = 0) to the defender's edge (x = width - 1). The field's size comes
## from the troops alone, never from where they stand, so arranging them never changes it: big armies make it
## taller ([member ContentDB.field_tallness]), so they meet on a broad front, and deep ones wider. Behind each
## side lies open ground ([member margin]); in front of it, its zone ([member zones]): the columns its units
## may stand in, as deep as its troops need with room to spare ([constant ZONE_ROOM]). Between the two zones
## lies a strip nobody may stand in at the start ([member ContentDB.middle_gap] columns), where the terrain's
## obstacles and a site's wall stand; they are placed before the units, so they too stay where they are.
##
## By default each side stands in bands ([Band]): one per army, or one for armies merged together, their fronts
## at the front of the zone. Bands in the front line stand above and below each other; a band can also stand in
## a second line behind them. The rows of a line are shared out between its bands as their troops need (a band
## at least as tall as its biggest being), with an empty row between bands. Inside its band, an army deploys its
## ranks from the back: back, then mid, then front, with an empty column between ranks; a rank with more units
## than its band is tall takes more columns.
##
## Units their player placed ([Placing], [member UnitState.spot]) stand there instead, army by army, the
## highest-ranked commander's army first. An army whose spots do not fit the field (a smaller field after a
## split) moves into it as a block, its shape kept (squeezed only when taller or deeper than the zone); a unit
## whose square is taken (by an army placed before it) takes the nearest free square in its zone and is listed in
## [member displaced]. Units without a spot stand where their band puts them, or, when their army has placed
## units, by their rank beside them; when that square is taken, on the nearest free one.
## Large beings ([member UnitDef.size] 2 or 3) take a block of size x size squares; in each rank the biggest
## stand nearest the enemy, in strips as wide as they are. A unit's deployment square is its top-left square.
## Terrain obstacles are scattered over the middle; a site's layout adds objects in the defender's half and
## may raise a wall line with a gate right in front of the defender's zone. Units behind it with a ranged weapon stand on the
## wall when they stand beside it ([method height_at]); unless their player placed their army, those with one go there by
## themselves, from the gate outward ([method _man_the_wall]).
## A layout with a tower ([member BattleLayoutDef.tower]) stands inside the defender's zone instead: a room walled all around, its
## gate toward the attacker. Defenders stand in it or around it; everyone in it stands above those outside ([method above]).
## Armies nobody placed fill it by themselves, commanders and archers first ([method _fill_tower]).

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
## The room of a tower in the defender's zone, without its walls; no area when there is none, and how much harder those in it
## are to hit from outside, in percent.
var tower: Rect2i = Rect2i()
var _tower_height: int = 0
## The pieces of its gate, and whether it stands open now ([Sortie]): then anybody can walk through.
var gate: Array[Obstacle] = []
var gate_open: bool = false
## Squares with something that stings before the defenders ([member BattleLayoutDef.belt]), and what it is; null for none.
var belt: Dictionary[Vector2i, bool] = {}
var belt_of: BattleObjectDef = null
## Its first and its last column, and for how many rounds the defenders wait behind it.
var belt_columns: Vector2i = Vector2i(-1, -1)
var belt_patience: int = 0
## The ships it is fought on, and what is water; null on land ([Decks]).
var decks: Decks = null
## Open columns behind each army: fleeing units leave the battle when they reach them.
var margin: int = 0
## Starting square of each unit (its top-left square), by unit id.
var deployment: Dictionary[int, Vector2i] = {}
## Footprint of each unit wider than one square, by unit id (missing = 1).
var sizes: Dictionary[int, int] = {}
## The columns each side's units may stand in at the start, as (first, last): the attacker's, then the defender's.
var zones: Array[Vector2i] = [Vector2i.ZERO, Vector2i.ZERO]
## Units their player placed that could not stand on their spot (no room, or taken by an army placed before).
var displaced: PackedInt32Array = PackedInt32Array()


## One part of a side's line: the units of one army (or of the side's merged armies) by rank, in placing order,
## the line it stands in (0 the front line, 1 behind it) and its formation. [member top] and [member rows] are the rows it
## was given when the field was built.
class Band:
	var ranks: Dictionary[String, PackedInt32Array] = {}
	var line: int = 0
	var top: int = 0
	var rows: int = 0
	var shape: String = ArmyState.SHAPE_LINE
	## In a formation other than the line: its units' squares ([method Formations.cells]) and how deep it is.
	var cells: Dictionary[int, Vector2i] = {}
	var depth: int = 0
	## Its commanders, by id: they stand in the middle of their column.
	var heads: Dictionary[int, bool] = {}

	static func of(unit_ranks: Dictionary[String, PackedInt32Array], in_line: int = 0) -> Band:
		var band: Band = Band.new()
		band.ranks = unit_ranks
		band.line = in_line
		return band


## Empty rows between bands, and empty columns between a front line and the line behind it.
const BAND_GAP: int = 1
const LINE_GAP: int = 2
## A zone's room to spare beyond what its side needs at the default: this share of that depth, at least
## [constant ZONE_ROOM_MIN] columns.
const ZONE_ROOM: float = 0.5
const ZONE_ROOM_MIN: int = 4
## Columns in front of a gate where nothing stands in the way, and rows beside it.
const GATE_ROOM: Vector2i = Vector2i(8, 1)
## A gate is as many squares wide as its layout says on a field this tall, and wider on taller ones.
const GATE_FIELD: int = 20
## Columns of a zone a tower needs beside its room: its walls, and a free one before and behind it.
const TOWER_ROOM: int = 4


## Where players placed their units, for [method build_bands].
class Placing:
	## Saved spots by unit id ([member UnitState.spot]).
	var spots: Dictionary[int, Vector2i] = {}
	## Each unit's army, by unit id.
	var army_of: Dictionary[int, int] = {}
	## Army ids, the first placed first: it keeps its spots when another army wants the same squares.
	var order: PackedInt32Array = PackedInt32Array()
	## Units of one square with a ranged weapon, by id: they belong on a wall.
	var shooters: Dictionary[int, bool] = {}
	## Commanders, by id: the first into a tower.
	var leaders: Dictionary[int, bool] = {}
	## What each unit is (its def id), by unit id.
	var kind_of: Dictionary[int, String] = {}


## Builds the field for a battle on [param on_terrain] with the site layout [param with_layout] ("" for none),
## each side standing in one band. [param attacker_ranks] and [param defender_ranks] map a rank to the unit ids
## standing in it, in placing order. [param unit_sizes] gives the footprint of units bigger than one square.
static func build(content: ContentDB, rng: GameRng, on_terrain: String, with_layout: String,
		attacker_ranks: Dictionary[String, PackedInt32Array], defender_ranks: Dictionary[String, PackedInt32Array],
		unit_sizes: Dictionary[int, int] = {}) -> Battlefield:
	return build_bands(content, rng, on_terrain, with_layout, [Band.of(attacker_ranks)] as Array[Band],
		[Band.of(defender_ranks)] as Array[Band], unit_sizes)


## As [method build], each side standing in [param attacker_bands] / [param defender_bands], listed from the top,
## and units their players placed where [param placing] says (none: every unit where its band puts it).
## [param gap]: the empty columns between the sides (-1: [member ContentDB.middle_gap]).
static func build_bands(content: ContentDB, rng: GameRng, on_terrain: String, with_layout: String,
		attacker_bands: Array[Band], defender_bands: Array[Band], unit_sizes: Dictionary[int, int] = {},
		placing: Placing = null, gap: int = -1) -> Battlefield:
	var field: Battlefield = Battlefield.new()
	var middle_gap: int = gap if gap >= 0 else content.middle_gap
	field.sizes = unit_sizes
	field.terrain_id = on_terrain
	field.layout_id = with_layout
	# Taller for big armies, growing with the square root of the squares the bigger side covers, so a big army
	# stands on a broad front instead of a long thin line.
	var biggest: int = maxi(field._side_squares(attacker_bands), field._side_squares(defender_bands))
	field.height = clampi(ceili(content.field_tallness * sqrt(float(biggest))), content.field_height, content.field_height_max)
	field.height = maxi(field.height, UnitDef.MAX_SIZE)
	field.margin = content.field_margin
	# Each zone as deep as the deeper side needs standing in one band, with room to spare.
	var deepest: int = maxi(field._depth(Battlefield._all_ranks(attacker_bands), field.height),
		field._depth(Battlefield._all_ranks(defender_bands), field.height))
	var zone: int = deepest + maxi(ZONE_ROOM_MIN, ceili(deepest * ZONE_ROOM))
	zone = maxi(zone, ceili((content.min_field_width - middle_gap - 2) / 2.0))
	var layout: BattleLayoutDef = content.get_battle_layout(with_layout)
	if layout != null and layout.tower.x > 0:
		zone = maxi(zone, layout.tower.x + TOWER_ROOM)
	field.width = zone * 2 + middle_gap + 2 + field.margin * 2
	field.zones = [Vector2i(1 + field.margin, field.margin + zone),
		Vector2i(field.width - 1 - field.margin - zone, field.width - 2 - field.margin)]
	var right_edge: int = field.zones[1].x - 2
	if layout != null and layout.tower.x > 0:
		field._raise_tower(content, layout)
	elif layout != null and not layout.wall.is_empty():
		field.wall_x = field.zones[1].x - 1
		right_edge = field.wall_x - 1
		var gate_size: int = maxi(layout.gate_size, floori(layout.gate_size * field.height / float(GATE_FIELD)))
		var gate_start: int = floori((field.height - gate_size) / 2.0)
		for y: int in field.height:
			var is_gate: bool = y >= gate_start and y < gate_start + gate_size
			field._add_obstacle(content.get_battle_object(layout.gate if is_gate else layout.wall), Vector2i(field.wall_x, y))
			if is_gate:
				field.gate.append(field.obstacles[Vector2i(field.wall_x, y)])
	if layout != null and not layout.belt.is_empty():
		field.belt_of = content.get_battle_object(layout.belt)
		field.belt_columns = Vector2i(field.zones[1].x - 1 - layout.belt_deep, field.zones[1].x - 2)
		field.belt_patience = layout.belt_patience
		for x: int in range(field.zones[1].x - 1 - layout.belt_deep, field.zones[1].x - 1):
			for y: int in field.height:
				if rng.range_int(1, 100) <= layout.belt_share:
					field.belt[Vector2i(x, y)] = true
		right_edge = field.zones[1].x - 2 - layout.belt_deep
	var terrain: TerrainDef = content.get_terrain(on_terrain)
	var left_edge: int = field.zones[0].y + 2
	if terrain != null:
		for scatter: BattleLayoutDef.Scatter in terrain.battle:
			field._scatter(content, rng, scatter, left_edge, right_edge)
			# The open ground behind the armies looks like the rest of the tile.
			field._scatter(content, rng, scatter, 0, field.margin - 1)
			field._scatter(content, rng, scatter, field.width - field.margin, field.width - 1)
	if layout != null:
		for scatter: BattleLayoutDef.Scatter in layout.scatter:
			field._scatter(content, rng, scatter, maxi(left_edge, floori(field.width / 2.0)), right_edge)
	# Where each band puts its units, the fronts at the front of the zones.
	field._share_rows(attacker_bands)
	field._share_rows(defender_bands)
	if placing != null:
		field._take_shape(attacker_bands, Battle.ATTACKER, placing)
		field._take_shape(defender_bands, Battle.DEFENDER, placing)
	var attacker_depth: int = field._side_depth(attacker_bands)
	var defender_depth: int = field._side_depth(defender_bands)
	field._deploy_side(attacker_bands, maxi(field.zones[0].x, field.zones[0].y - attacker_depth + 1), 1)
	field._deploy_side(defender_bands, mini(field.zones[1].y, field.zones[1].x + defender_depth - 1), -1)
	field._place(attacker_bands, defender_bands, placing if placing != null else Placing.new())
	return field


## A field with only the size and zones of [param data] ([method to_dict]): enough to turn squares into spots
## and back, and to find free squares, where the field is shown.
static func frame_of(data: Dictionary) -> Battlefield:
	var field: Battlefield = Battlefield.new()
	field.width = DictRead.get_int(data, "width", field.width)
	field.height = DictRead.get_int(data, "height", field.height)
	field.margin = DictRead.get_int(data, "margin")
	var pairs: Array = DictRead.get_array(data, "zones")
	for side: int in mini(pairs.size(), 2):
		var pair: Array = pairs[side] if pairs[side] is Array else []
		if pair.size() == 2:
			field.zones[side] = Vector2i(roundi(DictRead.to_float(pair[0])), roundi(DictRead.to_float(pair[1])))
	var room: Array = DictRead.get_array(data, "tower")
	if room.size() == 4:
		field.tower = Rect2i(roundi(DictRead.to_float(room[0])), roundi(DictRead.to_float(room[1])), roundi(DictRead.to_float(room[2])), roundi(DictRead.to_float(room[3])))
		for object: Dictionary in DictRead.get_dict_array(data, "objects"):
			var there: Obstacle = Obstacle.new()
			there.cell = Vector2i(DictRead.get_int(object, "x"), DictRead.get_int(object, "y"))
			field.obstacles[there.cell] = there
	if data.has("decks"):
		field.decks = Decks.read(DictRead.get_dict(data, "decks"), field)
	return field


## The square a unit [param footprint] squares wide stands on (its top-left) for [param spot] on [param side]
## ([member UnitState.spot]: columns back from the front of its zone, rows from the middle).
func square_of(spot: Vector2i, footprint: int, side: int) -> Vector2i:
	var row: int = floori(height / 2.0) + spot.y
	if side == 0:
		return Vector2i(zones[0].y - spot.x - footprint + 1, row)
	return Vector2i(zones[1].x + spot.x, row)


## The spot ([member UnitState.spot]) of a unit [param footprint] squares wide standing on [param cell] on
## [param side].
func spot_of(cell: Vector2i, footprint: int, side: int) -> Vector2i:
	if among_ships():
		return decks.spot_of(cell)
	var row: int = cell.y - floori(height / 2.0)
	if side == 0:
		return Vector2i(zones[0].y - (cell.x + footprint - 1), row)
	return Vector2i(cell.x - zones[1].x, row)


## Whether the battle is fought among ships, or from the shore: then not the zones say where units may be placed, but the ships ([method Decks.holds]).
func among_ships() -> bool:
	return decks != null and not (decks.hulls.is_empty() and decks.shore_to < 0)


## Whether a unit [param footprint] squares wide may stand on [param cell] (its top-left) at the start: inside
## [param side]'s zone, on no obstacle and no other unit ([param taken]: squares already stood on). Among ships [param afloat]
## says whether it swims.
func fits(cell: Vector2i, footprint: int, side: int, taken: Dictionary[Vector2i, bool], afloat: bool = false) -> bool:
	var columns: Vector2i = _columns(side)
	if cell.x < columns.x or cell.x + footprint - 1 > columns.y or cell.y < 0 or cell.y + footprint > height:
		return false
	for dx: int in footprint:
		for dy: int in footprint:
			var square: Vector2i = cell + Vector2i(dx, dy)
			if taken.has(square) or obstacles.has(square):
				return false
	return not among_ships() or decks.holds(cell, footprint, side, afloat)


## The columns [param side] may stand in: its zone, or among ships any.
func _columns(side: int) -> Vector2i:
	return zones[side] if not among_ships() else Vector2i(0, width - 1)


## The free square nearest [param target] where a unit [param footprint] squares wide fits in [param side]'s
## zone, searching outward ring by ring; [param target] itself when nothing fits (a full zone).
func nearest_free(target: Vector2i, footprint: int, side: int, taken: Dictionary[Vector2i, bool], afloat: bool = false) -> Vector2i:
	var columns: Vector2i = _columns(side)
	var start: Vector2i = Vector2i(clampi(target.x, columns.x, columns.y - footprint + 1),
		clampi(target.y, 0, height - footprint))
	var reach: int = maxi(columns.y - columns.x, height) + 1
	for ring: int in reach:
		var best: Vector2i = Vector2i(-1, -1)
		var best_distance: int = 1 << 30
		for dy: int in range(-ring, ring + 1):
			for dx: int in range(-ring, ring + 1):
				if maxi(absi(dx), absi(dy)) != ring:
					continue
				var cell: Vector2i = start + Vector2i(dx, dy)
				var distance: int = (cell.x - target.x) * (cell.x - target.x) + (cell.y - target.y) * (cell.y - target.y)
				if distance < best_distance and fits(cell, footprint, side, taken, afloat):
					best = cell
					best_distance = distance
		if best.x >= 0:
			return best
	return start


## Places every unit from the bands' default squares and [param placing] (see the class notes).
func _place(attacker_bands: Array[Band], defender_bands: Array[Band], placing: Placing) -> void:
	var defaults: Dictionary[int, Vector2i] = deployment.duplicate()
	deployment.clear()
	displaced.clear()
	var taken: Dictionary[Vector2i, bool] = {}
	var side_of: Dictionary[int, int] = {}
	var rank_of: Dictionary[int, String] = {}
	# Each army's units, in band order, placed ones and the others apart.
	var spotted: Dictionary[int, PackedInt32Array] = {}
	var loose: PackedInt32Array = PackedInt32Array()
	for side: int in 2:
		for band: Band in (attacker_bands if side == 0 else defender_bands):
			for rank: String in UnitDef.RANKS:
				if not band.ranks.has(rank):
					continue
				for unit_id: int in band.ranks[rank]:
					side_of[unit_id] = side
					rank_of[unit_id] = rank
					if placing.spots.has(unit_id) and placing.army_of.has(unit_id):
						var army_id: int = placing.army_of[unit_id]
						var ids: PackedInt32Array = spotted[army_id] if spotted.has(army_id) else PackedInt32Array()
						ids.append(unit_id)
						spotted[army_id] = ids
					else:
						loose.append(unit_id)
	# Placed units, army by army: the block moved onto the field if it must, then square by square.
	var blocks: Dictionary[int, Rect2i] = {}
	for army_id: int in placing.order:
		if spotted.has(army_id):
			blocks[army_id] = _place_block(spotted[army_id], side_of[spotted[army_id][0]], placing, taken)
	_man_the_wall(loose, side_of, blocks, placing, taken)
	_fill_tower(loose, side_of, blocks, placing, taken)
	# The others: first those whose own square is free, then the rest on the nearest free one.
	var targets: Dictionary[int, Vector2i] = {}
	var waiting: PackedInt32Array = PackedInt32Array()
	for unit_id: int in loose:
		if deployment.has(unit_id):
			continue
		var army_id: int = placing.army_of[unit_id] if placing.army_of.has(unit_id) else -1
		var target: Vector2i = defaults[unit_id] if defaults.has(unit_id) else Vector2i.ZERO
		if blocks.has(army_id):
			target = _with_its_kind(unit_id, side_of[unit_id], rank_of, placing, taken)
			if target.x < 0:
				target = _beside(blocks[army_id], unit_id, side_of[unit_id], rank_of[unit_id])
		targets[unit_id] = target
		if fits(target, size_of(unit_id), side_of[unit_id], taken):
			_stand(unit_id, target, taken)
		else:
			waiting.append(unit_id)
	for unit_id: int in waiting:
		_stand(unit_id, nearest_free(targets[unit_id], size_of(unit_id), side_of[unit_id], taken), taken)


## Defenders behind a wall whose player placed nobody of their army send those of [param loose] who shoot onto it: beside
## the gate first, then outward; not behind the gate itself, where the others come and go.
func _man_the_wall(loose: PackedInt32Array, side_of: Dictionary[int, int], blocks: Dictionary[int, Rect2i], placing: Placing,
		taken: Dictionary[Vector2i, bool]) -> void:
	if wall_x < 0:
		return
	var rows: Array[int] = []
	for y: int in height:
		if not obstacles.has(Vector2i(wall_x, y)) or not gate.has(obstacles[Vector2i(wall_x, y)]):
			rows.append(y)
	var middle: float = (height - 1) / 2.0
	rows.sort_custom(func(a: int, b: int) -> bool:
		return absf(a - middle) < absf(b - middle) or (absf(a - middle) == absf(b - middle) and a < b))
	var next: int = 0
	for unit_id: int in loose:
		if side_of[unit_id] != Battle.DEFENDER or not placing.shooters.has(unit_id) \
				or (placing.army_of.has(unit_id) and blocks.has(placing.army_of[unit_id])):
			continue
		while next < rows.size() and not fits(Vector2i(wall_x + 1, rows[next]), 1, Battle.DEFENDER, taken):
			next += 1
		if next == rows.size():
			return
		_stand(unit_id, Vector2i(wall_x + 1, rows[next]), taken)


## Defenders whose player placed nobody of their army go into the tower as long as there is room: commanders, then those who
## shoot, not behind the gate where the others come and go, then the others.
func _fill_tower(loose: PackedInt32Array, side_of: Dictionary[int, int], blocks: Dictionary[int, Rect2i], placing: Placing,
		taken: Dictionary[Vector2i, bool]) -> void:
	if not tower.has_area():
		return
	for turn: int in 3:
		for unit_id: int in loose:
			if side_of[unit_id] != Battle.DEFENDER or deployment.has(unit_id) \
					or (placing.army_of.has(unit_id) and blocks.has(placing.army_of[unit_id])) \
					or (turn == 0 and not placing.leaders.has(unit_id)) or (turn == 1 and not placing.shooters.has(unit_id)):
				continue
			var spot: Vector2i = _room_for(unit_id, taken, turn == 0, turn < 2)
			if spot.x >= 0:
				_stand(unit_id, spot, taken)


## The first free square in the tower for [param unit_id], from the gate's side or ([param behind]) from the back; (-1, -1) for
## none. [param off_gate]: not in the rows of the gate.
func _room_for(unit_id: int, taken: Dictionary[Vector2i, bool], behind: bool, off_gate: bool) -> Vector2i:
	var footprint: int = size_of(unit_id)
	for step: int in tower.size.x - footprint + 1:
		var x: int = tower.end.x - footprint - step if behind else tower.position.x + step
		for y: int in range(tower.position.y, tower.end.y - footprint + 1):
			if off_gate and y + footprint > gate[0].cell.y and y <= gate[gate.size() - 1].cell.y:
				continue
			if fits(Vector2i(x, y), footprint, Battle.DEFENDER, taken):
				return Vector2i(x, y)
	return Vector2i(-1, -1)


## The tower of [param layout] in the middle of the defender's zone: walls around its room, the gate toward the attacker.
func _raise_tower(content: ContentDB, layout: BattleLayoutDef) -> void:
	tower = Rect2i(Vector2i(zones[1].x + 2, floori((height - layout.tower.y) / 2.0)), layout.tower)
	var wall: BattleObjectDef = content.get_battle_object(layout.wall)
	_tower_height = wall.height
	var around: Rect2i = tower.grow(1)
	var gate_start: int = tower.position.y + floori((tower.size.y - layout.gate_size) / 2.0)
	for y: int in range(around.position.y, around.end.y):
		for x: int in range(around.position.x, around.end.x):
			var cell: Vector2i = Vector2i(x, y)
			if tower.has_point(cell):
				continue
			var is_gate: bool = x == around.position.x and y >= gate_start and y < gate_start + layout.gate_size
			_add_obstacle(content.get_battle_object(layout.gate) if is_gate else wall, cell)
			if is_gate:
				gate.append(obstacles[cell])


## Places the units [param ids] of one army on [param side] at their spots, moved onto the field as a block when
## they do not fit it. Returns the block's squares.
func _place_block(ids: PackedInt32Array, side: int, placing: Placing, taken: Dictionary[Vector2i, bool]) -> Rect2i:
	var wanted: Dictionary[int, Vector2i] = {}
	var low: Vector2i = Vector2i(1 << 30, 1 << 30)
	var high: Vector2i = Vector2i(-(1 << 30), -(1 << 30))
	var biggest: int = 1
	for unit_id: int in ids:
		var cell: Vector2i = square_of(placing.spots[unit_id], size_of(unit_id), side)
		wanted[unit_id] = cell
		biggest = maxi(biggest, size_of(unit_id))
		low = low.min(cell)
		high = high.max(cell + Vector2i.ONE * (size_of(unit_id) - 1))
	var area: Rect2i = Rect2i(Vector2i(zones[side].x, 0), Vector2i(zones[side].y - zones[side].x + 1, height))
	var span: Vector2i = high - low + Vector2i.ONE
	# Squeezed toward its top-left only when bigger than the zone, then moved in, its shape kept.
	var squeeze: Vector2 = Vector2.ONE
	for axis: int in 2:
		if span[axis] > area.size[axis]:
			squeeze[axis] = float(area.size[axis] - biggest) / maxf(float(span[axis] - biggest), 1.0)
	var shift: Vector2i = Vector2i.ZERO
	var squeezed: Vector2i = Vector2i(mini(span.x, area.size.x), mini(span.y, area.size.y))
	for axis: int in 2:
		shift[axis] = clampi(low[axis], area.position[axis], area.end[axis] - squeezed[axis]) - low[axis]
	for unit_id: int in ids:
		var offset: Vector2 = Vector2(wanted[unit_id] - low) * squeeze
		var target: Vector2i = low + shift + Vector2i(floori(offset.x), floori(offset.y))
		var cell: Vector2i = target if fits(target, size_of(unit_id), side, taken) \
			else nearest_free(target, size_of(unit_id), side, taken)
		if cell != wanted[unit_id]:
			displaced.append(unit_id)
		_stand(unit_id, cell, taken)
	return Rect2i(low + shift, squeezed)


## The free square beside units of [param unit_id]'s kind in its army, or beside those of its rank when it is the first of its
## kind; (-1, -1) without either. Rather in their column, making the line longer, than behind them, and near their middle.
func _with_its_kind(unit_id: int, side: int, rank_of: Dictionary[int, String], placing: Placing, taken: Dictionary[Vector2i, bool]) -> Vector2i:
	var footprint: int = size_of(unit_id)
	var away: int = -1 if side == Battle.ATTACKER else 1
	for by_rank: bool in [false, true]:
		var kin: Array[int] = []
		var middle: Vector2 = Vector2.ZERO
		for other: int in deployment:
			if placing.army_of.has(other) and placing.army_of[other] == placing.army_of[unit_id] and not placing.leaders.has(other) \
					and (rank_of[other] == rank_of[unit_id] if by_rank else placing.kind_of[other] == placing.kind_of[unit_id]):
				kin.append(other)
				middle += Vector2(deployment[other])
		if kin.is_empty():
			continue
		middle /= kin.size()
		var best: Vector2i = Vector2i(-1, -1)
		var best_score: float = INF
		for other: int in kin:
			for step: Vector2i in NEIGHBOURS:
				# Next to the other's block, whatever the size of the two.
				var cell: Vector2i = deployment[other] + Vector2i(size_of(other) if step.x > 0 else step.x * footprint,
					size_of(other) if step.y > 0 else step.y * footprint)
				if not fits(cell, footprint, side, taken):
					continue
				var score: float = (cell - deployment[other]).length() + (0.0 if step.x == 0 else (float(height) if step.x == away else height * 2.0)) \
					+ middle.distance_to(cell)
				if score < best_score:
					best = cell
					best_score = score
		if best.x >= 0:
			return best
	return Vector2i(-1, -1)


## Where a unit without a spot stands in its army's placed [param block]: front-rank units at its front, back-rank
## ones at its back, the others in its middle; level with its middle row.
func _beside(block: Rect2i, unit_id: int, side: int, rank: String) -> Vector2i:
	var footprint: int = size_of(unit_id)
	var front: int = block.end.x - footprint if side == 0 else block.position.x
	var back: int = block.position.x if side == 0 else block.end.x - footprint
	var x: int = floori((front + back) / 2.0)
	match rank:
		UnitDef.FRONT:
			x = front
		UnitDef.BACK:
			x = back
	return Vector2i(x, block.position.y + floori((block.size.y - footprint) / 2.0))


func _stand(unit_id: int, cell: Vector2i, taken: Dictionary[Vector2i, bool]) -> void:
	deployment[unit_id] = cell
	for dx: int in size_of(unit_id):
		for dy: int in size_of(unit_id):
			taken[cell + Vector2i(dx, dy)] = true


## Every unit of [param bands] by rank, as if they stood in one band.
static func _all_ranks(bands: Array[Band]) -> Dictionary[String, PackedInt32Array]:
	var all: Dictionary[String, PackedInt32Array] = {}
	for band: Band in bands:
		for rank: String in band.ranks:
			var ids: PackedInt32Array = all[rank] if all.has(rank) else PackedInt32Array()
			ids.append_array(band.ranks[rank])
			all[rank] = ids
	return all


func _side_squares(bands: Array[Band]) -> int:
	var total: int = 0
	for band: Band in bands:
		total += _squares(band.ranks)
	return total


## The footprint of the biggest being in [param ranks] (1 when empty).
func _biggest(ranks: Dictionary[String, PackedInt32Array]) -> int:
	var found: int = 1
	for rank: String in ranks:
		for unit_id: int in ranks[rank]:
			found = maxi(found, size_of(unit_id))
	return found


## The bands of [param bands] in line [param line], top first.
static func _in_line(bands: Array[Band], line: int) -> Array[Band]:
	var found: Array[Band] = []
	for band: Band in bands:
		if band.line == line and not band.ranks.is_empty():
			found.append(band)
	return found


## Shares the field's rows out between the bands of each line, as the squares their troops cover need, each
## band at least as tall as its biggest being; sets each band's top row.
func _share_rows(bands: Array[Band]) -> void:
	for line: int in 2:
		var in_line: Array[Band] = _in_line(bands, line)
		if in_line.is_empty():
			continue
		var room: int = height - (in_line.size() - 1) * BAND_GAP
		var total: int = 0
		for band: Band in in_line:
			total += _squares(band.ranks)
		for band: Band in in_line:
			band.rows = maxi(_biggest(band.ranks), floori(float(room) * _squares(band.ranks) / maxf(float(total), 1.0)))
		var used: int = 0
		for band: Band in in_line:
			used += band.rows
		while used > room:
			var cut: Band = null
			for band: Band in in_line:
				if band.rows > _biggest(band.ranks) and (cut == null or band.rows - _biggest(band.ranks) > cut.rows - _biggest(cut.ranks)):
					cut = band
			if cut == null:
				break
			cut.rows -= 1
			used -= 1
		while used < room:
			var grow: Band = in_line[0]
			for band: Band in in_line:
				if float(_squares(band.ranks)) / band.rows > float(_squares(grow.ranks)) / grow.rows:
					grow = band
			grow.rows += 1
			used += 1
		var top: int = 0
		for band: Band in in_line:
			band.top = top
			top += band.rows + BAND_GAP


## Lays out the formations of [param bands] that are no plain line, in their rows. Behind a wall those who shoot are left out:
## they stand on it.
func _take_shape(bands: Array[Band], side: int, placing: Placing) -> void:
	var room: int = zones[side].y - zones[side].x + 1
	if not _in_line(bands, 0).is_empty() and not _in_line(bands, 1).is_empty():
		room = floori((room - LINE_GAP) / 2.0)
	for band: Band in bands:
		if band.shape == ArmyState.SHAPE_LINE or band.rows <= 0:
			continue
		var ranks: Dictionary[String, PackedInt32Array] = band.ranks
		if side == Battle.DEFENDER and wall_x >= 0:
			ranks = {}
			for rank: String in band.ranks:
				var staying: PackedInt32Array = PackedInt32Array()
				for unit_id: int in band.ranks[rank]:
					if not placing.shooters.has(unit_id):
						staying.append(unit_id)
				ranks[rank] = staying
		band.cells = Formations.cells(band.shape, ranks, placing.leaders, sizes, band.rows, room)
		band.depth = 1
		for unit_id: int in band.cells:
			band.depth = maxi(band.depth, band.cells[unit_id].x + size_of(unit_id))


func _band_depth(band: Band) -> int:
	return band.depth if band.depth > 0 else _depth(band.ranks, band.rows)


## Columns a side needs: its lines, each as deep as its deepest band, with the gap between lines.
func _side_depth(bands: Array[Band]) -> int:
	var columns: int = 0
	var lines: int = 0
	for line: int in 2:
		var deepest: int = 0
		for band: Band in _in_line(bands, line):
			deepest = maxi(deepest, _band_depth(band))
		if deepest > 0:
			columns += deepest
			lines += 1
	return columns + maxi(lines - 1, 0) * LINE_GAP


## Places a side's bands from column [param edge] toward the enemy ([param direction]): the line behind first,
## then the front line, the fronts of a line's bands level. Returns the column of the side's front-most units.
func _deploy_side(bands: Array[Band], edge: int, direction: int) -> int:
	var x: int = edge
	var front: int = edge
	for line: int in [1, 0]:
		var in_line: Array[Band] = _in_line(bands, line)
		var deepest: int = 0
		for band: Band in in_line:
			deepest = maxi(deepest, _band_depth(band))
		if deepest == 0:
			continue
		front = x + (deepest - 1) * direction
		for band: Band in in_line:
			if band.depth > 0:
				_deploy_shape(band, front, direction)
			else:
				_deploy(band.ranks, x + (deepest - _band_depth(band)) * direction, direction, band.top, band.rows, band.heads)
		x += (deepest + LINE_GAP) * direction
	return front


## Places a band in formation, its foremost units in column [param front]; those it has no square for aim at its middle.
func _deploy_shape(band: Band, front: int, direction: int) -> void:
	for rank: String in band.ranks:
		for unit_id: int in band.ranks[rank]:
			var at: Vector2i = band.cells[unit_id] if band.cells.has(unit_id) else Vector2i(floori(band.depth / 2.0), floori(band.rows / 2.0))
			deployment[unit_id] = Vector2i(front - at.x - size_of(unit_id) + 1 if direction > 0 else front + at.x, band.top + at.y)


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


## How much harder a unit on [param cell] is to hit from below, in percent: that of the wall it stands on, when it stands
## right behind a piece that still stands; 0 on the ground.
func height_at(cell: Vector2i) -> int:
	if wall_x < 0 or cell.x != wall_x + 1:
		return 0
	var piece: Obstacle = obstacle_at(Vector2i(wall_x, cell.y))
	return piece.def.height if piece != null and piece.def.wall else 0


## Whether there is a wall or a tower.
func walled() -> bool:
	return wall_x >= 0 or tower.has_area()


## Whether [param cell] lies behind the defenders' wall, or in their tower.
func inside(cell: Vector2i) -> bool:
	return tower.has_point(cell) if tower.has_area() else wall_x >= 0 and cell.x > wall_x


## How much harder a unit in the tower on [param cell] is to hit for a shooter on [param shooter], in percent: 0 for one who is in
## the tower too, or without a tower.
func above(cell: Vector2i, shooter: Vector2i) -> int:
	return _tower_height if tower.has_point(cell) and not tower.has_point(shooter) else 0


## Whether a wall that still stands lies between two units, each [param size] squares wide at its top-left square.
func walled_off(a: Vector2i, size_a: int, b: Vector2i, size_b: int) -> bool:
	if tower.has_area():
		if tower.has_point(a) == tower.has_point(b):
			return false
		var span: Rect2i = Rect2i(a, Vector2i.ONE * size_a).merge(Rect2i(b, Vector2i.ONE * size_b)).intersection(tower.grow(1))
		for y: int in range(span.position.y, span.end.y):
			for x: int in range(span.position.x, span.end.x):
				if not tower.has_point(Vector2i(x, y)) and not obstacles.has(Vector2i(x, y)):
					return false
		return true
	if wall_x < 0 or (a.x > wall_x) == (b.x > wall_x):
		return false
	for y: int in range(mini(a.y, b.y), maxi(a.y + size_a, b.y + size_b)):
		var piece: Obstacle = obstacle_at(Vector2i(wall_x, y))
		if piece == null or not piece.def.wall:
			return false
	return true


func gate_at(cell: Vector2i) -> bool:
	return gate.any(func(piece: Obstacle) -> bool: return piece.cell == cell)


func open_gate() -> void:
	gate_open = true
	for piece: Obstacle in gate:
		obstacles.erase(piece.cell)


func close_gate() -> void:
	gate_open = false
	for piece: Obstacle in gate:
		if piece.hp > 0:
			obstacles[piece.cell] = piece


## Whether a piece of the gate was broken down: it cannot be closed any more.
func gate_broken() -> bool:
	return gate.any(func(piece: Obstacle) -> bool: return piece.hp <= 0)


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


## The number of [param cell]'s square in [method distances]: row by row, with a rim of one square around the field.
func number_of(cell: Vector2i) -> int:
	return (cell.y + 1) * (width + 2) + cell.x + 1


## For every square ([method number_of]), the cost for a unit of [param side] to reach the nearest square in
## [param targets]; [constant BLOCKED] when unreachable, and on the rim. Moving one square, diagonals included,
## costs 1; a square with a unit on it costs more ([param crowd_costs]: [member BattleCrowd.costs]; empty: no
## units), and one with an obstacle costs its hit points' worth, since the unit must break it first. Walls are
## impassable for the defender. With [param over_obstacles] (flying units) obstacles cost nothing extra.
func distances(targets: Array[Vector2i], side: int, crowd_costs: PackedInt32Array = PackedInt32Array(),
		over_obstacles: bool = false) -> PackedInt32Array:
	# Plain integer arrays instead of Vector2i lookups: this runs twice every battle round. The rim is never
	# entered, so no step needs a check whether it leaves the field.
	var row: int = width + 2
	var costs: PackedInt32Array = _step_costs(side, crowd_costs, over_obstacles)
	var dist: PackedInt32Array = PackedInt32Array()
	dist.resize(row * (height + 2))
	dist.fill(BLOCKED)
	_fill_rim(dist, -1)
	var beside: PackedInt32Array = PackedInt32Array([1, -1, row, -row, row + 1, 1 - row, row - 1, -row - 1])
	var buckets: Array[PackedInt32Array] = [PackedInt32Array()]
	for target: Vector2i in targets:
		var index: int = number_of(target)
		if dist[index] != 0:
			dist[index] = 0
			buckets[0].append(index)
	var current: int = 0
	while current < buckets.size():
		# Every step costs at least 1, so nothing is added to this bucket any more, and a square known to be
		# this near or one further cannot get nearer.
		for index: int in buckets[current]:
			if dist[index] != current:
				continue
			for step: int in beside:
				var next: int = index + step
				if dist[next] <= current + 1:
					continue
				var total: int = current + costs[next]
				if total < dist[next]:
					dist[next] = total
					while buckets.size() <= total:
						buckets.append(PackedInt32Array())
					buckets[total].append(next)
		buckets[current] = PackedInt32Array()
		current += 1
	_fill_rim(dist, BLOCKED)
	return dist


func _fill_rim(squares: PackedInt32Array, value: int) -> void:
	var row: int = width + 2
	for x: int in row:
		squares[x] = value
		squares[row * (height + 1) + x] = value
	for y: int in range(1, height + 1):
		squares[y * row] = value
		squares[y * row + row - 1] = value


## What entering each square costs a unit of [param side] (see [method distances]).
func _step_costs(side: int, crowd_costs: PackedInt32Array, over_obstacles: bool) -> PackedInt32Array:
	var costs: PackedInt32Array = crowd_costs.duplicate()
	if costs.is_empty():
		costs.resize((width + 2) * (height + 2))
		costs.fill(1)
	if over_obstacles:
		return costs
	if decks != null:
		for square: int in costs.size():
			if decks.wet[square] != 0:
				costs[square] = BLOCKED
	for cell: Vector2i in obstacles:
		if in_bounds(cell):
			var obstacle: Obstacle = obstacles[cell]
			costs[number_of(cell)] = 1 + ceili(obstacle.hp / HP_PER_STEP) if can_break(obstacle, side) else BLOCKED
	return costs


func to_dict() -> Dictionary:
	var objects: Array[Dictionary] = []
	var cells: Array[Vector2i] = []
	cells.assign(obstacles.keys())
	cells.sort()
	for cell: Vector2i in cells:
		objects.append(obstacles[cell].to_dict())
	var data: Dictionary = {"width": width, "height": height, "terrain": terrain_id, "layout": layout_id, "wall_x": wall_x, "margin": margin,
		"tower": [tower.position.x, tower.position.y, tower.size.x, tower.size.y] if tower.has_area() else [],
		"objects": objects, "zones": [[zones[0].x, zones[0].y], [zones[1].x, zones[1].y]], "displaced": Array(displaced)}
	if not belt.is_empty():
		var stinging: Array[Array] = []
		for cell: Vector2i in belt:
			stinging.append([cell.x, cell.y])
		data["belt"] = {"object": belt_of.id, "cells": stinging}
	if decks != null and not (decks.hulls.is_empty() and decks.shore_to < 0):
		data["decks"] = decks.to_dict()
	return data


## Whether something here stings a unit of [param size] squares standing on [param cell] (its top-left square).
func stings_at(cell: Vector2i, size: int) -> bool:
	if belt.is_empty():
		return false
	for y: int in size:
		for x: int in size:
			if belt.has(cell + Vector2i(x, y)):
				return true
	return false


func size_of(unit_id: int) -> int:
	return sizes[unit_id] if sizes.has(unit_id) else 1


## Columns a band [param rows] tall needs: the strips of each rank in use, and an empty column between ranks.
func _depth(ranks: Dictionary[String, PackedInt32Array], rows: int) -> int:
	var columns: int = 0
	var used: int = 0
	for rank: String in UnitDef.RANKS:
		var ids: PackedInt32Array = ranks[rank] if ranks.has(rank) else PackedInt32Array()
		if ids.is_empty():
			continue
		for strip: PackedInt32Array in _strips(ids, rows):
			columns += size_of(strip[0])
		used += 1
	return columns + maxi(used - 1, 0)


## A rank's units split into strips, the one nearest the enemy first: units of one size per strip (the biggest
## first), as many as fit in [param rows].
func _strips(ids: PackedInt32Array, rows: int) -> Array[PackedInt32Array]:
	var strips: Array[PackedInt32Array] = []
	for footprint: int in range(UnitDef.MAX_SIZE, 0, -1):
		var per_strip: int = maxi(floori(float(rows) / footprint), 1)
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


## Places a band's units in rows [param top] to [param top] + [param rows] - 1, rank by rank, starting at column
## [param edge] and moving [param direction] toward the enemy. Returns the column of its front-most units.
func _deploy(ranks: Dictionary[String, PackedInt32Array], edge: int, direction: int, top: int, rows: int,
		heads: Dictionary[int, bool] = {}) -> int:
	var x: int = edge
	var front: int = edge
	for rank: String in UnitDef.RANKS:
		var ids: PackedInt32Array = ranks[rank] if ranks.has(rank) else PackedInt32Array()
		if ids.is_empty():
			continue
		var strips: Array[PackedInt32Array] = _strips(ids, rows)
		var width_used: int = 0
		for strip: PackedInt32Array in strips:
			width_used += size_of(strip[0])
		# Strips fill from the side nearest the enemy; offsets count from the rank's edge-side column.
		var offset: int = width_used
		for strip: PackedInt32Array in strips:
			var footprint: int = size_of(strip[0])
			offset -= footprint
			var left: int = x + offset if direction > 0 else x - offset - footprint + 1
			var top_row: int = top + floori((rows - strip.size() * footprint) / 2.0)
			var column: PackedInt32Array = _heads_in_middle(strip, heads)
			for index: int in column.size():
				deployment[column[index]] = Vector2i(left, maxi(top_row, top) + index * footprint)
		front = x + (width_used - 1) * direction
		x += (width_used + 1) * direction
	return front


## [param column] with the commanders among it ([param heads]) in its middle.
static func _heads_in_middle(column: PackedInt32Array, heads: Dictionary[int, bool]) -> PackedInt32Array:
	var others: PackedInt32Array = PackedInt32Array()
	var found: PackedInt32Array = PackedInt32Array()
	for unit_id: int in column:
		(found if heads.has(unit_id) else others).append(unit_id)
	if found.is_empty() or others.is_empty():
		return column
	var half: int = floori(others.size() / 2.0)
	return others.slice(0, half) + found + others.slice(half)


func _scatter(content: ContentDB, rng: GameRng, scatter: BattleLayoutDef.Scatter, x_from: int, x_to: int) -> void:
	var def: BattleObjectDef = content.get_battle_object(scatter.object)
	if def == null or x_to < x_from:
		return
	var count: int = scatter.count + roundi(scatter.density * (x_to - x_from + 1) * height)
	for _attempt: int in count * 4:
		if count <= 0:
			return
		var cell: Vector2i = Vector2i(rng.range_int(x_from, x_to), rng.range_int(0, height - 1))
		if obstacles.has(cell) or _before_gate(cell):
			continue
		_add_obstacle(def, cell)
		count -= 1


## Whether [param cell] lies where people come out of the gate.
func _before_gate(cell: Vector2i) -> bool:
	if gate.is_empty() or cell.x >= gate[0].cell.x or cell.x < gate[0].cell.x - GATE_ROOM.x:
		return false
	return cell.y >= gate[0].cell.y - GATE_ROOM.y and cell.y <= gate[gate.size() - 1].cell.y + GATE_ROOM.y


func _add_obstacle(def: BattleObjectDef, cell: Vector2i) -> void:
	var obstacle: Obstacle = Obstacle.new()
	obstacle.id = obstacles.size() + 1
	obstacle.def = def
	obstacle.cell = cell
	obstacle.hp = def.hp
	obstacles[cell] = obstacle
