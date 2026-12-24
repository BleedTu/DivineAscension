class_name Formations
extends RefCounted
## The formations an army can stand in ([member ArmyState.shape]), as squares for its units: front soldiers, middle
## and back ones each where the formation wants them, commanders deep inside. [Battlefield] asks for them every time a
## field is built, so losses, recruits and another field are sorted in by themselves. The plain line is laid out by
## [Battlefield] itself; here it is only drawn for its button.
##
## Every formation is a few steps: units of one kind take the free squares it likes best, one after the other.

## A cost no unit pays unless nothing better is free.
const FAR: float = 100000.0
## One column further back weighs more than any row.
const COLUMN: float = 1000.0
## The formations that hold their ground when they defend (see [method holds]).
const DEFENSIVE: PackedStringArray = [ArmyState.SHAPE_TURTLE, ArmyState.SHAPE_MOON, ArmyState.SHAPE_TWO_LINES]


## The block of squares a formation is laid out on: columns back from the front, rows from its top.
class Ground:
	var rows: int = 1
	var depth: int = 1
	var sizes: Dictionary[int, int] = {}
	## Nobody stands right beside another (diagonals are free).
	var loose: bool = false
	var taken: PackedByteArray = PackedByteArray()
	var cells: Dictionary[int, Vector2i] = {}

	func size_of(unit_id: int) -> int:
		return sizes[unit_id] if sizes.has(unit_id) else 1

	func squares(ids: PackedInt32Array) -> int:
		var total: int = 0
		for unit_id: int in ids:
			total += size_of(unit_id) * size_of(unit_id)
		return total

	## The first column behind everybody placed so far.
	func behind() -> int:
		var last: int = 0
		for unit_id: int in cells:
			last = maxi(last, cells[unit_id].x + size_of(unit_id))
		return last

	func fits(x: int, y: int, footprint: int) -> bool:
		for dx: int in footprint:
			for dy: int in footprint:
				if taken[(x + dx) * rows + y + dy] != 0:
					return false
		return true

	func stand(unit_id: int, x: int, y: int) -> void:
		var footprint: int = size_of(unit_id)
		cells[unit_id] = Vector2i(x, y)
		for dx: int in range(-1, footprint + 1):
			for dy: int in range(-1, footprint + 1):
				var beside: int = int(dx < 0 or dx == footprint) + int(dy < 0 or dy == footprint)
				if beside > (1 if loose else 0) or x + dx < 0 or x + dx >= depth or y + dy < 0 or y + dy >= rows:
					continue
				taken[(x + dx) * rows + y + dy] = 1

	## Gives each of [param ids], the biggest first, the free square with the lowest [param cost]: called with the middle of the
	## unit, columns back from the front and rows from the middle of the block.
	func fill(ids: PackedInt32Array, cost: Callable) -> void:
		for footprint: int in range(UnitDef.MAX_SIZE, 0, -1):
			var waiting: PackedInt32Array = PackedInt32Array()
			for unit_id: int in ids:
				if size_of(unit_id) == footprint:
					waiting.append(unit_id)
			if waiting.is_empty():
				continue
			# Every square with its cost in one number, so sorting them is quick.
			var ranked: PackedInt64Array = PackedInt64Array()
			var half: float = (footprint - 1) * 0.5
			for x: int in depth - footprint + 1:
				for y: int in rows - footprint + 1:
					if fits(x, y, footprint):
						var worth: float = cost.call(x + half, y + half - (rows - 1) * 0.5)
						ranked.append((roundi(worth * 256.0) << 20) + x * rows + y)
			ranked.sort()
			var next: int = 0
			for unit_id: int in waiting:
				while next < ranked.size():
					var at: int = ranked[next] & 0xFFFFF
					next += 1
					var x: int = floori(float(at) / rows)
					if fits(x, at % rows, footprint):
						stand(unit_id, x, at % rows)
						break


## Whether an army in formation [param shape] keeps its ground when it defends without other orders: a wall of shields
## is worth nothing when everybody runs out of it.
static func holds(shape: String) -> bool:
	return DEFENSIVE.has(shape)


## The squares of the units in [param ranks] standing in formation [param shape] on a block [param rows] tall and
## [param depth] columns deep: their top-left square by unit id, columns counted back from the front. [param leaders]:
## the commanders among them; [param sizes]: the footprint of big ones. Units without room are left out.
static func cells(shape: String, ranks: Dictionary[String, PackedInt32Array], leaders: Dictionary[int, bool],
		sizes: Dictionary[int, int], rows: int, depth: int) -> Dictionary[int, Vector2i]:
	var ground: Ground = Ground.new()
	ground.rows = maxi(rows, 1)
	ground.depth = maxi(depth, 1)
	ground.sizes = sizes
	ground.loose = shape == ArmyState.SHAPE_LOOSE
	ground.taken.resize(ground.rows * ground.depth)
	var heads: PackedInt32Array = PackedInt32Array()
	var front: PackedInt32Array = _troops(ranks, UnitDef.FRONT, leaders, heads)
	var mid: PackedInt32Array = _troops(ranks, UnitDef.MID, leaders, heads)
	var back: PackedInt32Array = _troops(ranks, UnitDef.BACK, leaders, heads)
	# Without front soldiers the next ones stand in for them.
	if front.is_empty():
		front = mid
		mid = PackedInt32Array()
	if front.is_empty():
		front = back
		back = PackedInt32Array()
	match shape:
		ArmyState.SHAPE_TURTLE:
			_turtle(ground, front, mid, back, heads)
		ArmyState.SHAPE_MOON:
			_moon(ground, front, mid, back, heads)
		ArmyState.SHAPE_WEDGE:
			_wedge(ground, front, mid, back, heads)
		ArmyState.SHAPE_COLUMN:
			_column(ground, front, mid, back, heads)
		ArmyState.SHAPE_PINCER:
			_pincer(ground, front, mid, back, heads)
		ArmyState.SHAPE_TWO_LINES:
			_two_lines(ground, front, mid, back, heads)
		_:
			_line(ground, [front, mid, back, heads] as Array[PackedInt32Array])
	# The foremost stands in the first column.
	var first: int = depth
	for unit_id: int in ground.cells:
		first = mini(first, ground.cells[unit_id].x)
	for unit_id: int in ground.cells:
		ground.cells[unit_id] -= Vector2i(first, 0)
	return ground.cells


## The units of [param rank] who are no commanders; those are added to [param heads].
static func _troops(ranks: Dictionary[String, PackedInt32Array], rank: String, leaders: Dictionary[int, bool], heads: PackedInt32Array) -> PackedInt32Array:
	var found: PackedInt32Array = PackedInt32Array()
	if not ranks.has(rank):
		return found
	for unit_id: int in ranks[rank]:
		if leaders.has(unit_id):
			heads.append(unit_id)
		else:
			found.append(unit_id)
	return found


## Column after column from column [param from], from the middle outward, at most [param half] rows to each side; whoever finds no
## room there stands beside them, at the back.
static func _rows_from(from: float, half: float = INF) -> Callable:
	return func(x: float, y: float) -> float:
		if x < from:
			return FAR * 2.0 + (from - x) * COLUMN + absf(y)
		return x * COLUMN + absf(y) if absf(y) <= half else FAR + absf(y) * COLUMN - x


## One kind behind the other, a column free between them.
static func _line(ground: Ground, kinds: Array[PackedInt32Array]) -> void:
	for ids: PackedInt32Array in kinds:
		if not ids.is_empty():
			ground.fill(ids, _rows_from(ground.behind() + (0 if ground.cells.is_empty() or ground.loose else 1)))


## Front soldiers all around, the others inside, commanders in the centre.
static func _turtle(ground: Ground, front: PackedInt32Array, mid: PackedInt32Array, back: PackedInt32Array, heads: PackedInt32Array) -> void:
	var inside: float = float(ground.squares(mid) + ground.squares(back) + ground.squares(heads))
	var centre: float = minf(sqrt((inside + ground.squares(front)) / PI), ground.depth * 0.5) - 0.5
	var near: Callable = func(x: float, y: float) -> float: return Vector2(x - centre, y).length()
	for ids: PackedInt32Array in [heads, back, mid] as Array[PackedInt32Array]:
		ground.fill(ids, near)
	# Ring after ring, each from its front.
	var radius: float = sqrt(inside / PI)
	ground.fill(front, func(x: float, y: float) -> float:
		return maxf(roundf(Vector2(x - centre, y).length() - radius), 0.0) * COLUMN + x + absf(y) * 0.01)


## Front soldiers in an arc bent toward the enemy, its wings drawn back, the others inside it.
static func _moon(ground: Ground, front: PackedInt32Array, mid: PackedInt32Array, back: PackedInt32Array, heads: PackedInt32Array) -> void:
	var inside: float = float(ground.squares(mid) + ground.squares(back) + ground.squares(heads))
	var guards: float = float(ground.squares(front))
	# Wide enough for those inside and for an arc not too deep.
	var radius: float = maxf(sqrt(2.0 * inside / PI), guards / (1.5 * PI))
	radius = maxf(minf(radius, minf(ground.rows * 0.5 - 1.5, ground.depth - 2.5)), 0.5)
	var centre: float = minf(sqrt(radius * radius + 2.0 * guards / PI) - 0.5, ground.depth - 1.0)
	ground.fill(heads, func(x: float, y: float) -> float:
		return Vector2(x - centre, y).length() + (0.0 if x <= centre + 0.5 else FAR))
	# Arc after arc from the front, the wings last.
	ground.fill(front, func(x: float, y: float) -> float:
		var out: float = Vector2(x - centre, y).length() - radius
		return maxf(floorf(out), 0.0) * COLUMN + x + (0.0 if out >= 0.0 and x <= centre + 0.5 else FAR))
	for ids: PackedInt32Array in [mid, back] as Array[PackedInt32Array]:
		ground.fill(ids, func(x: float, y: float) -> float:
			var far: float = Vector2(x - centre, y).length()
			return ground.rows + ground.depth - far if far < radius + 0.5 and x <= centre + 0.5 else FAR + far)


## Front soldiers as a spearhead, the others behind it.
static func _wedge(ground: Ground, front: PackedInt32Array, mid: PackedInt32Array, back: PackedInt32Array, heads: PackedInt32Array) -> void:
	# Blunter when it would be too deep for those behind it.
	var others: float = float(ground.squares(mid) + ground.squares(back) + ground.squares(heads))
	var longest: float = maxf(ground.depth - 1.0 - ceilf(others / (ground.rows * 0.6)), 2.0)
	var slope: float = maxf(ground.squares(front) / (longest * longest), 1.0)
	ground.fill(front, func(x: float, y: float) -> float:
		return x * COLUMN + absf(y) + (0.0 if absf(y) <= x * slope + 0.5 else FAR))
	var half: float = maxf(ground.behind(), 2.0)
	for ids: PackedInt32Array in [mid, back, heads] as Array[PackedInt32Array]:
		if not ids.is_empty():
			ground.fill(ids, _rows_from(ground.behind(), half))


## Narrow and deep, to break through at one place.
static func _column(ground: Ground, front: PackedInt32Array, mid: PackedInt32Array, back: PackedInt32Array, heads: PackedInt32Array) -> void:
	var all: float = float(ground.squares(front) + ground.squares(mid) + ground.squares(back) + ground.squares(heads))
	var half: float = maxf(maxf(ceilf(sqrt(all / 2.5)), ceilf(all / (ground.depth - 1.0))), 3.0) * 0.5
	for ids: PackedInt32Array in [front, mid, heads, back] as Array[PackedInt32Array]:
		ground.fill(ids, _rows_from(0.0, half))


## Strong wings of front soldiers, a thin centre behind them with the others.
static func _pincer(ground: Ground, front: PackedInt32Array, mid: PackedInt32Array, back: PackedInt32Array, heads: PackedInt32Array) -> void:
	var held_back: int = floori(front.size() / 5.0)
	var centre: PackedInt32Array = front.slice(0, held_back)
	var wings: PackedInt32Array = front.slice(held_back)
	var inside: float = float(ground.squares(centre) + ground.squares(mid) + ground.squares(back) + ground.squares(heads))
	var wing: float = maxf(ceilf(sqrt(ground.squares(wings) * 0.5)), 1.0)
	var half: float = maxf(ceilf(sqrt(inside * 2.0)), 3.0) * 0.5
	var edge: float = minf(half + 1.0 + wing, ground.rows * 0.5)
	ground.fill(wings, func(x: float, y: float) -> float:
		return x * COLUMN + edge - absf(y) + (0.0 if absf(y) <= edge and absf(y) >= edge - wing else FAR))
	for ids: PackedInt32Array in [centre, mid, heads, back] as Array[PackedInt32Array]:
		ground.fill(ids, _rows_from(2.0, half))


## A third of the front soldiers wait behind the others and catch whoever breaks through.
static func _two_lines(ground: Ground, front: PackedInt32Array, mid: PackedInt32Array, back: PackedInt32Array, heads: PackedInt32Array) -> void:
	var first: int = ceili(front.size() * 2.0 / 3.0)
	for ids: PackedInt32Array in [front.slice(0, first), mid, back, heads, front.slice(first)] as Array[PackedInt32Array]:
		if not ids.is_empty():
			ground.fill(ids, _rows_from(ground.behind()))
