extends GutTest
## What the deep does to minds ([Madness]).

const SEA: int = 1

var core: GameCore


## Ruins beneath the sea, 20 x 9 tiles, the right half open sand; a Sunken City of the ancient Deep Ones at the left.
func before_each() -> void:
	var rows: PackedStringArray = PackedStringArray()
	for _y: int in 9:
		rows.append("~".repeat(20))
	core = TestFixtures.arena_worlds([rows, rows])
	var floor_map: WorldMap = WorldMap.create("underwater", 20, 9, "ruin_streets")
	for y: int in 9:
		for x: int in range(10, 20):
			floor_map.set_terrain(Vector2i(x, y), "sand_shelf")
	floor_map.above = 0
	core.state.worlds[SEA] = floor_map
	core.state.armies.clear()


func _deep_city() -> ArmyState:
	var seat: PlayerState = PlayerState.new()
	seat.id = core.state.players.size()
	seat.faction_id = "deep_ones"
	seat.is_ai = true
	seat.npc = true
	core.state.players.append(seat)
	TestFixtures.add_site(core, "sunken_city", Vector2i(2, 4), seat.id, SEA)
	return TestFixtures.add_army(core, seat.id, Vector2i(2, 4), {"ancient_sentinel": 1}, SEA)


func _army(cell: Vector2i, units: Dictionary[String, int], points: int = 0, traits: PackedStringArray = PackedStringArray(["amphibian"])) -> ArmyState:
	var army: ArmyState = TestFixtures.add_army(core, 0, cell, units, SEA)
	for trait_id: String in traits:
		Traits.grant_army(core.content, army, trait_id, Traits.FOREVER)
	for unit: UnitState in army.units:
		unit.madness = points
		Madness.show_level(core.content, army, unit)
	army.rest(core.content)
	return army


func _month(fought: Array[GameEvent] = []) -> Array[GameEvent]:
	return Madness.month_passed(core.content, core.state, fought)


func test_months_in_the_ruins_wear_minds_down_level_by_level() -> void:
	var army: ArmyState = _army(Vector2i(6, 4), {"captain": 1, "militia": 1})
	var man: UnitState = army.units[1]
	for _step: int in 4:
		assert_eq(_month().size(), 0)
	assert_eq([man.madness, Madness.level_of(man)], [20, 0], "nobody notices yet")
	var events: Array[GameEvent] = _month()
	assert_eq(events.size(), 1)
	assert_eq(DictRead.get_dict(events[0].data, "rose"), {"uneasy": 2})
	assert_true(man.traits.has("uneasy"))
	assert_eq(Traits.fighting_def(core.content, army, man).morale, core.content.get_unit("militia").morale - 1)
	for _step: int in 5:
		_month()
	assert_true(man.traits.has("haunted") and not man.traits.has("uneasy"), "one level at a time")


func test_the_worst_source_counts() -> void:
	assert_eq(Madness.source_at(core.content, core.state, WorldPos.at(SEA, Vector2i(6, 4))), 5)
	assert_eq(Madness.source_at(core.content, core.state, WorldPos.at(SEA, Vector2i(15, 4))), 0)
	assert_eq(Madness.source_at(core.content, core.state, WorldPos.at(0, Vector2i(6, 4))), 0, "nothing above the sea")
	core.state.worlds[SEA].set_terrain(Vector2i(15, 4), "abyssal_plain")
	assert_eq(Madness.source_at(core.content, core.state, WorldPos.at(SEA, Vector2i(15, 4))), 8)
	TestFixtures.add_site(core, "temple_of_the_sleeper", Vector2i(7, 4), GameState.NOBODY, SEA)
	assert_eq(Madness.source_at(core.content, core.state, WorldPos.at(SEA, Vector2i(6, 5))), 15)


func test_the_first_two_levels_fade_and_the_others_stay_until_they_are_healed() -> void:
	var calm: ArmyState = _army(Vector2i(15, 4), {"militia": 1}, 60)
	var mad: ArmyState = _army(Vector2i(17, 4), {"militia": 1}, 80)
	for _step: int in 40:
		_month()
	assert_eq(calm.units[0].madness, 0)
	assert_true(calm.units[0].traits.is_empty())
	assert_eq(mad.units[0].madness, 80)
	assert_eq(Madness.treat(core.content, mad, "rest"), 0)
	assert_eq(Madness.treat(core.content, mad, "all"), 1)
	assert_eq([mad.units[0].madness, mad.units[0].traits.size()], [0, 0])


func test_the_marked_the_undead_the_mindless_and_those_of_the_sea_are_immune() -> void:
	_army(Vector2i(6, 4), {"deep_one_ravager": 1, "damned": 1, "naga_guard": 1})
	for _step: int in 60:
		_month()
	for unit: UnitState in core.state.armies.values()[0].units:
		assert_eq(unit.madness, 0, unit.def_id)
	for trait_id: String in ["undead", "mechanical", "marked_by_madness", "commands_the_corrupted"]:
		assert_true(core.content.get_trait(trait_id).rules.has(TraitDef.UNSHAKEN), trait_id)


func test_a_battle_against_deep_ones_is_a_horror() -> void:
	var army: ArmyState = _army(Vector2i(15, 4), {"captain": 1, "dawn_spearman": 30})
	var foe: ArmyState = TestFixtures.add_army(core, GameState.NEUTRAL, Vector2i(16, 4), {"deep_one_lurker": 1}, SEA)
	_month(ConquestRules.attack(core.content, core.state, [army] as Array[ArmyState], foe.pos))
	assert_eq(army.units[0].madness, 3)
	var ordinary: ArmyState = TestFixtures.add_army(core, GameState.NEUTRAL, Vector2i(17, 4), {"militia": 1}, SEA)
	_month(ConquestRules.attack(core.content, core.state, [army] as Array[ArmyState], ordinary.pos))
	assert_eq(army.units[0].madness, 0, "and it fades")


func test_the_haunted_heal_at_half_speed() -> void:
	var healed: Array[int] = []
	for points: int in [0, 50]:
		var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(4 + points, 0) if points == 0 else Vector2i(8, 0), {"abyssal_behemoth": 1})
		army.units[0].madness = points
		Madness.show_level(core.content, army, army.units[0])
		army.units[0].hp = 10
		Economy.heal_units(core.content, core.state)
		healed.append(army.units[0].hp - 10)
		core.state.remove_army(army.id)
	assert_almost_eq(healed[1], healed[0] / 2.0, 1.0)


func test_the_lost_become_deep_ones_and_join_the_ancient_ones() -> void:
	var guard: ArmyState = _deep_city()
	var army: ArmyState = _army(Vector2i(7, 4), {"captain": 1, "militia": 3}, 0)
	for unit: UnitState in army.units.slice(1):
		unit.madness = 124
	var events: Array[GameEvent] = _month()
	assert_eq([DictRead.get_int(events[0].data, "turned"), DictRead.get_bool(events[0].data, "kept")], [3, false])
	assert_eq(army.units.size(), 1)
	var band: ArmyState = null
	for other: ArmyState in core.state.armies.values():
		if other.owner == GameState.NEUTRAL:
			band = other
	assert_eq(band.units[0].def_id, "maddened_militiaman")
	for _step: int in 6:
		if core.state.get_army(band.id) != null:
			Madness.wander(core.content, core.state, band)
			band.rest(core.content)
	assert_null(core.state.get_army(band.id))
	assert_eq(guard.units.size(), 4, "they swell the guard of the city")


func test_a_lost_commander_counts_as_dead_but_never_walks_off() -> void:
	_deep_city()
	var army: ArmyState = _army(Vector2i(15, 4), {"captain": 1, "militia": 2}, 0)
	army.units[0].madness = 110
	for _step: int in 80:
		_month()
	assert_false(army.leaderless(), "Broken he still leads")
	army.units[0].madness = 125
	_month()
	assert_true(army.leaderless())


func test_broken_soldiers_walk_off() -> void:
	_deep_city()
	var army: ArmyState = _army(Vector2i(15, 4), {"captain": 1, "militia": 10}, 0)
	for unit: UnitState in army.units.slice(1):
		unit.madness = 110
	var left: int = 0
	for _step: int in 12:
		for event: GameEvent in _month():
			left += DictRead.get_int(event.data, "left")
	assert_between(left, 3, 10)
	assert_eq(army.units.size(), 11 - left)


func test_who_commands_the_corrupted_keeps_them_all_and_gains_deep_ones() -> void:
	_deep_city()
	var army: ArmyState = _army(Vector2i(15, 4), {"captain": 1, "militia": 2, "dawn_archer": 1, "brute": 1, "silver_knight": 1}, 124)
	Traits.grant_unit(core.content, army, army.units[0], "commands_the_corrupted", Traits.FOREVER)
	army.units[0].madness = 0
	for _step: int in 30:
		_month()
	assert_eq(army.units.size(), 6, "nobody walks off")
	army.pos = WorldPos.at(SEA, Vector2i(7, 4))
	var events: Array[GameEvent] = _month()
	assert_eq([DictRead.get_int(events[0].data, "turned"), DictRead.get_bool(events[0].data, "kept")], [5, true])
	var kinds: Array[String] = []
	for unit: UnitState in army.units:
		kinds.append(unit.def_id)
		assert_eq(unit.madness, 0)
	assert_eq(kinds.count("maddened_militiaman"), 3, "only just turned")
	for unit_id: String in ["captain", "hollow_crossbowman", "deep_one_devourer"]:
		assert_has(kinds, unit_id)
	assert_eq(army.owner, 0)


func test_the_unhinged_strike_friends_but_not_under_a_master() -> void:
	for mastered: bool in [false, true]:
		var friendly: int = 0
		for game_seed: int in range(1, 9):
			var army: ArmyState = _army(Vector2i(15, 4), {"captain": 1, "militia": 12}, 80)
			if mastered:
				Traits.grant_unit(core.content, army, army.units[0], "commands_the_corrupted", Traits.FOREVER)
			var foe: ArmyState = TestFixtures.add_army(core, GameState.NEUTRAL, Vector2i(16, 4), {"brute": 3}, SEA)
			var report: Battle.Report = Battle.fight(core.content, GameRng.from_seed(game_seed), [army] as Array[ArmyState], [foe] as Array[ArmyState], Battle.Setting.of("plains"))
			for action: Dictionary in report.actions:
				if DictRead.get_string(action, "kind") == "strike" and army.has_unit(DictRead.get_int(action, "actor")) and army.has_unit(DictRead.get_int(action, "target")):
					friendly += 1
			core.state.remove_army(army.id)
			core.state.remove_army(foe.id)
		if mastered:
			assert_eq(friendly, 0)
		else:
			assert_gt(friendly, 5)


func test_whoever_goes_mad_fighting_a_cult_joins_it_when_the_month_ends() -> void:
	_deep_city()
	var army: ArmyState = _army(Vector2i(15, 4), {"captain": 1, "militia": 3}, 123)
	army.units[0].madness = 0
	var cult: ArmyState = TestFixtures.add_army(core, 1, Vector2i(16, 4), {"dream_herald": 1}, SEA)
	var units: Array[Dictionary] = [{"uid": cult.units[0].id, "def": "deep_one_ravager", "side": 0, "army": cult.id}]
	for unit: UnitState in army.units:
		units.append({"uid": unit.id, "def": unit.def_id, "side": 1, "army": army.id})
	var events: Array[GameEvent] = _month([GameEvent.make(GameEvent.BATTLE, {"units": units})])
	assert_eq(army.units.size(), 1, "only the captain is left")
	assert_eq(cult.count_of("maddened_militiaman"), 3)
	var joined: Array[GameEvent] = events.filter(func(event: GameEvent) -> bool: return event.type == GameEvent.LOST_JOINED)
	assert_eq(joined.size(), 1)
	assert_eq([joined[0].data["player"], joined[0].data["from"], joined[0].data["count"]], [1, 0, 3])
	assert_true(core.state.roaming_armies().is_empty(), "nobody walks off")


func test_madness_is_saved() -> void:
	var army: ArmyState = _army(Vector2i(6, 4), {"militia": 1}, 33)
	var copy: UnitState = UnitState.from_dict(army.units[0].to_dict())
	assert_eq([copy.madness, copy.traits.has("uneasy")], [33, true])
