extends GutTest
## Battle orders ([member ArmyState.battle_order], [member ArmyState.battle_target]): an army ordered to hold
## keeps its place until an enemy comes near or it is hurt; an army given a target goes for that enemy army.


## A fight with everyone at full health (a battle leaves its wounds on the units).
func _fight(core: GameCore, attackers: Array[ArmyState], defenders: Array[ArmyState]) -> Battle.Report:
	for army: ArmyState in attackers + defenders:
		for unit: UnitState in army.units:
			unit.hp = core.content.get_unit(unit.def_id).hp
	return Battle.fight(core.content, GameRng.from_seed(3), attackers, defenders, Battle.Setting.of("plains"))


## Where each unit stands after the moves of rounds up to [param last_round].
func _cells_after(report: Battle.Report, last_round: int) -> Dictionary[int, Vector2i]:
	var cells: Dictionary[int, Vector2i] = {}
	for unit: Dictionary in report.units:
		cells[DictRead.get_int(unit, "uid")] = Vector2i(DictRead.get_int(unit, "x"), DictRead.get_int(unit, "y"))
	for action: Dictionary in report.actions:
		if DictRead.get_int(action, "round") > last_round:
			break
		if DictRead.get_string(action, "kind") == "move":
			cells[DictRead.get_int(action, "unit")] = Vector2i(DictRead.get_int(action, "x"), DictRead.get_int(action, "y"))
	return cells


## The rounds in which units of [param army] moved.
func _move_rounds(report: Battle.Report, army: ArmyState) -> PackedInt32Array:
	var ids: Dictionary[int, bool] = {}
	for unit: UnitState in army.units:
		ids[unit.id] = true
	var rounds: PackedInt32Array = PackedInt32Array()
	for action: Dictionary in report.actions:
		if DictRead.get_string(action, "kind") == "move" and ids.has(DictRead.get_int(action, "unit")):
			var round_number: int = DictRead.get_int(action, "round")
			if rounds.is_empty() or rounds[rounds.size() - 1] != round_number:
				rounds.append(round_number)
	return rounds


func test_a_holding_army_waits_until_the_enemy_comes_near() -> void:
	var core: GameCore = TestFixtures.arena(PackedStringArray(["ppp"]), 1)
	var attackers: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), {"captain": 1, "militia": 12} as Dictionary[String, int])
	var defenders: ArmyState = TestFixtures.add_army(core, GameState.NEUTRAL, Vector2i(0, 0), {"militia": 12} as Dictionary[String, int])
	var free: Battle.Report = _fight(core, [attackers] as Array[ArmyState], [defenders] as Array[ArmyState])
	assert_eq(_move_rounds(free, defenders)[0], 1, "advancing defenders move at once")
	defenders.battle_order = ArmyState.ORDER_HOLD
	var held: Battle.Report = _fight(core, [attackers] as Array[ArmyState], [defenders] as Array[ArmyState])
	var rounds: PackedInt32Array = _move_rounds(held, defenders)
	assert_false(rounds.is_empty(), "they advance once released")
	assert_gt(rounds[0], 1, "but not before the enemy comes near")
	# When they first move, an attacker stood within the hold range of one of them.
	var cells: Dictionary[int, Vector2i] = _cells_after(held, rounds[0] - 1)
	var nearest: int = 1000
	for unit: UnitState in defenders.units:
		for foe: UnitState in attackers.units:
			var gap: Vector2i = (cells[unit.id] - cells[foe.id]).abs()
			nearest = mini(nearest, maxi(gap.x, gap.y))
	assert_lte(nearest, core.content.hold_range + 2, "released when the enemy came near")


func test_an_army_goes_for_its_target() -> void:
	var core: GameCore = TestFixtures.arena(PackedStringArray(["ppp"]), 1)
	var mine: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), {"captain": 1, "militia": 10} as Dictionary[String, int])
	var top: ArmyState = TestFixtures.add_army(core, GameState.NEUTRAL, Vector2i(0, 0), {"militia": 12} as Dictionary[String, int])
	var bottom: ArmyState = TestFixtures.add_army(core, GameState.NEUTRAL, Vector2i(0, 0), {"militia": 12} as Dictionary[String, int])
	top.band_order = 0
	bottom.band_order = 1
	for target: ArmyState in [top, bottom] as Array[ArmyState]:
		mine.battle_target = target.id
		var report: Battle.Report = _fight(core, [mine] as Array[ArmyState], [top, bottom] as Array[ArmyState])
		var cells: Dictionary[int, Vector2i] = _cells_after(report, 4)
		var near: float = 0.0
		var far: float = 0.0
		var other: ArmyState = bottom if target == top else top
		for unit: UnitState in mine.units:
			near += absf(cells[unit.id].y - _middle_row(cells, target))
			far += absf(cells[unit.id].y - _middle_row(cells, other))
		assert_lt(near, far, "closer to its target (%s) than to the other army" % ("top" if target == top else "bottom"))


func _middle_row(cells: Dictionary[int, Vector2i], army: ArmyState) -> float:
	var total: float = 0.0
	for unit: UnitState in army.units:
		total += cells[unit.id].y
	return total / army.units.size()


func test_a_target_not_in_the_battle_means_the_nearest_enemy() -> void:
	var core: GameCore = TestFixtures.arena(PackedStringArray(["ppp"]), 1)
	var mine: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), {"captain": 1, "militia": 8} as Dictionary[String, int])
	var foe: ArmyState = TestFixtures.add_army(core, GameState.NEUTRAL, Vector2i(0, 0), {"militia": 8} as Dictionary[String, int])
	var before: Dictionary = _fight(core, [mine] as Array[ArmyState], [foe] as Array[ArmyState]).to_dict()
	mine.battle_target = 999
	var after: Dictionary = _fight(core, [mine] as Array[ArmyState], [foe] as Array[ArmyState]).to_dict()
	assert_eq(after, before, "the same battle")


func test_set_battle_order_command() -> void:
	var core: GameCore = TestFixtures.arena(PackedStringArray(["ppp"]), 1)
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(1, 0), {"captain": 1, "militia": 4} as Dictionary[String, int])
	var foe: ArmyState = TestFixtures.add_army(core, GameState.NEUTRAL, Vector2i(2, 0), {"militia": 2} as Dictionary[String, int])
	assert_false(core.submit(SetBattleOrderCommand.create(0, army.id, 7, -1)).ok, "no such order")
	assert_false(core.submit(SetBattleOrderCommand.create(0, army.id, ArmyState.ORDER_HOLD, army.id)).ok, "not its own army")
	assert_false(core.submit(SetBattleOrderCommand.create(0, foe.id, ArmyState.ORDER_HOLD, -1)).ok, "not yours")
	assert_true(core.submit(SetBattleOrderCommand.create(0, army.id, ArmyState.ORDER_HOLD, foe.id)).ok)
	assert_eq(army.battle_order, ArmyState.ORDER_HOLD)
	assert_eq(army.battle_target, foe.id)
	var saved: ArmyState = ArmyState.from_dict(army.to_dict())
	assert_eq([saved.battle_order, saved.battle_target], [ArmyState.ORDER_HOLD, foe.id], "saved")
	var copy: Command = CommandCodec.from_dict(SetBattleOrderCommand.create(0, army.id, ArmyState.ORDER_HOLD, foe.id).to_dict())
	assert_true(copy is SetBattleOrderCommand)
	foe.attack_target = army.pos.duplicate_pos()
	assert_false(core.submit(SetBattleOrderCommand.create(0, army.id, ArmyState.ORDER_ADVANCE, -1)).ok,
		"a defender attacked keeps its orders")
