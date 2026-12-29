class_name BattleCrowd
extends RefCounted
## Who stands where on a battlefield and how many on each side still fight, kept up to date as units move, fall,
## flee and rout. A unit finds the nearest enemies by looking at the blocks of squares around it, nearest first,
## instead of at every unit on the field, so battles of thousands stay quick. Used by [Battle] only; it changes
## no rule: every answer is the same as looking at every unit.
##
## Squares are numbered row by row with a rim of one empty square around the field ([member row] squares a row), as
## in [method Battlefield.distances]: a step from any square of the field never leaves the lists.

## The field is split into blocks of this many squares a side ([constant BLOCK_BITS]: as a power of two); each
## side's fighting units are listed by block.
const BLOCK: int = 4
const BLOCK_BITS: int = 2
const FAR_OFF: int = 1 << 20

## Units still fighting (neither dead nor routed), by side.
var fighting: Array[int] = [0, 0]
## Squares in a row, the rim included, and the steps to the squares around one ([constant Battlefield.NEIGHBOURS]).
var row: int = 3
var steps: PackedInt32Array = PackedInt32Array()
## What each square costs to enter for the units on it ([constant Battlefield.CROWD_COST]), without obstacles.
var costs: PackedInt32Array = PackedInt32Array()
## Whether a side has units that hit and run (some may have fallen since).
var runners: Array[bool] = [false, false]
## How many who changed sides nobody strikes at for now ([member Battle.Fighter.spared]): they are not among those their enemies can find.
var spared: int = 0
## As of the last [method look], in the order of [member Battle.Fighter.order]: every unit on the field, those of each
## side, and those of each side still fighting.
var standing: Array[Battle.Fighter] = []
var side_standing: Array[Array] = [[], []]
var side_fighting: Array[Array] = [[], []]

## Every unit, by its [member Battle.Fighter.order].
var _fighters: Array[Battle.Fighter] = []
var _width: int = 1
var _height: int = 1
## The unit on each square (its order + 1; 0: none; a large being on every square it covers), and for each side
## those of it still fighting.
var _taken: PackedInt32Array = PackedInt32Array()
var _fighting_at: Array[PackedInt32Array] = []
## For each side, a box around all its fighting units: x and y of the first square, then of the last, and
## whether one of them moved since it was drawn ([method look]).
var _boxes: Array[PackedInt32Array] = []
var _moved: Array[bool] = [false, false]
var _blocks_x: int = 1
var _blocks_y: int = 1
## The fighting units with a square in each block: side 0's blocks first, then side 1's.
var _blocks: Array[Array] = []
## Whether a unit is on the field, by its [member Battle.Fighter.order].
var _placed: PackedByteArray = PackedByteArray()


## The crowd of [param fighters] on [param field], each standing on its [member Battle.Fighter.cell]. Numbers
## them in order ([member Battle.Fighter.order]).
static func of(field: Battlefield, fighters: Array[Battle.Fighter]) -> BattleCrowd:
	return on_squares(field.width, field.height, fighters)


## The crowd of [param fighters] on a field [param width] x [param height] squares (see [method of]).
static func on_squares(width: int, height: int, fighters: Array[Battle.Fighter]) -> BattleCrowd:
	var crowd: BattleCrowd = BattleCrowd.new()
	crowd._fighters = fighters
	crowd._width = width
	crowd._height = height
	crowd.row = width + 2
	for step: Vector2i in Battlefield.NEIGHBOURS:
		crowd.steps.append(step.y * crowd.row + step.x)
	var squares: int = crowd.row * (height + 2)
	crowd.costs.resize(squares)
	crowd.costs.fill(1)
	crowd._taken.resize(squares)
	for _side: int in 2:
		var none: PackedInt32Array = PackedInt32Array()
		none.resize(squares)
		crowd._fighting_at.append(none)
		crowd._boxes.append(PackedInt32Array())
	crowd._blocks_x = maxi(ceili(float(width) / BLOCK), 1)
	crowd._blocks_y = maxi(ceili(float(height) / BLOCK), 1)
	crowd._blocks.resize(crowd._blocks_x * crowd._blocks_y * 2)
	for index: int in crowd._blocks.size():
		crowd._blocks[index] = []
	crowd._placed.resize(fighters.size())
	for index: int in fighters.size():
		var fighter: Battle.Fighter = fighters[index]
		fighter.order = index
		crowd.place(fighter, fighter.cell)
		if fighter.active():
			crowd.fighting[fighter.side] += 1
		crowd.runners[fighter.side] = crowd.runners[fighter.side] or fighter.hit_and_run
	crowd.standing.assign(fighters)
	crowd.look()
	return crowd


## [param fighter] joins the battle on [member Battle.Fighter.cell], a free square ([method Battle._hatch]).
func join(fighter: Battle.Fighter) -> void:
	fighter.order = _fighters.size()
	_fighters.append(fighter)
	_placed.append(0)
	place(fighter, fighter.cell)
	fighting[fighter.side] += 1
	runners[fighter.side] = runners[fighter.side] or fighter.hit_and_run
	standing.append(fighter)
	side_standing[fighter.side].append(fighter)
	side_fighting[fighter.side].append(fighter)


## Looks over the field anew: who still stands and fights, and the boxes around both sides' fighting units.
func look() -> void:
	var before: Array[Battle.Fighter] = standing
	standing = []
	var first: Array[int] = [FAR_OFF, FAR_OFF, FAR_OFF, FAR_OFF]
	var last: Array[int] = [-FAR_OFF, -FAR_OFF, -FAR_OFF, -FAR_OFF]
	side_standing = [[], []]
	side_fighting = [[], []]
	for fighter: Battle.Fighter in before:
		if fighter.dead or fighter.fled:
			continue
		var side: int = fighter.side
		standing.append(fighter)
		side_standing[side].append(fighter)
		if fighter.routed:
			continue
		side_fighting[side].append(fighter)
		var x: int = fighter.cell.x
		var y: int = fighter.cell.y
		var wide: int = fighter.size - 1
		if x < first[side]:
			first[side] = x
		if x + wide > last[side]:
			last[side] = x + wide
		if y < first[side + 2]:
			first[side + 2] = y
		if y + wide > last[side + 2]:
			last[side + 2] = y + wide
	for side: int in 2:
		_boxes[side] = PackedInt32Array([first[side], first[side + 2], last[side], last[side + 2]])
		_moved[side] = false


## The number of [param cell]'s square.
func number_of(cell: Vector2i) -> int:
	return (cell.y + 1) * row + cell.x + 1


## The unit on [param cell], or null.
func unit_on(cell: Vector2i) -> Battle.Fighter:
	if cell.x < 0 or cell.y < 0 or cell.x >= _width or cell.y >= _height:
		return null
	var number: int = _taken[(cell.y + 1) * row + cell.x + 1]
	return _fighters[number - 1] if number > 0 else null


## Whether square [param number] has no unit on it.
func is_free(number: int) -> bool:
	return _taken[number] == 0


## Whether no other unit stands on any square [param fighter] would cover with its top-left square on
## [param anchor] (on the field).
func free_for(fighter: Battle.Fighter, anchor: Vector2i) -> bool:
	var first: int = (anchor.y + 1) * row + anchor.x + 1
	for dy: int in fighter.size:
		for dx: int in fighter.size:
			var number: int = _taken[first + dy * row + dx]
			if number != 0 and number != fighter.order + 1:
				return false
	return true


## Moves [param fighter] so its top-left square is [param anchor].
func place(fighter: Battle.Fighter, anchor: Vector2i) -> void:
	if fighter.size > 1 or _placed[fighter.order] == 0:
		vacate(fighter)
		fighter.cell = anchor
		_placed[fighter.order] = 1
		_stand(fighter, true)
		_list(fighter, true)
		return
	# The usual step of a unit of one square.
	var number: int = fighter.order + 1
	var from: int = (fighter.cell.y + 1) * row + fighter.cell.x + 1
	var to: int = (anchor.y + 1) * row + anchor.x + 1
	if _taken[from] == number:
		_taken[from] = 0
		costs[from] = 1
	_taken[to] = number
	costs[to] = 1 + Battlefield.CROWD_COST
	if not (fighter.dead or fighter.routed or fighter.spared > 0):
		var side: int = fighter.side
		_moved[side] = true
		_fighting_at[side][from] = 0
		_fighting_at[side][to] = number
		var base: int = side * _blocks_x * _blocks_y
		var from_block: int = base + (fighter.cell.y >> BLOCK_BITS) * _blocks_x + (fighter.cell.x >> BLOCK_BITS)
		var to_block: int = base + (anchor.y >> BLOCK_BITS) * _blocks_x + (anchor.x >> BLOCK_BITS)
		if to_block != from_block:
			_blocks[from_block].erase(fighter)
			_blocks[to_block].append(fighter)
	fighter.cell = anchor


## Takes [param fighter] off every square it covered.
func vacate(fighter: Battle.Fighter) -> void:
	if _placed[fighter.order] == 0:
		return
	_placed[fighter.order] = 0
	_stand(fighter, false)
	_list(fighter, false)


## [param fighter] is killed: it stops fighting and leaves its squares.
func fall(fighter: Battle.Fighter) -> void:
	if fighter.active():
		fighting[fighter.side] -= 1
	vacate(fighter)
	fighter.dead = true


## [param fighter] breaks and flees: it stops fighting but stays on its squares until it runs off.
func rout(fighter: Battle.Fighter) -> void:
	if fighter.active():
		fighting[fighter.side] -= 1
		_list(fighter, false)
	fighter.routed = true


## [param fighter] changes sides: from now on it fights for the other one.
func change_sides(fighter: Battle.Fighter) -> void:
	fighting[fighter.side] -= 1
	_list(fighter, false)
	fighter.side = 1 - fighter.side
	spared += 1 if fighter.spared > 0 else 0
	fighting[fighter.side] += 1
	_list(fighter, true)
	runners[fighter.side] = runners[fighter.side] or fighter.hit_and_run


## Those who changed sides long enough before round [param now] are enemies like all others.
func end_mercy(now: int) -> void:
	if spared == 0:
		return
	spared = 0
	for fighter: Battle.Fighter in standing:
		if fighter.spared == 0:
			continue
		if fighter.spared > now:
			spared += 1 if fighter.active() else 0
			continue
		fighter.spared = 0
		_list(fighter, true)


## Whether every fighting enemy of [param fighter] is more than [param reach] squares away for sure (false: some
## may be nearer).
func out_of_reach(fighter: Battle.Fighter, reach: int) -> bool:
	if _moved[1 - fighter.side]:
		return false
	var box: PackedInt32Array = _boxes[1 - fighter.side]
	var last: int = fighter.size - 1
	return box[0] - fighter.cell.x - last > reach or fighter.cell.x - box[2] > reach \
		or box[1] - fighter.cell.y - last > reach or fighter.cell.y - box[3] > reach


## Whether a fighting enemy touches [param fighter].
func touched(fighter: Battle.Fighter) -> bool:
	var enemies: PackedInt32Array = _fighting_at[1 - fighter.side]
	var here: int = (fighter.cell.y + 1) * row + fighter.cell.x + 1
	if fighter.size == 1:
		for step: int in steps:
			if enemies[here + step] != 0:
				return true
		return false
	for dy: int in range(-1, fighter.size + 1):
		for dx: int in range(-1, fighter.size + 1):
			if enemies[here + dy * row + dx] != 0:
				return true
	return false


## The fighting enemies touching any square [param fighter] covers, each once, in the order found: square by
## square, around each in the order of [constant Battlefield.NEIGHBOURS].
func beside(fighter: Battle.Fighter) -> Array[Battle.Fighter]:
	var found: Array[Battle.Fighter] = []
	var enemies: PackedInt32Array = _fighting_at[1 - fighter.side]
	var first: int = (fighter.cell.y + 1) * row + fighter.cell.x + 1
	for dy: int in fighter.size:
		for dx: int in fighter.size:
			var here: int = first + dy * row + dx
			for step: int in steps:
				var number: int = enemies[here + step]
				if number > 0:
					var enemy: Battle.Fighter = _fighters[number - 1]
					if (enemy.size == 1 and fighter.size == 1) or not found.has(enemy):
						found.append(enemy)
	return found


## Whether a fighting enemy of [param fighter] is within [param reach] squares. Asks first about the one it saw
## last time ([member Battle.Fighter.seen]): most stay near for many rounds.
func any_within(fighter: Battle.Fighter, reach: int) -> bool:
	var seen: Battle.Fighter = fighter.seen
	if seen != null and not (seen.dead or seen.routed) and Battle.gap(fighter, seen) <= reach:
		return true
	if out_of_reach(fighter, reach):
		return false
	var enemy_base: int = (1 - fighter.side) * _blocks_x * _blocks_y
	var last: int = fighter.size - 1 + reach
	for by: int in range(maxi((fighter.cell.y - reach) >> BLOCK_BITS, 0), mini((fighter.cell.y + last) >> BLOCK_BITS, _blocks_y - 1) + 1):
		for bx: int in range(maxi((fighter.cell.x - reach) >> BLOCK_BITS, 0), mini((fighter.cell.x + last) >> BLOCK_BITS, _blocks_x - 1) + 1):
			for other: Battle.Fighter in _blocks[enemy_base + by * _blocks_x + bx]:
				if Battle.gap(fighter, other) <= reach:
					fighter.seen = other
					return true
	return false


## The nearest fighting enemies of [param fighter] within [param reach] squares (all those at the same nearest
## distance, in the order of [member Battle.Fighter.order]). Looks at the blocks around it ring by ring and stops
## once no nearer enemy can be in the next ring.
func nearest_enemies(fighter: Battle.Fighter, reach: int) -> Array[Battle.Fighter]:
	var found: Array[Battle.Fighter] = []
	if out_of_reach(fighter, reach):
		return found
	var best: int = reach + 1
	var enemy_base: int = (1 - fighter.side) * _blocks_x * _blocks_y
	var x: int = fighter.cell.x
	var y: int = fighter.cell.y
	var low_x: int = x >> BLOCK_BITS
	var low_y: int = y >> BLOCK_BITS
	var high_x: int = mini((x + fighter.size - 1) >> BLOCK_BITS, _blocks_x - 1)
	var high_y: int = mini((y + fighter.size - 1) >> BLOCK_BITS, _blocks_y - 1)
	var ring: int = 0
	# A unit in ring k (k >= 1) is at least (k - 1) * BLOCK + 1 squares away.
	while ring == 0 or (ring - 1) * BLOCK + 1 <= mini(best, reach):
		if low_x - ring < 0 and low_y - ring < 0 and high_x + ring >= _blocks_x and high_y + ring >= _blocks_y:
			break
		for by: int in range(maxi(low_y - ring, 0), mini(high_y + ring, _blocks_y - 1) + 1):
			var whole_row: bool = ring == 0 or by == low_y - ring or by == high_y + ring
			var bx: int = low_x - ring
			while bx <= high_x + ring:
				if bx >= 0 and bx < _blocks_x:
					for other: Battle.Fighter in _blocks[enemy_base + by * _blocks_x + bx]:
						var distance: int = maxi(absi(other.cell.x - x), absi(other.cell.y - y)) if other.size == 1 and fighter.size == 1 \
							else Battle.gap(fighter, other)
						if distance > reach or distance > best:
							continue
						if distance < best:
							best = distance
							found.clear()
						if other.size == 1 or not found.has(other):
							found.append(other)
				bx = bx + 1 if whole_row else (high_x + ring if bx == low_x - ring else bx + 1)
		ring += 1
	if found.size() > 1:
		found.sort_custom(func(a: Battle.Fighter, b: Battle.Fighter) -> bool: return a.order < b.order)
	return found


## The fighting enemies of [param fighter] within [param reach] squares whose rank is [param rank] (the kind its
## army prefers), in the order of [member Battle.Fighter.order].
func enemies_within(fighter: Battle.Fighter, reach: int, rank: String) -> Array[Battle.Fighter]:
	return _within(fighter, reach, 1 - fighter.side).filter(func(other: Battle.Fighter) -> bool: return other.def.rank == rank)


## All fighting enemies of [param fighter] within [param reach] squares, in the order of [member Battle.Fighter.order].
func foes_within(fighter: Battle.Fighter, reach: int) -> Array[Battle.Fighter]:
	return _within(fighter, reach, 1 - fighter.side)


## The other units of [param fighter]'s side fighting within [param reach] squares, in the order of
## [member Battle.Fighter.order].
func friends_within(fighter: Battle.Fighter, reach: int) -> Array[Battle.Fighter]:
	return _within(fighter, reach, fighter.side)


## The units of [param side] fighting within [param reach] squares of [param fighter], itself left out, in order.
func _within(fighter: Battle.Fighter, reach: int, side: int) -> Array[Battle.Fighter]:
	var found: Array[Battle.Fighter] = []
	# A large being is listed in every block it covers.
	var seen: Dictionary[int, bool] = {}
	var base: int = side * _blocks_x * _blocks_y
	var last: int = fighter.size - 1 + reach
	for by: int in range(maxi((fighter.cell.y - reach) >> BLOCK_BITS, 0), mini((fighter.cell.y + last) >> BLOCK_BITS, _blocks_y - 1) + 1):
		for bx: int in range(maxi((fighter.cell.x - reach) >> BLOCK_BITS, 0), mini((fighter.cell.x + last) >> BLOCK_BITS, _blocks_x - 1) + 1):
			for other: Battle.Fighter in _blocks[base + by * _blocks_x + bx]:
				if other == fighter or Battle.gap(fighter, other) > reach or (other.size > 1 and seen.has(other.order)):
					continue
				if other.size > 1:
					seen[other.order] = true
				found.append(other)
	if found.size() > 1:
		found.sort_custom(func(a: Battle.Fighter, b: Battle.Fighter) -> bool: return a.order < b.order)
	return found


## Marks the squares [param fighter] covers as taken by it, or free again.
func _stand(fighter: Battle.Fighter, there: bool) -> void:
	var first: int = (fighter.cell.y + 1) * row + fighter.cell.x + 1
	for dy: int in fighter.size:
		for dx: int in fighter.size:
			var number: int = first + dy * row + dx
			if there:
				_taken[number] = fighter.order + 1
				costs[number] = 1 + Battlefield.CROWD_COST
			elif _taken[number] == fighter.order + 1:
				_taken[number] = 0
				costs[number] = 1


## Adds [param fighter] to its side's fighting units, by square and block, or takes it out; only while it fights.
func _list(fighter: Battle.Fighter, there: bool) -> void:
	if not fighter.active() or (there and fighter.spared > 0):
		return
	_moved[fighter.side] = _moved[fighter.side] or there
	var first: int = (fighter.cell.y + 1) * row + fighter.cell.x + 1
	for dy: int in fighter.size:
		for dx: int in fighter.size:
			_fighting_at[fighter.side][first + dy * row + dx] = fighter.order + 1 if there else 0
	var base: int = fighter.side * _blocks_x * _blocks_y
	var last: int = fighter.size - 1
	for by: int in range(fighter.cell.y >> BLOCK_BITS, mini((fighter.cell.y + last) >> BLOCK_BITS, _blocks_y - 1) + 1):
		for bx: int in range(fighter.cell.x >> BLOCK_BITS, mini((fighter.cell.x + last) >> BLOCK_BITS, _blocks_x - 1) + 1):
			var block: Array = _blocks[base + by * _blocks_x + bx]
			if there:
				block.append(fighter)
			else:
				block.erase(fighter)
