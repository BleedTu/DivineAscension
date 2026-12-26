extends GutTest
## Commands are checked against the rules: moving, turn order and the month rollover.

var core: GameCore


func before_each() -> void:
	core = TestFixtures.new_core(2024)


func _army_of(player_id: int) -> ArmyState:
	return core.state.armies_of(player_id)[0]


## A reachable tile of [param army]'s world, the farthest in sorted order (repeatable).
func _some_target(army: ArmyState) -> Vector2i:
	var reach: Pathfinder.Reach = core.reach_of(army.id)
	var cells: Array[Vector2i] = []
	for place: Vector3i in reach.costs:
		if reach.can_reach(place) and place.z == army.pos.world:
			cells.append(Vector2i(place.x, place.y))
	cells.sort()
	return cells[cells.size() - 1]


func test_new_game_gives_each_player_an_army() -> void:
	assert_eq(core.state.contestants(), 2)
	assert_eq(core.state.players[2].faction_id, "empire", "and the Empire's seat (an NPC faction) after them")
	assert_eq(core.state.players[core.state.players.size() - 2].faction_id, "naga", "those who live in the sea last")
	assert_eq(core.state.players[core.state.players.size() - 1].faction_id, "deep_ones")
	for seat: PlayerState in core.state.players.slice(3, -2):
		assert_eq(seat.faction_id, "npc_senator", "then a seat for every NPC senator")
	assert_true(core.state.players[2].npc)
	for player: PlayerState in core.state.players:
		if player.npc:
			continue
		var army: ArmyState = _army_of(player.id)
		assert_true(TestFixtures.content().get_unit(army.commander().def_id).commander)
		assert_eq(army.ap, army.max_ap(TestFixtures.content()))


func test_move_spends_action_points() -> void:
	var army: ArmyState = _army_of(0)
	var target: Vector2i = _some_target(army)
	var cost: int = core.reach_of(army.id).cost_to(Vector3i(target.x, target.y, 0))
	var before: int = army.ap
	var result: CommandResult = core.submit(MoveCommand.create(0, army.id, WorldPos.at(0, target)))
	assert_true(result.ok, result.reason)
	assert_eq(army.pos.cell, target)
	assert_eq(army.ap, before - cost)
	assert_eq(result.events[0].type, GameEvent.ARMY_MOVED)
	assert_eq(core.command_log.size(), 1)


func test_move_out_of_turn_is_refused() -> void:
	var army: ArmyState = _army_of(1)
	var result: CommandResult = core.submit(MoveCommand.create(1, army.id, WorldPos.at(0, _some_target(army))))
	assert_false(result.ok)
	assert_eq(result.reason, "It is not your turn.")
	assert_eq(core.command_log.size(), 0, "refused commands are not logged")


func test_moving_someone_elses_army_is_refused() -> void:
	var enemy: ArmyState = _army_of(1)
	var result: CommandResult = core.submit(MoveCommand.create(0, enemy.id, WorldPos.at(0, enemy.pos.cell + Vector2i(1, 0))))
	assert_false(result.ok)


func test_move_beyond_action_points_is_refused() -> void:
	var army: ArmyState = _army_of(0)
	var far: Vector2i = _army_of(1).pos.cell
	var result: CommandResult = core.submit(MoveCommand.create(0, army.id, WorldPos.at(0, far)))
	assert_false(result.ok)


func test_enemy_tile_is_blocked() -> void:
	var army: ArmyState = _army_of(0)
	var enemy: ArmyState = _army_of(1)
	enemy.pos = WorldPos.at(0, army.pos.cell + Vector2i(1, 0))
	assert_false(core.reach_of(army.id).can_reach(Pathfinder.node(enemy.pos)))


func test_end_turn_passes_to_next_player_then_new_month() -> void:
	var army: ArmyState = _army_of(0)
	core.submit(MoveCommand.create(0, army.id, WorldPos.at(0, _some_target(army))))
	assert_true(core.submit(EndTurnCommand.create(0)).ok)
	assert_eq(core.state.current_player, 1)
	assert_eq(core.state.turn, 0, "the month ends only after the last player")
	var result: CommandResult = core.submit(EndTurnCommand.create(1))
	assert_eq(core.state.current_player, 0)
	assert_eq(core.state.turn, 1)
	assert_eq(army.ap, army.max_ap(TestFixtures.content()), "action points refresh each month")
	var types: PackedStringArray = PackedStringArray()
	for event: GameEvent in result.events:
		# Random events (and what they find), rumbling mountains, growing lairs, mercenary offers, the Empire's patrols and the ground the army walks to depend on the dice; the order of the rest does not.
		# So do the Empire's politics (taxes, favor, decrees: see test_imperium and test_senate).
		if event.type not in [GameEvent.WORLD_EVENT, GameEvent.MERCENARIES_OFFERED, GameEvent.ARMY_MOVED, GameEvent.ATTACK_ORDERED,
				GameEvent.TAX_PAID, GameEvent.TRIBUTE_PAID, GameEvent.FAVOR_CHANGED, GameEvent.DECREE_ISSUED, GameEvent.FEUD_STARTED,
				GameEvent.RELATION_CHANGED, GameEvent.ARMY_LENT, GameEvent.ITEM_FOUND, GameEvent.SITE_RUMBLES, GameEvent.ARMY_WORN, GameEvent.LAIR_GREW]:
			types.append(event.type)
	var expected: PackedStringArray = PackedStringArray([GameEvent.TURN_ENDED])
	for _seat: PlayerState in core.state.players:
		expected.append(GameEvent.INCOME)
	expected.append_array([GameEvent.CLOUDS_DRIFTED, GameEvent.MONTH_STARTED, GameEvent.PLAYER_TURN_STARTED])
	assert_eq(types, expected, "income for every seat (they all hold sites), the clouds drift, then the new month")


func test_ai_plays_and_ends_its_turn() -> void:
	core.state.players[1].is_ai = true
	core.submit(EndTurnCommand.create(0))
	ConquestBot.run_ai_turns(core)
	assert_eq(core.state.current_player, 0)
	assert_eq(core.state.turn, 1)


func test_all_ai_game_does_not_loop_forever() -> void:
	for player: PlayerState in core.state.players:
		player.is_ai = true
	ConquestBot.run_ai_turns(core)
	assert_eq(core.state.turn, 1, "one round, then it stops")
