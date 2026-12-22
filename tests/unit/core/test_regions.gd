extends GutTest
## Regions and control: how a world is divided ([RegionMaker]), how control moves and what it brings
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


func _goal(core: GameCore, player: int, region: int) -> RegionControl.Parts:
	return RegionControl.goal(core.content, core.state, player, 0, region, RegionControl.troops_on(core.state, 0))


func test_every_tile_is_in_one_region_in_one_piece() -> void:
	var core: GameCore = GameCore.new_game(TestFixtures.content(), _setup(11))
	var map: WorldMap = core.state.worlds[0]
	var regions: RegionMap = map.regions
	assert_eq(regions.tiles.size(), map.tiles.size())
	assert_between(regions.list.size(), 8, 40)
	var land: PackedByteArray = RegionMaker.land_of(core.content, map)
	var land_tiles: int = land.count(1)
	assert_between(float(land_tiles) / regions.list.size(), 110.0, 290.0, "about 200 land tiles each")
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
		assert_null(core.state.worlds[world].regions, "only the Mortal Realm is divided")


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


func test_the_same_seed_makes_the_same_regions_and_leaves_the_game_as_it_was() -> void:
	var core: GameCore = GameCore.new_game(TestFixtures.content(), _setup(5))
	var twin: GameCore = GameCore.new_game(TestFixtures.content(), _setup(5))
	assert_eq(core.state.checksum(), twin.state.checksum())
	var plain_setup: GameSetup = _setup(5)
	plain_setup.regions = false
	var plain: GameCore = GameCore.new_game(TestFixtures.content(), plain_setup)
	assert_null(plain.state.worlds[0].regions)
	twin.state.regions = false
	twin.state.worlds[0].regions = null
	assert_eq(twin.state.checksum(), plain.state.checksum(), "but for its regions, the same game")


func test_a_home_starts_as_core_land() -> void:
	var core: GameCore = GameCore.new_game(TestFixtures.content(), _setup(11))
	for player: PlayerState in core.state.players:
		var home: SiteState = core.state.get_site(player.home_site)
		if home != null and home.owner == player.id and not player.npc:
			assert_eq(RegionControl.goods_of(core.content, core.state, player.id, home), 100)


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


func test_what_control_is_made_of() -> void:
	var core: GameCore = _strip()
	var rules: RegionsDef = core.content.regions
	assert_false(_goal(core, 0, 0).present, "nothing there, no control")
	var citadel: SiteState = TestFixtures.add_site(core, "citadel", Vector2i(2, 1), 0)
	core.state.players[0].home_site = citadel.id
	TestFixtures.add_site(core, "village", Vector2i(4, 0), GameState.NOBODY)
	var home: RegionControl.Parts = _goal(core, 0, 0)
	assert_eq([home.sites, home.centre, home.seat, home.near], [40, rules.centre, rules.seat, rules.near], "4 of 5 of the weight")
	assert_eq(home.total(), 100, "at most 100")
	TestFixtures.add_army(core, 0, Vector2i(9, 1), {"captain": 1, "militia": 6})
	var next: RegionControl.Parts = _goal(core, 0, 1)
	assert_eq([next.sites, next.near, next.troops, next.total()], [0, rules.near - rules.per_step, 7, rules.near - rules.per_step + 7])
	Relations.set_level(core.content, core.state, 0, 1, Relations.NEUTRAL)
	TestFixtures.add_army(core, 1, Vector2i(10, 1), {"captain": 1, "militia": 4})
	assert_eq(_goal(core, 0, 1).enemies, 0, "neutral troops do not matter")
	Relations.set_level(core.content, core.state, 0, 1, Relations.HOSTILE)
	assert_eq(_goal(core, 0, 1).enemies, 5, "those of an enemy do")
	citadel.owner = 1
	assert_eq(_goal(core, 0, 1).near, rules.far, "no fort left")
	assert_eq(_goal(core, 0, 0).total(), 0)


func test_control_moves_a_step_a_month_and_tells_of_new_bands() -> void:
	var core: GameCore = _strip()
	var rules: RegionsDef = core.content.regions
	var citadel: SiteState = TestFixtures.add_site(core, "citadel", Vector2i(2, 1), 0)
	core.state.players[0].home_site = citadel.id
	var map: RegionMap = core.state.worlds[0].regions
	assert_true(RegionControl.month_passed(core.content, core.state).is_empty(), "still wild")
	assert_eq(map.control_of(0, 0), rules.change)
	var events: Array[GameEvent] = RegionControl.month_passed(core.content, core.state)
	assert_eq(events.size(), 1)
	assert_eq(DictRead.get_string(events[0].data, "to"), "contested")
	assert_true(DictRead.get_bool(events[0].data, "up"))
	citadel.owner = 1
	events = RegionControl.month_passed(core.content, core.state)
	assert_eq(map.control_of(0, 0), rules.change, "it slips away as slowly")
	assert_eq(DictRead.get_string(events[0].data, "to"), "wild")


func test_only_the_share_control_allows_reaches_the_owner() -> void:
	var core: GameCore = _strip()
	TestFixtures.add_site(core, "village", Vector2i(2, 1), 0)
	TestFixtures.add_site(core, "village", Vector2i(3, 1), 0)
	var whole: Dictionary[String, int] = Economy.income_of(core.content, core.state, 0, true)
	var map: RegionMap = core.state.worlds[0].regions
	for band: RegionsDef.Band in core.content.regions.bands:
		map.control[0][0] = band.from
		var income: Dictionary[String, int] = Economy.income_of(core.content, core.state, 0)
		for resource_id: String in whole:
			assert_eq(income[resource_id], floori(whole[resource_id] * band.goods / 100.0), "%s, %s" % [band.id, resource_id])
	map.control[0][0] = 0
	core.state.regions = false
	assert_eq(Economy.income_of(core.content, core.state, 0), whole, "off: as if there were no regions")


func test_the_bot_prefers_sites_where_they_bring_control() -> void:
	var core: GameCore = _strip()
	var citadel: SiteState = TestFixtures.add_site(core, "citadel", Vector2i(2, 1), 0)
	core.state.players[0].home_site = citadel.id
	var near: SiteState = TestFixtures.add_site(core, "village", Vector2i(4, 1), GameState.NOBODY)
	var far: SiteState = TestFixtures.add_site(core, "village", Vector2i(9, 1), GameState.NOBODY)
	TestFixtures.add_site(core, "town", Vector2i(8, 1), GameState.NOBODY)
	assert_gt(ConquestBot._value_in_region(core.content, core.state, near, 0, 30.0),
		ConquestBot._value_in_region(core.content, core.state, far, 0, 30.0))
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
	RegionControl.month_passed(core.content, core.state)
	var map: RegionMap = core.state.worlds[0].regions
	map.control[1][1] = 40
	assert_eq(RegionControl.strongest(core.content, core.state, 0, 0, 1), [1] as Array[int])
	core.state.fog = true
	assert_eq(RegionControl.strongest(core.content, core.state, 0, 0, 1), [] as Array[int])
	TestFixtures.add_army(core, 0, Vector2i(7, 1), {"captain": 1})
	assert_eq(RegionControl.strongest(core.content, core.state, 0, 0, 1), [1] as Array[int], "its centre in sight")
