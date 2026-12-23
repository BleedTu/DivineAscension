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
	var here: Array[TileBar.Slice] = TileBar.tile_slices(0, _home().pos.cell)
	assert_eq(here.map(func(slice: TileBar.Slice) -> int: return slice.control), [55, 45], "the ring: everyone on the tile")
	assert_eq(here[1].faction, Game.core.state.players[empire].faction_id)
	Game.core.state.fog = true
	_hold(0, 0)
	Game.core.state.armies.clear()
	_home().owner = empire
	assert_eq(TileBar.slices_of(0, _region())[0].control, -1, "out of sight: unknown")
	assert_eq(TileBar.tile_slices(0, _home().pos.cell)[0].control, -1)


func test_goods_say_what_is_made_and_what_you_get() -> void:
	for player: PlayerState in Game.core.state.players:
		_hold(player.id, 0)
	_hold(0, 50)
	# So that its people keep none of the gold.
	Game.core.state.players[0].taxes["commoners"] = 100
	Game.core.state.players[0].taxes["elites"] = 100
	var goods: RegionInfo.Goods = RegionInfo.tile_goods(0, _home().pos.cell)
	assert_gt(goods.made["gold"], 1)
	assert_eq(goods.got["gold"], floori(goods.made["gold"] * 0.5), "half the control, half the goods")
	assert_gte(RegionInfo.goods(0, _region()).made["gold"], goods.made["gold"], "the region's sum")
	_home().owner = -1
	assert_true(RegionInfo.tile_goods(0, _home().pos.cell).got.is_empty(), "a site nobody holds pays nobody")


func test_the_crown_shows_who_holds_the_main_tile() -> void:
	assert_eq(Game.core.state.worlds[0].regions.list[_region()].centre, _home().pos.cell, "a home is its region's main tile")
	assert_eq(RegionInfo.main_holder(0, _region()), 0)
	_home().owner = -1
	assert_eq(RegionInfo.main_holder(0, _region()), -1)


func test_the_bar_shows_every_kind_of_tile() -> void:
	var bar: TileBar = TileBar.new()
	add_child_autofree(bar)
	var map: RegionMap = Game.core.state.worlds[0].regions
	var ocean: int = map.list.find_custom(func(region: RegionMap.Region) -> bool: return region.ocean)
	bar.show_tile(_home().pos, true)
	assert_true(bar._region.visible and bar._why.visible and bar._ring.visible)
	assert_eq(bar._name.text, Game.content.get_site(_home().def_id).name)
	if ocean >= 0:
		bar.show_tile(WorldPos.at(0, map.list[ocean].centre), true)
		assert_false(bar._why.visible or bar._ring.visible, "nobody controls the ocean")
		assert_eq(bar._name.text, RegionInfo.name_of(0, ocean))
	bar.show_tile(WorldPos.at(1, Vector2i(3, 3)), true)
	assert_false(bar._region.visible or bar._ring.visible, "no regions below ground")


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
