extends GutTest
## Regions on the screen: the status bar's parts ([TileBar], [RegionInfo]) and the map views ([MapVision]).


func before_each() -> void:
	var setup: GameSetup = Game.default_setup(7, "", 64)
	setup.fog = false
	Game.start_new_game(setup)


func after_all() -> void:
	Game.start_new_game(Game.default_setup(1, "", 64))


func _home() -> SiteState:
	return Game.core.state.get_site(Game.core.state.players[0].home_site)


func _region() -> int:
	return Game.core.state.worlds[0].regions.region_at(_home().pos.cell)


## Gives [param player] [param level] strength everywhere.
func _hold(player: int, level: int) -> void:
	var map: RegionMap = Game.core.state.worlds[0].regions
	var levels: PackedByteArray = PackedByteArray()
	levels.resize(map.tiles.size())
	levels.fill(level)
	map.set_strength(player, levels)


func test_the_bar_has_a_part_for_everyone_and_one_for_nobody() -> void:
	for player: PlayerState in Game.core.state.players:
		_hold(player.id, 0)
	var empire: int = Game.core.state.players.size() - 1
	_hold(0, 30)
	_hold(empire, 45)
	var slices: Array[TileBar.Slice] = TileBar.slices_of(0, _region())
	assert_eq(slices.map(func(slice: TileBar.Slice) -> int: return slice.control), [45, 30, 25], "the strongest first, then nobody's")
	assert_eq(slices.map(func(slice: TileBar.Slice) -> bool: return slice.mine), [false, true, false])
	_hold(0, 55)
	assert_eq(TileBar.slices_of(0, _region()).size(), 2, "nothing left for nobody")
	assert_string_contains(RegionInfo.tile(0, _home().pos.cell), "You 55 (")
	assert_string_contains(RegionInfo.tile(0, _home().pos.cell), Game.core.state.players[empire].name + " 45 (")
	Game.core.state.fog = true
	_hold(0, 0)
	Game.core.state.armies.clear()
	_home().owner = empire
	assert_eq(TileBar.slices_of(0, _region())[0].control, -1, "out of sight: unknown")
	assert_eq(RegionInfo.tile(0, _home().pos.cell), "")


func test_the_reasons_name_what_strength_is_made_of() -> void:
	var told: String = RegionInfo.reasons(0, _home().pos.cell)
	for part: String in ["Your strength here 100", "main tile +", "home or fort +", "your site +"]:
		assert_string_contains(told, part)
	_hold(0, 20)
	assert_string_contains(RegionInfo.reasons(0, _home().pos.cell), "20, rising to 100")


func test_the_main_tile_names_its_site_and_holder() -> void:
	var region: RegionMap.Region = Game.core.state.worlds[0].regions.list[_region()]
	assert_eq(region.centre, _home().pos.cell, "a home is its region's main tile")
	var citadel: String = Game.content.get_site(_home().def_id).name
	assert_string_contains(RegionInfo.main_tile(0, _region()), citadel)
	assert_string_ends_with(RegionInfo.main_tile(0, _region()), "held by you")


func test_the_views_colour_what_they_show() -> void:
	var map: RegionMap = Game.core.state.worlds[0].regions
	var home: Vector2i = _home().pos.cell
	assert_false(MapVision.picture_job(MapVision.LAND, 0).is_valid(), "nothing to paint")
	assert_false(MapVision.picture_job(MapVision.CONTROL, 1).is_valid(), "no regions there")
	var mine: MapVision.Picture = MapVision.picture_job(MapVision.MINE, 0).call()
	assert_eq(mine.colors.get_size(), Vector2i(map.width, map.width))
	assert_eq(mine.numbers[home.y * map.width + home.x], map.share_at(0, map.tile_of(home)), "the control of the tile")
	for tile: int in map.tiles.size():
		if map.strength_at(0, tile) == 0 and mine.numbers[tile] != 0:
			fail_test("a number where the player has no control")
	var hot: Color = mine.colors.get_pixelv(home)
	assert_gt(hot.r, hot.b, "hot at home")
	var everyone: MapVision.Picture = MapVision.picture_job(MapVision.CONTROL, 0).call()
	var all: Image = everyone.colors
	assert_gt(all.get_pixelv(home).a, 0.5)
	for region: int in map.list.size():
		var held: bool = map.total_at(map.tile_of(map.list[region].centre)) > 0
		assert_eq(all.get_pixelv(map.list[region].centre).a > 0.0, held, "coloured only where someone has control")
