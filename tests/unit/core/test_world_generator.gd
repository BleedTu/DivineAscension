extends GutTest
## Map generation is repeatable from its seed and gives every player a fair, connected start.


func _generate(game_seed: int, starts: int = 2) -> WorldGenerator.Result:
	var db: ContentDB = TestFixtures.content()
	return WorldGenerator.generate(db, db.get_world(db.world_order[0]), GameRng.from_seed(game_seed), starts)


func test_same_seed_gives_same_map() -> void:
	var a: WorldGenerator.Result = _generate(42)
	var b: WorldGenerator.Result = _generate(42)
	assert_eq(a.map.to_dict(), b.map.to_dict())
	assert_eq(a.starts, b.starts)


func test_different_seeds_give_different_maps() -> void:
	assert_ne(_generate(1).map.to_dict(), _generate(2).map.to_dict())


func test_map_has_the_defined_size_and_valid_tiles() -> void:
	var db: ContentDB = TestFixtures.content()
	var def: WorldDef = db.get_world(db.world_order[0])
	var map: WorldMap = _generate(7).map
	assert_eq(Vector2i(map.width, map.height), Vector2i(def.width, def.height))
	assert_true(map.is_valid())
	for terrain_id: String in map.palette:
		assert_not_null(db.get_terrain(terrain_id), terrain_id)


func test_starts_are_distinct_on_start_terrain_and_connected() -> void:
	var db: ContentDB = TestFixtures.content()
	for game_seed: int in [3, 11, 99, 1234, 5555]:
		var result: WorldGenerator.Result = _generate(game_seed, 3)
		assert_eq(result.starts.size(), 3)
		assert_ne(result.starts[0], result.starts[1])
		for start: Vector2i in result.starts:
			assert_eq(result.map.terrain_at(start), db.get_world(db.world_order[0]).start_terrain)
		var reach: Pathfinder.Reach = Pathfinder.reachable(db, result.map, 0, result.starts[0], 100000, {})
		for start: Vector2i in result.starts.slice(1):
			assert_true(reach.can_reach(start), "seed %d: start %s not reachable" % [game_seed, start])


func test_starts_are_spread_apart() -> void:
	var result: WorldGenerator.Result = _generate(8)
	var gap: Vector2i = (result.starts[0] - result.starts[1]).abs()
	assert_gt(maxi(gap.x, gap.y), 8, "starts too close: %s" % [result.starts])
