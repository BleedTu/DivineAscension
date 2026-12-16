extends GutTest
## The Phase 1 gate: the conquest bot plays a legal game that replays exactly. Taming every world with every
## faction (whole games) is in tests/slow/test_ai_games.gd (full check only).


func test_the_bot_plays_a_legal_replayable_game() -> void:
	var core: GameCore = TestFixtures.new_core(8)
	for _month: int in 12:
		for _seat: int in core.state.players.size():
			ConquestBot.play_turn(core, core.state.current().id)
	var replayed: GameCore = GameCore.replay(core.content, core.setup, core.command_log)
	assert_eq(replayed.state.checksum(), core.state.checksum())
