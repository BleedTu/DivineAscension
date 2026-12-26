extends GutTest
## Wounds ([Wounds]): heavy blows leave survivors with wounds, chosen by weight and damage type; small ones heal
## with rest, healing rituals treat them, lasting ones need a strong ritual or an item; crippled troops can be
## dismissed.

var core: GameCore


func before_each() -> void:
	core = TestFixtures.arena(PackedStringArray(["ppp"]), 1)


func _army(player_id: int, units: Dictionary[String, int]) -> ArmyState:
	return TestFixtures.add_army(core, player_id, Vector2i.ZERO, units)


func test_wounds_load_as_flaws() -> void:
	assert_gte(core.content.wound_ids.size(), 8)
	for wound_id: String in core.content.wound_ids:
		var wound: TraitDef = core.content.get_trait(wound_id)
		assert_true(wound.wound and not wound.good, wound_id)
	assert_eq(core.content.get_trait("lost_leg").rest, 0, "a lost leg does not grow back by itself")
	assert_gt(core.content.get_trait("deep_cut").rest, 0)
	var errors: PackedStringArray = PackedStringArray()
	TraitDef.from_dict({"id": "odd", "wound": true, "from": ["music"]}, errors)
	assert_eq(errors.size(), 1)


func test_a_heavy_blow_wounds_about_as_often_as_the_rules_say_and_fits_its_damage_type() -> void:
	var militia: UnitDef = core.content.get_unit("militia")
	var rng: GameRng = GameRng.from_seed(5)
	var wounded: int = 0
	for _i: int in 1000:
		var wound: String = Wounds.roll(core.content, rng, militia, PackedStringArray(["fire"]))
		if wound.is_empty():
			continue
		wounded += 1
		var from: PackedStringArray = core.content.get_trait(wound).from_types
		assert_true(from.is_empty() or from.has("fire"), "%s comes from fire or anything" % wound)
	assert_between(wounded / 1000.0, core.content.wound_chance / 100.0 - 0.05, core.content.wound_chance / 100.0 + 0.05)
	assert_eq(Wounds.roll(core.content, rng, militia, PackedStringArray()), "", "no heavy blow, no wound")
	var ghost: UnitDef = militia.with_traits([core.content.get_trait("ethereal")] as Array[TraitDef], core.content.weapons, core.content.spells)
	for _i: int in 50:
		assert_eq(Wounds.roll(core.content, rng, ghost, PackedStringArray(["slashing", "fire"])), "", "the ethereal are never wounded")


func test_a_unit_never_gets_a_wound_it_has() -> void:
	var rng: GameRng = GameRng.from_seed(9)
	var all_but_one: Array[TraitDef] = []
	for wound_id: String in core.content.wound_ids:
		if wound_id != "deep_cut":
			all_but_one.append(core.content.get_trait(wound_id))
	var scarred: UnitDef = core.content.get_unit("militia").with_traits(all_but_one, core.content.weapons, core.content.spells)
	for _i: int in 50:
		assert_true(["", "deep_cut"].has(Wounds.roll(core.content, rng, scarred, PackedStringArray(["piercing"]))))


func test_survivors_of_a_battle_keep_wounds_from_heavy_blows() -> void:
	var attackers: ArmyState = _army(0, {"dawn_herald": 1, "dawn_swordsman": 30} as Dictionary[String, int])
	var defenders: ArmyState = _army(GameState.NEUTRAL, {"militia": 30, "brute": 4} as Dictionary[String, int])
	# About three such battles in four leave a wound.
	var report: Battle.Report = null
	for battle_seed: int in range(1, 11):
		report = Battle.fight(core.content, GameRng.from_seed(battle_seed), [attackers] as Array[ArmyState],
			[defenders] as Array[ArmyState], Battle.Setting.of("plains"))
		if not report.wounds.is_empty():
			break
	assert_false(report.wounds.is_empty(), "big battles leave wounds")
	if report.wounds.is_empty():
		return
	for entry: Dictionary in report.wounds:
		assert_false(report.dead.has(DictRead.get_int(entry, "unit")), "only survivors keep wounds")
	assert_true(report.to_dict().has("wounds"), "the report carries them")
	Wounds.apply(core.content, [attackers, defenders] as Array[ArmyState], report.wounds)
	var first: int = DictRead.get_int(report.wounds[0], "unit")
	var held: bool = false
	for army: ArmyState in [attackers, defenders]:
		for unit: UnitState in army.units:
			if unit.id == first:
				held = unit.traits.has(DictRead.get_string(report.wounds[0], "trait"))
	assert_true(held, "the unit has its wound")


func test_small_wounds_heal_with_rest_and_give_their_hit_points_back() -> void:
	var army: ArmyState = _army(0, {"dawn_herald": 1, "militia": 1} as Dictionary[String, int])
	var soldier: UnitState = army.units[1]
	var full: int = core.content.get_unit("militia").hp
	Traits.grant_unit(core.content, army, soldier, "deep_cut", core.content.get_trait("deep_cut").rest)
	assert_eq(Traits.fighting_def(core.content, army, soldier).hp, full - 2)
	assert_eq(soldier.hp, full - 2)
	var events: Array[GameEvent] = Traits.month_passed(core.content, core.state)
	assert_eq(events.size(), 1, "healed after a month of rest")
	assert_eq(soldier.hp, full)


func test_healing_rituals_treat_small_wounds_and_restoration_treats_lasting_ones() -> void:
	var army: ArmyState = _army(0, {"dawn_herald": 1, "militia": 2} as Dictionary[String, int])
	Traits.grant_unit(core.content, army, army.units[1], "broken_bones", 2)
	Traits.grant_unit(core.content, army, army.units[2], "lost_leg", Traits.FOREVER)
	core.state.players[0].resources["white_gems"] = 100
	core.state.players[0].resources["gold"] = 500
	core.state.players[0].resources["green_gems"] = 10
	assert_true(core.submit(CastRitualCommand.create(0, army.id, "hymn_of_mending")).ok)
	assert_false(army.units[1].traits.has("broken_bones"), "a healing ritual sets bones")
	assert_true(army.units[2].traits.has("lost_leg"), "but grows no leg")
	army.rest(core.content)
	var result: CommandResult = core.submit(CastRitualCommand.create(0, army.id, "rite_of_restoration"))
	assert_true(result.ok, result.reason)
	assert_false(army.units[2].traits.has("lost_leg"), "restoration does")


func test_a_wooden_leg_makes_up_for_a_lost_one() -> void:
	var army: ArmyState = _army(0, {"dawn_herald": 1} as Dictionary[String, int])
	var leader: UnitState = army.units[0]
	var move: int = core.content.get_unit("dawn_herald").move
	Traits.grant_unit(core.content, army, leader, "lost_leg", Traits.FOREVER)
	assert_eq(Traits.fighting_def(core.content, army, leader).move, move - 1)
	Items.give(core.content, core.state, army, "wooden_leg")
	assert_eq(Traits.fighting_def(core.content, army, leader).move, move, "worn, it treats the wound")


func test_crippled_troops_can_be_dismissed_but_not_the_commander() -> void:
	var army: ArmyState = _army(0, {"dawn_herald": 1, "militia": 3} as Dictionary[String, int])
	Traits.grant_unit(core.content, army, army.units[1], "lost_arm", Traits.FOREVER)
	Traits.grant_unit(core.content, army, army.units[2], "deep_cut", 1)
	var crippled: Array[UnitState] = Wounds.wounded_units(army, core.content, true)
	assert_eq(crippled.size(), 1, "only lasting wounds cripple")
	assert_eq(Wounds.count(army, core.content), {"lost_arm": 1, "deep_cut": 1})
	assert_false(core.submit(DismissUnitsCommand.create(0, army.id, [army.leader_id] as Array[int])).ok)
	var command: DismissUnitsCommand = DismissUnitsCommand.create(0, army.id, [crippled[0].id] as Array[int])
	var copy: Command = CommandCodec.from_dict(command.to_dict())
	assert_true(copy is DismissUnitsCommand, "saved and replayed")
	assert_true(core.submit(command).ok)
	assert_eq(army.units.size(), 3)
	assert_true(Wounds.wounded_units(army, core.content, true).is_empty())
