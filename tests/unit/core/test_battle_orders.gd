extends GutTest
## Battle orders ([member ArmyState.battle_order], [member ArmyState.battle_focus]): units strike back at whoever
## struck at them, then prefer the kind of enemy their army focuses on, then commanders; hit and run falls back
## after a charge and keeps archers at a distance; defenders hold (behind walls on Auto) until the attackers are
## weak or time runs short, and their front units go to a breach.


## A fight with everyone at full health (a battle leaves its wounds on the units).
func _fight(core: GameCore, attackers: Array[ArmyState], defenders: Array[ArmyState], setting: Battle.Setting = null,
		game_seed: int = 3) -> Battle.Report:
	for army: ArmyState in attackers + defenders:
		for unit: UnitState in army.units:
			unit.hp = core.content.get_unit(unit.def_id).hp
	return Battle.fight(core.content, GameRng.from_seed(game_seed), attackers, defenders,
		setting if setting != null else Battle.Setting.of("plains"))


func _army(core: GameCore, player_id: int, units: Dictionary[String, int]) -> ArmyState:
	return TestFixtures.add_army(core, player_id, Vector2i(0, 0), units)


## The rounds in which units of [param army] moved.
func _move_rounds(report: Battle.Report, army: ArmyState) -> PackedInt32Array:
	var ids: Dictionary[int, bool] = _ids(army)
	var rounds: PackedInt32Array = PackedInt32Array()
	for action: Dictionary in report.actions:
		if DictRead.get_string(action, "kind") == "move" and ids.has(DictRead.get_int(action, "unit")):
			var round_number: int = DictRead.get_int(action, "round")
			if rounds.is_empty() or rounds[rounds.size() - 1] != round_number:
				rounds.append(round_number)
	return rounds


func _ids(army: ArmyState) -> Dictionary[int, bool]:
	var ids: Dictionary[int, bool] = {}
	for unit: UnitState in army.units:
		ids[unit.id] = true
	return ids


func _fighter(core: GameCore, def_id: String, side: int) -> Battle.Fighter:
	var fighter: Battle.Fighter = Battle.Fighter.new()
	fighter.def = core.content.get_unit(def_id)
	fighter.side = side
	fighter.hp = fighter.def.hp
	return fighter


func _strike(round_number: int, game_seed: int) -> Battle.Strike:
	var strike: Battle.Strike = Battle.Strike.new()
	strike.rng = GameRng.from_seed(game_seed)
	strike.round_number = round_number
	return strike


func test_units_strike_back_then_prefer_their_focus_then_commanders() -> void:
	var core: GameCore = TestFixtures.arena(PackedStringArray(["ppp"]), 1)
	var me: Battle.Fighter = _fighter(core, "dawn_spearman", 0)
	var spear: Battle.Fighter = _fighter(core, "militia", 1)
	var archer: Battle.Fighter = _fighter(core, "dawn_archer", 1)
	var captain: Battle.Fighter = _fighter(core, "captain", 1)
	var around: Array[Battle.Fighter] = [spear, archer, captain]
	for game_seed: int in 20:
		assert_eq(Battle._pick(_strike(5, game_seed), me, around, true), captain, "a commander, of no focus")
		assert_ne(Battle._pick(_strike(5, game_seed), me, around, false), null)
	me.focus = UnitDef.BACK
	for game_seed: int in 20:
		assert_eq(Battle._pick(_strike(5, game_seed), me, around, true), archer, "the kind it focuses on first")
	me.struck_by = spear
	me.struck_round = 4
	for game_seed: int in 20:
		assert_eq(Battle._pick(_strike(5, game_seed), me, around, true), spear, "whoever struck at it last round")
	assert_eq(Battle._pick(_strike(7, 1), me, [archer] as Array[Battle.Fighter], true), archer, "an old blow is forgotten")


func test_of_two_enemies_as_near_a_unit_goes_for_the_kind_it_focuses_on() -> void:
	var core: GameCore = TestFixtures.arena(PackedStringArray(["ppp"]), 1)
	var mine: ArmyState = _army(core, 0, {"captain": 1} as Dictionary[String, int])
	var foes: ArmyState = _army(core, GameState.NEUTRAL, {"militia": 1, "dawn_archer": 1} as Dictionary[String, int])
	# The captain in the middle, a militiaman and an archer who wait as far to either side of them.
	foes.battle_order = ArmyState.ORDER_HOLD
	mine.units[0].spot = Vector2i(0, 4)
	foes.units[0].spot = Vector2i(0, 1)
	foes.units[1].spot = Vector2i(0, 7)
	var first: Dictionary[String, PackedInt32Array] = {}
	for focus: String in [UnitDef.FRONT, UnitDef.BACK]:
		mine.battle_focus = focus
		var struck: PackedInt32Array = PackedInt32Array()
		for game_seed: int in range(1, 9):
			var report: Battle.Report = _fight(core, [mine] as Array[ArmyState], [foes] as Array[ArmyState], null, game_seed)
			for action: Dictionary in report.actions:
				if DictRead.get_string(action, "kind") == "strike" and DictRead.get_int(action, "actor") == mine.units[0].id:
					struck.append(DictRead.get_int(action, "target"))
					break
		first[focus] = struck
	for focus: String in first:
		var wanted: int = foes.units[0 if focus == UnitDef.FRONT else 1].id
		assert_gt(first[focus].size(), 4, "most battles come to blows")
		assert_eq(first[focus].count(wanted), first[focus].size(), "focus on the %s" % focus)


func test_hit_and_run_archers_keep_their_distance() -> void:
	var core: GameCore = TestFixtures.arena(PackedStringArray(["ppp"]), 1)
	var archers: ArmyState = _army(core, 0, {"captain": 1, "dawn_archer": 10} as Dictionary[String, int])
	var foes: ArmyState = _army(core, GameState.NEUTRAL, {"brute": 4} as Dictionary[String, int])
	archers.battle_order = ArmyState.ORDER_HIT_AND_RUN
	var report: Battle.Report = _fight(core, [archers] as Array[ArmyState], [foes] as Array[ArmyState])
	var start: Dictionary[int, int] = {}
	for unit: Dictionary in report.units:
		start[DictRead.get_int(unit, "uid")] = DictRead.get_int(unit, "x")
	var back: int = 0
	for action: Dictionary in report.actions:
		var unit_id: int = DictRead.get_int(action, "unit")
		if DictRead.get_string(action, "kind") == "move" and _ids(archers).has(unit_id):
			if DictRead.get_int(action, "x") < start[unit_id]:
				back += 1
			start[unit_id] = DictRead.get_int(action, "x")
	assert_gt(back, 0, "archers stepped back from the enemy")


func after_all() -> void:
	# The content is shared with the other tests: the made-up unit goes again.
	TestFixtures.content().units.erase("test_lancer")


func test_hit_and_run_chargers_fall_back_and_charge_again() -> void:
	var core: GameCore = TestFixtures.arena(PackedStringArray(["ppp"]), 1)
	if not core.content.units.has("test_lancer"):
		var errors: PackedStringArray = PackedStringArray()
		core.content.units["test_lancer"] = UnitDef.from_dict({"id": "test_lancer", "rank": "front", "hp": 30, "attack": 12,
			"defense": 12, "strength": 2, "armor": 3, "morale": 20, "battle_move": 2, "weapons": ["lance"]}, errors, core.content.weapons)
	var riders: ArmyState = _army(core, 0, {"captain": 1, "test_lancer": 4} as Dictionary[String, int])
	var foes: ArmyState = _army(core, GameState.NEUTRAL, {"militia": 30} as Dictionary[String, int])
	riders.battle_order = ArmyState.ORDER_HIT_AND_RUN
	var report: Battle.Report = _fight(core, [riders] as Array[ArmyState], [foes] as Array[ArmyState])
	var lancers: Dictionary[int, bool] = {}
	for unit: UnitState in riders.units:
		if unit.def_id == "test_lancer":
			lancers[unit.id] = true
	# A lancer moving back (x falling) after it had fought, then striking again.
	var start: Dictionary[int, int] = {}
	for unit: Dictionary in report.units:
		start[DictRead.get_int(unit, "uid")] = DictRead.get_int(unit, "x")
	var fell_back: Dictionary[int, int] = {}
	var charged_again: bool = false
	for action: Dictionary in report.actions:
		var kind: String = DictRead.get_string(action, "kind")
		if kind == "move" and lancers.has(DictRead.get_int(action, "unit")):
			var unit_id: int = DictRead.get_int(action, "unit")
			if DictRead.get_int(action, "x") < start[unit_id]:
				fell_back[unit_id] = DictRead.get_int(action, "round")
			start[unit_id] = DictRead.get_int(action, "x")
		elif kind == "strike" and fell_back.has(DictRead.get_int(action, "actor")) \
				and DictRead.get_int(action, "round") > fell_back[DictRead.get_int(action, "actor")]:
			charged_again = true
	assert_false(fell_back.is_empty(), "lancers fell back")
	assert_true(charged_again, "and struck again after")


func test_a_holding_defender_waits_until_late() -> void:
	var core: GameCore = TestFixtures.arena(PackedStringArray(["ppp"]), 1)
	var attackers: ArmyState = _army(core, 0, {"captain": 1, "dawn_archer": 30} as Dictionary[String, int])
	var defenders: ArmyState = _army(core, GameState.NEUTRAL, {"brute": 3} as Dictionary[String, int])
	var free: Battle.Report = _fight(core, [attackers] as Array[ArmyState], [defenders] as Array[ArmyState])
	assert_eq(_move_rounds(free, defenders)[0], 1, "on Auto in the open, defenders advance at once")
	defenders.battle_order = ArmyState.ORDER_HOLD
	var held: Battle.Report = _fight(core, [attackers] as Array[ArmyState], [defenders] as Array[ArmyState])
	var rounds: PackedInt32Array = _move_rounds(held, defenders)
	assert_true(rounds.is_empty() or rounds[0] > core.content.hold_rounds, "they hold against stronger attackers")


func test_a_holding_defender_sallies_against_weak_attackers() -> void:
	var core: GameCore = TestFixtures.arena(PackedStringArray(["ppp"]), 1)
	var attackers: ArmyState = _army(core, 0, {"captain": 1, "militia": 4} as Dictionary[String, int])
	var defenders: ArmyState = _army(core, GameState.NEUTRAL, {"militia": 30} as Dictionary[String, int])
	defenders.battle_order = ArmyState.ORDER_HOLD
	var report: Battle.Report = _fight(core, [attackers] as Array[ArmyState], [defenders] as Array[ArmyState])
	assert_eq(_move_rounds(report, defenders)[0], 1, "far stronger: out at once")


func test_on_auto_defenders_hold_behind_a_wall_until_it_is_breached() -> void:
	var core: GameCore = TestFixtures.arena(PackedStringArray(["ppp"]), 1)
	var attackers: ArmyState = _army(core, 0, {"dawn_herald": 1, "dawn_spearman": 40} as Dictionary[String, int])
	var defenders: ArmyState = _army(core, GameState.NEUTRAL, {"militia": 12, "dawn_archer": 4} as Dictionary[String, int])
	var setting: Battle.Setting = Battle.Setting.of("plains", "town_palisade")
	var report: Battle.Report = _fight(core, [attackers] as Array[ArmyState], [defenders] as Array[ArmyState], setting)
	var breached: int = 0
	for action: Dictionary in report.actions:
		if DictRead.get_string(action, "kind") == "break" and DictRead.get_bool(action, "destroyed"):
			breached = DictRead.get_int(action, "round")
			break
	assert_gt(breached, 0, "the attackers break the palisade")
	var rounds: PackedInt32Array = _move_rounds(report, defenders)
	assert_false(rounds.is_empty(), "the defenders move once it is breached")
	assert_gt(rounds[0], breached - 1, "not before")
	assert_lte(rounds[0], core.content.hold_rounds, "long before their hold runs out")
	var archers: ArmyState = ArmyState.new()
	for unit: UnitState in defenders.units:
		if unit.def_id == "dawn_archer":
			archers.units.append(unit)
	var archer_moves: PackedInt32Array = _move_rounds(report, archers)
	assert_true(archer_moves.is_empty() or archer_moves[0] > rounds[0], "the archers keep their places")
	defenders.battle_order = ArmyState.ORDER_ADVANCE
	var out: Battle.Report = _fight(core, [attackers] as Array[ArmyState], [defenders] as Array[ArmyState], setting)
	var out_moves: PackedInt32Array = _move_rounds(out, archers)
	assert_false(out_moves.is_empty(), "ordered to advance, the archers go out too")


func test_set_battle_order_command() -> void:
	var core: GameCore = TestFixtures.arena(PackedStringArray(["ppp"]), 1)
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(1, 0), {"captain": 1, "militia": 4} as Dictionary[String, int])
	var foe: ArmyState = TestFixtures.add_army(core, GameState.NEUTRAL, Vector2i(2, 0), {"militia": 2} as Dictionary[String, int])
	assert_false(core.submit(SetBattleOrderCommand.create(0, army.id, "charge", "")).ok, "no such order")
	assert_false(core.submit(SetBattleOrderCommand.create(0, army.id, ArmyState.ORDER_HOLD, "sides")).ok, "no such kind")
	assert_false(core.submit(SetBattleOrderCommand.create(0, foe.id, ArmyState.ORDER_HOLD, "")).ok, "not yours")
	assert_true(core.submit(SetBattleOrderCommand.create(0, army.id, ArmyState.ORDER_HIT_AND_RUN, UnitDef.BACK)).ok)
	assert_eq([army.battle_order, army.battle_focus], [ArmyState.ORDER_HIT_AND_RUN, UnitDef.BACK])
	var saved: ArmyState = ArmyState.from_dict(army.to_dict())
	assert_eq([saved.battle_order, saved.battle_focus], [ArmyState.ORDER_HIT_AND_RUN, UnitDef.BACK], "saved")
	var copy: Command = CommandCodec.from_dict(SetBattleOrderCommand.create(0, army.id, ArmyState.ORDER_HOLD, "").to_dict())
	assert_true(copy is SetBattleOrderCommand)
	foe.attack_target = army.pos.duplicate_pos()
	assert_false(core.submit(SetBattleOrderCommand.create(0, army.id, ArmyState.ORDER_ADVANCE, "")).ok,
		"a defender attacked keeps its orders")
