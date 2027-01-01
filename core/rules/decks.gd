class_name Decks
extends RefCounted
## The ships of a battle at sea ([Ships]) as the ground it is fought on.
##
## - Every ship lies with its bow up, in a lane (one above the other) and one of [constant COLUMNS] columns. Attackers begin in the second
##   column and defenders in the third, side by side; ships one side has more of dock at the free side of an enemy, in the outer columns, and
##   those without a berth wait in lanes of their own.
## - Ships beside each other are joined by three planks ([constant PLANKS]), the only way across for whoever neither swims nor flies. An
##   attack from the coast has the shore in place of the attackers' ships.
## - The soldiers are spread over their side's ships by the places these have. Who has no ship comes from the water, on the side their army
##   chose ([member ArmyState.flank]). A ship stops nobody who swims.
## - Players may place their units before the battle ([method holds]): crews on any of their own ships, those from the coast on the shore, and
##   swimmers in the open water on both sides of the ships.
## - A ship belongs to the side that alone has fighters on it. One with nobody left to fight beside it casts off and docks at the nearest
##   enemy with a free side ([method _sail]).
## - Who falls into the water and cannot swim is overboard ([method drop]): they neither move nor fight, and try to climb onto the nearest
##   ship every round ([constant CLIMBS]). After [constant SAFE] rounds they lose [constant DROWNS] percent of their hit points each.
## - Blows of very large beings and siege weapons at people on a ship damage it too ([method strain]). When it sinks they are all in the water.
## - Who flees runs away from the enemy on their own ship; when that is taken they jump ([method flee]).

const LONG: int = 22
const WIDE: int = 9
## Squares of water between two ships side by side, and between lanes.
const GAP: int = 3
const LANE_GAP: int = 2
const COLUMNS: int = 4
## How far in from both sides the deck begins in each row, from the bow down.
const SHAPE: PackedInt32Array = [4, 3, 2, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 2]
## The rows of each plank (first, how many): the middle one is as broad as the largest beings.
const PLANKS: Array[Vector2i] = [Vector2i(5, 2), Vector2i(9, 4), Vector2i(15, 2)]
## Where the ship itself is shown among the troops on it: at the helm.
const HELM: Vector2i = Vector2i(4, 20)
## The chance in percent to climb out of the water each round, by size.
const CLIMBS: PackedInt32Array = [5, 3, 2, 1]
const SAFE: int = 5
const DROWNS: int = 10
const DROWNING: String = "drowning"
## Rounds from casting off until the planks lie at the next ship.
const VOYAGE: int = 2
## What a ship's planks take off every blow.
const TIMBER: int = 4

## One ship, or the shore.
class Hull:
	## The ship; null for the shore.
	var unit: UnitState = null
	## Whose fighters hold it.
	var side: int = 0
	## Its top-left square, and its berth.
	var at: Vector2i = Vector2i.ZERO
	var lane: int = 0
	var column: int = 0
	## Which way its first crew looks: 1 to the right.
	var face: int = 1
	var hp: int = 1
	var max_hp: int = 1
	var places: int = 0
	var sunk: bool = false
	## The army it belongs to.
	var army: int = 0
	## The round its planks go down after a voyage; 0: they lie.
	var arrives: int = 0

	func shore() -> bool:
		return unit == null

	func rect() -> Rect2i:
		return Rect2i(at, Vector2i(WIDE, LONG))

var hulls: Array[Hull] = []
## The planks that lie: (number of a ship, number of the one to its right).
var joined: Array[Vector2i] = []
var lanes: int = 1
## The column of squares where the first berth begins, and up to which there is shore (-1: none).
var first_x: int = 0
var shore_to: int = -1
var shore_terrain: String = ""
## By square ([method Battlefield.number_of]): whether it is water, and the number of the ship on it + 1 (planks: 0).
var wet: PackedByteArray = PackedByteArray()
var deck: PackedInt32Array = PackedInt32Array()
var _field: Battlefield
# What one side moves by this round: by the size of a being and by the ship it runs to.
var _broad: Dictionary[int, PackedInt32Array] = {}
var _home: Dictionary[int, PackedInt32Array] = {}
var _side: int = 0
var _enemies: Array[Battle.Fighter] = []
var _costs: PackedInt32Array = PackedInt32Array()


# --- Laying out the battle ---

## Whether a battle in [param where] needs this: at sea, with a ship or somebody who can neither swim nor fly.
static func needed(content: ContentDB, where: Battle.Setting, armies: Array[ArmyState], fighters: Array[Battle.Fighter]) -> bool:
	return Ships.is_water(content.get_terrain(where.terrain_id)) and (fighters.any(func(fighter: Battle.Fighter) -> bool: return not fighter.crosses) \
		or armies.any(func(army: ArmyState) -> bool: return Ships.places(content, army) > 0))


## Lays the ships of both sides on a field of water and puts all of [param fighters] on them or into the water. Null when there are no ships and
## no shore: then the field is an ordinary one, all of it water ([method flood]).
static func lay(content: ContentDB, where: Battle.Setting, attackers: Array[ArmyState], defenders: Array[ArmyState],
		fighters: Array[Battle.Fighter], placing: Battlefield.Placing) -> Battlefield:
	var decks: Decks = Decks.new()
	var fleets: Array[Array] = [[], []]
	var army_of: Dictionary[Hull, int] = {}
	for side: int in 2:
		for army: ArmyState in (attackers if side == Battle.ATTACKER else defenders):
			for unit: UnitState in army.units:
				if not Ships.is_ship(content, unit.def_id):
					continue
				var hull: Hull = Hull.new()
				hull.unit = unit
				hull.side = side
				hull.hp = unit.hp
				hull.max_hp = content.get_unit(unit.def_id).hp
				hull.places = content.get_unit(unit.def_id).carries
				fleets[side].append(hull)
				army_of[hull] = army.id
				hull.army = army.id
	var ashore: bool = not where.ashore.is_empty()
	if fleets[0].is_empty() and fleets[1].is_empty() and not ashore:
		return null
	var crews: Dictionary[Hull, Array] = {}
	var swimmers: Array[Battle.Fighter] = []
	var landed: Array[Battle.Fighter] = []
	_embark(fighters, fleets, army_of, where, crews, swimmers, landed)
	decks._berth(fleets, ashore)
	var field: Battlefield = Battlefield.new()
	field.terrain_id = where.terrain_id
	field.margin = content.field_margin
	field.sizes = {}
	decks._measure(field, 4 + ceili(_squares(swimmers) / float(decks.lanes * LONG)), landed)
	field.decks = decks
	decks._field = field
	decks._join_all(1)
	decks.chart()
	var taken: Dictionary[Vector2i, bool] = {}
	for fighter: Battle.Fighter in fighters:
		if fighter.size > 1:
			field.sizes[fighter.unit.id] = fighter.size
	for hull: Hull in decks.hulls:
		taken[hull.at + HELM] = true
	# Who was placed by hand first, so that nobody else stands there.
	for hull: Hull in crews:
		crews[hull] = decks._put(Array(crews[hull], TYPE_OBJECT, "RefCounted", Battle.Fighter), placing, taken, false)
	swimmers = decks._put(swimmers, placing, taken, true)
	landed = decks._put(landed, placing, taken, false)
	for hull: Hull in decks.hulls:
		if crews.has(hull):
			var crew: Array[Battle.Fighter] = []
			crew.assign(crews[hull])
			decks._man(hull, crew, taken, swimmers)
	decks._line_the_shore(landed, taken)
	decks._launch(swimmers, where, taken)
	return field


static func _squares(fighters: Array[Battle.Fighter]) -> int:
	var total: int = 0
	for fighter: Battle.Fighter in fighters:
		total += fighter.size * fighter.size
	return total


## A field without ships whose every square is water, for those who cannot swim ([param field]).
static func flood(field: Battlefield) -> void:
	field.decks = Decks.new()
	field.decks._field = field
	field.decks.chart()


## Shares [param fighters] out: onto the ships by the places they have, those of their own army first; to the shore; else into the water.
static func _embark(fighters: Array[Battle.Fighter], fleets: Array[Array], army_of: Dictionary[Hull, int], where: Battle.Setting,
		crews: Dictionary[Hull, Array], swimmers: Array[Battle.Fighter], landed: Array[Battle.Fighter]) -> void:
	var left: Dictionary[Hull, int] = {}
	for swims: bool in [false, true]:
		for fighter: Battle.Fighter in fighters:
			if fighter.crosses != swims:
				continue
			if fighter.side == Battle.ATTACKER and where.ashore.has(fighter.army_id):
				landed.append(fighter)
				continue
			var aboard: Hull = null
			for own: bool in [true, false]:
				for hull: Hull in fleets[fighter.side]:
					# Swimmers keep to the ships of their own army.
					if aboard != null or (army_of[hull] == fighter.army_id) != own or (swims and not own):
						continue
					if not left.has(hull):
						left[hull] = hull.places
					if left[hull] >= fighter.size * fighter.size:
						aboard = hull
			if aboard == null:
				swimmers.append(fighter)
				continue
			left[aboard] -= fighter.size * fighter.size
			if not crews.has(aboard):
				crews[aboard] = []
			crews[aboard].append(fighter)


## Gives every ship its berth.
func _berth(fleets: Array[Array], ashore: bool) -> void:
	var mine: Array[Hull] = []
	mine.assign(fleets[Battle.ATTACKER])
	var theirs: Array[Hull] = []
	theirs.assign(fleets[Battle.DEFENDER])
	# With the shore on their left the defenders lie in the second column.
	var theirs_at: int = 1 if ashore else 2
	var mine_at: int = 2 if ashore else 1
	for index: int in mine.size():
		_moor(mine[index], index, mine_at)
	for index: int in theirs.size():
		_moor(theirs[index], index, theirs_at)
	# Those without an opponent beside them take the free side of one who has.
	var pairs: int = mini(mine.size(), theirs.size())
	var more: Array[Hull] = mine if mine.size() > theirs.size() else theirs
	for index: int in range(pairs, more.size()):
		var ship: Hull = more[index]
		if index - pairs < pairs:
			_moor(ship, index - pairs, (0 if not ashore else 3) if ship.side == Battle.DEFENDER else 3)
		else:
			_moor(ship, index - pairs, ship.column)
	for hull: Hull in hulls:
		lanes = maxi(lanes, hull.lane + 1)
		hull.face = 1 if hull.column < 2 and not (ashore and hull.side == Battle.DEFENDER) else -1
	if ashore:
		shore_to = 0


func _moor(hull: Hull, lane: int, column: int) -> void:
	hull.lane = lane
	hull.column = column
	if not hulls.has(hull):
		hulls.append(hull)


## The size of the field and where the berths are on it: only the columns that can be needed.
func _measure(field: Battlefield, room: int, landed: Array[Battle.Fighter]) -> void:
	field.height = lanes * LONG + (lanes + 1) * LANE_GAP
	var low: int = COLUMNS
	var high: int = 0
	var sides: Dictionary[int, bool] = {}
	for hull: Hull in hulls:
		low = mini(low, hull.column)
		high = maxi(high, hull.column)
		sides[hull.side] = true
	if lanes > 1 and sides.size() > 1:
		low = 0 if shore_to < 0 else 1
		high = COLUMNS - 1
	var beach: int = 0
	if shore_to >= 0:
		low = 1
		beach = 8 + ceili(_squares(landed) * 1.4 / field.height)
	var left: int = field.margin + (beach + GAP if shore_to >= 0 else room)
	first_x = left - low * (WIDE + GAP)
	field.width = left + (high - low + 1) * (WIDE + GAP) - GAP + room + field.margin
	if shore_to >= 0:
		shore_to = left - GAP - 1
	for hull: Hull in hulls:
		hull.at = berth_at(hull.lane, hull.column)
	for side: int in 2:
		var own: Array[Hull] = hulls.filter(func(hull: Hull) -> bool: return hull.side == side)
		if side == Battle.ATTACKER and shore_to >= 0:
			field.zones[side] = Vector2i(0, shore_to)
		elif own.is_empty():
			field.zones[side] = Vector2i(0, left - 2) if side == Battle.ATTACKER else Vector2i(field.width - room - field.margin + 1, field.width - 1)
		else:
			field.zones[side] = Vector2i(own[0].at.x, own[0].at.x + WIDE - 1)
			for hull: Hull in own:
				field.zones[side] = Vector2i(mini(field.zones[side].x, hull.at.x), maxi(field.zones[side].y, hull.at.x + WIDE - 1))


func berth_at(lane: int, column: int) -> Vector2i:
	return Vector2i(first_x + column * (WIDE + GAP), LANE_GAP + lane * (LONG + LANE_GAP))


## Works out anew what is water and what is deck.
func chart() -> void:
	var squares: int = (_field.width + 2) * (_field.height + 2)
	wet.resize(squares)
	wet.fill(1)
	deck.resize(squares)
	deck.fill(0)
	for y: int in _field.height if shore_to >= 0 else 0:
		for x: int in shore_to + 1:
			wet[_field.number_of(Vector2i(x, y))] = 0
	for index: int in hulls.size():
		if hulls[index].sunk:
			continue
		for cell: Vector2i in cells_of(hulls[index]):
			wet[_field.number_of(cell)] = 0
			deck[_field.number_of(cell)] = index + 1
	for plank: Rect2i in planks():
		for y: int in range(plank.position.y, plank.end.y):
			for x: int in range(plank.position.x, plank.end.x):
				wet[_field.number_of(Vector2i(x, y))] = 0


static func cells_of(hull: Hull) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for y: int in LONG:
		for x: int in range(SHAPE[y], WIDE - SHAPE[y]):
			cells.append(hull.at + Vector2i(x, y))
	return cells


## The squares of water every plank lies over.
func planks() -> Array[Rect2i]:
	var found: Array[Rect2i] = []
	for pair: Vector2i in joined:
		var right: Hull = hulls[pair.y]
		for plank: Vector2i in PLANKS:
			found.append(Rect2i(right.at.x - GAP, right.at.y + plank.x, GAP, plank.y))
	return found


## Lays the planks between all ships side by side whose voyage is over by [param round_number]. Returns whether there are new ones. The shore has
## the number -1.
func _join_all(round_number: int) -> bool:
	var before: Array[Vector2i] = joined.duplicate()
	joined.clear()
	for right: int in hulls.size():
		var hull: Hull = hulls[right]
		if hull.sunk or hull.arrives > round_number:
			continue
		if shore_to >= 0 and hull.column == 1:
			joined.append(Vector2i(-1, right))
		for left: int in hulls.size():
			var other: Hull = hulls[left]
			if not other.sunk and other.arrives <= round_number and other.lane == hull.lane and other.column == hull.column - 1:
				joined.append(Vector2i(left, right))
	return joined != before


## Puts those of [param fighters] where their player placed them, or as near as they can stand ([method holds]; [param afloat]: in the water).
## Returns the others.
func _put(fighters: Array[Battle.Fighter], placing: Battlefield.Placing, taken: Dictionary[Vector2i, bool], afloat: bool) -> Array[Battle.Fighter]:
	var others: Array[Battle.Fighter] = []
	for fighter: Battle.Fighter in fighters:
		var id: int = fighter.unit.id
		if not placing.spots.has(id):
			others.append(fighter)
			continue
		var cell: Vector2i = _field.nearest_free(square_of(placing.spots[id]), fighter.size, fighter.side, taken, afloat)
		if not _field.fits(cell, fighter.size, fighter.side, taken, afloat) or not _stand(fighter, cell, taken):
			others.append(fighter)
	return others


## The spot ([member UnitState.spot]) of a unit whose top-left square is [param cell]: counted from the ships farthest left and the middle row,
## so that it stays the same place when the field grows.
func spot_of(cell: Vector2i) -> Vector2i:
	return Vector2i(UnitState.AT_SEA + cell.x - _berths_from(), cell.y - floori(_field.height / 2.0))


func square_of(spot: Vector2i) -> Vector2i:
	return Vector2i(spot.x - UnitState.AT_SEA + _berths_from(), spot.y + floori(_field.height / 2.0))


func _berths_from() -> int:
	return _ships_span().x if not hulls.is_empty() else shore_to


## The columns from the ship farthest left to the one farthest right; all shore when there is none.
func _ships_span() -> Vector2i:
	var span: Vector2i = Vector2i(_field.width, shore_to)
	for hull: Hull in hulls:
		span = Vector2i(mini(span.x, hull.at.x), maxi(span.y, hull.at.x + WIDE - 1))
	return span


## The open water beside the ships, where swimmers begin: left of them (not where the shore is) and right of them.
func waters() -> Array[Rect2i]:
	var span: Vector2i = _ships_span()
	var found: Array[Rect2i] = []
	if shore_to < 0 and span.x > 1:
		found.append(Rect2i(0, 0, span.x - 1, _field.height))
	if span.y + 2 < _field.width:
		found.append(Rect2i(span.y + 2, 0, _field.width - span.y - 2, _field.height))
	return found


## Where [param side] may place its units, for showing it: its ships and its shore ([param aboard]), and the water ([param afloat]).
func grounds_of(side: int, aboard: bool, afloat: bool) -> Array[Rect2i]:
	var found: Array[Rect2i] = []
	if aboard:
		for hull: Hull in hulls:
			if hull.side == side:
				found.append(hull.rect())
		if side == Battle.ATTACKER and shore_to >= 0:
			found.append(Rect2i(0, 0, shore_to + 1, _field.height))
	if afloat:
		found.append_array(waters())
	return found


## Which way a unit of [param side] with its middle at [param at] looks before the battle: crews as their ship does, swimmers toward the ships; 1 is
## to the right.
func face_at(at: Vector2, side: int) -> int:
	var aboard: int = hull_at(Vector2i(at.round()))
	if aboard >= 0:
		return hulls[aboard].face
	var span: Vector2i = _ships_span()
	if at.x < span.x:
		return 1
	return -1 if at.x > span.y else (1 if side == Battle.ATTACKER else -1)


## Puts [param loose] on [param hull] by rank, the front at the rail toward the enemy and commanders in the middle. Who finds no room goes to
## [param others].
func _man(hull: Hull, loose: Array[Battle.Fighter], taken: Dictionary[Vector2i, bool], others: Array[Battle.Fighter]) -> void:
	var free: Array[Vector2i] = cells_of(hull)
	var middle: float = hull.at.y + LONG / 2.0
	var depth: int = 0
	for rank: String in ["front", "mid", "back"]:
		var line: Array[Battle.Fighter] = loose.filter(func(fighter: Battle.Fighter) -> bool: return fighter.def.rank == rank)
		line.sort_custom(func(a: Battle.Fighter, b: Battle.Fighter) -> bool:
			if a.size != b.size:
				return a.size > b.size
			if a.def.commander != b.def.commander:
				return a.def.commander
			return a.unit.id < b.unit.id)
		var deepest: int = depth - 1
		for fighter: Battle.Fighter in line:
			var best: Vector2i = Vector2i(-1, -1)
			var least: float = INF
			for cell: Vector2i in free:
				var back: int = hull.at.x + WIDE - cell.x - fighter.size if hull.face > 0 else cell.x - hull.at.x
				# In front of its rank's place only when there is no other.
				var cost: float = (back if back >= depth else 100 - back) * 100.0 + absf(cell.y + fighter.size / 2.0 - middle)
				if cost < least and _open(cell, fighter.size, taken):
					best = cell
					least = cost
			if not _stand(fighter, best, taken):
				others.append(fighter)
				continue
			var stands: int = hull.at.x + WIDE - 1 - best.x if hull.face > 0 else best.x - hull.at.x + fighter.size - 1
			deepest = maxi(deepest, stands)
		depth = mini(deepest + 1, WIDE - 1)


## Attackers from the coast: rank behind rank before the planks.
func _line_the_shore(landed: Array[Battle.Fighter], taken: Dictionary[Vector2i, bool]) -> void:
	var middle: float = _field.height / 2.0
	var free: Array[Vector2i] = []
	for y: int in _field.height if not landed.is_empty() else 0:
		for x: int in shore_to + 1:
			free.append(Vector2i(x, y))
	free.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.x > b.x or (a.x == b.x and absf(a.y - middle) < absf(b.y - middle)))
	var ranks: PackedStringArray = ["front", "mid", "back"]
	landed.sort_custom(func(a: Battle.Fighter, b: Battle.Fighter) -> bool:
		if a.def.rank != b.def.rank:
			return ranks.find(a.def.rank) < ranks.find(b.def.rank)
		return a.size > b.size or (a.size == b.size and a.unit.id < b.unit.id))
	for fighter: Battle.Fighter in landed:
		for cell: Vector2i in free:
			if _open(cell, fighter.size, taken):
				_stand(fighter, cell, taken)
				break


## Who comes from the water, on the side their army chose, those nearest to the ships in the middle first.
func _launch(swimmers: Array[Battle.Fighter], where: Battle.Setting, taken: Dictionary[Vector2i, bool]) -> void:
	var from: int = _field.width
	var to: int = shore_to
	for hull: Hull in hulls:
		from = mini(from, hull.at.x)
		to = maxi(to, hull.at.x + WIDE - 1)
	# The free squares on both sides, the best first, and how many of them are taken for sure.
	var water: Array[Array] = [_water_from(_field.margin, from - 2, true), _water_from(to + 2, _field.width - 1, false)]
	var used: PackedInt32Array = PackedInt32Array([0, 0])
	var count: int = 0
	for fighter: Battle.Fighter in swimmers:
		var flank: String = where.flanks[fighter.army_id] if where.flanks.has(fighter.army_id) else ""
		var left: bool = flank == ArmyState.FLANK_LEFT or (flank != ArmyState.FLANK_RIGHT and count % 2 == 0)
		count += 1
		if shore_to >= 0:
			left = false
		var from_side: int = 0 if left else 1
		var best: Vector2i = Vector2i(-1, -1)
		var index: int = used[from_side]
		while index < water[from_side].size() and best.x < 0:
			var at: Vector2i = water[from_side][index]
			if _clear(at, fighter.size, taken) and _all_wet(at, fighter.size):
				best = at
			index += 1
			if fighter.size == 1:
				used[from_side] = index
		if not _stand(fighter, best, taken):
			_stand(fighter, _any_water(fighter.size, taken), taken)


## The squares of the columns [param from] to [param to], those nearest to the ships ([param toward_right]: which lie to the right) and to the
## middle first.
func _water_from(from: int, to: int, toward_right: bool) -> Array[Vector2i]:
	var middle: float = _field.height / 2.0
	var rows: Array[int] = []
	for y: int in _field.height:
		rows.append(y)
	rows.sort_custom(func(a: int, b: int) -> bool: return absf(a - middle) < absf(b - middle) or (absf(a - middle) == absf(b - middle) and a < b))
	var found: Array[Vector2i] = []
	for step: int in maxi(to - from + 1, 0):
		for y: int in rows:
			found.append(Vector2i(to - step if toward_right else from + step, y))
	return found


func _any_water(size: int, taken: Dictionary[Vector2i, bool]) -> Vector2i:
	for x: int in _field.width - size + 1:
		for y: int in _field.height - size + 1:
			if _clear(Vector2i(x, y), size, taken) and _all_wet(Vector2i(x, y), size):
				return Vector2i(x, y)
	return Vector2i.ZERO


func _stand(fighter: Battle.Fighter, cell: Vector2i, taken: Dictionary[Vector2i, bool]) -> bool:
	if cell.x < 0:
		return false
	fighter.cell = cell
	_field.deployment[fighter.unit.id] = cell
	fighter.hull = hull_at(cell)
	for square: Vector2i in fighter.cells():
		taken[square] = true
	return true


func _open(cell: Vector2i, size: int, taken: Dictionary[Vector2i, bool]) -> bool:
	return _clear(cell, size, taken) and not wet_at(cell, size)


func _clear(cell: Vector2i, size: int, taken: Dictionary[Vector2i, bool]) -> bool:
	for y: int in size:
		for x: int in size:
			if taken.has(cell + Vector2i(x, y)):
				return false
	return true


# --- What is where ---

## Whether any square a unit [param size] squares wide covers at [param cell] is water, or off the field.
func wet_at(cell: Vector2i, size: int = 1) -> bool:
	for y: int in size:
		for x: int in size:
			var square: Vector2i = cell + Vector2i(x, y)
			if not _field.in_bounds(square) or wet[_field.number_of(square)] != 0:
				return true
	return false


func _all_wet(cell: Vector2i, size: int) -> bool:
	for y: int in size:
		for x: int in size:
			var square: Vector2i = cell + Vector2i(x, y)
			if not _field.in_bounds(square) or wet[_field.number_of(square)] == 0:
				return false
	return true


## The number of the ship [param cell] lies on; -1 for none.
func hull_at(cell: Vector2i) -> int:
	return deck[_field.number_of(cell)] - 1 if _field.in_bounds(cell) else -1


## Whether the units of [param side] may be placed at [param cell] before the battle: on their own ships or shore, or ([param afloat]) in the
## water beside the ships.
func holds(cell: Vector2i, size: int, side: int, afloat: bool = false) -> bool:
	if afloat:
		return waters().any(func(water: Rect2i) -> bool: return water.encloses(Rect2i(cell, Vector2i.ONE * size)))
	for y: int in size:
		for x: int in size:
			var index: int = hull_at(cell + Vector2i(x, y))
			if index < 0 and not (side == Battle.ATTACKER and cell.x + x <= shore_to):
				return false
			if index >= 0 and hulls[index].side != side:
				return false
	return true


# --- Moving ---

## [param side] moves next, against [param enemies]; [param costs]: [member BattleCrowd.costs].
func begin_moves(side: int, enemies: Array, costs: PackedInt32Array) -> void:
	_side = side
	_enemies.assign(enemies)
	_costs = costs
	_broad.clear()
	_home.clear()


## A step of a being of several squares that needs ground under all of them toward the nearest enemy it can get to.
func step_broad(fighter: Battle.Fighter, crowd: BattleCrowd) -> bool:
	if not _broad.has(fighter.size):
		_broad[fighter.size] = _ways_for(fighter.size)
	var dist: PackedInt32Array = _broad[fighter.size]
	var least: int = dist[_field.number_of(fighter.cell)]
	var best: Vector2i = fighter.cell
	for step: Vector2i in Battlefield.NEIGHBOURS:
		var next: Vector2i = fighter.cell + step
		if dist[_field.number_of(next)] < least and not wet_at(next, fighter.size) and crowd.free_for(fighter, next):
			least = dist[_field.number_of(next)]
			best = next
	if best == fighter.cell:
		return false
	crowd.place(fighter, best)
	return true


## For every square: how many steps a being of [param size] squares standing there has to an enemy.
func _ways_for(size: int) -> PackedInt32Array:
	var dist: PackedInt32Array = PackedInt32Array()
	dist.resize(wet.size())
	dist.fill(Battlefield.BLOCKED)
	var queue: Array[Vector2i] = []
	for enemy: Battle.Fighter in _enemies:
		for y: int in range(enemy.cell.y - size, enemy.cell.y + enemy.size + 1):
			for x: int in range(enemy.cell.x - size, enemy.cell.x + enemy.size + 1):
				var at: Vector2i = Vector2i(x, y)
				if not wet_at(at, size) and dist[_field.number_of(at)] != 0:
					dist[_field.number_of(at)] = 0
					queue.append(at)
	var index: int = 0
	while index < queue.size():
		var here: Vector2i = queue[index]
		index += 1
		for step: Vector2i in Battlefield.NEIGHBOURS:
			var next: Vector2i = here + step
			if not wet_at(next, size) and dist[_field.number_of(next)] == Battlefield.BLOCKED:
				dist[_field.number_of(next)] = dist[_field.number_of(here)] + 1
				queue.append(next)
	return dist


## A fleeing unit. Who swims or flies leaves the battle at the nearer side, attackers from the coast by land; the others run as far as they can
## get from the enemy on their own ship ([param away]: steps from the enemy), and into the water when that is taken.
func flee(strike: Battle.Strike, fighter: Battle.Fighter, away: PackedInt32Array) -> void:
	if fighter.overboard > 0:
		return
	var crowd: BattleCrowd = strike.crowd
	if fighter.crosses or fighter.cell.x <= shore_to:
		var direction: int = -1 if fighter.cell.x <= shore_to or fighter.cell.x + fighter.size / 2.0 < _field.width / 2.0 else 1
		for _step: int in fighter.def.battle_move:
			var edge: int = fighter.cell.x + direction if direction < 0 else fighter.cell.x + fighter.size
			if edge < _field.margin or edge >= _field.width - _field.margin:
				crowd.vacate(fighter)
				fighter.fled = true
				strike.report.actions.append({"round": strike.round_number, "kind": "flee", "unit": fighter.unit.id})
				return
			for dy: int in [0, -1, 1]:
				if Battle._fits(fighter, fighter.cell + Vector2i(direction, dy), _field, crowd):
					crowd.place(fighter, fighter.cell + Vector2i(direction, dy))
					break
		return
	var own: bool = fighter.hull >= 0 and hulls[fighter.hull].side == fighter.side and not hulls[fighter.hull].sunk
	if not own:
		_jump(strike, fighter)
	elif hull_at(fighter.cell) == fighter.hull:
		for _step: int in fighter.def.battle_move:
			var before: Vector2i = fighter.cell
			if not Battle._step_away(fighter, _field, away, crowd):
				return
			if hull_at(fighter.cell) != fighter.hull:
				crowd.place(fighter, before)
				return
	elif fighter.size > 1 or _way_home(fighter)[_field.number_of(fighter.cell)] >= Battlefield.BLOCKED:
		_jump(strike, fighter)
	else:
		for _step: int in fighter.def.battle_move:
			if hull_at(fighter.cell) == fighter.hull or not Battle._step_toward_enemy(fighter, _field, _way_home(fighter), crowd):
				return


func _way_home(fighter: Battle.Fighter) -> PackedInt32Array:
	if not _home.has(fighter.hull):
		_home[fighter.hull] = _field.distances(cells_of(hulls[fighter.hull]), _side, _costs)
	return _home[fighter.hull]


func _jump(strike: Battle.Strike, fighter: Battle.Fighter) -> void:
	var to: Vector2i = _free_near(strike.crowd, fighter, true)
	if to.x >= 0:
		strike.crowd.place(fighter, to)
		drop(strike, fighter)


## The square nearest to [param fighter] with room for it: water, or a deck ([param water]: which); (-1, -1) for none.
func _free_near(crowd: BattleCrowd, fighter: Battle.Fighter, water: bool, not_in: Rect2i = Rect2i()) -> Vector2i:
	var best: Vector2i = Vector2i(-1, -1)
	for ring: int in range(0, maxi(_field.width, _field.height)):
		for y: int in range(fighter.cell.y - ring, fighter.cell.y + ring + 1):
			for x: int in range(fighter.cell.x - ring, fighter.cell.x + ring + 1):
				var at: Vector2i = Vector2i(x, y)
				if maxi(absi(x - fighter.cell.x), absi(y - fighter.cell.y)) != ring or not _field.in_bounds(at) or not _field.in_bounds(at + Vector2i.ONE * (fighter.size - 1)):
					continue
				if (best.x >= 0 and at.distance_squared_to(fighter.cell) >= best.distance_squared_to(fighter.cell)) \
						or (not_in.has_area() and not_in.intersects(Rect2i(at, Vector2i.ONE * fighter.size))) or not crowd.free_for(fighter, at):
					continue
				if _all_wet(at, fighter.size) if water else _on_deck(at, fighter.size):
					best = at
		if best.x >= 0:
			return best
	return best


func _on_deck(cell: Vector2i, size: int) -> bool:
	for y: int in size:
		for x: int in size:
			if hull_at(cell + Vector2i(x, y)) < 0:
				return false
	return true


# --- In the water ---

## [param fighter] is in the water now. Who swims or flies does not mind.
static func drop(strike: Battle.Strike, fighter: Battle.Fighter) -> void:
	if fighter.crosses or fighter.overboard > 0 or not fighter.on_field():
		return
	fighter.overboard = strike.round_number
	strike.report.actions.append({"round": strike.round_number, "kind": "splash", "unit": fighter.unit.id, "x": fighter.cell.x, "y": fighter.cell.y})


## A new round: who is in the water drowns or climbs out; ships change hands and cast off; planks go down where one arrived.
func begin_round(strike: Battle.Strike) -> void:
	for fighter: Battle.Fighter in strike.fighters:
		if fighter.on_field() and not fighter.crosses:
			if fighter.overboard == 0 and wet_at(fighter.cell, fighter.size):
				drop(strike, fighter)
			elif fighter.overboard > 0:
				_struggle(strike, fighter)
	if hulls.is_empty():
		return
	_count_heads(strike)
	for index: int in hulls.size():
		_sail(strike, index)
	if _join_all(strike.round_number):
		chart()
		strike.report.actions.append(_told_planks(strike.round_number, true))


func _struggle(strike: Battle.Strike, fighter: Battle.Fighter) -> void:
	if strike.round_number - fighter.overboard > SAFE and not fighter.def.has_rule(TraitDef.WATER_BREATHING):
		var harm: int = ceili(fighter.def.hp * DROWNS / 100.0)
		Battle._hurt(strike, fighter, harm)
		strike.report.actions.append({"round": strike.round_number, "kind": "tick", "unit": fighter.unit.id, "effect": DROWNING, "actor": 0,
			"damage": harm, "killed": fighter.dead})
		if fighter.dead:
			return
	if hulls.is_empty() or strike.rng.range_int(1, 100) > CLIMBS[fighter.size - 1]:
		return
	var to: Vector2i = _free_near(strike.crowd, fighter, false)
	if to.x < 0:
		return
	strike.crowd.place(fighter, to)
	fighter.overboard = 0
	strike.report.actions.append({"round": strike.round_number, "kind": "climb", "unit": fighter.unit.id, "x": to.x, "y": to.y})


# --- Ships ---

## Who fights on each ship: [member Hull.side] is the side that alone does. Nobody: it stays as it was.
func _count_heads(strike: Battle.Strike) -> void:
	var heads: Array[PackedInt32Array] = _heads(strike)
	for index: int in hulls.size():
		var hull: Hull = hulls[index]
		if not hull.sunk and heads[hull.side][index] == 0 and heads[1 - hull.side][index] > 0:
			hull.side = 1 - hull.side
			strike.report.actions.append({"round": strike.round_number, "kind": "taken", "ship": hull.unit.id, "side": hull.side})


## How many fighters each side has on each ship.
func _heads(strike: Battle.Strike) -> Array[PackedInt32Array]:
	var heads: Array[PackedInt32Array] = [PackedInt32Array(), PackedInt32Array()]
	for side: int in 2:
		heads[side].resize(hulls.size())
	for fighter: Battle.Fighter in strike.fighters:
		var index: int = hull_at(fighter.cell) if fighter.active() and fighter.on_field() else -1
		if index >= 0:
			heads[fighter.side][index] += 1
	return heads


## Ship number [param index] casts off when its side has fighters aboard and no enemy on it or on a ship beside it, and there is an enemy ship
## with a free side.
func _sail(strike: Battle.Strike, index: int) -> void:
	var hull: Hull = hulls[index]
	if hull.sunk or hull.arrives > strike.round_number:
		return
	var heads: Array[PackedInt32Array] = _heads(strike)
	if heads[hull.side][index] == 0 or heads[1 - hull.side][index] > 0 or (shore_to >= 0 and hull.column == 1 and hull.side == Battle.DEFENDER):
		return
	for other: int in hulls.size():
		# Also one that only arrives.
		if not hulls[other].sunk and hulls[other].lane == hull.lane and absi(hulls[other].column - hull.column) == 1 and heads[1 - hull.side][other] > 0:
			return
	var berth: Vector2i = Vector2i(-1, -1)
	var least: int = 1 << 20
	for other: int in hulls.size():
		if hulls[other].sunk or heads[1 - hull.side][other] == 0:
			continue
		for column: int in [hulls[other].column - 1, hulls[other].column + 1]:
			var at: Vector2i = berth_at(hulls[other].lane, column)
			var away: int = absi(hulls[other].lane - hull.lane) * 4 + absi(column - hull.column)
			if away < least and column >= 0 and column < COLUMNS and at.x > shore_to and at.x >= 0 and at.x + WIDE <= _field.width and _is_free(hulls[other].lane, column):
				berth = Vector2i(hulls[other].lane, column)
				least = away
	if berth.x < 0:
		return
	# Those of theirs who stand on its planks jump aboard, here or on the other side.
	for fighter: Battle.Fighter in strike.fighters:
		if fighter.on_field() and fighter.side == hull.side and not fighter.crosses and fighter.overboard == 0 \
				and fighter.cells().any(func(cell: Vector2i) -> bool: return hull_at(cell) < 0 and hull.rect().grow(GAP).has_point(cell) and cell.x > shore_to):
			var onto: Vector2i = _free_near(strike.crowd, fighter, false)
			if onto.x < 0:
				return
			strike.crowd.place(fighter, onto)
			strike.report.actions.append({"round": strike.round_number, "kind": "move", "unit": fighter.unit.id, "x": onto.x, "y": onto.y})
	_go(strike, hull, index, berth)


func _is_free(lane: int, column: int) -> bool:
	return not hulls.any(func(hull: Hull) -> bool: return not hull.sunk and hull.lane == lane and hull.column == column)


func _go(strike: Battle.Strike, hull: Hull, index: int, berth: Vector2i) -> void:
	var to: Vector2i = berth_at(berth.x, berth.y)
	var shift: Vector2i = to - hull.at
	var aboard: Array[Battle.Fighter] = []
	var in_the_way: Array[Battle.Fighter] = []
	for fighter: Battle.Fighter in strike.fighters:
		if not fighter.on_field():
			continue
		if fighter.cells().any(func(cell: Vector2i) -> bool: return hull_at(cell) == index):
			aboard.append(fighter)
		elif Rect2i(to, Vector2i(WIDE, LONG)).intersects(Rect2i(fighter.cell, Vector2i.ONE * fighter.size)):
			in_the_way.append(fighter)
	for fighter: Battle.Fighter in in_the_way:
		var aside: Vector2i = _free_near(strike.crowd, fighter, true, Rect2i(to, Vector2i(WIDE, LONG)))
		if aside.x < 0:
			return
		strike.crowd.place(fighter, aside)
		strike.report.actions.append({"round": strike.round_number, "kind": "move", "unit": fighter.unit.id, "x": aside.x, "y": aside.y})
	for fighter: Battle.Fighter in aboard:
		strike.crowd.vacate(fighter)
	for fighter: Battle.Fighter in aboard:
		strike.crowd.place(fighter, fighter.cell + shift)
	hull.at = to
	hull.lane = berth.x
	hull.column = berth.y
	hull.arrives = strike.round_number + VOYAGE
	_join_all(strike.round_number)
	chart()
	strike.report.actions.append({"round": strike.round_number, "kind": "sail", "ship": hull.unit.id, "x": to.x, "y": to.y,
		"units": aboard.map(func(fighter: Battle.Fighter) -> int: return fighter.unit.id)})
	strike.report.actions.append(_told_planks(strike.round_number, true))
	strike.crowd.look()
	_drop_the_wet(strike)


## A blow of [param raw] strength at somebody at [param cell] by one of [param side] damages the ship they stand on, when it is not theirs.
func strain(strike: Battle.Strike, cell: Vector2i, side: int, raw: int) -> void:
	var index: int = hull_at(cell)
	if index < 0 or hulls[index].side == side or raw <= TIMBER:
		return
	var hull: Hull = hulls[index]
	hull.hp -= raw - TIMBER
	strike.report.actions.append({"round": strike.round_number, "kind": "hull", "ship": hull.unit.id, "damage": raw - TIMBER})
	if hull.hp > 0:
		return
	hull.sunk = true
	_join_all(strike.round_number)
	chart()
	strike.report.actions.append({"round": strike.round_number, "kind": "sink", "ship": hull.unit.id})
	strike.report.actions.append(_told_planks(strike.round_number))
	_drop_the_wet(strike)


func _drop_the_wet(strike: Battle.Strike) -> void:
	for fighter: Battle.Fighter in strike.fighters:
		if fighter.on_field() and not fighter.crosses and wet_at(fighter.cell, fighter.size):
			drop(strike, fighter)


## The battle is over: the ships keep their damage. Returns the ids of those that sank.
func settle() -> Array[int]:
	var lost: Array[int] = []
	for hull: Hull in hulls:
		hull.unit.hp = maxi(hull.hp, 0)
		if hull.sunk:
			lost.append(hull.unit.id)
	return lost


# --- For the report ---

## [param early]: before anybody moves in that round.
func _told_planks(round_number: int, early: bool = false) -> Dictionary:
	return {"round": round_number, "kind": "planks", "planks": _planks_told(), "early": early}


## The ships as if they stood among their crews, at the helm: for looking at an army's troops and handing them over.
func at_the_helm() -> Array[Dictionary]:
	var shown: Array[Dictionary] = []
	for hull: Hull in hulls:
		shown.append({"uid": hull.unit.id, "def": hull.unit.def_id, "side": hull.side, "army": hull.army, "rank": UnitDef.BACK, "hp": hull.hp,
			"max_hp": hull.max_hp, "x": hull.at.x + HELM.x, "y": hull.at.y + HELM.y, "size": 1})
	return shown


func _planks_told() -> Array[Array]:
	var told: Array[Array] = []
	for plank: Rect2i in planks():
		told.append([plank.position.x, plank.position.y, plank.size.x, plank.size.y])
	return told


func to_dict() -> Dictionary:
	var ships: Array[Dictionary] = []
	for hull: Hull in hulls:
		ships.append({"id": hull.unit.id, "def": hull.unit.def_id, "side": hull.side, "x": hull.at.x, "y": hull.at.y, "face": hull.face, "hp": hull.hp, "max_hp": hull.max_hp})
	return {"ships": ships, "planks": _planks_told(), "shore": shore_to, "shore_terrain": shore_terrain}


## The ships as [method to_dict] told them, on [param field]: enough to know where units can stand before the battle.
static func read(data: Dictionary, field: Battlefield) -> Decks:
	var decks: Decks = Decks.new()
	decks._field = field
	decks.shore_to = DictRead.get_int(data, "shore", -1)
	for told: Dictionary in DictRead.get_dict_array(data, "ships"):
		var hull: Hull = Hull.new()
		hull.side = DictRead.get_int(told, "side")
		hull.at = Vector2i(DictRead.get_int(told, "x"), DictRead.get_int(told, "y"))
		hull.face = DictRead.get_int(told, "face", 1 if hull.side == Battle.ATTACKER else -1)
		decks.hulls.append(hull)
	decks.chart()
	return decks
