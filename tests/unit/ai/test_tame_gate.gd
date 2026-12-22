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


func test_only_a_few_armies_go_up_among_the_clouds() -> void:
	var core: GameCore = TestFixtures.new_core(1)
	var army: ArmyState = core.state.armies_of(0)[0]
	var sky: int = core.state.world_index_of("cloud_realm")
	for number: int in ConquestBot.MAX_ALOFT:
		assert_false(ConquestBot.stays_grounded(core.content, core.state, 0, army), "%d are up there" % number)
		var other: ArmyState = ArmyState.from_dict(army.to_dict())
		other.id = 9000 + number
		other.pos = WorldPos.at(sky, army.pos.cell)
		core.state.armies[other.id] = other
	assert_true(ConquestBot.stays_grounded(core.content, core.state, 0, army), "enough are up there")
	assert_false(ConquestBot.stays_grounded(core.content, core.state, 0, core.state.armies[9000]), "one that is there goes on")
	for id: int in core.state.army_ids_sorted():
		if core.state.armies[id].owner == GameState.NEUTRAL:
			core.state.armies.erase(id)
	for id: int in core.state.site_ids_sorted():
		if core.content.get_site(core.state.sites[id].def_id).is_lair:
			core.state.sites.erase(id)
	assert_false(ConquestBot.stays_grounded(core.content, core.state, 0, army), "nothing left to do on the ground: up it goes")
