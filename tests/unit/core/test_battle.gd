extends GutTest
## Auto-battles are repeatable, follow the odds, and their log matches what happened.


func _armies(game_seed: int, attackers: Dictionary[String, int], defenders: Dictionary[String, int]) -> Array:
	var core: GameCore = TestFixtures.arena(PackedStringArray(["ppp"]), game_seed)
	var attacker: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), attackers)
	var defender: ArmyState = TestFixtures.add_army(core, GameState.NEUTRAL, Vector2i(1, 0), defenders)
	return [core, attacker, defender]


func _fight(game_seed: int, attackers: Dictionary[String, int], defenders: Dictionary[String, int]) -> Battle.Report:
	var setup: Array = _armies(game_seed, attackers, defenders)
	var core: GameCore = setup[0]
	var attacker: ArmyState = setup[1]
	var defender: ArmyState = setup[2]
	return Battle.fight(core.content, core.state.rng, [attacker], [defender])


func test_same_seed_gives_the_same_battle() -> void:
	var a: Battle.Report = _fight(5, {"dawn_herald": 1, "dawn_spearman": 6}, {"militia": 6})
	var b: Battle.Report = _fight(5, {"dawn_herald": 1, "dawn_spearman": 6}, {"militia": 6})
	assert_eq(a.to_dict(), b.to_dict())


func test_nothing_of_a_battle_stays_in_memory() -> void:
	var setup: Array = _armies(5, {"dawn_herald": 1, "dawn_spearman": 20, "dawn_archer": 10}, {"militia": 30})
	var core: GameCore = setup[0]
	var attacker: ArmyState = setup[1]
	var defender: ArmyState = setup[2]
	Battle.fight(core.content, core.state.rng, [attacker], [defender])
	var before: float = Performance.get_monitor(Performance.OBJECT_COUNT)
	for unit: UnitState in attacker.units + defender.units:
		unit.hp = core.content.get_unit(unit.def_id).hp
	Battle.fight(core.content, core.state.rng, [attacker], [defender])
	assert_eq(Performance.get_monitor(Performance.OBJECT_COUNT), before, "units that struck each other are let go")


func test_a_much_stronger_side_wins() -> void:
	var wins: int = 0
	for game_seed: int in 20:
		if _fight(game_seed, {"dawn_herald": 1, "dawn_spearman": 15}, {"militia": 3}).winner == Battle.ATTACKER:
			wins += 1
	assert_gte(wins, 19, "the strong attacker won %d of 20" % wins)


func test_a_much_weaker_attacker_loses() -> void:
	var losses: int = 0
	for game_seed: int in 20:
		# A lone caster commander strikes from afar with its spells, so it faces a pack.
		if _fight(game_seed, {"dawn_herald": 1}, {"wolf": 10, "brute": 1}).winner == Battle.DEFENDER:
			losses += 1
	assert_gte(losses, 19, "the weak attacker lost %d of 20" % losses)


func test_report_matches_the_units_hit_points() -> void:
	var setup: Array = _armies(9, {"dawn_herald": 1, "dawn_spearman": 5, "dawn_archer": 3}, {"bandit": 6})
	var core: GameCore = setup[0]
	var attacker: ArmyState = setup[1]
	var defender: ArmyState = setup[2]
	var report: Battle.Report = Battle.fight(core.content, core.state.rng, [attacker], [defender])
	assert_eq(report.units.size(), attacker.units.size() + defender.units.size())
	var hp: Dictionary[int, int] = {}
	for entry: Dictionary in report.units:
		hp[DictRead.get_int(entry, "uid")] = DictRead.get_int(entry, "hp")
	var killed: Array[int] = []
	for action: Dictionary in report.actions:
		var kind: String = DictRead.get_string(action, "kind")
		if kind == "tick":
			var burnt: int = DictRead.get_int(action, "unit")
			hp[burnt] = hp[burnt] - DictRead.get_int(action, "damage")
			if DictRead.get_bool(action, "killed"):
				killed.append(burnt)
			continue
		if kind == "heal":
			var healed: int = DictRead.get_int(action, "unit")
			hp[healed] = hp[healed] + DictRead.get_int(action, "amount")
			continue
		if kind != "strike":
			continue
		if DictRead.get_bool(action, "hit"):
			var target: int = DictRead.get_int(action, "target")
			hp[target] = hp[target] - DictRead.get_int(action, "damage")
		var actor: int = DictRead.get_int(action, "actor")
		hp[actor] = hp[actor] + DictRead.get_int(action, "drained")
		if DictRead.get_bool(action, "killed"):
			killed.append(DictRead.get_int(action, "target"))
	killed.sort()
	var dead: Array[int] = report.dead.duplicate()
	dead.sort()
	assert_eq(killed, dead, "every death in the log is in the dead list")
	for army: ArmyState in [attacker, defender]:
		for unit: UnitState in army.units:
			assert_eq(unit.hp, maxi(hp[unit.id], 0), "unit %d hit points follow the log" % unit.id)
			assert_eq(unit.hp <= 0, report.dead.has(unit.id))


func test_losing_sides_rout_but_fearless_units_never_do() -> void:
	var routs: int = 0
	var fearless_routs: int = 0
	for game_seed: int in 30:
		routs += _fight(game_seed, {"dawn_herald": 1, "dawn_spearman": 12}, {"militia": 6}).routed.size()
		var report: Battle.Report = _fight(game_seed, {"dusk_seer": 1, "dusk_shade": 3}, {"bandit": 8})
		for entry: Dictionary in report.units:
			if DictRead.get_string(entry, "def") == "dusk_shade" and report.routed.has(DictRead.get_int(entry, "uid")):
				fearless_routs += 1
	assert_gt(routs, 0, "beaten militia should flee sometimes")
	assert_eq(fearless_routs, 0, "shades are fearless")


func test_hit_chance_is_bounded() -> void:
	assert_almost_eq(Battle.hit_chance(10, 10), 0.5, 0.001)
	assert_almost_eq(Battle.hit_chance(100, 0), 0.95, 0.001)
	assert_almost_eq(Battle.hit_chance(0, 100), 0.1, 0.001)
