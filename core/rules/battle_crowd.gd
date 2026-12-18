class_name BattleCrowd
extends RefCounted
## Who stands where on a battlefield and how many on each side still fight, kept up to date as units move, fall,
## flee and rout. A unit finds the nearest enemies by looking at the blocks of squares around it, nearest first,
## instead of at every unit on the field, so battles of thousands stay quick. Used by [Battle] only; it changes
## no rule: every answer is the same as looking at every unit.

## The field is split into blocks of this many squares a side; each side's units are listed by block.
const BLOCK: int = 4

## The unit on each square (a large being on every square it covers).
var at: Dictionary[Vector2i, Battle.Fighter] = {}
## Units still fighting (neither dead nor routed), by side.
var fighting: Array[int] = [0, 0]

var _blocks_x: int = 1
var _blocks_y: int = 1
## The units with a square in each block: side 0's blocks first, then side 1's.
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
	return crowd


## Moves [param fighter] so its top-left square is [param anchor].
func place(fighter: Battle.Fighter, anchor: Vector2i) -> void:
	vacate(fighter)
	fighter.cell = anchor
	for cell: Vector2i in fighter.cells():
		at[cell] = fighter
	_placed[fighter.order] = 1
	for block: int in _blocks_of(fighter):
		_blocks[block].append(fighter)


## Takes [param fighter] off every square it covered.
func vacate(fighter: Battle.Fighter) -> void:
	for cell: Vector2i in fighter.cells():
		if at.has(cell) and at[cell] == fighter:
			at.erase(cell)
	if _placed[fighter.order] == 0:
		return
	_placed[fighter.order] = 0
	for block: int in _blocks_of(fighter):
		_blocks[block].erase(fighter)


## [param fighter] is killed: it stops fighting and leaves its squares.
func fall(fighter: Battle.Fighter) -> void:
	if fighter.active():
		fighting[fighter.side] -= 1
	fighter.dead = true
	vacate(fighter)


## [param fighter] breaks and flees: it stops fighting but stays on its squares until it runs off.
func rout(fighter: Battle.Fighter) -> void:
	if fighter.active():
		fighting[fighter.side] -= 1
	fighter.routed = true


## The nearest fighting enemies of [param fighter] within [param reach] squares (all those at the same nearest
## distance, in the order of [member Battle.Fighter.order]). Looks at the blocks around it ring by ring and stops
## once no nearer enemy can be in the next ring.
func nearest_enemies(fighter: Battle.Fighter, reach: int) -> Array[Battle.Fighter]:
	var found: Array[Battle.Fighter] = []
	var best: int = reach + 1
	var enemy_base: int = (1 - fighter.side) * _blocks_x * _blocks_y
	var low_x: int = _block_x(fighter.cell.x)
	var low_y: int = _block_y(fighter.cell.y)
	var high_x: int = _block_x(fighter.cell.x + fighter.size - 1)
	var high_y: int = _block_y(fighter.cell.y + fighter.size - 1)
	var ring: int = 0
	# A unit in ring k (k >= 1) is at least (k - 1) * BLOCK + 1 squares away.
	while ring == 0 or (ring - 1) * BLOCK + 1 <= mini(best, reach):
		if low_x - ring < 0 and low_y - ring < 0 and high_x + ring >= _blocks_x and high_y + ring >= _blocks_y:
			break
		for by: int in range(low_y - ring, high_y + ring + 1):
			if by < 0 or by >= _blocks_y:
				continue
			var whole_row: bool = ring == 0 or by == low_y - ring or by == high_y + ring
			var bx: int = low_x - ring
			while bx <= high_x + ring:
				if bx >= 0 and bx < _blocks_x:
					var block: Array = _blocks[enemy_base + by * _blocks_x + bx]
					for other: Battle.Fighter in block:
						if not other.active():
							continue
						var distance: int = Battle.gap(fighter, other)
						if distance > reach or distance > best:
							continue
						if distance < best:
							best = distance
							found.clear()
						if not found.has(other):
							found.append(other)
				bx = bx + 1 if whole_row else (high_x + ring if bx == low_x - ring else bx + 1)
		ring += 1
	if found.size() > 1:
		found.sort_custom(func(a: Battle.Fighter, b: Battle.Fighter) -> bool: return a.order < b.order)
	return found


## The fighting enemies of [param fighter] within [param reach] squares whose rank is [param rank] (the kind its
## army prefers), in the order of [member Battle.Fighter.order].
func enemies_within(fighter: Battle.Fighter, reach: int, rank: String) -> Array[Battle.Fighter]:
	var found: Array[Battle.Fighter] = []
	# A large being is listed in every block it covers.
	var seen: Dictionary[int, bool] = {}
	var enemy_base: int = (1 - fighter.side) * _blocks_x * _blocks_y
	for by: int in range(maxi(_block_y(fighter.cell.y - reach), 0), mini(_block_y(fighter.cell.y + fighter.size - 1 + reach), _blocks_y - 1) + 1):
		for bx: int in range(maxi(_block_x(fighter.cell.x - reach), 0), mini(_block_x(fighter.cell.x + fighter.size - 1 + reach), _blocks_x - 1) + 1):
			var block: Array = _blocks[enemy_base + by * _blocks_x + bx]
			for other: Battle.Fighter in block:
				if other.active() and other.def.rank == rank and not seen.has(other.order) and Battle.gap(fighter, other) <= reach:
					seen[other.order] = true
					found.append(other)
	if found.size() > 1:
		found.sort_custom(func(a: Battle.Fighter, b: Battle.Fighter) -> bool: return a.order < b.order)
	return found


## The blocks [param fighter] has a square in, on its side's list.
func _blocks_of(fighter: Battle.Fighter) -> PackedInt32Array:
	var blocks: PackedInt32Array = PackedInt32Array()
	var base: int = fighter.side * _blocks_x * _blocks_y
	for by: int in range(_block_y(fighter.cell.y), _block_y(fighter.cell.y + fighter.size - 1) + 1):
		for bx: int in range(_block_x(fighter.cell.x), _block_x(fighter.cell.x + fighter.size - 1) + 1):
			blocks.append(base + by * _blocks_x + bx)
	return blocks


func _block_x(x: int) -> int:
	return clampi(floori(float(x) / BLOCK), 0, _blocks_x - 1)


func _block_y(y: int) -> int:
	return clampi(floori(float(y) / BLOCK), 0, _blocks_y - 1)
