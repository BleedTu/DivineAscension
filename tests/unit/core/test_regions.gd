extends GutTest
## Regions and control: how a world is divided ([RegionMaker]), how strength on its tiles moves and who gets the goods
## ([RegionControl]).


func _setup(game_seed: int) -> GameSetup:
	var setup: GameSetup = TestFixtures.two_humans(game_seed)
	setup.map_size = 64
	setup.regions = true
	return setup


## A strip of plains 12 wide and 3 high, divided by hand: region 0 is its left half, region 1 its right half.
func _strip() -> GameCore:
	var core: GameCore = TestFixtures.arena(PackedStringArray(["p".repeat(12), "p".repeat(12), "p".repeat(12)]))
	var map: RegionMap = RegionMap.new()
	map.width = 12
	for tile: int in 36:
		map.tiles.append(0 if tile % 12 < 6 else 1)
	for index: int in 2:
		var region: RegionMap.Region = RegionMap.Region.new()
		region.centre = Vector2i(2 + index * 6, 1)
		region.middle = region.centre
		region.land = 18
		map.list.append(region)
	map.fit(core.state.players.size())
	core.state.worlds[0].regions = map
	core.state.regions = true
	return core


func _parts(core: GameCore, player: int, cell: Vector2i) -> RegionControl.Parts:
	return RegionControl.parts_at(core.content, core.state, player, 0, cell)


## Gives [param player] [param level] strength on every tile of the strip.
func _hold(core: GameCore, player: int, level: int) -> void:
	var levels: PackedByteArray = PackedByteArray()
	levels.resize(36)
	levels.fill(level)
	core.state.worlds[0].regions.set_strength(player, levels)


func test_every_tile_is_in_one_region_in_one_piece() -> void:
	var core: GameCore = GameCore.new_game(TestFixtures.content(), _setup(11))
	var map: WorldMap = core.state.worlds[0]
	var regions: RegionMap = map.regions
	assert_eq(regions.tiles.size(), map.tiles.size())
	assert_between(regions.list.size(), 8, 40)
	var land: PackedByteArray = RegionMaker.land_of(core.content, map)
	var of_land: int = 0
	for region: RegionMap.Region in regions.list:
		of_land += 0 if region.ocean else 1
	assert_gt(regions.list.size(), of_land, "the ocean has regions too")
	assert_between(float(land.count(1)) / of_land, 110.0, 290.0, "about 200 land tiles each")
	var seen: PackedByteArray = PackedByteArray()
	seen.resize(regions.tiles.size())
	var pieces: PackedInt32Array = PackedInt32Array()
	pieces.resize(regions.list.size())
	for start: int in regions.tiles.size():
		if seen[start] == 1:
			continue
		pieces[regions.tiles[start]] += 1
		var queue: PackedInt32Array = PackedInt32Array([start])
		seen[start] = 1
		while not queue.is_empty():
			var tile: int = queue[-1]
			queue.remove_at(queue.size() - 1)
			for next: int in RegionMaker._beside(tile, map.width, regions.tiles.size()):
				if seen[next] == 0 and regions.tiles[next] == regions.tiles[tile]:
					seen[next] = 1
					queue.append(next)
	for region: int in regions.list.size():
		assert_eq(pieces[region], 1, "region %d is in one piece" % region)
	var names: Dictionary[String, bool] = {}
	for region: RegionMap.Region in regions.list:
		names[core.content.regions.name_of(region.words)] = true
	assert_eq(names.size(), regions.list.size(), "every name once")
	for world: int in range(1, core.state.worlds.size()):
		assert_eq(core.state.worlds[world].regions != null, core.state.worlds[world].above >= 0, "only the Mortal Realm and the ground beneath its sea are divided")


func test_a_lake_belongs_whole_to_one_region() -> void:
	for game_seed: int in [2, 11]:
		var core: GameCore = GameCore.new_game(TestFixtures.content(), _setup(game_seed))
		var map: WorldMap = core.state.worlds[0]
		var division: RegionsDef.Division = core.content.regions.divisions[map.def_id]
		var lakes: Array[PackedInt32Array] = RegionMaker._lakes(map, RegionMaker.land_of(core.content, map), division.lake)
		assert_gt(lakes.size(), 0, "there are lakes to look at")
		for lake: PackedInt32Array in lakes:
			var owners: Dictionary[int, bool] = {}
			for tile: int in lake:
				owners[map.regions.tiles[tile]] = true
			assert_eq(owners.size(), 1)


func test_the_ocean_has_regions_of_its_own() -> void:
	var core: GameCore = GameCore.new_game(TestFixtures.content(), _setup(7))
	var map: WorldMap = core.state.worlds[0]
	var regions: RegionMap = map.regions
	var division: RegionsDef.Division = core.content.regions.divisions[map.def_id]
	var land: PackedByteArray = RegionMaker.land_of(core.content, map)
	var isles: int = 0
	for tile: int in regions.tiles.size():
		if regions.list[regions.tiles[tile]].ocean:
			isles += land[tile]
	assert_lt(isles, division.isle * 4, "no land but the smallest isles")
	for region: int in regions.list.size():
		var deep: int = 0
		for tile: int in regions.tiles_of(region):
			deep += 1 if division.deep.has(map.terrain_at(Vector2i(tile % map.width, floori(float(tile) / map.width)))) else 0
		if regions.list[region].ocean:
			assert_eq(regions.list[region].terrain, "deep_sea")
			assert_gt(deep, 0)
			for player: PlayerState in core.state.players:
				assert_lt(RegionControl.control_of(core.content, core.state, player.id, 0, region), 25, "nobody rules it at the start")
		else:
			assert_lt(deep, division.pocket + division.lake, "land regions end at the shallows")
	var text: String = JSON.stringify(regions.to_dict())
	var parsed: Dictionary = JSON.parse_string(text)
	var loaded: RegionMap = RegionMap.from_dict(parsed, regions.tiles.size())
	assert_eq(loaded.list.map(func(region: RegionMap.Region) -> bool: return region.ocean),
		regions.list.map(func(region: RegionMap.Region) -> bool: return region.ocean))


func test_the_same_seed_makes_the_same_regions_on_the_same_land() -> void:
	var core: GameCore = GameCore.new_game(TestFixtures.content(), _setup(5))
	var twin: GameCore = GameCore.new_game(TestFixtures.content(), _setup(5))
	assert_eq(core.state.checksum(), twin.state.checksum())
	var plain_setup: GameSetup = _setup(5)
	plain_setup.regions = false
	var plain: GameCore = GameCore.new_game(TestFixtures.content(), plain_setup)
	assert_null(plain.state.worlds[0].regions)
	# Islands come with the regions and take a little of the coast.
	var realm: WorldDef = TestFixtures.content().get_world("mortal_realm")
	var islands: IslandsDef = realm.islands
	realm.islands = null
	core = GameCore.new_game(TestFixtures.content(), _setup(5))
	realm.islands = islands
	var land: WorldMap = core.state.worlds[0]
	for tile: int in land.width * land.height:
		var cell: Vector2i = Vector2i(tile % land.width, floori(float(tile) / land.width))
		if land.terrain_at(cell) != plain.state.worlds[0].terrain_at(cell):
			var gate: SiteState = core.state.site_at(WorldPos.at(0, cell))
			var other: SiteState = plain.state.site_at(WorldPos.at(0, cell))
			assert_true((gate != null and gate.link != null) or (other != null and other.link != null), "the same land but for the ground gates raise")
	assert_eq(core.state.sites[core.state.players[1].home_site].pos.cell, plain.state.sites[plain.state.players[1].home_site].pos.cell, "and homes")


func test_a_home_starts_as_strong_as_can_be() -> void:
	var core: GameCore = GameCore.new_game(TestFixtures.content(), _setup(11))
	for player: PlayerState in core.state.players:
		var home: SiteState = core.state.get_site(player.home_site)
		if home != null and home.owner == player.id and not player.npc:
			var map: RegionMap = core.state.worlds[0].regions
			assert_eq(map.strength_at(player.id, map.tile_of(home.pos.cell)), 100)
			assert_eq(RegionControl.strongest_at(core.content, core.state, player.id, 0, home.pos.cell)[0], player.id)
			assert_gt(RegionControl.goods_of(core.content, core.state, player.id, home), 50, "whoever lives next door")


func test_a_saved_game_keeps_its_regions_and_replays() -> void:
	var core: GameCore = GameCore.new_game(TestFixtures.content(), _setup(3))
	TestFixtures.play_random_months(core, 3, GameRng.from_seed(9))
	var text: String = JSON.stringify(core.to_save_dict())
	var parsed: Dictionary = JSON.parse_string(text)
	var loaded: GameCore = GameCore.from_save_dict(core.content, parsed)
	assert_eq(loaded.state.checksum(), core.state.checksum())
	TestFixtures.play_random_months(core, 2, GameRng.from_seed(4))
	TestFixtures.play_random_months(loaded, 2, GameRng.from_seed(4))
	assert_eq(loaded.state.checksum(), core.state.checksum(), "and goes on the same")
	assert_eq(GameCore.replay(core.content, core.setup, core.command_log).state.checksum(), core.state.checksum())


func test_what_strength_is_made_of() -> void:
	var core: GameCore = _strip()
	var rules: RegionsDef = core.content.regions
	assert_eq(_parts(core, 0, Vector2i(2, 1)).total(), 0, "nothing there, no strength")
	var citadel: SiteState = TestFixtures.add_site(core, "citadel", Vector2i(2, 1), 0)
	core.state.players[0].home_site = citadel.id
	TestFixtures.add_site(core, "village", Vector2i(4, 0), 0)
	var home: RegionControl.Parts = _parts(core, 0, Vector2i(2, 1))
	assert_eq([home.centre, home.fort, home.held, home.troops], [rules.centre, rules.seat, rules.held, 0])
	assert_eq(home.total(), 100, "at most 100")
	var beside: RegionControl.Parts = _parts(core, 0, Vector2i(3, 1))
	assert_eq([beside.centre, beside.held], [rules.centre, 0], "a site counts on its own tile only")
	assert_between(beside.fort, 1, rules.seat - 1, "a home fades with the distance")
	var next: RegionControl.Parts = _parts(core, 0, Vector2i(9, 1))
	assert_eq(next.centre, 0, "a main tile counts in its own region only")
	assert_lt(next.fort, beside.fort)
	assert_gt(next.fort, 0, "a home reaches over the border")
	TestFixtures.add_army(core, 0, Vector2i(9, 1), {"captain": 1, "militia": 6})
	assert_eq(_parts(core, 0, Vector2i(9, 1)).troops, 7 * rules.troop)
	assert_between(_parts(core, 0, Vector2i(10, 1)).troops, 1, 7 * rules.troop - 1)
	TestFixtures.add_army(core, 0, Vector2i(9, 1), {"captain": 1, "militia": 40})
	assert_eq(_parts(core, 0, Vector2i(9, 1)).troops, rules.troops_most, "many armies count no more than the most")


func test_the_whole_map_at_once_is_the_same_as_tile_by_tile() -> void:
	var core: GameCore = GameCore.new_game(TestFixtures.content(), _setup(4))
	var map: RegionMap = core.state.worlds[0].regions
	for player: PlayerState in core.state.players:
		var goals: PackedByteArray = RegionControl._goals(core.content, core.state, map, 0, player.id)
		for tile: int in range(0, map.tiles.size(), 7):
			var cell: Vector2i = Vector2i(tile % map.width, floori(float(tile) / map.width))
			if goals[tile] != RegionControl.parts_at(core.content, core.state, player.id, 0, cell).total():
				fail_test("player %d, tile %s" % [player.id, cell])
	assert_eq(map.strength[0], RegionControl._goals(core.content, core.state, map, 0, 0), "a game starts with all of it")


func test_a_guest_brings_no_strength() -> void:
	var core: GameCore = _strip()
	TestFixtures.add_site(core, "village", Vector2i(8, 1), 1)
	TestFixtures.add_army(core, 0, Vector2i(9, 1), {"captain": 1, "militia": 6})
	Relations.set_level(core.content, core.state, 0, 1, Relations.NEUTRAL)
	assert_eq(_parts(core, 0, Vector2i(9, 1)).troops, 0)
	Relations.set_level(core.content, core.state, 0, 1, Relations.HOSTILE)
	assert_gt(_parts(core, 0, Vector2i(9, 1)).troops, 0)


func test_strength_moves_a_step_a_month_and_tells_of_new_bands() -> void:
	var core: GameCore = _strip()
	var rules: RegionsDef = core.content.regions
	var citadel: SiteState = TestFixtures.add_site(core, "citadel", Vector2i(2, 1), 0)
	core.state.players[0].home_site = citadel.id
	var map: RegionMap = core.state.worlds[0].regions
	assert_true(RegionControl.month_passed(core.content, core.state).is_empty(), "still wild")
	assert_eq(map.strength_at(0, map.tile_of(Vector2i(2, 1))), rules.change)
	assert_eq(RegionControl.control_of(core.content, core.state, 0, 0, 0), rules.change, "its only paying site")
	var events: Array[GameEvent] = RegionControl.month_passed(core.content, core.state)
	assert_eq(DictRead.get_string(events[0].data, "to"), "contested")
	assert_true(DictRead.get_bool(events[0].data, "up"))
	citadel.owner = 1
	events = RegionControl.month_passed(core.content, core.state)
	assert_eq(map.strength_at(0, map.tile_of(Vector2i(2, 1))), rules.change, "it slips away as slowly")
	assert_eq(map.strength_at(1, map.tile_of(Vector2i(2, 1))), rules.change, "while the new holder's grows")
	assert_eq(DictRead.get_string(events[0].data, "to"), "wild")


func test_everyone_gets_their_share_of_what_a_site_makes() -> void:
	var core: GameCore = _strip()
	for cell: Vector2i in [Vector2i(2, 1), Vector2i(3, 1)]:
		TestFixtures.add_site(core, "village", cell, 0)
	core.state.regions = false
	var whole: Dictionary[String, int] = Economy.income_of(core.content, core.state, 0)
	assert_true(Economy.income_of(core.content, core.state, 1).is_empty())
	core.state.regions = true
	# Strength of the holder and of a rival, and the percent each gets.
	for case: PackedInt32Array in [PackedInt32Array([0, 0, 0, 0]), PackedInt32Array([60, 0, 60, 0]), PackedInt32Array([60, 30, 60, 30]),
			PackedInt32Array([100, 0, 100, 0]), PackedInt32Array([100, 100, 50, 50]), PackedInt32Array([90, 60, 60, 40])]:
		for player: int in 2:
			_hold(core, player, case[player])
			assert_eq(core.state.worlds[0].regions.strength_at(player, 0), case[player])
		for player: int in 2:
			var income: Dictionary[String, int] = Economy.income_of(core.content, core.state, player)
			for resource_id: String in ["gold", "food"]:
				assert_eq(income[resource_id] if income.has(resource_id) else 0, floori(whole[resource_id] * case[player + 2] / 100.0),
					"%s: player %d, %s" % [case, player, resource_id])
			assert_eq(RegionControl.control_of(core.content, core.state, player, 0, 0), case[player + 2], "the region sums it up")
	var gold: int = whole["gold"]
	assert_eq(Economy.missed_of(core.content, core.state, 0)["gold"], floori(gold * 0.4))
	assert_eq(Economy.tapped_of(core.content, core.state, 1)["gold"], floori(gold * 0.4))


func test_a_region_counts_its_sites_by_what_they_pay() -> void:
	var core: GameCore = _strip()
	var map: RegionMap = core.state.worlds[0].regions
	var town: SiteState = TestFixtures.add_site(core, "town", Vector2i(2, 1), 0)
	TestFixtures.add_site(core, "hamlet", Vector2i(4, 1), GameState.NOBODY)
	var levels: PackedByteArray = PackedByteArray()
	levels.resize(36)
	levels[map.tile_of(town.pos.cell)] = 100
	map.set_strength(0, levels)
	assert_between(RegionControl.control_of(core.content, core.state, 0, 0, 0), 51, 99, "the town pays more than the hamlet")
	assert_eq(RegionControl.control_of(core.content, core.state, 0, 0, 1), 0)
	levels.fill(50)
	map.set_strength(0, levels)
	assert_eq(RegionControl.control_of(core.content, core.state, 0, 0, 1), 50, "without sites, its land")


func test_a_save_from_before_control_by_tile_gets_it() -> void:
	var core: GameCore = GameCore.new_game(TestFixtures.content(), _setup(3))
	var saved: Dictionary = JSON.parse_string(JSON.stringify(core.to_save_dict()))
	var world: Dictionary = DictRead.get_dict_array(DictRead.get_dict(saved, "state"), "worlds")[0]
	var regions: Dictionary = DictRead.get_dict(world, "regions")
	assert_true(regions.erase("strength"))
	regions["control"] = []
	var loaded: GameCore = GameCore.from_save_dict(core.content, saved)
	var most: int = 0
	for player: int in core.state.players.size():
		for tile: int in core.state.worlds[0].regions.tiles.size():
			most = maxi(most, absi(loaded.state.worlds[0].regions.strength_at(player, tile) - core.state.worlds[0].regions.strength_at(player, tile)))
	assert_lte(most, 2, "but for the builders, who came after control was given out")


func test_the_bot_prefers_sites_where_it_gets_the_goods() -> void:
	var core: GameCore = _strip()
	var citadel: SiteState = TestFixtures.add_site(core, "citadel", Vector2i(2, 1), 0)
	core.state.players[0].home_site = citadel.id
	var near: SiteState = TestFixtures.add_site(core, "village", Vector2i(4, 1), GameState.NOBODY)
	var far: SiteState = TestFixtures.add_site(core, "village", Vector2i(10, 1), GameState.NOBODY)
	var main_tile: SiteState = TestFixtures.add_site(core, "village", Vector2i(8, 1), GameState.NOBODY)
	assert_gt(ConquestBot._value_in_region(core.content, core.state, near, 0, 30.0),
		ConquestBot._value_in_region(core.content, core.state, far, 0, 30.0))
	assert_gt(ConquestBot._value_in_region(core.content, core.state, main_tile, 0, 30.0),
		ConquestBot._value_in_region(core.content, core.state, far, 0, 30.0), "a main tile brings more than its own goods")
	core.state.regions = false
	assert_eq(ConquestBot._value_in_region(core.content, core.state, far, 0, 30.0), 30.0)


func test_the_cheat_turns_regions_on_and_off() -> void:
	var setup: GameSetup = _setup(2)
	setup.regions = false
	var core: GameCore = GameCore.new_game(TestFixtures.content(), setup)
	assert_true(core.submit(DebugCommand.create(0, "regions")).ok)
	assert_true(core.state.regions)
	assert_not_null(core.state.worlds[0].regions, "divided now")
	assert_true(core.submit(DebugCommand.create(0, "regions")).ok)
	assert_false(core.state.regions)


func test_in_the_fog_only_known_regions_tell_who_controls_them() -> void:
	var core: GameCore = _strip()
	TestFixtures.add_site(core, "village", Vector2i(8, 1), 1)
	_hold(core, 1, 40)
	assert_eq(RegionControl.strongest(core.content, core.state, 0, 0, 1), [1] as Array[int])
	core.state.fog = true
	assert_eq(RegionControl.strongest(core.content, core.state, 0, 0, 1), [] as Array[int])
	TestFixtures.add_army(core, 0, Vector2i(7, 1), {"captain": 1})
	assert_eq(RegionControl.strongest(core.content, core.state, 0, 0, 1), [1] as Array[int], "its centre in sight")
