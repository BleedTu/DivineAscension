extends GutTest
## The Cloud Realm: made above the mortal world and as big as it, islands of lasting cloud where the cloud folk
## build, clouds that drift every month carrying armies, and Skyreach Peak, one tile in both worlds.


func _cloud_index(core: GameCore) -> int:
	return core.state.world_index_of("cloud_realm")


## A game whose world 0 is a small cloud world of open sky, with lasting cloud on [param lasting] and one
## drifting cloud on [param cloud] heading [param heading].
func _sky(lasting: Array[Vector2i], cloud: Array[Vector2i], heading: Vector2i) -> GameCore:
	var core: GameCore = TestFixtures.arena(["p"])
	var map: WorldMap = WorldMap.create("cloud_realm", 8, 6, "open_air")
	for cell: Vector2i in lasting:
		map.set_terrain(cell, "cloudbank")
	var drift: WorldMap.Drift = WorldMap.Drift.new()
	drift.cells = cloud
	drift.heading = heading
	map.drifts.append(drift)
	CloudDrift.repaint(map, core.content.get_world("cloud_realm"))
	core.state.worlds[0] = map
	core.state.rng = _steady_rng(4)
	return core


## A random stream whose first [param draws] rolls keep a cloud's wind as it is (none under the turn chance),
## so the drift tests do not depend on where the game's own stream stands.
func _steady_rng(draws: int) -> GameRng:
	for game_seed: int in range(1, 10000):
		var probe: GameRng = GameRng.from_seed(game_seed)
		var steady: bool = true
		for _draw: int in draws:
			steady = steady and probe.range_int(1, 100) > CloudDrift.TURN_CHANCE
		if steady:
			return GameRng.from_seed(game_seed)
	return GameRng.from_seed(1)


func test_the_cloud_realm_lies_over_the_mortal_world_with_islands_and_drifting_clouds() -> void:
	var core: GameCore = TestFixtures.new_core(7)
	var index: int = _cloud_index(core)
	assert_gt(index, 0, "made with the mortal world")
	var sky: WorldMap = core.state.worlds[index]
	var ground: WorldMap = core.state.worlds[0]
	assert_eq(Vector2i(sky.width, sky.height), Vector2i(ground.width, ground.height), "tile over tile")
	var counts: Dictionary[String, int] = {"open_air": 0, "cloudbank": 0, "drifting_cloud": 0}
	for y: int in sky.height:
		for x: int in sky.width:
			counts[sky.terrain_at(Vector2i(x, y))] += 1
	assert_gt(counts["open_air"], sky.width * sky.height * 0.7, "mostly open sky")
	assert_gt(counts["cloudbank"], 40, "islands of lasting cloud")
	assert_gt(sky.drifts.size(), 5, "and drifting clouds")
	for drift: WorldMap.Drift in sky.drifts:
		for cell: Vector2i in drift.cells:
			assert_true(sky.terrain_at(cell) in ["drifting_cloud", "cloudbank"])
	for site: SiteState in core.state.sites.values():
		if site.pos.world == index:
			assert_eq(sky.terrain_at(site.pos.cell), "cloudbank", "%s stands on lasting cloud" % site.def_id)


func test_skyreach_peak_is_one_mountain_reaching_into_the_clouds() -> void:
	for game_seed: int in [1, 2, 3, 7]:
		var core: GameCore = TestFixtures.new_core(game_seed)
		var index: int = _cloud_index(core)
		var ends: Array[SiteState] = []
		for site: SiteState in core.state.sites.values():
			if site.def_id == "skyreach_peak":
				ends.append(site)
		assert_eq(ends.size(), 2, "seed %d: one peak, seen from both worlds" % game_seed)
		if ends.size() != 2:
			continue
		var low: SiteState = ends[0] if ends[0].pos.world == 0 else ends[1]
		var high: SiteState = ends[1] if low == ends[0] else ends[0]
		assert_eq(high.pos.world, index)
		assert_eq(low.pos.cell, high.pos.cell, "straight above")
		assert_eq(core.state.worlds[0].terrain_at(low.pos.cell), "mountains")
		assert_eq(core.state.worlds[index].terrain_at(high.pos.cell), "cloudbank")
		assert_true(low.link.equals(high.pos) and high.link.equals(low.pos), "the way leads up and down")
		assert_false(core.state.armies_at(high.pos).is_empty(), "the summit is guarded")


func test_a_drifting_cloud_carries_the_army_on_it_and_leaves_lasting_cloud_alone() -> void:
	var core: GameCore = _sky([Vector2i(4, 2)], [Vector2i(2, 2), Vector2i(3, 2)], Vector2i.RIGHT)
	var rider: ArmyState = TestFixtures.add_army(core, 0, Vector2i(3, 2), {"militia": 2})
	var settled: ArmyState = TestFixtures.add_army(core, 0, Vector2i(4, 2), {"militia": 2})
	var events: Array[GameEvent] = CloudDrift.drift(core.content, core.state)
	var map: WorldMap = core.state.worlds[0]
	var speed: int = core.content.get_world("cloud_realm").clouds.speed
	assert_eq(speed, 2, "the Cloud Realm's clouds move two tiles a month")
	assert_eq(map.drifts[0].cells, [Vector2i(4, 2), Vector2i(5, 2)] as Array[Vector2i])
	assert_eq(rider.pos.cell, Vector2i(4, 2), "carried onto the lasting cloud, and set down there")
	assert_eq(settled.pos.cell, Vector2i(4, 2), "an army on lasting cloud stays")
	assert_eq(map.terrain_at(Vector2i(2, 2)), "open_air", "the sky opens where the cloud was")
	assert_eq(map.terrain_at(Vector2i(3, 2)), "open_air")
	assert_eq(map.terrain_at(Vector2i(5, 2)), "drifting_cloud")
	assert_eq(map.terrain_at(Vector2i(4, 2)), "cloudbank", "lasting cloud is never moved")
	assert_eq(events[events.size() - 1].type, GameEvent.CLOUDS_DRIFTED)
	assert_eq(events[0].type, GameEvent.ARMY_MOVED)
	CloudDrift.drift(core.content, core.state)
	assert_eq(rider.pos.cell, Vector2i(4, 2), "once set down on lasting cloud, it stays")


func test_a_cloud_turns_at_the_edge_and_holds_still_rather_than_carry_an_army_onto_a_rival() -> void:
	var core: GameCore = _sky([], [Vector2i(6, 1), Vector2i(7, 1)], Vector2i.RIGHT)
	for _month: int in 5:
		CloudDrift.drift(core.content, core.state)
		for cell: Vector2i in core.state.worlds[0].drifts[0].cells:
			assert_true(core.state.worlds[0].in_bounds(cell), "never leaves the map")
	var blocked: GameCore = _sky([Vector2i(4, 3)], [Vector2i(3, 3)], Vector2i.RIGHT)
	var rider: ArmyState = TestFixtures.add_army(blocked, 0, Vector2i(3, 3), {"militia": 2})
	TestFixtures.add_army(blocked, 1, Vector2i(4, 3), {"militia": 2})
	CloudDrift.drift(blocked.content, blocked.state)
	assert_eq(blocked.state.worlds[0].drifts[0].cells, [Vector2i(3, 3)] as Array[Vector2i], "held for the month")
	assert_eq(rider.pos.cell, Vector2i(3, 3))


func test_clouds_drift_at_the_end_of_the_month_and_are_saved() -> void:
	var core: GameCore = TestFixtures.new_core(7)
	var sky: WorldMap = core.state.worlds[_cloud_index(core)]
	var before: Array[Vector2i] = sky.drifts[0].cells.duplicate()
	for _player: int in core.state.players.size():
		assert_true(core.submit(EndTurnCommand.create(core.state.current().id)).ok)
	assert_ne(sky.drifts[0].cells, before, "the wind moved it")
	var saved: WorldMap = WorldMap.from_dict(sky.to_dict())
	assert_eq(saved.drifts.size(), sky.drifts.size())
	assert_eq(saved.drifts[0].cells, sky.drifts[0].cells)
	assert_eq(saved.drifts[0].heading, sky.drifts[0].heading)
	assert_false(core.state.worlds[0].to_dict().has("drifts"), "worlds without clouds save as before")
