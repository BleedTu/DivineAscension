extends GutTest
## The Phase 2 gate: armies cross worlds. Games are played on every world joined by gates; gates come in
## linked pairs; the pathfinder routes through them; an army can attack through a gate and fight on the far
## side; each world keeps its own rules every month.

const ARMY: Dictionary[String, int] = {"dawn_herald": 1, "dawn_spearman": 15}


## World 0 and world 1, both open ground, joined by a gate from (1, 0) on world 0 to (0, 0) on world 1.
func _two_worlds() -> GameCore:
	var core: GameCore = TestFixtures.arena_worlds([PackedStringArray(["pppp"]), PackedStringArray(["cccc"])] as Array[PackedStringArray])
	core.state.worlds[1].def_id = "underworld"
	TestFixtures.add_gate(core, WorldPos.at(0, Vector2i(1, 0)), WorldPos.at(1, Vector2i(0, 0)))
	return core


func _types(result: CommandResult) -> PackedStringArray:
	var types: PackedStringArray = PackedStringArray()
	for event: GameEvent in result.events:
		types.append(event.type)
	return types


func test_games_are_played_on_every_world_joined_by_gates() -> void:
	var core: GameCore = TestFixtures.new_core(3)
	var ids: PackedStringArray = PackedStringArray()
	for map: WorldMap in core.state.worlds:
		ids.append(map.def_id)
	assert_eq(ids, core.content.worlds_linked_from(core.setup.world_id))
	assert_gt(ids.size(), 1)
	for player: PlayerState in core.state.players:
		assert_eq(core.state.armies_of(player.id)[0].pos.world, 0, "players start on the first world")


func test_gates_come_in_linked_pairs_on_open_ground() -> void:
	for game_seed: int in [1, 2, 3, 4]:
		var core: GameCore = TestFixtures.new_core(game_seed)
		var expected: Dictionary[int, int] = {}
		for link_def: GateLinkDef in core.content.gate_links:
			for world_id: String in link_def.worlds:
				var index: int = core.state.world_index_of(world_id)
				expected[index] = expected.get(index, 0) + link_def.count
		var per_world: Dictionary[int, int] = {}
		for site_id: int in core.state.site_ids_sorted():
			var site: SiteState = core.state.sites[site_id]
			if site.link == null:
				continue
			per_world[site.pos.world] = (per_world[site.pos.world] if per_world.has(site.pos.world) else 0) + 1
			var other: SiteState = core.state.site_at(site.link)
			assert_not_null(other, "seed %d: a gate leads to a gate" % game_seed)
			assert_true(other.link.equals(site.pos), "seed %d: gates lead both ways" % game_seed)
			assert_ne(other.pos.world, site.pos.world)
			var terrain: TerrainDef = core.content.get_terrain(core.state.worlds[site.pos.world].terrain_at(site.pos.cell))
			assert_true(terrain.passable)
		assert_eq(per_world, expected, "seed %d" % game_seed)


func test_every_gate_can_be_walked_to_from_the_start() -> void:
	var core: GameCore = TestFixtures.new_core(6)
	var open: Array[int] = []
	for world_id: String in core.content.worlds_linked_from(core.setup.world_id, false):
		open.append(core.state.world_index_of(world_id))
	var army: ArmyState = core.state.armies_of(0)[0]
	var far: Pathfinder.Reach = Pathfinder.reachable(MovementRules.graph_of(core.content, core.state), Pathfinder.node(army.pos),
		100000, {})
	for site_id: int in core.state.site_ids_sorted():
		var site: SiteState = core.state.sites[site_id]
		if site.link != null and open.has(site.pos.world):
			assert_true(far.can_reach(Pathfinder.node(site.pos)), "gate at %s" % site.pos)
		elif site.link != null:
			assert_false(far.can_reach(Pathfinder.node(site.pos)), "%s at %s needs the ritual" % [site.def_id, site.pos])


func test_paths_run_through_gates() -> void:
	var core: GameCore = _two_worlds()
	var graph: Pathfinder.Graph = MovementRules.graph_of(core.content, core.state)
	var reach: Pathfinder.Reach = Pathfinder.reachable(graph, Vector3i(0, 0, 0), 10, {})
	assert_eq(reach.cost_to(Vector3i(1, 0, 0)), 1)
	assert_eq(reach.cost_to(Vector3i(0, 0, 1)), 1 + core.content.gate_cost, "stepping through costs gate_cost")
	assert_eq(reach.path_to(Vector3i(1, 0, 1)), [Vector3i(1, 0, 0), Vector3i(0, 0, 1), Vector3i(1, 0, 1)] as Array[Vector3i])


func test_army_moves_through_a_gate_to_another_world() -> void:
	var core: GameCore = _two_worlds()
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), ARMY)
	var result: CommandResult = core.submit(MoveCommand.create(0, army.id, WorldPos.at(1, Vector2i(0, 0))))
	assert_true(result.ok, result.reason)
	assert_true(army.pos.equals(WorldPos.at(1, Vector2i(0, 0))))
	assert_eq(army.ap, army.max_ap(core.content) - 1 - core.content.gate_cost)
	assert_has(_types(result), GameEvent.GATE_CROSSED)
	var moved: GameEvent = result.events[0]
	assert_eq(moved.type, GameEvent.ARMY_MOVED)
	assert_eq(DictRead.get_array(moved.data, "path"), [[1, 0, 0], [0, 0, 1]], "the path lists every step with its world")


func test_without_a_gate_other_worlds_cannot_be_reached() -> void:
	var core: GameCore = TestFixtures.arena_worlds([PackedStringArray(["pppp"]), PackedStringArray(["cccc"])] as Array[PackedStringArray])
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), ARMY)
	assert_false(core.submit(MoveCommand.create(0, army.id, WorldPos.at(1, Vector2i(0, 0)))).ok)
	assert_eq(army.pos.world, 0)


func test_a_guard_on_the_far_side_blocks_the_gate() -> void:
	var core: GameCore = _two_worlds()
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), ARMY)
	TestFixtures.add_army(core, GameState.NEUTRAL, Vector2i(0, 0), {"cave_crawler": 2}, 1)
	var reach: Pathfinder.Reach = core.reach_of(army.id)
	assert_false(reach.can_reach(Vector3i(1, 0, 1)), "no way past the guard")
	assert_true(reach.can_attack(Vector3i(0, 0, 1)), "the guard can be attacked through the gate")
	assert_eq(reach.attack_from[Vector3i(0, 0, 1)], Vector3i(1, 0, 0), "from the near end of the gate")


## The roadmap's Phase 2 gate: route through a gate and fight on the far side.
func test_armies_route_through_a_gate_and_fight_on_the_far_side() -> void:
	var core: GameCore = _two_worlds()
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), ARMY)
	var guard: ArmyState = TestFixtures.add_army(core, GameState.NEUTRAL, Vector2i(0, 0), {"cave_crawler": 2}, 1)
	var result: CommandResult = core.submit(MoveCommand.create(0, army.id, WorldPos.at(1, Vector2i(0, 0))))
	assert_true(result.ok, result.reason)
	var battle: GameEvent = null
	for event: GameEvent in result.events:
		if event.type == GameEvent.BATTLE:
			battle = event
	assert_not_null(battle)
	assert_eq(DictRead.get_int(DictRead.get_dict(battle.data, "pos"), "w"), 1, "the battle is on the far world")
	var field: Dictionary = DictRead.get_dict(battle.data, "field")
	assert_eq(DictRead.get_string(field, "terrain"), "cavern", "fought on the far side's terrain")
	assert_eq(DictRead.get_string(field, "layout"), "rift_stones", "among the gate's stones")
	assert_null(core.state.get_army(guard.id))
	assert_true(army.pos.equals(WorldPos.at(1, Vector2i(0, 0))), "the winner stands on the far side")
	assert_has(_types(result), GameEvent.GATE_CROSSED)
	assert_has(_types(result), GameEvent.WORLD_TAMED, "the far world had nothing else wild left")


func test_gates_cannot_be_captured() -> void:
	var core: GameCore = _two_worlds()
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), ARMY)
	var result: CommandResult = core.submit(MoveCommand.create(0, army.id, WorldPos.at(0, Vector2i(1, 0))))
	assert_true(result.ok, result.reason)
	assert_does_not_have(_types(result), GameEvent.SITE_CAPTURED)
	assert_eq(core.state.site_at(army.pos).owner, GameState.NOBODY)


func test_each_world_pays_by_its_own_rules() -> void:
	var core: GameCore = _two_worlds()
	TestFixtures.add_site(core, "mine", Vector2i(3, 0), 0, 0)
	TestFixtures.add_site(core, "mine", Vector2i(3, 0), 0, 1)
	var mine: SiteDef = core.content.get_site("mine")
	var underworld: WorldDef = core.content.get_world("underworld")
	var income: Dictionary[String, int] = Economy.income_of(core.content, core.state, 0)
	assert_eq(income["iron"], mine.income["iron"] + underworld.scale_income("iron", mine.income["iron"]))
	assert_eq(income["gold"], mine.income["gold"] + underworld.scale_income("gold", mine.income["gold"]))
	assert_gt(underworld.scale_income("iron", 100), 100, "the underworld is rich in iron")


func test_each_world_heals_by_its_own_rules() -> void:
	var core: GameCore = _two_worlds()
	var above: ArmyState = TestFixtures.add_army(core, 0, Vector2i(3, 0), {"brute": 1})
	var below: ArmyState = TestFixtures.add_army(core, 0, Vector2i(3, 0), {"brute": 1}, 1)
	above.units[0].hp = 1
	below.units[0].hp = 1
	Economy.heal_units(core.content, core.state)
	var full: int = core.content.get_unit("brute").hp
	assert_eq(above.units[0].hp, 1 + ceili(full * core.content.heal_percent / 100.0))
	assert_eq(below.units[0].hp, 1 + maxi(ceili(full * core.content.get_world("underworld").heal_percent / 100.0), 1))


func test_lairs_grow_faster_where_the_world_says_so() -> void:
	var core: GameCore = _two_worlds()
	var above: SiteState = TestFixtures.add_site(core, "crawler_nest", Vector2i(3, 0), GameState.NOBODY, 0)
	var below: SiteState = TestFixtures.add_site(core, "crawler_nest", Vector2i(3, 0), GameState.NOBODY, 1)
	var grown: Dictionary[int, int] = {}
	for _month: int in 6:
		for event: GameEvent in Independents.grow_lairs(core.content, core.state):
			var site_id: int = DictRead.get_int(event.data, "site")
			grown[site_id] = (grown[site_id] if grown.has(site_id) else 0) + 1
	assert_gt(grown[below.id], grown[above.id])


func test_gates_survive_saving() -> void:
	var core: GameCore = TestFixtures.new_core(4)
	var data: Dictionary = DictRead.parse_json(JSON.stringify(core.state.to_dict()))
	var loaded: GameState = GameState.from_dict(data)
	assert_eq(loaded.checksum(), core.state.checksum())
	var links: int = 0
	for site_id: int in loaded.site_ids_sorted():
		if loaded.sites[site_id].link != null:
			links += 1
	var expected: int = 0
	for link_def: GateLinkDef in core.content.gate_links:
		expected += link_def.count * 2
	assert_eq(links, expected)


func test_the_bot_crosses_into_the_underworld_and_fights_there() -> void:
	var db: ContentDB = TestFixtures.content()
	var core: GameCore = GameCore.new_game(db, GameSetup.create(2, db.world_order[0]).add_seat("Bot", db.faction_order[0], true))
	var won_below: bool = false
	while core.state.turn < 90 and not won_below:
		for event: GameEvent in ConquestBot.play_turn(core, 0):
			if event.type == GameEvent.BATTLE and DictRead.get_int(DictRead.get_dict(event.data, "pos"), "w") == 1:
				won_below = won_below or DictRead.get_int(event.data, "winner") == Battle.ATTACKER
	assert_true(won_below, "the bot won a battle on the second world within 90 months")
