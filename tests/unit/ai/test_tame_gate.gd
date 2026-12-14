extends GutTest
## The Phase 1 gate: one faction alone, played by the conquest bot, clears every guard and lair of a world.
## Also a balance alarm: if content changes make a world untameable, this fails.

const SEEDS: Array[int] = [1, 3]
const MAX_MONTHS: int = 80


func test_conquest_bot_tames_the_world_with_every_faction() -> void:
	var db: ContentDB = TestFixtures.content()
	for faction_id: String in db.faction_order:
		for game_seed: int in SEEDS:
			var setup: GameSetup = GameSetup.create(game_seed, db.world_order[0]).add_seat("Bot", faction_id, true)
			var core: GameCore = GameCore.new_game(db, setup)
			var tamed_events: int = 0
			while core.state.turn < MAX_MONTHS and ConquestRules.wild_left(db, core.state, 0) > 0:
				for event: GameEvent in ConquestBot.play_turn(core, 0):
					if event.type == GameEvent.WORLD_TAMED:
						tamed_events += 1
			assert_eq(ConquestRules.wild_left(db, core.state, 0), 0,
				"%s seed %d: world not tamed in %d months" % [faction_id, game_seed, MAX_MONTHS])
			assert_eq(tamed_events, 1, "%s seed %d: one WORLD_TAMED event" % [faction_id, game_seed])


func test_the_bot_plays_a_legal_replayable_game() -> void:
	var core: GameCore = TestFixtures.new_core(8)
	for _month: int in 12:
		for _seat: int in core.state.players.size():
			ConquestBot.play_turn(core, core.state.current().id)
	var replayed: GameCore = GameCore.replay(core.content, core.setup, core.command_log)
	assert_eq(replayed.state.checksum(), core.state.checksum())
