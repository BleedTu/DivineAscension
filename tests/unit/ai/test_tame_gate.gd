extends GutTest
## The Phase 1 gate, grown with Phase 2: one faction alone, played by the conquest bot, clears every guard and
## lair of every world, crossing gates to reach them. Also a balance alarm: if content changes make a world
## untameable, this fails. Random events are off: revolts, beasts and rifts would keep bringing the wild back.

const SEEDS: Array[int] = [1, 3]
const MAX_MONTHS: int = 110


func test_conquest_bot_tames_every_world_with_every_faction() -> void:
	var db: ContentDB = TestFixtures.content()
	for faction_id: String in db.faction_order:
		for game_seed: int in SEEDS:
			var setup: GameSetup = GameSetup.create(game_seed, db.world_order[0]).add_seat("Bot", faction_id, true)
			setup.random_events = false
			var core: GameCore = GameCore.new_game(db, setup)
			var tamed: Dictionary[int, int] = {}
			while core.state.turn < MAX_MONTHS and not core.state.is_over() and ConquestRules.wild_left_everywhere(db, core.state) > 0:
				for event: GameEvent in ConquestBot.play_turn(core, 0):
					if event.type == GameEvent.WORLD_TAMED:
						var world: int = DictRead.get_int(event.data, "world")
						tamed[world] = (tamed[world] if tamed.has(world) else 0) + 1
			for world: int in core.state.worlds.size():
				assert_eq(ConquestRules.wild_left(db, core.state, world), 0,
					"%s seed %d: world %d not tamed in %d months" % [faction_id, game_seed, world, MAX_MONTHS])
				assert_eq(tamed[world] if tamed.has(world) else 0, 1, "%s seed %d: one WORLD_TAMED event for world %d" % [faction_id, game_seed, world])


func test_the_bot_plays_a_legal_replayable_game() -> void:
	var core: GameCore = TestFixtures.new_core(8)
	for _month: int in 12:
		for _seat: int in core.state.players.size():
			ConquestBot.play_turn(core, core.state.current().id)
	var replayed: GameCore = GameCore.replay(core.content, core.setup, core.command_log)
	assert_eq(replayed.state.checksum(), core.state.checksum())
