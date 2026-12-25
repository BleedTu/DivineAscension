extends GutTest
## The kinds of world a new game can be played on ([WorldTypeDef], [LandShape]).

var content: ContentDB


func before_all() -> void:
	content = TestFixtures.content()


func _land(type_id: String, game_seed: int, side: int = 64) -> WorldGenerator.Result:
	return WorldGenerator.generate(content, content.get_world("mortal_realm"), GameRng.from_seed(game_seed), 2, side, false, null, content.get_world_type(type_id))


func _is_sea(map: WorldMap, cell: Vector2i) -> bool:
	return ["sea", "deep_sea", "fjord", "ford"].has(map.terrain_at(cell))


## Every tile joined to [param from] over tiles that are sea, or that are not.
func _joined(map: WorldMap, from: Vector2i, sea: bool) -> Dictionary[Vector2i, bool]:
	var found: Dictionary[Vector2i, bool] = {from: true}
	var line: Array[Vector2i] = [from]
	while not line.is_empty():
		var here: Vector2i = line.pop_back()
		for step: Vector2i in Pathfinder.STRAIGHT:
			var next: Vector2i = here + step
			if map.in_bounds(next) and not found.has(next) and _is_sea(map, next) == sea:
				found[next] = true
				line.append(next)
	return found


func test_the_kinds_on_offer() -> void:
	assert_eq(content.world_type_order, PackedStringArray(["continent", "great_ocean", "inland_sea", "broken_coast", "two_lands", "highlands"]))
	assert_eq(content.get_world_type("").id, "continent", "the usual world is the default")
	assert_null(content.get_world_type("flat"))
	for type_id: String in content.world_type_order:
		assert_false(content.world_types[type_id].description.is_empty(), type_id)


func test_the_default_is_the_world_as_it_always_was() -> void:
	var plain: WorldGenerator.Result = WorldGenerator.generate(content, content.get_world("mortal_realm"), GameRng.from_seed(5), 2, 64)
	assert_eq(_land("continent", 5).map.tiles, plain.map.tiles)
	assert_eq(_land("continent", 5).starts, plain.starts)


func test_every_kind_gives_a_playable_land() -> void:
	for type_id: String in content.world_type_order:
		for game_seed: int in [1, 2, 3]:
			var made: WorldGenerator.Result = _land(type_id, game_seed)
			var what: String = "%s, seed %d" % [type_id, game_seed]
			assert_gte(made.land.size(), int(0.35 * 64 * 64), what)
			assert_eq(made.starts.size(), 2, what)
			assert_true(made.land.has(made.starts[0]) and made.land.has(made.starts[1]) and made.starts[0] != made.starts[1], what)
			assert_gt(made.placements.size(), 80, what)
			assert_eq(_land(type_id, game_seed).map.tiles, made.map.tiles, "the same seed, the same land: " + what)


func test_the_great_ocean_leaves_a_fifth_less_land() -> void:
	var usual: int = 0
	var less: int = 0
	for game_seed: int in 4:
		for cell: int in 128 * 128:
			var at: Vector2i = Vector2i(cell % 128, floori(cell / 128.0))
			usual += 0 if _is_sea(_kept("continent", game_seed), at) else 1
			less += 0 if _is_sea(_kept("great_ocean", game_seed), at) else 1
	assert_between(less / float(usual), 0.76, 0.84)


## A map of 128 x 128 tiles, made once.
var _maps: Dictionary[String, WorldMap] = {}


func _kept(type_id: String, game_seed: int) -> WorldMap:
	var key: String = "%s %d" % [type_id, game_seed]
	if not _maps.has(key):
		_maps[key] = _land(type_id, game_seed, 128).map
	return _maps[key]


func test_armies_wade_through_two_of_the_inland_seas_three_channels() -> void:
	for game_seed: int in 6:
		var made: WorldGenerator.Result = _land("inland_sea", game_seed, 128)
		var what: String = "seed %d" % game_seed
		# The fords, each a few tiles that hang together.
		var left: Dictionary[Vector2i, bool] = {}
		for y: int in 128:
			for x: int in 128:
				if made.map.terrain_at(Vector2i(x, y)) == "ford":
					left[Vector2i(x, y)] = true
		var fords: int = 0
		while not left.is_empty():
			fords += 1
			var line: Array[Vector2i] = [left.keys()[0]]
			while not line.is_empty():
				var here: Vector2i = line.pop_back()
				left.erase(here)
				for step: Vector2i in Pathfinder.STRAIGHT:
					if left.has(here + step):
						line.append(here + step)
		assert_between(fords, 2, 3, what)
		# Without them the land falls into pieces; with them it hangs together.
		var land: int = 0
		for tile: int in 128 * 128:
			land += 0 if _is_sea(made.map, Vector2i(tile % 128, floori(tile / 128.0))) else 1
		assert_gt(made.land.size(), roundi(land * 0.9), "the land is joined, " + what)
		var dry: int = _joined(made.map, made.starts[0], false).size()
		assert_lt(dry, roundi(land * 0.9), "only by the fords, " + what)


func test_more_than_one_channel_needs_a_ford() -> void:
	var errors: PackedStringArray = PackedStringArray()
	WorldTypeDef.from_dict({"id": "x", "description": "x", "inland_sea": {"size": [0.1, 0.2], "channels": 3}}, errors)
	assert_eq(errors.size(), 1)


func test_the_inland_sea_reaches_the_ocean() -> void:
	for game_seed: int in 6:
		var map: WorldMap = _land("inland_sea", game_seed, 128).map
		var ocean: Dictionary[Vector2i, bool] = _joined(map, Vector2i.ZERO, true)
		var inside: int = 0
		for y: int in range(50, 78):
			for x: int in range(50, 78):
				inside += 1 if ocean.has(Vector2i(x, y)) else 0
		assert_gt(inside, 400, "a wide sea in the middle that the ocean flows into, seed %d" % game_seed)


func test_the_two_lands_have_one_bridge() -> void:
	var type: WorldTypeDef = content.get_world_type("two_lands")
	for game_seed: int in 4:
		var made: WorldGenerator.Result = _land("two_lands", game_seed, 128)
		var west: int = 0
		var east: int = 0
		for cell: Vector2i in made.land:
			west += 1 if cell.x < 40 else 0
			east += 1 if cell.x > 88 else 0
		assert_gt(mini(west, east), 1500, "both lands can be walked to, seed %d" % game_seed)
		# The bridge is the only narrow place: almost every row in between crosses the strait.
		var dry: int = 0
		for y: int in range(16, 112):
			var water: int = 0
			for x: int in range(36, 92):
				water += 1 if _is_sea(made.map, Vector2i(x, y)) else 0
			dry += 1 if water < 6 else 0
		assert_lt(dry, type.bridge * 3, "seed %d" % game_seed)


func test_arms_of_the_sea_and_mountains() -> void:
	var coast: Dictionary[String, int] = {}
	var high: Dictionary[String, int] = {}
	for type_id: String in ["continent", "broken_coast", "highlands"]:
		var map: WorldMap = _land(type_id, 9, 128).map
		coast[type_id] = 0
		high[type_id] = 0
		for y: int in range(1, 127):
			for x: int in range(1, 127):
				var cell: Vector2i = Vector2i(x, y)
				if not _is_sea(map, cell) and Pathfinder.STRAIGHT.any(func(step: Vector2i) -> bool: return _is_sea(map, cell + step)):
					coast[type_id] += 1
				if ["hills", "stone", "mountains", "glacier", "canyon_wall"].has(map.terrain_at(cell)):
					high[type_id] += 1
	assert_gt(coast["broken_coast"], roundi(coast["continent"] * 1.15), "a longer coast")
	assert_gt(high["highlands"], high["continent"] * 2, "far more high ground")


func test_the_kind_is_chosen_for_a_game_and_saved() -> void:
	var setup: GameSetup = GameSetup.create(3, content.world_order[0])
	setup.map_size = 64
	setup.add_seat("A", content.faction_order[0], true)
	setup.add_seat("B", content.faction_order[1], true)
	setup.world_type = "flat"
	assert_eq(setup.validate(content).size(), 1, "no such world")
	setup.world_type = "inland_sea"
	assert_eq(GameSetup.from_dict(setup.to_dict()).world_type, "inland_sea")
	var game: GameCore = GameCore.new_game(content, setup)
	assert_eq(game.state.worlds[0].tiles, WorldGenerator.generate(content, content.get_world("mortal_realm"), GameRng.from_seed(3), 2, 64, false, null,
		content.get_world_type("inland_sea")).map.tiles)
	var sunken: WorldMap = game.state.worlds[game.state.world_index_of("underwater")]
	assert_ne(sunken.terrain_at(Vector2i(32, 32)), "sea_rock", "and there is a world beneath the inland sea")


func test_a_kind_without_a_description_is_an_error() -> void:
	var errors: PackedStringArray = PackedStringArray()
	WorldTypeDef.from_dict({"id": "x"}, errors)
	assert_eq(errors.size(), 1)
