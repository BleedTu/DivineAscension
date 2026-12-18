extends GutTest
## Phase 0 gate: save, load and replay. The same seed and commands always give the same game state, and a
## saved game continues exactly as if it had never been closed.

const MONTHS: int = 6


func _played(game_seed: int) -> GameCore:
	var core: GameCore = TestFixtures.new_core(game_seed)
	TestFixtures.play_random_months(core, MONTHS, GameRng.from_seed(game_seed + 1))
	return core


func test_scripted_game_actually_plays() -> void:
	var core: GameCore = _played(77)
	assert_eq(core.state.turn, MONTHS)
	assert_gt(core.command_log.size(), MONTHS * 2, "moves were made, not just turn ends")


func test_same_seed_and_commands_give_same_state() -> void:
	assert_eq(_played(77).state.checksum(), _played(77).state.checksum())


func test_different_seeds_give_different_states() -> void:
	assert_ne(_played(77).state.checksum(), _played(78).state.checksum())


func test_replay_rebuilds_the_exact_state() -> void:
	var core: GameCore = _played(31)
	var replayed: GameCore = GameCore.replay(core.content, core.setup, core.command_log)
	assert_not_null(replayed, "every logged command is accepted again")
	assert_eq(replayed.state.checksum(), core.state.checksum())


func test_save_and_load_round_trip_through_json() -> void:
	var core: GameCore = _played(5)
	var text: String = JSON.stringify(core.to_save_dict())
	var data: Dictionary = DictRead.parse_json(text)
	var loaded: GameCore = GameCore.from_save_dict(core.content, data)
	assert_not_null(loaded)
	assert_eq(loaded.state.checksum(), core.state.checksum())
	assert_eq(loaded.command_log.size(), core.command_log.size())


func test_loaded_game_continues_identically() -> void:
	var core: GameCore = _played(9)
	var data: Dictionary = DictRead.parse_json(JSON.stringify(core.to_save_dict()))
	var loaded: GameCore = GameCore.from_save_dict(core.content, data)
	# The random generator's position is saved too, so both continue the same way.
	TestFixtures.play_random_months(core, 3, GameRng.from_seed(500))
	TestFixtures.play_random_months(loaded, 3, GameRng.from_seed(500))
	assert_eq(loaded.state.checksum(), core.state.checksum())
	assert_eq(loaded.state.rng.to_dict(), core.state.rng.to_dict())


func test_large_seeds_survive_saving() -> void:
	var setup: GameSetup = TestFixtures.two_humans(9_007_199_254_740_993)
	var data: Dictionary = DictRead.parse_json(JSON.stringify(setup.to_dict()))
	var loaded: GameSetup = GameSetup.from_dict(data)
	assert_eq(loaded.game_seed, setup.game_seed, "seeds above 2^53 must not lose precision")


func test_damaged_or_foreign_saves_are_refused() -> void:
	var core: GameCore = _played(1)
	var data: Dictionary = core.to_save_dict()
	data["version"] = SaveUpgrades.CURRENT + 1
	assert_null(GameCore.from_save_dict(core.content, data), "newer version")
	assert_string_contains(GameCore.save_problem(data), "newer version")
	var damaged: Dictionary = core.to_save_dict()
	var state: Dictionary = damaged["state"]
	var worlds: Array = state["worlds"]
	var world: Dictionary = worlds[0]
	world["tiles"] = "AAAA"
	assert_null(GameCore.from_save_dict(core.content, damaged), "tile data does not fit the map")
	var unknown: Dictionary = core.to_save_dict()
	var commands: Array = unknown["commands"]
	commands.append({"type": "summon_dragon", "player": 0})
	assert_null(GameCore.from_save_dict(core.content, unknown), "unknown command type")
