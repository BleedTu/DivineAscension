extends GutTest
## Islands in the ocean around the land ([IslandsDef], [IslandMaker]).

var content: ContentDB
var _worlds: Dictionary[String, WorldGenerator.Result] = {}


func before_all() -> void:
	content = TestFixtures.content()


func _world(side: int, game_seed: int, type_id: String = "", regions: bool = true) -> WorldGenerator.Result:
	var key: String = "%d %d %s %s" % [side, game_seed, type_id, regions]
	if not _worlds.has(key):
		_worlds[key] = WorldGenerator.generate(content, content.get_world("mortal_realm"), GameRng.from_seed(game_seed), 2, side, regions, null,
			content.get_world_type(type_id))
	return _worlds[key]


func _game(side: int, game_seed: int) -> GameCore:
	var setup: GameSetup = GameSetup.create(game_seed, content.world_order[0])
	setup.map_size = side
	setup.regions = true
	setup.add_seat("A", "dawn_covenant", false).add_seat("B", "dusk_conclave", false)
	return GameCore.new_game(content, setup)


func _count(result: WorldGenerator.Result, kind: String) -> int:
	return result.islands.filter(func(island: IslandMaker.Island) -> bool: return island.kind == kind).size()


func test_a_big_world_has_four_to_nine() -> void:
	assert_between(_world(256, 7).islands.size(), 4, 9)
	assert_between(_world(256, 3, "great_ocean").islands.size(), 7, 10, "more in the Great Ocean")
	for result: WorldGenerator.Result in [_world(256, 7), _world(256, 3, "great_ocean")] as Array[WorldGenerator.Result]:
		assert_between(_count(result, "trade"), 1, 2)
		assert_gte(_count(result, "pirates"), 1)
		assert_gte(_count(result, "abandoned"), 1)


func test_small_worlds_have_fewer_and_those_without_regions_none() -> void:
	for game_seed: int in [2, 7]:
		assert_between(_world(64, game_seed).islands.size(), 1, 5)
	assert_eq(_world(64, 7, "", false).islands.size(), 0, "nobody could reach them: docks come with the regions")


func test_the_same_seed_makes_the_same_islands() -> void:
	var again: WorldGenerator.Result = WorldGenerator.generate(content, content.get_world("mortal_realm"), GameRng.from_seed(7), 2, 64, true, null,
		content.get_world_type(""))
	assert_true(again.map.tiles == _world(64, 7).map.tiles)
	assert_eq(again.islands.map(func(island: IslandMaker.Island) -> Vector2i: return island.middle),
		_world(64, 7).islands.map(func(island: IslandMaker.Island) -> Vector2i: return island.middle))


func test_deep_sea_lies_all_around_them() -> void:
	for result: WorldGenerator.Result in [_world(64, 7), _world(128, 4, "broken_coast"), _world(256, 7)] as Array[WorldGenerator.Result]:
		var map: WorldMap = result.map
		for island: IslandMaker.Island in result.islands:
			assert_gte(island.tiles.size(), IslandMaker.LEAST_LAND)
			var seen: Dictionary[Vector2i, bool] = {island.tiles[0]: true}
			var line: Array[Vector2i] = [island.tiles[0]]
			var land: int = 0
			while not line.is_empty():
				var here: Vector2i = line.pop_back()
				land += 1 if content.get_terrain(map.terrain_at(here)).water.is_empty() else 0
				for step: Vector2i in Pathfinder.STRAIGHT:
					var next: Vector2i = here + step
					if map.in_bounds(next) and not seen.has(next) and map.terrain_at(next) != "deep_sea":
						seen[next] = true
						line.append(next)
			assert_eq(land, island.tiles.size(), "a %s island reaches nothing but its own shallows" % island.kind)


func test_nobody_starts_there() -> void:
	for result: WorldGenerator.Result in [_world(64, 7), _world(64, 2), _world(256, 7)] as Array[WorldGenerator.Result]:
		for island: IslandMaker.Island in result.islands:
			for start: Vector2i in result.starts:
				assert_false(island.tiles.has(start))


func test_ports_lie_at_the_water_and_every_island_has_something() -> void:
	for result: WorldGenerator.Result in [_world(64, 7), _world(256, 7)] as Array[WorldGenerator.Result]:
		for island: IslandMaker.Island in result.islands:
			var here: Array[WorldGenerator.Placement] = result.placements.filter(func(one: WorldGenerator.Placement) -> bool: return island.tiles.has(one.cell))
			assert_gt(here.size(), 0, "%s island" % island.kind)
			for one: WorldGenerator.Placement in here:
				if content.get_site(one.site).ships != null:
					assert_true(Pathfinder.STRAIGHT.any(func(step: Vector2i) -> bool:
						return not content.get_terrain(result.map.terrain_at(one.cell + step)).water.is_empty()), one.site)


func test_each_is_a_region_of_its_own() -> void:
	for side: int in [64, 128]:
		var core: GameCore = _game(side, 7)
		var regions: RegionMap = core.state.worlds[0].regions
		var made: WorldGenerator.Result = _world(side, 7)
		assert_eq(core.state.worlds[0].tiles.size(), made.map.tiles.size())
		for island: IslandMaker.Island in made.islands:
			var number: int = regions.region_at(island.middle)
			assert_true(island.tiles.all(func(cell: Vector2i) -> bool: return regions.region_at(cell) == number), "one region")
			assert_eq(regions.list[number].land, island.tiles.size(), "and nothing else in it")
			assert_false(regions.list[number].ocean)


func test_who_lives_there() -> void:
	var core: GameCore = _game(64, 7)
	var guarded: Dictionary[String, bool] = {}
	for site: SiteState in core.state.sites_on(0):
		for army: ArmyState in core.state.armies_at(site.pos):
			if site.def_id == "pirate_port":
				guarded["pirates"] = army.count_of("pirate") >= 6
			elif site.def_id == "free_port":
				guarded["militia"] = army.count_of("militia") >= 8
				assert_lt(army.size(), 20, "only a small militia")
	assert_eq(guarded, {"pirates": true, "militia": true} as Dictionary[String, bool])


func test_ruins_are_emptied_by_whoever_comes_first() -> void:
	var core: GameCore = TestFixtures.arena(PackedStringArray(["ppp"]))
	TestFixtures.add_site(core, "old_ruins", Vector2i(1, 0))
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), {"dawn_herald": 1})
	var gold: int = core.state.players[0].resources["gold"]
	assert_true(core.submit(MoveCommand.create(0, army.id, WorldPos.at(0, Vector2i(1, 0)))).ok)
	assert_between(core.state.players[0].resources["gold"] - gold, 30, 100)
	assert_eq(core.state.site_at(WorldPos.at(0, Vector2i(1, 0))).def_id, "ruins")
