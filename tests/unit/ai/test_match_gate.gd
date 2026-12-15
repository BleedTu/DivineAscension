extends GutTest
## The Phase 3 gate, the first playable: a full game between two AI players, from setup to victory. Also
## checks that the AI fights rivals and casts rituals, and that a whole game replays exactly.

const SEEDS: Array[int] = [3, 8]
const MAX_MONTHS: int = 200


func _ai_game(game_seed: int) -> GameCore:
	var db: ContentDB = TestFixtures.content()
	var setup: GameSetup = GameSetup.create(game_seed, db.world_order[0])
	for faction_id: String in db.faction_order:
		setup.add_seat(faction_id, faction_id, true)
	return GameCore.new_game(db, setup)


func test_ai_games_are_played_to_a_victory() -> void:
	for game_seed: int in SEEDS:
		var core: GameCore = _ai_game(game_seed)
		var won: Array[GameEvent] = []
		while core.state.turn < MAX_MONTHS and not core.state.is_over():
			for event: GameEvent in ConquestBot.run_ai_turns(core):
				if event.type == GameEvent.GAME_WON:
					won.append(event)
		assert_true(core.state.is_over(), "seed %d: no winner in %d months" % [game_seed, MAX_MONTHS])
		assert_eq(won.size(), 1, "seed %d: one GAME_WON event" % game_seed)
		assert_has(["conquest", "heavenly_throne"], core.state.victory)
		var replayed: GameCore = GameCore.replay(core.content, core.setup, core.command_log)
		assert_not_null(replayed, "seed %d: every command is accepted again" % game_seed)
		assert_eq(replayed.state.checksum(), core.state.checksum(), "seed %d: the game replays exactly" % game_seed)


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


func test_the_ai_casts_rituals() -> void:
	var core: GameCore = _ai_game(4)
	var casts: int = 0
	for _month: int in 12:
		for event: GameEvent in ConquestBot.run_ai_turns(core):
			if event.type == GameEvent.RITUAL_CAST:
				casts += 1
	assert_gt(casts, 0)
