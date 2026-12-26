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
