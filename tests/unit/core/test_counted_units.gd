extends GutTest
## Guards nobody has met are only counted ([member ArmyState.units]); whoever looks at them one by one finds the same people as ever.

var content: ContentDB = TestFixtures.content()


func _guards(kinds: Dictionary[String, int], first: int = 100) -> ArmyState:
	var army: ArmyState = ArmyState.new()
	army.id = 1
	army.owner = GameState.NEUTRAL
	var next: int = first
	for unit_id: String in kinds:
		army.join(content.get_unit(unit_id), next, kinds[unit_id])
		next += kinds[unit_id]
	return army


func _through_a_save(army: ArmyState) -> ArmyState:
	var data: Dictionary = DictRead.parse_json(JSON.stringify(army.to_dict()))
	return ArmyState.from_dict(data)


func test_they_are_counted_until_somebody_asks_for_them() -> void:
	var army: ArmyState = _guards({"militia": 7, "dawn_archer": 3})
	assert_true(army.asleep())
	assert_eq([army.size(), army.count_of("militia"), army.count_of("dawn_archer"), army.count_of("captain")], [10, 7, 3, 0])
	assert_true(army.has_kind("dawn_archer") and not army.has_kind("captain"))
	assert_true(army.has_unit(100) and army.has_unit(109) and not army.has_unit(110) and not army.has_unit(99))
	assert_eq(army.face(), "militia")
	army.leader_id = 108
	assert_eq(army.face(), "dawn_archer", "whoever leads them")
	assert_true(army.asleep(), "counting wakes nobody")
	var ids: Array = army.units.map(func(unit: UnitState) -> int: return unit.id)
	assert_eq(ids, range(100, 110))
	assert_false(army.asleep())
	assert_eq([army.units[0].def_id, army.units[7].def_id, army.units[9].hp], ["militia", "dawn_archer", content.get_unit("dawn_archer").hp])
	assert_eq([army.size(), army.count_of("militia"), army.has_kind("dawn_archer"), army.has_unit(109)], [10, 7, true, true], "the same as before")
	assert_eq(army.face(), "dawn_archer")


func test_everything_is_the_same_whether_they_are_counted_or_not() -> void:
	var counted: ArmyState = _guards({"militia": 7, "dawn_archer": 3})
	var awake: ArmyState = _guards({"militia": 7, "dawn_archer": 3})
	assert_eq(awake.units.size(), 10)
	assert_eq(JSON.stringify(counted.to_dict()), JSON.stringify(awake.to_dict()), "the same save")
	assert_eq(NpcFactions.power_of(content, [counted]), NpcFactions.power_of(content, [awake]))
	assert_eq(ConquestBot.army_power(content, counted), ConquestBot.army_power(content, awake))
	assert_eq(counted.max_ap(content), awake.max_ap(content))
	assert_eq(Traits.walk_costs(content, counted), Traits.walk_costs(content, awake))
	assert_eq(Traits.move_costs(content, counted), Traits.move_costs(content, awake))
	assert_eq(Stealth.lurks(content, counted), Stealth.lurks(content, awake))
	counted.rest(content)
	awake.rest(content)
	assert_eq([counted.ap, counted.acts], [awake.ap, awake.acts])
	assert_true(counted.asleep(), "none of that wakes them")


func test_a_save_keeps_those_in_a_row_as_one_entry() -> void:
	var army: ArmyState = _guards({"militia": 5})
	army.join(content.get_unit("militia"), 105)
	army.join(content.get_unit("militia"), 300, 2)
	var units: Array[Dictionary] = DictRead.get_dict_array(army.to_dict(), "units")
	assert_eq(units.map(func(entry: Dictionary) -> int: return DictRead.get_int(entry, "n", 1)), [6, 2], "their numbers follow each other or not")
	var back: ArmyState = _through_a_save(army)
	assert_true(back.asleep())
	assert_eq(back.units.map(func(unit: UnitState) -> int: return unit.id), [100, 101, 102, 103, 104, 105, 300, 301])


func test_who_has_something_to_tell_is_saved_alone() -> void:
	var army: ArmyState = _guards({"militia": 6})
	army.units[1].xp = 30
	army.units[4].hp -= 1
	var units: Array[Dictionary] = DictRead.get_dict_array(army.to_dict(), "units")
	assert_eq(units.map(func(entry: Dictionary) -> int: return DictRead.get_int(entry, "n", 1)), [1, 1, 2, 1, 1])
	var back: ArmyState = _through_a_save(army)
	assert_eq(JSON.stringify(back.to_dict()), JSON.stringify(army.to_dict()))
	assert_eq([back.size(), back.units[1].xp, back.units[4].hp], [6, 30, army.units[4].hp])


func test_wounded_guards_of_a_save_still_heal() -> void:
	var core: GameCore = TestFixtures.new_core(3)
	var army: ArmyState = TestFixtures.add_army(core, GameState.NEUTRAL, Vector2i(1, 1), {"militia": 3})
	for unit: UnitState in army.units:
		unit.hp = 1
	var back: ArmyState = _through_a_save(army)
	assert_true(back.asleep())
	core.state.armies[army.id] = back
	Economy.heal_units(content, core.state)
	assert_gt(back.units[0].hp, 1)


func test_those_who_join_people_become_people() -> void:
	var army: ArmyState = _guards({"militia": 2})
	army.units[0].xp = 5
	army.join(content.get_unit("dawn_archer"), 200, 2)
	assert_false(army.asleep())
	assert_eq(army.units.map(func(unit: UnitState) -> int: return unit.id), [100, 101, 200, 201])
	army.units = []
	assert_true(army.is_empty())
	army.join(content.get_unit("dawn_archer"), 300)
	assert_true(army.asleep())
	assert_eq(army.size(), 1)


func test_most_guards_of_a_new_game_are_only_counted() -> void:
	var core: GameCore = TestFixtures.new_core(4)
	var asleep: int = 0
	var guards: int = 0
	for army: ArmyState in core.state.all_armies():
		if army.owner == GameState.NEUTRAL and army.band == null:
			guards += 1
			asleep += int(army.asleep())
	assert_gt(guards, 5)
	assert_gt(asleep, guards * 0.9)
