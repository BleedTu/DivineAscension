extends GutTest
## The crowd index ([BattleCrowd]) gives the same answers as looking at every unit: the nearest enemies within
## reach (large beings included), and how many still fight, while units move, fall and rout.


func _fighter(def_id: String, side: int, size: int) -> Battle.Fighter:
	var fighter: Battle.Fighter = Battle.Fighter.new()
	fighter.def = TestFixtures.content().get_unit(def_id)
	fighter.unit = UnitState.new()
	fighter.unit.def_id = def_id
	fighter.hp = fighter.def.hp
	fighter.side = side
	fighter.size = size
	return fighter


func _on_field(fighter: Battle.Fighter, anchor: Vector2i, width: int, height: int) -> bool:
	return anchor.x >= 0 and anchor.y >= 0 and anchor.x + fighter.size <= width and anchor.y + fighter.size <= height


## Whether [param fighter] fits at [param anchor] on a [param width] x [param height] field among [param taken].
func _fits(fighter: Battle.Fighter, anchor: Vector2i, width: int, height: int, taken: Dictionary[Vector2i, Battle.Fighter]) -> bool:
	for cell: Vector2i in fighter.cells_at(anchor):
		if cell.x < 0 or cell.y < 0 or cell.x >= width or cell.y >= height:
			return false
		if taken.has(cell) and taken[cell] != fighter:
			return false
	return true


## The nearest fighting enemies within reach, found by looking at every unit (the rule the index must follow).
func _by_hand(fighter: Battle.Fighter, fighters: Array[Battle.Fighter], reach: int) -> Array[Battle.Fighter]:
	var found: Array[Battle.Fighter] = []
	var best: int = reach + 1
	for other: Battle.Fighter in fighters:
		if other.side == fighter.side or not other.active():
			continue
		var distance: int = Battle.gap(fighter, other)
		if distance > reach:
			continue
		if distance < best:
			best = distance
			found.clear()
		if distance == best:
			found.append(other)
	return found


func _counts(fighters: Array[Battle.Fighter]) -> Array[int]:
	var counts: Array[int] = [0, 0]
	for fighter: Battle.Fighter in fighters:
		if fighter.active():
			counts[fighter.side] += 1
	return counts


func test_nearest_enemies_match_looking_at_every_unit() -> void:
	var width: int = 45
	var height: int = 22
	for game_seed: int in [1, 2, 3]:
		var rng: GameRng = GameRng.from_seed(game_seed)
		var fighters: Array[Battle.Fighter] = []
		var taken: Dictionary[Vector2i, Battle.Fighter] = {}
		for index: int in 160:
			var size: int = [1, 1, 1, 1, 1, 2, 3, 4][rng.range_int(0, 7)]
			var fighter: Battle.Fighter = _fighter("levy", rng.range_int(0, 1), size)
			for _try: int in 30:
				var anchor: Vector2i = Vector2i(rng.range_int(0, width - 1), rng.range_int(0, height - 1))
				if _fits(fighter, anchor, width, height, taken):
					fighter.cell = anchor
					for cell: Vector2i in fighter.cells():
						taken[cell] = fighter
					fighters.append(fighter)
					break
		var crowd: BattleCrowd = BattleCrowd.on_squares(width, height, fighters)
		for turn: int in 4:
			assert_eq(crowd.fighting, _counts(fighters), "units still fighting, by side")
			for fighter: Battle.Fighter in fighters:
				if not fighter.on_field():
					continue
				for reach: int in [1, 2, 5, 12, 40]:
					assert_eq(crowd.nearest_enemies(fighter, reach), _by_hand(fighter, fighters, reach),
						"seed %d, turn %d, reach %d" % [game_seed, turn, reach])
					assert_eq(crowd.any_within(fighter, reach), not _by_hand(fighter, fighters, reach).is_empty(), "any within %d" % reach)
				var touching: Array[Battle.Fighter] = crowd.beside(fighter)
				touching.sort_custom(func(a: Battle.Fighter, b: Battle.Fighter) -> bool: return a.order < b.order)
				assert_eq(touching, _by_hand(fighter, fighters, 1), "seed %d, turn %d, touching" % [game_seed, turn])
				assert_eq(crowd.touched(fighter), not touching.is_empty())
				assert_eq(crowd.unit_on(fighter.cell), fighter)
			# Some units step aside, a few fall or flee.
			if turn % 2 == 1:
				crowd.look()
			for fighter: Battle.Fighter in fighters:
				if not fighter.on_field():
					continue
				var roll: int = rng.range_int(1, 20)
				if roll == 1:
					crowd.fall(fighter)
				elif roll == 2:
					crowd.rout(fighter)
				elif roll <= 12:
					var next: Vector2i = fighter.cell + Battlefield.NEIGHBOURS[rng.range_int(0, 7)]
					if _on_field(fighter, next, width, height) and crowd.free_for(fighter, next):
						crowd.place(fighter, next)
