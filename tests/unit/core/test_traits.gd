extends GutTest
## Traits ([TraitDef], [Traits]): what they change in a unit's numbers, who carries them and for how long, how
## they change where armies go, what they do in battle, and that the AI counts them.


func _core() -> GameCore:
	return TestFixtures.arena(PackedStringArray(["pp~~pp", "pp~~pp", "ppffpp"]), 1)


func _army(core: GameCore, player_id: int, units: Dictionary[String, int], cell: Vector2i = Vector2i.ZERO) -> ArmyState:
	return TestFixtures.add_army(core, player_id, cell, units)


func _trait(core: GameCore, trait_id: String) -> Array[TraitDef]:
	return [core.content.get_trait(trait_id)] as Array[TraitDef]


func test_the_starting_set_loads_and_bad_entries_are_reported() -> void:
	var db: ContentDB = TestFixtures.content()
	assert_gte(db.traits.size(), 15)
	for trait_id: String in ["flying", "swimming", "ethereal", "undead", "regeneration", "forest_stride"]:
		assert_not_null(db.get_trait(trait_id), trait_id)
	var errors: PackedStringArray = PackedStringArray()
	TraitDef.from_dict({"id": "odd", "stats": {"luck": 2}, "rules": ["teleporting"], "resist": {"music": 10}}, errors)
	assert_eq(errors.size(), 3, "an unknown stat, rule and damage type")


func test_traits_change_numbers_rules_and_resistances() -> void:
	var core: GameCore = _core()
	var base: UnitDef = core.content.get_unit("militia")
	var tough: UnitDef = base.with_traits(_trait(core, "tough") + _trait(core, "strong"), core.content.weapons, core.content.spells)
	assert_eq([tough.hp, tough.strength], [base.hp + 4, base.strength + 2])
	assert_eq(base.hp, core.content.get_unit("militia").hp, "the kind itself is unchanged")
	assert_eq(tough.traits, PackedStringArray(["tough", "strong"]))
	var undead: UnitDef = base.with_traits(_trait(core, "undead"), core.content.weapons, core.content.spells)
	assert_eq(undead.morale, UnitDef.FEARLESS, "fearless")
	assert_eq([undead.resist_to("poison"), undead.resist_to("radiant")], [100, -50])
	assert_same(base.with_traits(_trait(core, "tough"), core.content.weapons, core.content.spells).with_traits(
		_trait(core, "tough"), core.content.weapons, core.content.spells).hp, base.hp + 4, "a trait counts once")


func test_units_items_and_armies_carry_traits_and_timed_ones_run_out() -> void:
	var core: GameCore = _core()
	var army: ArmyState = _army(core, 0, {"dawn_herald": 1, "militia": 2} as Dictionary[String, int])
	var soldier: UnitState = army.units[1]
	var full: int = core.content.get_unit("militia").hp
	Traits.grant_army(core.content, army, "tough", 2)
	assert_eq(Traits.fighting_def(core.content, army, soldier).hp, full + 4, "every unit of the army")
	assert_eq(soldier.hp, full + 4, "and the hit points come at once")
	Traits.grant_unit(core.content, army, soldier, "swift", Traits.FOREVER)
	assert_eq(Traits.fighting_def(core.content, army, soldier).battle_move, core.content.get_unit("militia").battle_move + 1)
	var data: Dictionary = DictRead.parse_json(JSON.stringify(army.to_dict()))
	var saved: ArmyState = ArmyState.from_dict(data)
	assert_eq([saved.traits, saved.units[1].traits], [{"tough": 2}, {"swift": 0}], "saved with the game")
	var events: Array[GameEvent] = Traits.month_passed(core.content, core.state)
	assert_eq(events.size(), 0, "one month of two left")
	events = Traits.month_passed(core.content, core.state)
	assert_eq(events.size(), 1, "now it runs out")
	assert_eq(DictRead.get_string(events[0].data, "trait"), "tough")
	assert_eq(soldier.hp, full, "the extra hit points go with it")
	assert_true(soldier.traits.has("swift"), "a trait for good stays")


func test_an_item_gives_its_wearer_traits() -> void:
	var core: GameCore = _core()
	var content: ContentDB = ContentDB.load_from_dir()
	core.content = content
	var wings: ItemDef = ItemDef.from_dict({"id": "test_wings", "slot": "misc", "traits": ["flying"]}, PackedStringArray())
	content.items[wings.id] = wings
	var army: ArmyState = _army(core, 0, {"dawn_herald": 1} as Dictionary[String, int])
	Items.give(content, core.state, army, "test_wings")
	assert_true(Traits.fighting_def(content, army, army.units[0]).has_rule(TraitDef.FLYING))


func test_flying_and_swimming_armies_cross_the_sea_and_stride_makes_forests_easy() -> void:
	var core: GameCore = _core()
	var walkers: ArmyState = _army(core, 0, {"dawn_herald": 1} as Dictionary[String, int])
	var sea: Vector3i = Vector3i(2, 0, 0)
	assert_false(MovementRules.reach_of(core.content, core.state, walkers).can_reach(sea), "no one walks on the sea")
	Traits.grant_army(core.content, walkers, "flying", Traits.FOREVER)
	walkers.ap = 4
	var reach: Pathfinder.Reach = MovementRules.reach_of(core.content, core.state, walkers)
	assert_true(reach.can_reach(sea), "flying")
	assert_true(reach.can_reach(Vector3i(4, 0, 0)), "across it to the far shore")
	var mixed: ArmyState = _army(core, 0, {"dawn_herald": 1, "militia": 1} as Dictionary[String, int])
	Traits.grant_unit(core.content, mixed, mixed.units[0], "swimming", Traits.FOREVER)
	assert_false(MovementRules.reach_of(core.content, core.state, mixed).can_reach(sea), "only when every unit can")
	Traits.grant_army(core.content, mixed, "swimming", Traits.FOREVER)
	assert_true(MovementRules.reach_of(core.content, core.state, mixed).can_reach(sea))
	var forest: TerrainDef = core.content.get_terrain("forest")
	var strider: UnitDef = core.content.get_unit("militia").with_traits(_trait(core, "forest_stride"), core.content.weapons, core.content.spells)
	assert_eq([Traits.step_cost(core.content.get_unit("militia"), forest), Traits.step_cost(strider, forest)], [forest.move_cost, 1])


func test_an_army_whose_flight_ends_over_the_sea_comes_down_on_land() -> void:
	var core: GameCore = _core()
	var army: ArmyState = _army(core, 0, {"dawn_herald": 1} as Dictionary[String, int], Vector2i(2, 0))
	Traits.grant_army(core.content, army, "flying", 1)
	var events: Array[GameEvent] = Traits.month_passed(core.content, core.state)
	assert_eq(events.size(), 1)
	assert_true(core.content.get_terrain(core.state.worlds[0].terrain_at(army.pos.cell)).passable, "on land again")
	assert_true(events[0].data.has("to"))


func _fight(core: GameCore, attackers: ArmyState, defenders: ArmyState, layout: String = "", game_seed: int = 3) -> Battle.Report:
	return Battle.fight(core.content, GameRng.from_seed(game_seed), [attackers] as Array[ArmyState],
		[defenders] as Array[ArmyState], Battle.Setting.of("plains", layout))


func _count(report: Battle.Report, kind: String, key: String = "") -> int:
	var found: int = 0
	for action: Dictionary in report.actions:
		if DictRead.get_string(action, "kind") == kind and (key.is_empty() or action.has(key)):
			found += 1
	return found


func test_blows_pass_through_the_ethereal() -> void:
	var core: GameCore = _core()
	var ghosts: ArmyState = _army(core, GameState.NEUTRAL, {"militia": 8} as Dictionary[String, int])
	Traits.grant_army(core.content, ghosts, "ethereal", Traits.FOREVER)
	var report: Battle.Report = _fight(core, _army(core, 0, {"dawn_herald": 1, "dawn_spearman": 8} as Dictionary[String, int]), ghosts)
	var through: int = _count(report, "strike", "through")
	var struck: int = 0
	for action: Dictionary in report.actions:
		if DictRead.get_string(action, "kind") == "strike" and ghosts.has_unit(DictRead.get_int(action, "target")) \
				and DictRead.get_bool(action, "hit"):
			struck += 1
	assert_gt(through, 0)
	assert_between(float(through) / struck, 0.6, 0.9, "about three blows in four pass through")


func test_regeneration_heals_every_round_and_the_unhealable_cannot_be_healed() -> void:
	var core: GameCore = _core()
	var trolls: ArmyState = _army(core, GameState.NEUTRAL, {"militia": 6} as Dictionary[String, int])
	Traits.grant_army(core.content, trolls, "regeneration", Traits.FOREVER)
	var report: Battle.Report = _fight(core, _army(core, 0, {"dawn_herald": 1, "dawn_spearman": 6} as Dictionary[String, int]), trolls)
	var regrown: int = 0
	for action: Dictionary in report.actions:
		if DictRead.get_string(action, "kind") == "heal" and DictRead.get_string(action, "trait") == TraitDef.REGENERATE:
			regrown += 1
			assert_lte(DictRead.get_int(action, "amount"), 2)
	assert_gt(regrown, 0)
	var machine: Battle.Fighter = Battle.Fighter.new()
	machine.unit = UnitState.create(1, core.content.get_unit("militia"))
	machine.def = core.content.get_unit("militia").with_traits(_trait(core, "mechanical"), core.content.weapons, core.content.spells)
	machine.hp = 1
	var strike: Battle.Strike = Battle.Strike.new()
	strike.rng = GameRng.from_seed(1)
	strike.report = Battle.Report.new()
	Battle._bless(strike, machine, machine, core.content.spells["mend"])
	assert_eq(machine.hp, 1, "no spell heals a machine")


func test_flying_units_go_over_walls() -> void:
	var core: GameCore = _core()
	var defenders: ArmyState = _army(core, GameState.NEUTRAL, {"militia": 10} as Dictionary[String, int])
	var walkers: Battle.Report = _fight(core, _army(core, 0, {"dawn_herald": 1, "dawn_spearman": 12} as Dictionary[String, int]),
		defenders, "citadel_walls")
	for unit: UnitState in defenders.units:
		unit.hp = core.content.get_unit(unit.def_id).hp
	var flyers: ArmyState = _army(core, 0, {"dawn_herald": 1, "dawn_spearman": 12} as Dictionary[String, int])
	Traits.grant_army(core.content, flyers, "flying", Traits.FOREVER)
	var flown: Battle.Report = _fight(core, flyers, defenders, "citadel_walls")
	assert_gt(_count(walkers, "break"), 0, "walkers must break the wall")
	assert_eq(_count(flown, "break"), 0, "flyers never strike it")


func test_the_ai_counts_traits_and_casts_a_bestowal() -> void:
	var core: GameCore = _core()
	var army: ArmyState = _army(core, 0, {"dawn_herald": 1, "dawn_spearman": 6} as Dictionary[String, int])
	var before: float = ConquestBot.army_power(core.content, army)
	assert_gt(ConquestBot._trait_gain(core.content, army, "ethereal"), 0.0, "worth casting")
	Traits.grant_army(core.content, army, "ethereal", 2)
	assert_gt(ConquestBot.army_power(core.content, army), before * 1.3, "ethereal troops count for much more")
	assert_eq(ConquestBot._trait_gain(core.content, army, "ethereal"), 0.0, "not twice")
	core.state.players[0].resources["white_gems"] = 100
	var result: CommandResult = core.submit(CastRitualCommand.create(0, army.id, "dawnstride"))
	assert_true(result.ok, result.reason)
	assert_eq(army.traits["swift"], 3, "the army is swift for three months")


func test_the_stats_window_lists_every_effect_of_a_trait() -> void:
	var db: ContentDB = TestFixtures.content()
	assert_eq(db.get_trait("undead").effect_lines(db).size(), 4, "three resistances and fearless")
	assert_string_contains(db.get_trait("regeneration").effect_lines(db)[0], "2")
	assert_eq(db.get_trait("forest_stride").effect_lines(db).size(), 5, "one line a terrain")
	assert_eq(db.get_trait("flying").icon, "flying", "the icon is named after the trait")
