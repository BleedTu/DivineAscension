extends GutTest
## How games end: the Heavenly Throne and other ways to win from data/victory.json, elimination and conquest,
## and citadel garrisons.

var core: GameCore
var throne: VictoryDef


func before_each() -> void:
	core = TestFixtures.arena(PackedStringArray(["pppppppp", "pppppppp"]))
	throne = core.content.get_victory("heavenly_throne")


## Player 0 holds the Heavenly Throne and [param gates] Heavenly Gates; player 1 has a citadel, so stays in.
func _hold_the_throne(gates: int) -> Array[SiteState]:
	TestFixtures.add_site(core, "citadel", Vector2i(7, 1), 1)
	var held: Array[SiteState] = [TestFixtures.add_site(core, "heavenly_throne", Vector2i(0, 0), 0)]
	for index: int in gates:
		held.append(TestFixtures.add_site(core, "heavenly_gate", Vector2i(2 + index, 1), 0))
	return held


func _end_month() -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for _seat: int in core.state.players.size():
		events.append_array(core.submit(EndTurnCommand.create(core.state.current().id)).events)
	return events


func _types(events: Array[GameEvent]) -> PackedStringArray:
	var types: PackedStringArray = PackedStringArray()
	for event: GameEvent in events:
		types.append(event.type)
	return types


func test_the_heavenly_throne_needs_the_throne_and_four_gates_for_seven_months() -> void:
	assert_not_null(throne)
	assert_eq(throne.months, 7)
	assert_true(throne.faction.is_empty(), "every faction can win this way")


func test_holding_the_throne_and_all_gates_for_seven_months_wins() -> void:
	_hold_the_throne(4)
	for month: int in throne.months - 1:
		var events: Array[GameEvent] = _end_month()
		assert_has(_types(events), GameEvent.GOAL_PROGRESS)
		assert_false(core.state.is_over(), "not yet after %d months" % (month + 1))
	assert_eq(core.state.players[0].goal_months["heavenly_throne"], throne.months - 1)
	assert_has(_types(_end_month()), GameEvent.GAME_WON)
	assert_eq(core.state.winner, 0)
	assert_eq(core.state.victory, "heavenly_throne")


func test_three_gates_are_not_enough() -> void:
	_hold_the_throne(3)
	for _month: int in throne.months + 2:
		assert_does_not_have(_types(_end_month()), GameEvent.GOAL_PROGRESS)
	assert_false(core.state.is_over())


func test_losing_a_gate_starts_the_count_again() -> void:
	var held: Array[SiteState] = _hold_the_throne(4)
	for _month: int in 3:
		_end_month()
	held[2].owner = 1
	assert_has(_types(_end_month()), GameEvent.GOAL_BROKEN)
	assert_false(core.state.players[0].goal_months.has("heavenly_throne"))
	held[2].owner = 0
	_end_month()
	assert_eq(core.state.players[0].goal_months["heavenly_throne"], 1, "counting starts over")


func test_a_factions_own_way_to_win_is_only_theirs() -> void:
	var db: ContentDB = ContentDB.load_from_dir()
	var errors: PackedStringArray = PackedStringArray()
	var own: VictoryDef = VictoryDef.from_dict({"id": "dawn_test", "faction": db.faction_order[0], "months": 2,
		"requires": [{"hold": "shrine", "count": 3}]}, errors)
	assert_true(errors.is_empty(), ", ".join(errors))
	db.victories.append(own)
	assert_has(db.victories_for(db.faction_order[0]), own)
	assert_does_not_have(db.victories_for(db.faction_order[1]), own)
	assert_eq(db.victories_for(db.faction_order[0])[0].id, "heavenly_throne", "global ways to win come first")


func test_requirements_of_every_kind() -> void:
	var errors: PackedStringArray = PackedStringArray()
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), {"dawn_herald": 1, "dawn_spearman": 3})
	var checks: Dictionary = {
		{"hold": "shrine", "count": 1}: false,
		{"resource": "gold", "amount": 10}: true,
		{"unit": "dawn_spearman", "count": 3}: true,
		{"unit": "dawn_spearman", "count": 4}: false,
		{"secret": "heavenly_origin"}: false,
	}
	core.state.players[0].resources["gold"] = 10
	for data: Dictionary in checks:
		var requirement: RequirementDef = RequirementDef.from_dict(data, "test", errors)
		var expected: bool = checks[data]
		assert_eq(VictoryRules.meets(core.content, core.state, 0, requirement), expected, str(data))
	core.state.players[0].secrets.append("heavenly_origin")
	assert_true(VictoryRules.meets(core.content, core.state, 0, RequirementDef.from_dict({"secret": "heavenly_origin"}, "test", errors)))
	assert_true(errors.is_empty(), ", ".join(errors))
	assert_not_null(army)


func test_beating_the_last_rival_wins_by_conquest() -> void:
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), {"dawn_herald": 1, "dawn_spearman": 20})
	TestFixtures.add_army(core, 1, Vector2i(2, 0), {"dusk_seer": 1})
	var result: CommandResult = core.submit(MoveCommand.create(0, army.id, WorldPos.at(0, Vector2i(2, 0))))
	assert_true(result.ok, result.reason)
	var types: PackedStringArray = _types(result.events)
	assert_has(types, GameEvent.PLAYER_ELIMINATED)
	assert_has(types, GameEvent.GAME_WON)
	assert_true(core.state.players[1].eliminated)
	assert_eq(core.state.victory, "conquest")


func test_a_player_with_a_citadel_is_not_out() -> void:
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), {"dawn_herald": 1, "dawn_spearman": 20})
	TestFixtures.add_army(core, 1, Vector2i(2, 0), {"dusk_seer": 1})
	TestFixtures.add_site(core, "citadel", Vector2i(7, 1), 1)
	assert_true(core.submit(MoveCommand.create(0, army.id, WorldPos.at(0, Vector2i(2, 0)))).ok)
	assert_false(core.state.players[1].eliminated, "they can still recruit a new commander")
	assert_false(core.state.is_over())


func test_eliminated_players_are_skipped() -> void:
	var setup: GameSetup = TestFixtures.two_humans(5).add_seat("C", TestFixtures.content().faction_order[0], false)
	core = GameCore.new_game(TestFixtures.content(), setup)
	core.state.players[1].eliminated = true
	assert_true(core.submit(EndTurnCommand.create(0)).ok)
	assert_eq(core.state.current().id, 2)


func test_a_rival_citadel_is_defended_by_its_garrison() -> void:
	TestFixtures.add_site(core, "citadel", Vector2i(3, 0), 1)
	var weak: ArmyState = TestFixtures.add_army(core, 0, Vector2i(1, 0), {"dawn_herald": 1})
	var reach: Pathfinder.Reach = core.reach_of(weak.id)
	assert_true(reach.can_attack(Vector3i(3, 0, 0)), "an empty rival citadel must be attacked")
	assert_false(reach.can_reach(Vector3i(3, 0, 0)), "and cannot just be walked into")
	var result: CommandResult = core.submit(MoveCommand.create(0, weak.id, WorldPos.at(0, Vector2i(3, 0))))
	assert_true(result.ok, result.reason)
	assert_has(_types(result.events), GameEvent.BATTLE)
	assert_eq(core.state.site_at(WorldPos.at(0, Vector2i(3, 0))).owner, 1, "the garrison held")
	assert_eq(core.state.armies_of(1).size(), 0, "the garrison is not an army on the map")


func test_a_strong_army_storms_a_garrisoned_citadel() -> void:
	TestFixtures.add_site(core, "citadel", Vector2i(3, 0), 1)
	TestFixtures.add_army(core, 1, Vector2i(7, 1), {"dusk_seer": 1})
	var strong: ArmyState = TestFixtures.add_army(core, 0, Vector2i(1, 0), {"dawn_herald": 1, "dawn_spearman": 30, "lightbearer": 4})
	assert_true(core.submit(MoveCommand.create(0, strong.id, WorldPos.at(0, Vector2i(3, 0)))).ok)
	assert_eq(core.state.site_at(WorldPos.at(0, Vector2i(3, 0))).owner, 0)


func test_the_outcome_survives_saving() -> void:
	core.state.players[1].eliminated = true
	core.state.players[0].secrets.append("heavenly_origin")
	core.state.players[0].rituals_done.append("seek_heavenly_origin")
	core.state.players[0].goal_months["heavenly_throne"] = 3
	core.state.winner = 0
	core.state.victory = "conquest"
	var data: Dictionary = DictRead.parse_json(JSON.stringify(core.state.to_dict()))
	var loaded: GameState = GameState.from_dict(data)
	assert_eq(loaded.checksum(), core.state.checksum())
	assert_true(loaded.players[1].eliminated)
	assert_eq(loaded.victory, "conquest")
	assert_has(loaded.players[0].secrets, "heavenly_origin")
	assert_has(loaded.players[0].rituals_done, "seek_heavenly_origin")
	assert_eq(loaded.players[0].goal_months["heavenly_throne"], 3)
