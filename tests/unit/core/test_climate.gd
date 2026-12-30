extends GutTest
## The Mortal Realm's climate: cold in the north in every world, hot in the south with more left to chance, and
## the biomes with their sites on a map of the ordinary size.

const SEEDS: Array[int] = [1, 2, 3]
const FROST: PackedStringArray = ["tundra", "snow_pine", "glacier"]
const EMBER: PackedStringArray = ["badlands", "ash_flat", "canyon_wall"]
const WEALD: PackedStringArray = ["weald", "weald_clearing"]

static var _made: Dictionary[int, WorldGenerator.Result] = {}


func _world() -> WorldDef:
	return TestFixtures.content().get_world("mortal_realm")


func _map(game_seed: int) -> WorldGenerator.Result:
	if not _made.has(game_seed):
		_made[game_seed] = WorldGenerator.generate(TestFixtures.content(), _world(), GameRng.from_seed(game_seed), 2, 128, true)
	return _made[game_seed]


## The tiles of [param kinds] on rows [param from] to [param to] (shares of the map's height), and all land there.
func _count(map: WorldMap, kinds: PackedStringArray, from: float, to: float) -> Vector2i:
	var found: Vector2i = Vector2i.ZERO
	for y: int in range(floori(map.height * from), floori(map.height * to)):
		for x: int in map.width:
			var terrain_id: String = map.terrain_at(Vector2i(x, y))
			if terrain_id in ["sea", "deep_sea", "fjord"]:
				continue
			found += Vector2i(1 if kinds.has(terrain_id) else 0, 1)
	return found


func test_chance_moves_the_heat_more_in_the_south() -> void:
	var climate: ClimateDef = _world().climate
	assert_gt(climate.heat_at(1.0, 0.5) - climate.heat_at(1.0, -0.5), (climate.heat_at(0.0, 0.5) - climate.heat_at(0.0, -0.5)) * 2.0)
	assert_lt(climate.heat_at(0.0, 1.0), climate.biomes[0].hottest, "the northern edge is always cold")


func test_the_north_is_frozen_and_the_south_partly_burnt() -> void:
	for game_seed: int in SEEDS:
		var map: WorldMap = _map(game_seed).map
		var north: Vector2i = _count(map, FROST, 0.0, 0.15)
		assert_gt(north.x, north.y * 9.0 / 10.0, "seed %d: the north is Frostfjords" % game_seed)
		var south: Vector2i = _count(map, EMBER, 0.8, 1.0)
		assert_between(south.x / float(south.y), 0.25, 0.95, "seed %d: much of the south is Ember Badlands, not all" % game_seed)
		assert_eq(_count(map, FROST, 0.5, 1.0).x, 0, "seed %d: no snow in the southern half" % game_seed)
		assert_eq(_count(map, EMBER, 0.0, 0.45).x, 0, "seed %d: no badlands in the northern half" % game_seed)
		assert_gt(_count(map, WEALD, 0.15, 0.85).x, 300, "seed %d: old forest between them" % game_seed)


func test_every_biome_site_finds_its_place_on_an_ordinary_map() -> void:
	for game_seed: int in SEEDS:
		var result: WorldGenerator.Result = _map(game_seed)
		var counts: Dictionary[String, int] = {}
		var on_islands: Dictionary[Vector2i, bool] = {}
		for island: IslandMaker.Island in result.islands:
			for cell: Vector2i in island.tiles:
				on_islands[cell] = true
		for placement: WorldGenerator.Placement in result.placements:
			if on_islands.has(placement.cell):
				continue
			counts[placement.site] = (counts[placement.site] if counts.has(placement.site) else 0) + 1
		for rule: WorldDef.SiteRule in _world().site_rules:
			var expected: int = roundi(_world().site_count(rule, result.ratio, true) * rule.regions_percent / 100.0)
			assert_eq(counts[rule.site] if counts.has(rule.site) else 0, expected,
				"seed %d: %s" % [game_seed, rule.site])


func test_the_capitol_stands_clear_of_the_biomes() -> void:
	for game_seed: int in SEEDS:
		var result: WorldGenerator.Result = _map(game_seed)
		for placement: WorldGenerator.Placement in result.placements:
			if placement.site != "capitolum_palace":
				continue
			for dy: int in range(-6, 7):
				for dx: int in range(-6, 7):
					var cell: Vector2i = placement.cell + Vector2i(dx, dy)
					if result.map.in_bounds(cell):
						assert_false((FROST + EMBER + WEALD).has(result.map.terrain_at(cell)), "seed %d: %s" % [game_seed, cell])


func test_the_same_seed_gives_the_same_climate() -> void:
	var again: WorldGenerator.Result = WorldGenerator.generate(TestFixtures.content(), _world(), GameRng.from_seed(1), 2, 128, true)
	assert_eq(again.map.to_dict(), _map(1).map.to_dict())


func test_the_empire_stands_together_away_from_the_players() -> void:
	for game_seed: int in SEEDS:
		var result: WorldGenerator.Result = _map(game_seed)
		var palace: Vector2i = WorldGenerator.NONE
		for placement: WorldGenerator.Placement in result.placements:
			if placement.site == "capitolum_palace":
				palace = placement.cell
		for start: Vector2i in result.starts:
			assert_gt(_gap(start, palace), 26, "seed %d: nobody starts inside the Empire" % game_seed)
		for placement: WorldGenerator.Placement in result.placements:
			for rule: WorldDef.SiteRule in _world().site_rules:
				if rule.site == placement.site and rule.near == "capitolum_palace":
					assert_true(_gap(placement.cell, palace) <= rule.within, "seed %d: %s" % [game_seed, rule.site])


func _gap(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))
