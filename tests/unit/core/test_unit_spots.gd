extends GutTest
## Free placement: the field's size comes from the troops alone; each side's units stand in its zone, with a
## strip in the middle nobody stands in; units their player placed ([member UnitState.spot]) stand there, an army
## that does not fit moves in as a block, and a unit whose square is taken goes to the nearest free one.


func _army(core: GameCore, player_id: int, units: Dictionary[String, int]) -> ArmyState:
	return TestFixtures.add_army(core, player_id, Vector2i(0, 0), units)


func _muster(core: GameCore, attackers: Array[ArmyState], defenders: Array[ArmyState]) -> Battle.Report:
	return Battle.muster(core.content, GameRng.from_seed(5), attackers, defenders, Battle.Setting.of("forest"))


func _cell(report: Battle.Report, unit_id: int) -> Vector2i:
	for unit: Dictionary in report.units:
		if DictRead.get_int(unit, "uid") == unit_id:
			return Vector2i(DictRead.get_int(unit, "x"), DictRead.get_int(unit, "y"))
	return Vector2i(-1, -1)


func _field(report: Battle.Report) -> Battlefield:
	var field: Battlefield = Battlefield.new()
	field.width = DictRead.get_int(report.field, "width")
	field.height = DictRead.get_int(report.field, "height")
	var zones: Array = DictRead.get_array(report.field, "zones")
	for side: int in 2:
		var pair: Array = zones[side]
		field.zones[side] = Vector2i(roundi(DictRead.to_float(pair[0])), roundi(DictRead.to_float(pair[1])))
	return field


func _armies() -> Array:
	var core: GameCore = TestFixtures.arena(PackedStringArray(["fff"]), 1)
	var hero: ArmyState = _army(core, 0, {"dawn_herald": 1, "dawn_spearman": 20, "dawn_archer": 6} as Dictionary[String, int])
	var captain: ArmyState = _army(core, 0, {"captain": 1, "dawn_spearman": 12} as Dictionary[String, int])
	var enemy: ArmyState = _army(core, GameState.NEUTRAL, {"militia": 30} as Dictionary[String, int])
	return [core, hero, captain, enemy]


func test_the_field_stays_the_same_however_the_armies_stand() -> void:
	var setup: Array = _armies()
	var core: GameCore = setup[0]
	var hero: ArmyState = setup[1]
	var captain: ArmyState = setup[2]
	var enemy: ArmyState = setup[3]
	var mine: Array[ArmyState] = [hero, captain]
	var before: Battle.Report = _muster(core, mine, [enemy] as Array[ArmyState])
	captain.band_line = 1
	hero.merged = true
	captain.merged = true
	hero.units[3].spot = Vector2i(2, -8)
	var after: Battle.Report = _muster(core, mine, [enemy] as Array[ArmyState])
	before.field.erase("displaced")
	after.field.erase("displaced")
	assert_eq(after.field, before.field, "same size, zones and obstacles")


func test_nobody_stands_in_the_middle_strip() -> void:
	var setup: Array = _armies()
	var core: GameCore = setup[0]
	var report: Battle.Report = _muster(core, [setup[1], setup[2]] as Array[ArmyState], [setup[3]] as Array[ArmyState])
	var field: Battlefield = _field(report)
	assert_eq(field.zones[1].x - field.zones[0].y - 1, core.content.middle_gap, "the strip is middle_gap wide")
	for unit: Dictionary in report.units:
		var side: int = DictRead.get_int(unit, "side")
		var x: int = DictRead.get_int(unit, "x")
		assert_true(x >= field.zones[side].x and x <= field.zones[side].y, "in its own zone")
	for object: Dictionary in DictRead.get_dict_array(report.field, "objects"):
		var x: int = DictRead.get_int(object, "x")
		assert_false(x >= field.zones[0].x and x <= field.zones[1].y and (x <= field.zones[0].y or x >= field.zones[1].x),
			"no obstacle in a zone")


func test_spots_are_kept_and_mirror_for_defenders() -> void:
	var field: Battlefield = Battlefield.new()
	field.width = 60
	field.height = 21
	field.zones = [Vector2i(9, 20), Vector2i(35, 46)]
	for side: int in 2:
		for footprint: int in [1, 3]:
			var spot: Vector2i = Vector2i(4, -3)
			assert_eq(field.spot_of(field.square_of(spot, footprint, side), footprint, side), spot)
	assert_eq(field.square_of(Vector2i.ZERO, 1, 0), Vector2i(20, 10), "the attacker's front column, middle row")
	assert_eq(field.square_of(Vector2i.ZERO, 1, 1), Vector2i(35, 10), "the defender's front column")


func test_placed_units_stand_on_their_spots() -> void:
	var setup: Array = _armies()
	var core: GameCore = setup[0]
	var hero: ArmyState = setup[1]
	var defender: ArmyState = setup[3]
	hero.units[0].spot = Vector2i(5, -4)
	defender.units[0].spot = Vector2i(1, 3)
	var report: Battle.Report = _muster(core, [hero] as Array[ArmyState], [defender] as Array[ArmyState])
	var field: Battlefield = _field(report)
	assert_eq(_cell(report, hero.units[0].id), field.square_of(Vector2i(5, -4), 1, 0))
	assert_eq(_cell(report, defender.units[0].id), field.square_of(Vector2i(1, 3), 1, 1))
	assert_true(DictRead.get_array(report.field, "displaced").is_empty())


func test_an_army_too_far_out_moves_in_as_a_block() -> void:
	var setup: Array = _armies()
	var core: GameCore = setup[0]
	var captain: ArmyState = setup[2]
	# Placed for a much taller field: rows 40 to 42 below the middle.
	for index: int in 3:
		captain.units[index].spot = Vector2i(2, 40 + index)
	var report: Battle.Report = _muster(core, [captain] as Array[ArmyState], [setup[3]] as Array[ArmyState])
	var field: Battlefield = _field(report)
	var first: Vector2i = _cell(report, captain.units[0].id)
	assert_eq(first.y, field.height - 3, "at the bottom of the field")
	assert_eq(_cell(report, captain.units[1].id), first + Vector2i(0, 1), "shape kept")
	assert_eq(_cell(report, captain.units[2].id), first + Vector2i(0, 2), "shape kept")


func test_the_higher_ranked_army_keeps_a_contested_square() -> void:
	var setup: Array = _armies()
	var core: GameCore = setup[0]
	var hero: ArmyState = setup[1]
	var captain: ArmyState = setup[2]
	captain.units[1].spot = Vector2i(0, 0)
	hero.units[1].spot = Vector2i(0, 0)
	var report: Battle.Report = _muster(core, [captain, hero] as Array[ArmyState], [setup[3]] as Array[ArmyState])
	var field: Battlefield = _field(report)
	assert_eq(_cell(report, hero.units[1].id), field.square_of(Vector2i.ZERO, 1, 0), "the hero's army first")
	var moved: Vector2i = _cell(report, captain.units[1].id)
	assert_eq(maxi(absi(moved.x - field.square_of(Vector2i.ZERO, 1, 0).x), absi(moved.y - field.square_of(Vector2i.ZERO, 1, 0).y)), 1,
		"the captain's next to it")
	assert_eq(Array(DictRead.get_array(report.field, "displaced")), [captain.units[1].id])


func test_a_new_unit_stands_beside_its_placed_army() -> void:
	var setup: Array = _armies()
	var core: GameCore = setup[0]
	var captain: ArmyState = setup[2]
	for index: int in captain.units.size() - 1:
		captain.units[index].spot = Vector2i(index % 2, -12 + floori(index / 2.0))
	var report: Battle.Report = _muster(core, [captain] as Array[ArmyState], [setup[3]] as Array[ArmyState])
	var field: Battlefield = _field(report)
	var newcomer: Vector2i = _cell(report, captain.units[captain.units.size() - 1].id)
	var corner: Vector2i = field.square_of(Vector2i(0, -12), 1, 0)
	assert_lt(absi(newcomer.y - corner.y), 9, "near its army's rows, not in the middle of the field")
	assert_lt(absi(newcomer.x - corner.x), 3)


func test_place_units_command() -> void:
	var core: GameCore = TestFixtures.arena(PackedStringArray(["ppp"]), 1)
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(1, 0), {"captain": 1, "dawn_spearman": 4} as Dictionary[String, int])
	var other: ArmyState = TestFixtures.add_army(core, GameState.NEUTRAL, Vector2i(2, 0), {"militia": 2} as Dictionary[String, int])
	var units: Array[int] = [army.units[1].id, army.units[2].id]
	var places: Array[Vector2i] = [Vector2i(3, -2), UnitState.NO_SPOT]
	assert_false(core.submit(PlaceUnitsCommand.create(0, [other.units[0].id] as Array[int], [Vector2i.ZERO] as Array[Vector2i])).ok,
		"not yours")
	assert_false(core.submit(PlaceUnitsCommand.create(0, units, [Vector2i(-5, 0), Vector2i.ZERO] as Array[Vector2i])).ok,
		"off the field")
	assert_true(core.submit(PlaceUnitsCommand.create(0, units, places)).ok)
	assert_eq(army.units[1].spot, Vector2i(3, -2))
	assert_false(army.units[2].has_spot())
	assert_eq(UnitState.from_dict(army.units[1].to_dict()).spot, Vector2i(3, -2), "saved")
	var copy: Command = CommandCodec.from_dict(PlaceUnitsCommand.create(0, units, places).to_dict())
	assert_true(copy is PlaceUnitsCommand)
	var placed: PlaceUnitsCommand = copy
	assert_eq(placed.spots, places)
	other.attack_target = army.pos.duplicate_pos()
	assert_false(core.submit(PlaceUnitsCommand.create(0, units, places)).ok, "a defender attacked keeps its places")
