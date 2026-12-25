extends GutTest
## The slow tests: whole games played by the AI, from start to victory or until every world is tamed. They
## run in the full check (tools/check.sh full) before every commit, not in the quick one. They also guard
## balance: content that makes a world untameable or a game endless fails here.

## Two full games between AI players, each to a victory (from test_match_gate).
const MATCH_SEEDS: Array[int] = [5, 8]
const MATCH_MONTHS: int = 200
## One faction alone tames every world it can reach (from test_tame_gate). How long it takes depends mostly on
## where the dice send it and how the clouds drift (about 200 to 390 months on
## seeds 1 to 5), so this limit only catches a world that cannot be tamed at all. Random events are off: revolts, beasts and rifts would keep bringing the wild back.
const TAME_SEEDS: Array[int] = [1, 3]
const TAME_MONTHS: int = 400


## Dawn against Dusk (the Senator has its own game below: in a three-way game its AI can take far longer than
## [constant MATCH_MONTHS] to finish the last rival off).
func _ai_game(game_seed: int, factions: PackedStringArray = ["dawn_covenant", "dusk_conclave"], roaming: bool = false) -> GameCore:
	var db: ContentDB = TestFixtures.content()
	var setup: GameSetup = GameSetup.create(game_seed, db.world_order[0])
	setup.roaming = roaming
	for faction_id: String in factions:
		setup.add_seat(faction_id, faction_id, true)
	return GameCore.new_game(db, setup)


func test_an_ai_senator_trains_its_slaves_and_its_game_replays_exactly() -> void:
	var core: GameCore = _ai_game(6, ["senator", "dusk_conclave"], true)
	var trained: int = 0
	while core.state.turn < 60 and not core.state.is_over():
		for event: GameEvent in ConquestBot.run_ai_turns(core):
			if event.type == GameEvent.RITUAL_CAST and DictRead.get_string(event.data, "ritual").begins_with("train_"):
				trained += DictRead.get_int(event.data, "count")
	assert_gt(trained, 0, "slaves were trained")
	var replayed: GameCore = GameCore.replay(core.content, core.setup, core.command_log)
	assert_not_null(replayed)
	assert_eq(replayed.state.checksum(), core.state.checksum(), "the game replays exactly, patrols, raiders and all")


func test_ai_games_are_played_to_a_victory() -> void:
	for game_seed: int in MATCH_SEEDS:
		var core: GameCore = _ai_game(game_seed)
		var won: Array[GameEvent] = []
		while core.state.turn < MATCH_MONTHS and not core.state.is_over():
			for event: GameEvent in ConquestBot.run_ai_turns(core):
				if event.type == GameEvent.GAME_WON:
					won.append(event)
		assert_true(core.state.is_over(), "seed %d: no winner in %d months" % [game_seed, MATCH_MONTHS])
		assert_eq(won.size(), 1, "seed %d: one GAME_WON event" % game_seed)
		assert_has(["conquest", "heavenly_throne"], core.state.victory)
		var replayed: GameCore = GameCore.replay(core.content, core.setup, core.command_log)
		assert_not_null(replayed, "seed %d: every command is accepted again" % game_seed)
		assert_eq(replayed.state.checksum(), core.state.checksum(), "seed %d: the game replays exactly" % game_seed)


## Dawn and Dusk only: the Senator, without magic or summons yet, cannot beat every lair and roost alone (by design
## a weaker start; it leaves the dragons and much of the Underworld wild in all that time).
func test_conquest_bot_tames_every_world_with_the_dawn_covenant() -> void:
	_tame("dawn_covenant")


func test_conquest_bot_tames_every_world_with_the_dusk_conclave() -> void:
	_tame("dusk_conclave")


func _tame(faction_id: String) -> void:
	var db: ContentDB = TestFixtures.content()
	for game_seed: int in TAME_SEEDS:
		var setup: GameSetup = GameSetup.create(game_seed, db.world_order[0]).add_seat("Bot", faction_id, true)
		setup.random_events = false
		var core: GameCore = GameCore.new_game(db, setup)
		var worlds: Array[int] = []
		for world_id: String in db.worlds_linked_from(setup.world_id, false):
			# The bots do not go beneath the sea yet.
			if db.get_world(world_id).sea == null:
				worlds.append(core.state.world_index_of(world_id))
		var tamed: Dictionary[int, int] = {}
		while core.state.turn < TAME_MONTHS and not core.state.is_over() and _wild(db, core, worlds) > 0:
			for event: GameEvent in ConquestBot.play_turn(core, 0):
				if event.type == GameEvent.WORLD_TAMED:
					var world: int = DictRead.get_int(event.data, "world")
					tamed[world] = (tamed[world] if tamed.has(world) else 0) + 1
		for world: int in worlds:
			assert_eq(ConquestRules.wild_left(db, core.state, world), 0,
				"%s seed %d: world %d not tamed in %d months" % [faction_id, game_seed, world, TAME_MONTHS])
			assert_eq(tamed[world] if tamed.has(world) else 0, 1, "%s seed %d: one WORLD_TAMED event for world %d" % [faction_id, game_seed, world])


func _wild(db: ContentDB, core: GameCore, worlds: Array[int]) -> int:
	var total: int = 0
	for world: int in worlds:
		total += ConquestRules.wild_left(db, core.state, world)
	return total


func test_the_bot_crosses_into_the_underworld_and_fights_there() -> void:
	var db: ContentDB = TestFixtures.content()
	var core: GameCore = GameCore.new_game(db, GameSetup.create(2, db.world_order[0]).add_seat("Bot", db.faction_order[0], true))
	var below: int = core.state.world_index_of("underworld")
	var won_below: bool = false
	while core.state.turn < 90 and not won_below:
		for event: GameEvent in ConquestBot.play_turn(core, 0):
			if event.type == GameEvent.BATTLE and DictRead.get_int(DictRead.get_dict(event.data, "pos"), "w") == below:
				won_below = won_below or DictRead.get_int(event.data, "winner") == Battle.ATTACKER
	assert_true(won_below, "the bot won a battle in the Underworld within 90 months")
