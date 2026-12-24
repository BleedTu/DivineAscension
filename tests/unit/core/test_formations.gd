extends GutTest
## Formations ([Formations]): where each kind of soldier stands in them, that they fit every battlefield, that new
## units find their own kind, and that those made for defending keep their ground.


func _army(core: GameCore, player_id: int, units: Dictionary[String, int], at: Vector2i = Vector2i(1, 0)) -> ArmyState:
	return TestFixtures.add_army(core, player_id, at, units)


func _core() -> GameCore:
	return TestFixtures.arena(PackedStringArray(["ppp"]), 1)


func _muster(core: GameCore, attackers: Array[ArmyState], defenders: Array[ArmyState]) -> Battle.Report:
	return Battle.muster(core.content, GameRng.from_seed(5), attackers, defenders, Battle.Setting.of("plains"))


## Every unit's square in [param report], by id.
func _cells(report: Battle.Report) -> Dictionary[int, Vector2i]:
	var found: Dictionary[int, Vector2i] = {}
	for unit: Dictionary in report.units:
		found[DictRead.get_int(unit, "uid")] = Vector2i(DictRead.get_int(unit, "x"), DictRead.get_int(unit, "y"))
	return found


func _of_kind(army: ArmyState, def_id: String) -> Array[int]:
	var found: Array[int] = []
	for unit: UnitState in army.units:
		if unit.def_id == def_id:
			found.append(unit.id)
	return found


## 14 front soldiers (1 to 14), 2 middle ones, 5 back ones and a commander (22), in [param shape].
func _sample(shape: String, rows: int = 20, depth: int = 10) -> Dictionary[int, Vector2i]:
	var ranks: Dictionary[String, PackedInt32Array] = {
		UnitDef.FRONT: PackedInt32Array(range(1, 15)), UnitDef.MID: PackedInt32Array([15, 16]),
		UnitDef.BACK: PackedInt32Array([17, 18, 19, 20, 21, 22])}
	return Formations.cells(shape, ranks, {22: true} as Dictionary[int, bool], {} as Dictionary[int, int], rows, depth)


func test_everybody_has_a_square_of_their_own_in_every_formation() -> void:
	for shape: String in ArmyState.SHAPES:
		for block: Vector2i in [Vector2i(20, 10), Vector2i(7, 12), Vector2i(40, 7)] as Array[Vector2i]:
			var cells: Dictionary[int, Vector2i] = _sample(shape, block.x, block.y)
			var used: Dictionary[Vector2i, bool] = {}
			var foremost: int = block.y
			for unit_id: int in cells:
				used[cells[unit_id]] = true
				foremost = mini(foremost, cells[unit_id].x)
				assert_true(Rect2i(Vector2i.ZERO, Vector2i(block.y, block.x)).has_point(cells[unit_id]), shape)
			assert_eq(used.size(), cells.size(), shape)
			assert_eq(foremost, 0, shape)
			if shape != ArmyState.SHAPE_LOOSE:
				assert_eq(cells.size(), 22, shape)


func test_turtle_shell_has_soldiers_around_and_the_commander_deep_inside() -> void:
	var cells: Dictionary[int, Vector2i] = _sample(ArmyState.SHAPE_TURTLE)
	for step: Vector2i in Battlefield.NEIGHBOURS:
		assert_true(cells.values().has(cells[22] + step), "somebody on every side of the commander")
	for inner: int in range(15, 22):
		var front: Array[int] = []
		front.assign(range(1, 15))
		assert_true(front.any(func(guard: int) -> bool: return cells[guard].y == cells[inner].y and cells[guard].x < cells[inner].x),
			"a front soldier before each of the others")
		assert_true(front.any(func(guard: int) -> bool: return cells[guard].y < cells[inner].y))
		assert_true(front.any(func(guard: int) -> bool: return cells[guard].y > cells[inner].y))


func test_the_other_formations_look_like_their_names() -> void:
	var wedge: Dictionary[int, Vector2i] = _sample(ArmyState.SHAPE_WEDGE)
	var tip: int = 0
	for unit_id: int in wedge:
		tip += 1 if wedge[unit_id].x == 0 else 0
	assert_between(tip, 1, 2, "a point toward the enemy")
	var column: Dictionary[int, Vector2i] = _sample(ArmyState.SHAPE_COLUMN)
	var rows: Dictionary[int, bool] = {}
	for unit_id: int in column:
		rows[column[unit_id].y] = true
	assert_lt(rows.size(), 5, "narrow")
	var pincer: Dictionary[int, Vector2i] = _sample(ArmyState.SHAPE_PINCER)
	for unit_id: int in range(15, 23):
		assert_gt(pincer[unit_id].x, 1, "the others behind the wings")
	var two: Dictionary[int, Vector2i] = _sample(ArmyState.SHAPE_TWO_LINES)
	assert_lt(two[1].x, two[17].x)
	assert_gt(two[14].x, two[17].x, "the last soldiers wait behind the archers")
	var moon: Dictionary[int, Vector2i] = _sample(ArmyState.SHAPE_MOON)
	assert_gt(moon[22].x, 1, "the commander behind the arc")
	var loose: Dictionary[int, Vector2i] = _sample(ArmyState.SHAPE_LOOSE)
	for unit_id: int in loose:
		for step: Vector2i in Pathfinder.STRAIGHT:
			assert_false(loose.values().has(loose[unit_id] + step), "nobody right beside another")


func test_an_army_stands_in_its_formation_on_both_sides() -> void:
	var core: GameCore = _core()
	var units: Dictionary[String, int] = {"captain": 1, "dawn_spearman": 14, "dawn_archer": 5}
	for shape: String in ArmyState.SHAPES:
		var left: ArmyState = _army(core, 0, units)
		var right: ArmyState = _army(core, GameState.NEUTRAL, units, Vector2i(2, 0))
		left.shape = shape
		right.shape = shape
		var report: Battle.Report = _muster(core, [left] as Array[ArmyState], [right] as Array[ArmyState])
		var cells: Dictionary[int, Vector2i] = _cells(report)
		assert_eq(cells.size(), 40)
		var width: int = DictRead.get_int(report.field, "width")
		var mirrored: int = 0
		for index: int in left.units.size():
			var a: Vector2i = cells[left.units[index].id]
			var b: Vector2i = cells[right.units[index].id]
			mirrored += 1 if a.y == b.y and a.x == width - 1 - b.x else 0
		assert_eq(mirrored, 20, "%s: the defenders are a mirror of the attackers" % shape)


func test_a_big_army_with_giants_fits_in_every_formation() -> void:
	var core: GameCore = _core()
	var giant: String = ""
	for def_id: String in core.content.units:
		if core.content.units[def_id].size == 3 and not core.content.units[def_id].commander:
			giant = def_id
			break
	assert_ne(giant, "")
	for shape: String in ArmyState.SHAPES:
		var big: ArmyState = _army(core, 0, {"captain": 1, giant: 3, "dawn_spearman": 150, "dawn_archer": 60} as Dictionary[String, int])
		var behind: ArmyState = _army(core, 0, {"captain": 1, "dawn_spearman": 20} as Dictionary[String, int])
		big.shape = shape
		behind.shape = shape
		behind.band_line = 1
		var foe: ArmyState = _army(core, GameState.NEUTRAL, {"militia": 5} as Dictionary[String, int], Vector2i(2, 0))
		var report: Battle.Report = _muster(core, [big, behind] as Array[ArmyState], [foe] as Array[ArmyState])
		var used: Dictionary[Vector2i, bool] = {}
		var covered: int = 0
		for unit: Dictionary in report.units:
			for dx: int in DictRead.get_int(unit, "size", 1):
				for dy: int in DictRead.get_int(unit, "size", 1):
					used[Vector2i(DictRead.get_int(unit, "x") + dx, DictRead.get_int(unit, "y") + dy)] = true
					covered += 1
		assert_eq(used.size(), covered, "%s: nobody on another's square" % shape)


func test_new_units_stand_with_their_own_kind() -> void:
	var core: GameCore = _core()
	var army: ArmyState = _army(core, 0, {"captain": 1, "dawn_spearman": 6, "dawn_archer": 3} as Dictionary[String, int])
	var other: ArmyState = _army(core, 0, {"captain": 1, "dawn_archer": 1, "dawn_spearman": 1} as Dictionary[String, int])
	# Spearmen high up on the field, archers far below them.
	var row: int = -9
	for unit_id: int in _of_kind(army, "dawn_spearman"):
		army.units.filter(func(unit: UnitState) -> bool: return unit.id == unit_id)[0].spot = Vector2i(1, row)
		row += 1
	row = 6
	for unit_id: int in _of_kind(army, "dawn_archer"):
		army.units.filter(func(unit: UnitState) -> bool: return unit.id == unit_id)[0].spot = Vector2i(4, row)
		row += 1
	army.units[0].spot = Vector2i(5, 0)
	other.units[1].spot = Vector2i(0, 0)
	var joining: Array[int] = [other.units[1].id, other.units[2].id]
	assert_true(core.submit(TransferUnitsCommand.create(0, other.id, army.id, joining)).ok)
	var foe: ArmyState = _army(core, GameState.NEUTRAL, {"militia": 5} as Dictionary[String, int], Vector2i(2, 0))
	var cells: Dictionary[int, Vector2i] = _cells(_muster(core, [army] as Array[ArmyState], [foe] as Array[ArmyState]))
	for def_id: String in ["dawn_spearman", "dawn_archer"]:
		var kin: Array[int] = _of_kind(army, def_id)
		var newcomer: int = kin[kin.size() - 1]
		assert_true(joining.has(newcomer))
		assert_eq(cells[newcomer].x, cells[kin[0]].x, "%s: in the same column" % def_id)
		assert_true(kin.any(func(unit_id: int) -> bool: return absi(cells[unit_id].y - cells[newcomer].y) == 1), "right beside one of them")


func test_the_first_of_a_kind_stands_with_its_rank() -> void:
	var core: GameCore = _core()
	var army: ArmyState = _army(core, 0, {"captain": 1, "dawn_spearman": 4, "militia": 1} as Dictionary[String, int])
	for index: int in 5:
		army.units[index].spot = Vector2i(2 if index > 0 else 6, -8 + index)
	var foe: ArmyState = _army(core, GameState.NEUTRAL, {"militia": 5} as Dictionary[String, int], Vector2i(2, 0))
	var cells: Dictionary[int, Vector2i] = _cells(_muster(core, [army] as Array[ArmyState], [foe] as Array[ArmyState]))
	assert_eq(cells[army.units[5].id].x, cells[army.units[1].id].x, "front soldiers beside front soldiers")


func test_units_of_one_kind_stand_together_in_the_line() -> void:
	var core: GameCore = _core()
	var army: ArmyState = _army(core, 0, {"captain": 1, "dawn_spearman": 3, "militia": 3} as Dictionary[String, int])
	# As if recruited in turn.
	var mixed: Array[UnitState] = [army.units[0]]
	for index: int in 3:
		mixed.append(army.units[1 + index])
		mixed.append(army.units[4 + index])
	army.units = mixed
	var foe: ArmyState = _army(core, GameState.NEUTRAL, {"militia": 5} as Dictionary[String, int], Vector2i(2, 0))
	var cells: Dictionary[int, Vector2i] = _cells(_muster(core, [army] as Array[ArmyState], [foe] as Array[ArmyState]))
	for def_id: String in ["dawn_spearman", "militia"]:
		var kin: Array[int] = _of_kind(army, def_id)
		for index: int in 2:
			assert_eq(cells[kin[index + 1]].y - cells[kin[index]].y, 1, def_id)


func test_arrange_army_command() -> void:
	var core: GameCore = _core()
	var army: ArmyState = _army(core, 0, {"captain": 1, "dawn_spearman": 4} as Dictionary[String, int])
	var foe: ArmyState = _army(core, GameState.NEUTRAL, {"militia": 2} as Dictionary[String, int], Vector2i(2, 0))
	army.units[1].spot = Vector2i(3, 3)
	assert_false(core.submit(ArrangeArmyCommand.create(0, foe.id, ArmyState.SHAPE_TURTLE)).ok, "not yours")
	assert_false(core.submit(ArrangeArmyCommand.create(0, army.id, "circus")).ok, "no such formation")
	assert_true(core.submit(ArrangeArmyCommand.create(0, army.id, ArmyState.SHAPE_TURTLE)).ok)
	assert_eq(army.shape, ArmyState.SHAPE_TURTLE)
	assert_false(army.units[1].has_spot(), "nobody keeps a place set by hand")
	assert_eq(ArmyState.from_dict(army.to_dict()).shape, ArmyState.SHAPE_TURTLE, "saved")
	var copy: Command = CommandCodec.from_dict(ArrangeArmyCommand.create(0, army.id, ArmyState.SHAPE_MOON).to_dict())
	assert_true(copy is ArrangeArmyCommand)
	var arranged: ArrangeArmyCommand = copy
	assert_eq(arranged.shape, ArmyState.SHAPE_MOON)
	foe.attack_target = army.pos.duplicate_pos()
	assert_false(core.submit(ArrangeArmyCommand.create(0, army.id, ArmyState.SHAPE_LINE)).ok, "attacked already")


## The first round in which one of [param army]'s units walks; 1000 for never.
func _first_step(report: Battle.Report, army: ArmyState) -> int:
	for action: Dictionary in report.actions:
		if DictRead.get_string(action, "kind") == "move" and army.has_unit(DictRead.get_int(action, "unit")):
			return DictRead.get_int(action, "round")
	return 1000


func test_defensive_formations_hold_their_ground() -> void:
	for shape: String in [ArmyState.SHAPE_LINE, ArmyState.SHAPE_TURTLE]:
		var core: GameCore = _core()
		var army: ArmyState = _army(core, 0, {"captain": 1, "dawn_spearman": 20} as Dictionary[String, int])
		army.shape = shape
		var foe: ArmyState = _army(core, GameState.NEUTRAL, {"dawn_spearman": 45} as Dictionary[String, int], Vector2i(2, 0))
		var report: Battle.Report = Battle.fight(core.content, GameRng.from_seed(3), [foe] as Array[ArmyState], [army] as Array[ArmyState],
			Battle.Setting.of("plains"))
		if shape == ArmyState.SHAPE_LINE:
			assert_eq(_first_step(report, army), 1, "a line goes to meet the enemy")
		else:
			assert_gt(_first_step(report, army), 1, "a shell waits")
