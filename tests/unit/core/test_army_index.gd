extends GutTest
## The lists of who stands where, whose each army is and who attacks: only armies that changed are filed anew, and the lists stay the same as if
## all were counted again. And a way found with only one goal in mind is the same as the one of a whole search.

var core: GameCore


func before_each() -> void:
	core = TestFixtures.arena(PackedStringArray(["pppppppp", "pppppppp", "pppppppp", "pppppppp", "pppppppp", "pppppppp"]))
	core.state.armies.clear()


func _cell(rng: GameRng) -> WorldPos:
	return WorldPos.at(0, Vector2i(rng.range_int(0, 7), rng.range_int(0, 5)))


func _ids(armies: Array[ArmyState]) -> Array[int]:
	var ids: Array[int] = []
	for army: ArmyState in armies:
		ids.append(army.id)
	return ids


## What a full count finds: those of the armies in id order that [param fits].
func _counted(fits: Callable) -> Array[int]:
	var ids: Array[int] = []
	for army_id: int in core.state.armies:
		if fits.call(core.state.armies[army_id]):
			ids.append(army_id)
	ids.sort()
	return ids


func _wrong() -> String:
	var state: GameState = core.state
	if state.army_ids_sorted() != _counted(func(_army: ArmyState) -> bool: return true):
		return "ids"
	for owner_id: int in [-1, 0, 1] as Array[int]:
		if _ids(state.armies_of(owner_id, true)) != _counted(func(army: ArmyState) -> bool: return army.owner == owner_id):
			return "owner %d" % owner_id
	if _ids(state.attacking_armies()) != _counted(func(army: ArmyState) -> bool: return army.attack_target != null):
		return "attacking"
	if _ids(state.roaming_armies()) != _counted(func(army: ArmyState) -> bool: return army.owner == GameState.NEUTRAL and army.band != null):
		return "roaming"
	if _ids(state.owned_armies()) != _counted(func(army: ArmyState) -> bool: return army.owner >= 0):
		return "owned"
	if _ids(state.all_armies()) != state.army_ids_sorted():
		return "all"
	if _ids(state.armies_on(0)) != _counted(func(army: ArmyState) -> bool: return army.pos.world == 0):
		return "world"
	for y: int in 6:
		for x: int in 8:
			var at: WorldPos = WorldPos.at(0, Vector2i(x, y))
			if _ids(state.armies_at(at)) != _counted(func(army: ArmyState) -> bool: return army.pos.equals(at)):
				return "tile %d, %d" % [x, y]
	return ""


func test_the_lists_stay_right_whatever_happens() -> void:
	var rng: GameRng = GameRng.from_seed(8)
	var state: GameState = core.state
	var stranger: ArmyState = ArmyState.new()
	for step: int in 3000:
		# Several things at once now and then, before anybody asks.
		for _change: int in rng.range_int(1, 4):
			var ids: Array[int] = []
			ids.assign(state.armies.keys())
			var army: ArmyState = state.armies[ids[rng.range_int(0, ids.size() - 1)]] if not ids.is_empty() else null
			var what: int = rng.range_int(0, 13)
			if army == null or (what == 0 and ids.size() < 25):
				TestFixtures.add_army(core, rng.range_int(-1, 1), _cell(rng).cell, {"militia": 1})
			elif what == 1:
				state.remove_army(army.id)
			elif what == 2:
				army.owner = rng.range_int(-1, 1)
			elif what == 3:
				army.attack_target = _cell(rng) if army.attack_target == null else null
			elif what >= 12:
				army.band = BandState.create("bandits", -1, BandState.RAID) if army.band == null else null
			elif what == 4:
				# Somebody of another game, or one that is not in it yet.
				stranger.pos = _cell(rng)
			elif what == 5 and rng.range_int(1, 20) == 1:
				state.armies.erase(army.id)
				ArmyState.moves += 1
			else:
				army.pos = _cell(rng)
		var wrong: String = _wrong()
		if not wrong.is_empty():
			fail_test("step %d: %s" % [step, wrong])
			return
	pass_test("3000 steps")


func test_a_new_army_that_was_asked_about_too_early_is_found() -> void:
	var army: ArmyState = ArmyState.new()
	army.id = core.state.new_id()
	army.owner = 1
	army.pos = WorldPos.at(0, Vector2i(2, 2))
	assert_eq(core.state.armies_at(army.pos).size(), 0, "not in the game yet")
	core.state.armies[army.id] = army
	assert_eq(core.state.armies_at(army.pos), [army] as Array[ArmyState])


func test_a_search_for_one_goal_finds_the_same_way() -> void:
	var game: GameCore = TestFixtures.new_core(6)
	var graph: Pathfinder.Graph = MovementRules.graph_of(game.content, game.state)
	var rng: GameRng = GameRng.from_seed(3)
	var map: WorldMap = game.state.worlds[0]
	var ways: int = 0
	for _try: int in 60:
		var from: Vector3i = Vector3i(rng.range_int(0, map.width - 1), rng.range_int(0, map.height - 1), 0)
		var to: Vector3i = Vector3i(rng.range_int(0, map.width - 1), rng.range_int(0, map.height - 1), 0)
		var whole: Pathfinder.Reach = Pathfinder.reachable(graph, from, 1 << 20, {})
		var quick: Pathfinder.Reach = Pathfinder.reachable(graph, from, 1 << 20, {}, to)
		assert_eq(quick.can_reach(to), whole.can_reach(to))
		assert_eq(quick.path_to(to), whole.path_to(to))
		ways += 1 if whole.can_reach(to) else 0
	assert_gt(ways, 10)


## Armies made for a moment only (a garrison) and those the lists saw before they joined the game.
func test_armies_seen_before_they_join_the_game_are_filed_when_they_do() -> void:
	var state: GameState = core.state
	var late: Array[ArmyState] = []
	for index: int in 5:
		var army: ArmyState = ArmyState.new()
		army.id = state.new_id()
		army.owner = -1
		army.pos = WorldPos.at(0, Vector2i(index, 1))
		late.append(army)
		assert_eq(state.armies_of(-1, true).size(), 0, "not in the game yet")
	for army: ArmyState in late:
		state.armies[army.id] = army
		assert_eq(_wrong(), "")
	for _index: int in GameState.WAITING_MOST * 2:
		var guard: ArmyState = ArmyState.new()
		guard.id = -7
		guard.pos = WorldPos.at(0, Vector2i(2, 2))
		assert_eq(state.armies_at(guard.pos).size(), 0)
	late[0].pos = WorldPos.at(0, Vector2i(6, 4))
	state.remove_army(late[1].id)
	assert_eq(_wrong(), "")


## Worlds no gate leads to are left out of a search, and the ways are the same.
func test_a_search_leaves_out_worlds_it_cannot_get_to() -> void:
	var game: GameCore = TestFixtures.new_core(6)
	var graph: Pathfinder.Graph = MovementRules.graph_of(game.content, game.state)
	var here: Pathfinder.Graph = Pathfinder.Graph.new()
	here.content = game.content
	here.worlds = game.state.worlds
	here.costs = graph.costs
	var start: Vector3i = Pathfinder.node(game.state.sites_on(1)[0].pos)
	var alone: Pathfinder.Reach = Pathfinder.reachable(here, start, 1 << 20, {})
	assert_false(alone.can_reach(Vector3i(1, 1, 0)))
	var tiles: int = 0
	for node: Vector3i in alone.costs:
		assert_eq(node.z, 1)
		tiles += 1
	assert_gt(tiles, 10)
	var joined: Pathfinder.Reach = Pathfinder.reachable(graph, start, 1 << 20, {})
	assert_gte(joined.costs.size(), tiles, "with gates it gets at least as far")
