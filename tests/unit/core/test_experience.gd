extends GutTest
## Experience ([Experience]): survivors of a battle gain a little for surviving, killing and the harm they dealt;
## stronger units and commanders need more for each level; a level raises a unit's stats and morale, keeps across
## saves and gives its hit points at once.

var core: GameCore


func before_each() -> void:
	core = TestFixtures.arena(PackedStringArray(["ppp"]), 1)


func _army(player_id: int, units: Dictionary[String, int]) -> ArmyState:
	return TestFixtures.add_army(core, player_id, Vector2i.ZERO, units)


func test_the_levels_load_in_order() -> void:
	var levels: Array[ContentDB.ExperienceLevel] = core.content.xp_levels
	assert_eq(levels.size(), 3)
	assert_eq(levels[0].id, "experienced")
	assert_eq(levels[2].id, "veteran")
	for index: int in range(1, levels.size()):
		assert_gt(levels[index].xp, levels[index - 1].xp, "each level needs more")


func test_stronger_units_and_commanders_need_more_for_each_level() -> void:
	var militia: UnitDef = core.content.get_unit("militia")
	var swordsman: UnitDef = core.content.get_unit("dawn_swordsman")
	var dragon: UnitDef = core.content.get_unit("red_dragon")
	var captain: UnitDef = core.content.get_unit("captain")
	assert_eq(Experience.needed(core.content, militia, 1), core.content.xp_levels[0].xp, "a militiaman is the measure")
	assert_gt(Experience.needed(core.content, swordsman, 1), Experience.needed(core.content, militia, 1))
	assert_gt(Experience.needed(core.content, dragon, 1), Experience.needed(core.content, swordsman, 1) * 5)
	var plain: float = maxf(pow(captain.power() / core.content.xp_power_reference, core.content.xp_power_exponent), 1.0)
	assert_almost_eq(Experience.factor(core.content, captain), plain * core.content.xp_commander, 0.001, "commanders need more")


func test_a_level_raises_stats_and_morale_and_gives_its_hit_points() -> void:
	var army: ArmyState = _army(0, {"dawn_herald": 1, "dawn_swordsman": 1} as Dictionary[String, int])
	var soldier: UnitState = army.units[1]
	var base: UnitDef = core.content.get_unit("dawn_swordsman")
	assert_eq(Experience.level_of(core.content, soldier), 0)
	assert_eq(Traits.fighting_def(core.content, army, soldier), base, "no level, no copy")
	var veteran: int = Experience.needed(core.content, base, 3)
	Experience.apply(core.content, core.state, [army] as Array[ArmyState], [{"unit": soldier.id, "xp": veteran}] as Array[Dictionary])
	assert_eq(Experience.level_of(core.content, soldier), 3)
	var raised: UnitDef = Traits.fighting_def(core.content, army, soldier)
	assert_gt(raised.hp, base.hp)
	assert_gt(raised.attack, base.attack)
	assert_gt(raised.defense, base.defense)
	assert_gt(raised.strength, base.strength)
	assert_eq(raised.morale, base.morale + core.content.xp_levels[2].morale)
	assert_eq(soldier.hp, raised.hp, "the new hit points come at once")
	var loaded: UnitState = UnitState.from_dict(soldier.to_dict())
	assert_eq(loaded.xp, veteran, "kept in saves")


func test_fearless_units_stay_fearless() -> void:
	var shade: UnitDef = core.content.get_unit("dusk_shade")
	assert_eq(Experience.at_level(core.content, shade, 3).morale, UnitDef.FEARLESS)


func test_survivors_gain_experience_from_a_battle_and_the_dead_do_not() -> void:
	var attackers: ArmyState = _army(0, {"dawn_herald": 1, "dawn_swordsman": 20} as Dictionary[String, int])
	var defenders: ArmyState = _army(GameState.NEUTRAL, {"militia": 20} as Dictionary[String, int])
	var report: Battle.Report = Battle.fight(core.content, GameRng.from_seed(4), [attackers] as Array[ArmyState],
		[defenders] as Array[ArmyState], Battle.Setting.of("plains"))
	assert_false(report.experience.is_empty())
	var most: int = 0
	for entry: Dictionary in report.experience:
		assert_false(report.dead.has(DictRead.get_int(entry, "unit")), "only survivors learn")
		assert_gte(DictRead.get_int(entry, "xp"), core.content.xp_survive, "at least for surviving")
		most = maxi(most, DictRead.get_int(entry, "xp"))
	assert_gt(most, core.content.xp_survive, "fighters who killed and hurt learned more")
	assert_true(report.to_dict().has("experience"), "the report carries it")
	Experience.apply(core.content, core.state, [attackers, defenders] as Array[ArmyState], report.experience)
	var learned: int = 0
	for unit: UnitState in attackers.units:
		learned += unit.xp
	assert_gt(learned, 0)


func test_one_battle_is_not_enough_to_become_a_veteran() -> void:
	var attackers: ArmyState = _army(0, {"dawn_herald": 1, "dawn_swordsman": 20} as Dictionary[String, int])
	var defenders: ArmyState = _army(GameState.NEUTRAL, {"militia": 40} as Dictionary[String, int])
	var report: Battle.Report = Battle.fight(core.content, GameRng.from_seed(9), [attackers] as Array[ArmyState],
		[defenders] as Array[ArmyState], Battle.Setting.of("plains"))
	for entry: Dictionary in report.experience:
		assert_lt(DictRead.get_int(entry, "level", 0), 3, "levels take time")
