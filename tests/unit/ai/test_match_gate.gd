extends GutTest
## The Phase 3 gate: the AI fights rivals and casts rituals. The full games between AI players, from setup to
## victory, are in tests/slow/test_ai_games.gd (full check only).


func _ai_game(game_seed: int) -> GameCore:
	var db: ContentDB = TestFixtures.content()
	var setup: GameSetup = GameSetup.create(game_seed, db.world_order[0])
	for faction_id: String in db.faction_order:
		setup.add_seat(faction_id, faction_id, true)
	return GameCore.new_game(db, setup)


func test_the_ai_attacks_a_beatable_rival_army() -> void:
	var core: GameCore = TestFixtures.arena(PackedStringArray(["pppppp"]))
	TestFixtures.add_army(core, 0, Vector2i(0, 0), {"dawn_herald": 1, "dawn_spearman": 20})
	var rival: ArmyState = TestFixtures.add_army(core, 1, Vector2i(3, 0), {"dusk_seer": 1})
	TestFixtures.add_site(core, "citadel", Vector2i(5, 0), 1)
	ConquestBot.play_turn(core, 0, true)
	assert_true(core.state.armies_of(0)[0].attack_target != null, "the rival army is attacked at the end of the month")
	ConquestRules.resolve_attacks(core.content, core.state)
	assert_null(core.state.get_army(rival.id), "the rival army was hunted down")


func test_the_ai_leaves_rivals_alone_when_told_to() -> void:
	var core: GameCore = TestFixtures.arena(PackedStringArray(["pppppp"]))
	TestFixtures.add_army(core, 0, Vector2i(0, 0), {"dawn_herald": 1, "dawn_spearman": 20})
	var rival: ArmyState = TestFixtures.add_army(core, 1, Vector2i(3, 0), {"dusk_seer": 1})
	ConquestBot.play_turn(core, 0, false)
	assert_not_null(core.state.get_army(rival.id))


func test_an_army_on_its_way_to_a_far_target_does_not_turn_back_home() -> void:
	# The village is farther than the bot's first look around, its citadel close behind it.
	var core: GameCore = TestFixtures.arena(PackedStringArray(["p".repeat(70)]))
	TestFixtures.add_site(core, "citadel", Vector2i(4, 0), 0)
	TestFixtures.add_site(core, "village", Vector2i(68, 0), GameState.NEUTRAL)
	core.state.players[0].resources["gold"] = 0
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(10, 0), {"dawn_herald": 1, "dawn_spearman": 20})
	assert_gt(58, army.max_ap(core.content) * ConquestBot.SEARCH_MONTHS, "the village is out of the first look")
	ConquestBot.play_turn(core, 0, false)
	assert_gt(core.state.get_army(army.id).pos.cell.x, 10, "it goes on toward the village")


func test_the_ai_casts_rituals() -> void:
	var core: GameCore = _ai_game(4)
	var casts: int = 0
	for _month: int in 12:
		for event: GameEvent in ConquestBot.run_ai_turns(core):
			if event.type == GameEvent.RITUAL_CAST:
				casts += 1
	assert_gt(casts, 0)
