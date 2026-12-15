extends GutTest
## How games end: the Rite of Ascension, elimination and conquest, and citadel garrisons.

var core: GameCore
var rite: RitualDef


func before_each() -> void:
	core = TestFixtures.arena(PackedStringArray(["pppppppp", "pppppppp"]))
	rite = core.content.get_ritual("rite_of_ascension")


## Player 0 with a caster in its citadel, [param holy] shrines and enough Divinity; player 1 with a citadel.
func _ready_for_rite(holy: int) -> ArmyState:
	TestFixtures.add_site(core, "citadel", Vector2i(0, 0), 0)
	TestFixtures.add_site(core, "citadel", Vector2i(7, 1), 1)
	TestFixtures.add_army(core, 1, Vector2i(7, 1), {"dusk_seer": 1})
	for index: int in holy:
		TestFixtures.add_site(core, "shrine", Vector2i(2 + index, 1), 0)
	core.state.players[0].resources["divinity"] = rite.cost["divinity"]
	return TestFixtures.add_army(core, 0, Vector2i(0, 0), {"dawn_herald": 1})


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


func test_the_rite_needs_holy_sites_divinity_and_a_citadel() -> void:
	var army: ArmyState = _ready_for_rite(rite.shrines - 1)
	assert_false(core.submit(CastRitualCommand.create(0, army.id, rite.id)).ok, "too few holy sites")
	TestFixtures.add_site(core, "shrine", Vector2i(6, 0), 0)
	army.pos = WorldPos.at(0, Vector2i(1, 0))
	assert_false(core.submit(CastRitualCommand.create(0, army.id, rite.id)).ok, "not in a citadel")
	army.pos = WorldPos.at(0, Vector2i(0, 0))
	core.state.players[0].resources["divinity"] = 0
	assert_false(core.submit(CastRitualCommand.create(0, army.id, rite.id)).ok, "no Divinity")
	core.state.players[0].resources["divinity"] = rite.cost["divinity"]
	var result: CommandResult = core.submit(CastRitualCommand.create(0, army.id, rite.id))
	assert_true(result.ok, result.reason)
	assert_has(_types(result.events), GameEvent.ASCENSION_BEGUN)
	assert_eq(core.state.players[0].ascension_left, rite.months)


func test_holding_the_holy_sites_to_the_end_wins_by_ascension() -> void:
	var army: ArmyState = _ready_for_rite(rite.shrines)
	assert_true(core.submit(CastRitualCommand.create(0, army.id, rite.id)).ok)
	var events: Array[GameEvent] = []
	for _month: int in rite.months:
		assert_false(core.state.is_over())
		events.append_array(_end_month())
	assert_has(_types(events), GameEvent.GAME_WON)
	assert_eq(core.state.winner, 0)
	assert_eq(core.state.victory, "ascension")
	var refused: CommandResult = core.submit(EndTurnCommand.create(core.state.current().id))
	assert_false(refused.ok, "no commands once the game is over")


func test_losing_a_holy_site_breaks_the_rite() -> void:
	var army: ArmyState = _ready_for_rite(rite.shrines)
	assert_true(core.submit(CastRitualCommand.create(0, army.id, rite.id)).ok)
	_end_month()
	for site: SiteState in core.state.sites_of(0):
		if core.content.get_site(site.def_id).holy:
			site.owner = 1
			break
	assert_has(_types(_end_month()), GameEvent.ASCENSION_BROKEN)
	assert_eq(core.state.players[0].ascension_left, 0)
	assert_false(core.state.is_over())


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
	core.state.players[0].ascension_left = 3
	core.state.players[0].ascension_shrines = 3
	core.state.winner = 0
	core.state.victory = "conquest"
	var data: Dictionary = DictRead.parse_json(JSON.stringify(core.state.to_dict()))
	var loaded: GameState = GameState.from_dict(data)
	assert_eq(loaded.checksum(), core.state.checksum())
	assert_true(loaded.players[1].eliminated)
	assert_eq(loaded.victory, "conquest")
