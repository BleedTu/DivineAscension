extends GutTest
## Battles at sea are fought on the ships ([Decks]): planks, the water, ships that sail on, swimmers and the wind that throws people overboard.

const MEN: Dictionary[String, int] = {"dawn_herald": 1, "dawn_swordsman": 22, "dawn_archer": 12, "ship": 1}

var content: ContentDB
var _next: int = 1


func before_each() -> void:
	content = TestFixtures.content()
	_next = 1


func _army(side: int, units: Dictionary[String, int], flank: String = "") -> ArmyState:
	var army: ArmyState = ArmyState.new()
	army.id = _next
	_next += 1
	army.owner = side
	army.flank = flank
	for unit_id: String in units:
		for _i: int in units[unit_id]:
			army.units.append(UnitState.create(_next, content.get_unit(unit_id)))
			_next += 1
	army.leader_id = army.units[0].id
	return army


func _fight(attackers: Array[ArmyState], defenders: Array[ArmyState], battle_seed: int = 1, where: Battle.Setting = null) -> Battle.Report:
	return Battle.fight(content, GameRng.from_seed(battle_seed), attackers, defenders, where if where != null else Battle.Setting.of("sea"))


func _of_kind(report: Battle.Report, kind: String) -> Array[Dictionary]:
	return report.actions.filter(func(action: Dictionary) -> bool: return action["kind"] == kind)


## The ships as the report tells them, on a field of its size.
func _decks(report: Battle.Report) -> Decks:
	return Battlefield.frame_of(report.field).decks


func test_ships_are_ground_and_the_planks_the_only_way_across() -> void:
	var report: Battle.Report = _fight([_army(0, MEN)], [_army(1, {"captain": 1, "militia": 30, "ship": 1})])
	assert_false(report.units.any(func(unit: Dictionary) -> bool: return unit["def"] == "ship"))
	var decks: Decks = _decks(report)
	assert_eq(decks.hulls.size(), 2)
	var planks: Array = DictRead.get_array(DictRead.get_dict(report.field, "decks"), "planks")
	assert_eq(planks.size(), 3)
	var over: int = 0
	for unit: Dictionary in report.units:
		var at: Vector2i = Vector2i(DictRead.get_int(unit, "x"), DictRead.get_int(unit, "y"))
		assert_eq(decks.hulls[decks.hull_at(at)].side, DictRead.get_int(unit, "side"), "everybody begins on a ship of theirs")
	for move: Dictionary in _of_kind(report, "move"):
		var to: Vector2i = Vector2i(DictRead.get_int(move, "x"), DictRead.get_int(move, "y"))
		var on_plank: bool = planks.any(func(plank: Array) -> bool:
			return Rect2i(roundi(DictRead.to_float(plank[0])), roundi(DictRead.to_float(plank[1])), roundi(DictRead.to_float(plank[2])), roundi(DictRead.to_float(plank[3]))).has_point(to))
		over += 1 if on_plank else 0
		assert_true(on_plank or decks.hull_at(to) >= 0, "nobody walks on the water")
	assert_gt(over, 0)


func test_the_largest_beings_get_across_too() -> void:
	var report: Battle.Report = _fight([_army(0, {"dawn_herald": 1, "throne_warden": 3, "ship": 1})], [_army(1, {"captain": 1, "militia": 30, "ship": 1})], 2)
	assert_eq(report.winner, Battle.ATTACKER)


func test_two_ships_board_one_from_both_sides() -> void:
	var report: Battle.Report = _fight([_army(0, MEN), _army(0, MEN)], [_army(1, MEN)], 3)
	var decks: Decks = _decks(report)
	var columns: Array[int] = []
	for hull: Decks.Hull in decks.hulls:
		columns.append(hull.at.x)
	columns.sort()
	var middle: Array[Decks.Hull] = decks.hulls.filter(func(hull: Decks.Hull) -> bool: return hull.side == Battle.DEFENDER)
	assert_eq(middle[0].at.x, columns[1])
	assert_eq(DictRead.get_array(DictRead.get_dict(report.field, "decks"), "planks").size(), 6)


func test_a_ship_that_has_won_sails_to_the_next() -> void:
	var weak: Dictionary[String, int] = {"captain": 1, "militia": 6, "ship": 1}
	var report: Battle.Report = _fight([_army(0, MEN), _army(0, MEN)], [_army(1, weak), _army(1, MEN)], 4)
	var sails: Array[Dictionary] = _of_kind(report, "sail")
	assert_gt(sails.size(), 0)
	assert_gt(DictRead.get_array(sails[0], "units").size(), 0, "with everybody on it")
	var after: Array[Dictionary] = _of_kind(report, "planks").filter(func(action: Dictionary) -> bool: return DictRead.get_int(action, "round") > DictRead.get_int(sails[0], "round"))
	assert_gt(after.size(), 0, "and lays its planks there")


func test_swimmers_come_from_the_side_they_chose() -> void:
	var guards: Dictionary[String, int] = {"naga_spearmaster": 1, "naga_guard": 10}
	for flank: String in ArmyState.FLANKS:
		var report: Battle.Report = Battle.muster(content, GameRng.from_seed(1), [_army(-1, guards, flank)] as Array[ArmyState],
			[_army(0, MEN)] as Array[ArmyState], Battle.Setting.of("sea"))
		var ship: int = _decks(report).hulls[0].at.x
		var left: int = 0
		var right: int = 0
		for unit: Dictionary in report.units:
			if unit["side"] == Battle.ATTACKER:
				left += 1 if DictRead.get_int(unit, "x") < ship else 0
				right += 1 if DictRead.get_int(unit, "x") >= ship + Decks.WIDE else 0
		assert_eq(left + right, 11, "all of them in the water")
		assert_eq(left > 0, flank != ArmyState.FLANK_RIGHT)
		assert_eq(right > 0, flank != ArmyState.FLANK_LEFT)


func test_swimmers_climb_aboard_as_they_like() -> void:
	var report: Battle.Report = _fight([_army(-1, {"naga_spearmaster": 1, "naga_guard": 40})], [_army(0, {"dawn_herald": 1, "dawn_archer": 10, "ship": 1})], 6)
	assert_eq(report.winner, Battle.ATTACKER)
	assert_eq(_of_kind(report, "climb").size(), 0)


func test_who_cannot_swim_drowns_or_climbs_out() -> void:
	var lost: ArmyState = _army(1, {"captain": 1, "militia": 30})
	var report: Battle.Report = _fight([_army(0, {"dawn_herald": 1, "dawn_swordsman": 5, "ship": 1})], [lost], 8)
	assert_eq(_of_kind(report, "splash").filter(func(action: Dictionary) -> bool: return action["round"] == 1).size(), 31)
	assert_gt(_of_kind(report, "climb").size(), 0)
	var ticks: Array[Dictionary] = _of_kind(report, "tick")
	assert_gt(ticks.size(), 0)
	assert_eq(DictRead.get_int(ticks[0], "round"), 1 + Decks.SAFE + 1, "the first rounds are safe")
	assert_eq(DictRead.get_string(ticks[0], "effect"), Decks.DROWNING)
	for index: int in range(1, Decks.CLIMBS.size()):
		assert_lt(Decks.CLIMBS[index], Decks.CLIMBS[index - 1], "the larger, the harder")


func test_the_whirlwind_throws_people_overboard() -> void:
	var thrown: int = 0
	var splashed: int = 0
	for battle_seed: int in range(1, 5):
		var report: Battle.Report = _fight([_army(0, {"wind_mage": 1, "dawn_swordsman": 30, "ship": 1})], [_army(1, {"captain": 1, "militia": 30, "ship": 1})], battle_seed)
		thrown += _of_kind(report, "throw").size()
		splashed += _of_kind(report, "splash").size()
	assert_gt(thrown, 4)
	assert_gt(splashed, 0)
	var on_land: Battle.Report = _fight([_army(0, {"wind_mage": 1, "dawn_swordsman": 30})], [_army(1, {"captain": 1, "militia": 30})], 1, Battle.Setting.of("plains"))
	assert_gt(_of_kind(on_land, "throw").size(), 0, "on land too")
	assert_eq(_of_kind(on_land, "splash").size(), 0)


func test_giants_break_a_ship_and_ordinary_soldiers_do_not() -> void:
	var guarded: ArmyState = _army(0, MEN)
	var ship: UnitState = guarded.units[guarded.units.size() - 1]
	var report: Battle.Report = _fight([_army(-1, {"abyssal_behemoth": 3})], [guarded], 10)
	assert_gt(_of_kind(report, "hull").size(), 0)
	if not _of_kind(report, "sink").is_empty():
		assert_has(report.dead, ship.id)
		assert_eq(ship.hp, 0)
		assert_gt(_of_kind(report, "splash").size(), 0, "everybody on it is in the water")
	else:
		assert_lt(ship.hp, content.get_unit("ship").hp)
	assert_eq(_of_kind(_fight([_army(0, MEN)], [_army(1, MEN)], 1), "hull").size(), 0)


func test_from_the_coast_the_planks_lead_to_the_shore() -> void:
	var core: GameCore = TestFixtures.arena(PackedStringArray(["pp~~", "pp~~"]))
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(1, 0), {"dawn_herald": 1, "dawn_swordsman": 30})
	var guards: ArmyState = TestFixtures.add_army(core, 1, Vector2i(2, 0), {"ship": 1, "militia": 5})
	guards.leader_id = 0
	var where: Battle.Setting = Battle.Setting.at(content, core.state, guards.pos, [army] as Array[ArmyState])
	assert_true(where.ashore.has(army.id))
	var report: Battle.Report = _fight([army], [guards], 7, where)
	assert_eq(report.winner, Battle.ATTACKER)
	assert_gt(_decks(report).shore_to, 0)
	assert_eq(_of_kind(report, "splash").size(), 0)


func test_the_same_battle_comes_out_the_same() -> void:
	var told: Array[String] = []
	for _time: int in 2:
		_next = 1
		told.append(JSON.stringify(_fight([_army(0, MEN), _army(0, MEN)], [_army(1, MEN), _army(1, MEN)], 5).to_dict()))
	assert_eq(told[0], told[1])


func test_looking_at_the_troops_shows_the_ship_at_the_helm() -> void:
	var army: ArmyState = _army(0, MEN)
	var none: Array[ArmyState] = []
	var report: Battle.Report = Battle.muster(content, GameRng.from_seed(1), none, [army] as Array[ArmyState], Battle.Setting.of("sea"))
	assert_eq(report.units.size(), army.size())
	assert_eq(report.units.filter(func(unit: Dictionary) -> bool: return unit["def"] == "ship").size(), 1)
	var frame: Battlefield = Battlefield.frame_of(report.field)
	var deck: Vector2i = frame.decks.hulls[0].at + Vector2i(6, 12)
	var free: Dictionary[Vector2i, bool] = {}
	assert_true(frame.fits(deck, 1, Battle.DEFENDER, free))
	assert_false(frame.fits(deck + Vector2i(Decks.WIDE, 0), 1, Battle.DEFENDER, free), "nobody is placed in the water")
	army.units[3].spot = frame.spot_of(deck, 1, Battle.DEFENDER)
	report = Battle.muster(content, GameRng.from_seed(1), none, [army] as Array[ArmyState], Battle.Setting.of("sea"))
	var placed: Dictionary = report.units.filter(func(unit: Dictionary) -> bool: return unit["uid"] == army.units[3].id)[0]
	assert_eq(Vector2i(DictRead.get_int(placed, "x"), DictRead.get_int(placed, "y")), deck, "it stands where its player put it")


func test_the_side_is_an_order_and_is_saved() -> void:
	var core: GameCore = TestFixtures.arena(PackedStringArray(["~~"]))
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), {"naga_spearmaster": 1, "naga_guard": 3})
	assert_true(core.submit(SetBattleOrderCommand.create(0, army.id, ArmyState.ORDER_AUTO, "", ArmyState.FLANK_LEFT)).ok)
	assert_false(core.submit(SetBattleOrderCommand.create(0, army.id, ArmyState.ORDER_AUTO, "", "above")).ok)
	assert_eq(ArmyState.from_dict(army.to_dict()).flank, ArmyState.FLANK_LEFT)


# --- Placing units by hand ---

func _muster(attackers: Array[ArmyState], defenders: Array[ArmyState], where: Battle.Setting = null) -> Battle.Report:
	return Battle.muster(content, GameRng.from_seed(1), attackers, defenders, where if where != null else Battle.Setting.of("sea"))


func _at(report: Battle.Report, unit: UnitState) -> Vector2i:
	for shown: Dictionary in report.units:
		if shown["uid"] == unit.id:
			return Vector2i(DictRead.get_int(shown, "x"), DictRead.get_int(shown, "y"))
	return Vector2i(-1, -1)


func test_swimmers_can_be_placed_on_both_sides_of_the_ship() -> void:
	var swimmers: ArmyState = _army(0, {"naga_spearmaster": 1, "naga_guard": 10})
	var prey: ArmyState = _army(1, MEN)
	for turned: bool in [false, true]:
		swimmers.owner = 1 if turned else 0
		var attackers: Array[ArmyState] = [prey if turned else swimmers]
		var defenders: Array[ArmyState] = [swimmers if turned else prey]
		var side: int = Battle.DEFENDER if turned else Battle.ATTACKER
		var frame: Battlefield = Battlefield.frame_of(_muster(attackers, defenders).field)
		var waters: Array[Rect2i] = frame.decks.waters()
		assert_eq(waters.size(), 2, "left and right of the ship")
		assert_eq(frame.decks.grounds_of(side, false, true), waters)
		var wanted: Dictionary[int, Vector2i] = {}
		for index: int in 2:
			for row: int in 5:
				var cell: Vector2i = Vector2i(waters[index].position.x + row % 2, 2 + row * 3)
				assert_true(frame.fits(cell, 1, side, {} as Dictionary[Vector2i, bool], true), "%s" % cell)
				wanted[index * 5 + row] = cell
				swimmers.units[index * 5 + row].spot = frame.spot_of(cell, 1, side)
		assert_false(frame.fits(frame.decks.hulls[0].at + Vector2i(4, 8), 1, side, {} as Dictionary[Vector2i, bool], true), "not on the enemy's deck")
		var report: Battle.Report = _muster(attackers, defenders)
		for index: int in wanted:
			assert_eq(_at(report, swimmers.units[index]), wanted[index], "where its player put it")
		# The water grows with more swimmers: they keep their places at the ship.
		var crowd: ArmyState = _army(swimmers.owner, {"naga_guard": 150})
		if turned:
			defenders.append(crowd)
		else:
			attackers.append(crowd)
		report = _muster(attackers, defenders)
		var more: Battlefield = Battlefield.frame_of(report.field)
		assert_gt(more.width, frame.width)
		for index: int in wanted:
			assert_eq(_at(report, swimmers.units[index]).x - more.decks.hulls[0].at.x, wanted[index].x - frame.decks.hulls[0].at.x)


func test_everybody_looks_toward_the_enemy() -> void:
	var report: Battle.Report = _muster([_army(0, {"naga_spearmaster": 1, "naga_guard": 10})] as Array[ArmyState], [_army(1, MEN)] as Array[ArmyState])
	var decks: Decks = _decks(report)
	for unit: Dictionary in report.units:
		if unit["side"] == Battle.ATTACKER:
			var at: Vector2 = Vector2(DictRead.get_float(unit, "x"), DictRead.get_float(unit, "y"))
			assert_eq(decks.face_at(at, Battle.ATTACKER), 1 if at.x < decks.hulls[0].at.x else -1)
	# Two ships board one from both sides: the crew on its right looks left.
	report = _muster([_army(0, MEN), _army(0, MEN)] as Array[ArmyState], [_army(1, MEN)] as Array[ArmyState])
	decks = _decks(report)
	var prey: int = decks.hulls.filter(func(hull: Decks.Hull) -> bool: return hull.side == 1)[0].at.x
	for hull: Decks.Hull in decks.hulls:
		if hull.side == 0:
			assert_eq(decks.face_at(Vector2(hull.at + Vector2i(4, 10)), 0), 1 if hull.at.x < prey else -1)


func test_crews_can_be_placed_on_every_ship_of_theirs() -> void:
	var fleet: Array[ArmyState] = [_army(0, MEN), _army(0, MEN)]
	var prey: Array[ArmyState] = [_army(1, MEN)]
	var frame: Battlefield = Battlefield.frame_of(_muster(fleet, prey).field)
	var index: int = 0
	var wanted: Dictionary[int, Vector2i] = {}
	for hull: Decks.Hull in frame.decks.hulls:
		if hull.side == 0:
			wanted[index] = hull.at + Vector2i(6, 11)
			fleet[0].units[index].spot = frame.spot_of(wanted[index], 1, 0)
			index += 1
	assert_eq(index, 2)
	var report: Battle.Report = _muster(fleet, prey)
	for number: int in wanted:
		assert_eq(_at(report, fleet[0].units[number]), wanted[number])


func test_attackers_from_the_coast_can_be_placed_on_the_shore() -> void:
	var core: GameCore = TestFixtures.arena(PackedStringArray(["pp~~", "pp~~"]))
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(1, 0), {"dawn_herald": 1, "dawn_swordsman": 30})
	var guards: ArmyState = TestFixtures.add_army(core, 1, Vector2i(2, 0), {"ship": 1, "militia": 5})
	guards.leader_id = 0
	var where: Battle.Setting = Battle.Setting.at(content, core.state, guards.pos, [army] as Array[ArmyState])
	var frame: Battlefield = Battlefield.frame_of(_muster([army] as Array[ArmyState], [guards] as Array[ArmyState], where).field)
	var cell: Vector2i = Vector2i(1, 3)
	assert_true(frame.fits(cell, 1, 0, {} as Dictionary[Vector2i, bool]))
	army.units[5].spot = frame.spot_of(cell, 1, 0)
	assert_eq(_at(_muster([army] as Array[ArmyState], [guards] as Array[ArmyState], where), army.units[5]), cell)


func test_places_on_land_mean_nothing_at_sea_and_the_other_way_round() -> void:
	var army: ArmyState = _army(0, {"naga_spearmaster": 1, "naga_guard": 10})
	var prey: Array[ArmyState] = [_army(1, MEN)]
	var plain: Battle.Report = _muster([army] as Array[ArmyState], prey)
	var dry: Battle.Report = _muster([army] as Array[ArmyState], prey, Battle.Setting.of("plains"))
	army.units[2].spot = Vector2i(3, 5)
	assert_eq(_at(_muster([army] as Array[ArmyState], prey), army.units[2]), _at(plain, army.units[2]))
	army.units[2].spot = Vector2i(UnitState.AT_SEA + 12, 5)
	assert_true(army.units[2].spot_at_sea())
	assert_eq(_at(_muster([army] as Array[ArmyState], prey, Battle.Setting.of("plains")), army.units[2]), _at(dry, army.units[2]))


func test_a_place_at_sea_can_be_ordered_and_is_saved() -> void:
	var core: GameCore = TestFixtures.arena(PackedStringArray(["~~"]))
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), {"naga_spearmaster": 1, "naga_guard": 3})
	var unit: UnitState = army.units[1]
	for x: int in [-9, 14]:
		var spot: Vector2i = Vector2i(UnitState.AT_SEA + x, -4)
		assert_true(core.submit(PlaceUnitsCommand.create(0, [unit.id] as Array[int], [spot] as Array[Vector2i])).ok)
		assert_eq(ArmyState.from_dict(army.to_dict()).units[1].spot, spot)
	assert_false(core.submit(PlaceUnitsCommand.create(0, [unit.id] as Array[int], [Vector2i(-7, 0)] as Array[Vector2i])).ok)
	assert_false(core.submit(PlaceUnitsCommand.create(0, [unit.id] as Array[int], [Vector2i(3000, 0)] as Array[Vector2i])).ok)
