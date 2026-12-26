extends GutTest
## The Game autoload starts games, forwards commands, runs the AI and saves and loads through files.

const SLOT: String = "test_slot"


func after_all() -> void:
	DirAccess.remove_absolute(Game.SAVE_DIR.path_join("%s.json" % SLOT))


func test_autoload_has_clean_content() -> void:
	assert_not_null(Game.content)
	assert_eq(Game.content.errors, PackedStringArray())


func test_default_game_is_human_against_ai() -> void:
	watch_signals(Game)
	assert_true(Game.start_new_game(Game.default_setup(12, "", 128)))
	assert_signal_emitted(Game, "game_started")
	assert_false(Game.core.state.current().is_ai, "the human moves first")
	assert_true(Game.core.state.players[1].is_ai)


func test_end_turn_runs_the_ai_and_returns_to_the_human() -> void:
	Game.start_new_game(Game.default_setup(12, "", 128))
	watch_signals(Game)
	assert_true(Game.end_turn())
	assert_signal_emitted(Game, "events_happened")
	assert_eq(Game.core.state.current_player, 0)
	assert_eq(Game.core.state.turn, 1)


func test_refused_command_is_reported() -> void:
	Game.start_new_game(Game.default_setup(12, "", 128))
	watch_signals(Game)
	assert_false(Game.submit(EndTurnCommand.create(1)))
	assert_signal_emitted_with_parameters(Game, "command_refused", ["It is not your turn."])


func test_save_and_load_through_a_file() -> void:
	Game.start_new_game(Game.default_setup(33, "", 128))
	Game.end_turn()
	var saved: String = Game.core.state.checksum()
	assert_eq(Game.save_game(SLOT), "")
	Game.start_new_game(Game.default_setup(34, "", 128))
	assert_ne(Game.core.state.checksum(), saved)
	assert_eq(Game.load_game(SLOT), "")
	assert_eq(Game.core.state.checksum(), saved)


func test_loading_a_missing_slot_fails_cleanly() -> void:
	assert_ne(Game.load_game("no_such_slot"), "")
	assert_ne(await Game.begin_loading("no_such_slot"), "")
	assert_false(Game.loading)


func test_a_game_made_on_another_thread_is_the_same() -> void:
	var setup: GameSetup = Game.default_setup(35, "", 64)
	Game.start_new_game(setup)
	var at_once: String = Game.core.state.checksum()
	watch_signals(Game)
	assert_true(await Game.begin_new_game(setup))
	assert_signal_emit_count(Game, "loading_started", 1)
	assert_signal_emit_count(Game, "game_started", 1)
	assert_signal_emit_count(Game, "loading_ended", 1)
	assert_eq(Game.core.state.checksum(), at_once)
	assert_false(get_tree().paused, "everything moves again")


func test_only_one_game_is_made_at_a_time() -> void:
	watch_signals(Game)
	Game.call("begin_new_game", Game.default_setup(36, "", 64))
	assert_true(Game.loading)
	assert_false(await Game.begin_new_game(Game.default_setup(37, "", 64)), "the first is not there yet")
	await Game.loading_ended
	assert_eq(Game.core.setup.game_seed, 36)
	assert_signal_emit_count(Game, "game_started", 1)


func test_a_save_read_on_another_thread_is_the_same() -> void:
	Game.start_new_game(Game.default_setup(38, "", 64))
	Game.end_turn()
	var saved: String = Game.core.state.checksum()
	assert_eq(Game.save_game(SLOT), "")
	Game.start_new_game(Game.default_setup(39, "", 64))
	assert_eq(await Game.begin_loading(SLOT), "")
	assert_eq(Game.core.state.checksum(), saved)
