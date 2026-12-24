extends GutTest
## The people of the regions on the screen: the land window ([LandWindow]), the status bar's people and building ground
## ([TileBar], [RegionInfo]), the view of the building ground ([MapVision]) and the towns in the recruit window.


func before_each() -> void:
	var setup: GameSetup = Game.default_setup(7, "", 64)
	setup.fog = false
	Game.start_new_game(setup)


func after_all() -> void:
	Game.start_new_game(Game.default_setup(1, "", 64))


func _home() -> SiteState:
	return Game.core.state.get_site(Game.core.state.players[0].home_site)


## A free tile of the home's region where [param building] can stand.
func _ground_for(building: String) -> WorldPos:
	var map: RegionMap = Game.core.state.worlds[0].regions
	for tile: int in map.tiles_of(map.region_at(_home().pos.cell)):
		var pos: WorldPos = WorldPos.at(0, Vector2i(tile % map.width, floori(float(tile) / map.width)))
		if Game.core.state.site_at(pos) == null and Game.core.state.armies_at(pos).is_empty() \
				and Game.content.get_site(building).build.terrain.has(Game.core.state.worlds[0].terrain_at(pos.cell)):
			return pos
	return null


func _buttons(under: Node) -> Array[Button]:
	var found: Array[Button] = []
	for child: Node in under.get_children():
		if child is Button:
			found.append(child as Button)
		found.append_array(_buttons(child))
	return found


func _press(under: Node, text: String) -> bool:
	for button: Button in _buttons(under):
		if button.text == text and not button.disabled:
			button.pressed.emit()
			return true
	return false


func test_building_and_closing_from_the_window() -> void:
	var state: GameState = Game.core.state
	# The builder everyone starts with.
	var army: ArmyState = state.armies_of(0)[-1]
	assert_true(Builders.leads(Game.content, army))
	army.pos = _ground_for("farm")
	army.rest(Game.content)
	state.players[0].resources["gold"] = 500
	state.players[0].resources["wood"] = 500
	var window: LandWindow = LandWindow.new()
	add_child_autofree(window)
	window.open(army.id)
	var farm_rows: Array[Button] = _buttons(window).filter(func(button: Button) -> bool: return button.flat and not button.disabled)
	assert_gt(farm_rows.size(), 1, "all he can put up somewhere")
	watch_signals(window)
	for row: Button in farm_rows:
		row.pressed.emit()
	assert_signal_emitted_with_parameters(window, "place_requested", [army.id, "farm"], _emitted(window, "farm"))
	var map_view: MapView = MapView.new()
	add_child_autofree(map_view)
	map_view.select_army(army.id)
	map_view.start_placing(army.id, Game.content.get_site("farm"))
	assert_true(map_view._places.has(army.pos.cell))
	assert_false(map_view._places.has(_home().pos.cell))
	map_view.place_building(_home().pos, false)
	assert_eq(map_view.placing, army.id, "not there: choose on")
	map_view.place_building(army.pos, false)
	assert_eq(map_view.placing, -1, "done")
	var farm: SiteState = state.site_at(army.pos)
	assert_eq(farm.def_id if farm != null else "", "farm")
	assert_eq(RegionInfo.site_status(farm), "Being built: 3 months left")
	window.refresh()
	assert_true(_press(window, "Close"))
	assert_eq(farm.worker_count(), 0)
	assert_string_contains(RegionInfo.site_status(farm), "Closed")
	window.refresh()
	assert_true(_press(window, "Open"))
	assert_eq(farm.worker_count(), 30)


## The number of the emission of place_requested for [param building].
func _emitted(window: LandWindow, building: String) -> int:
	for index: int in get_signal_emit_count(window, "place_requested"):
		if get_signal_parameters(window, "place_requested", index)[1] == building:
			return index
	return 0


func test_the_window_without_an_army_shows_the_home() -> void:
	var window: LandWindow = LandWindow.new()
	add_child_autofree(window)
	window.open(-1)
	assert_eq(window._region, Game.core.state.worlds[0].regions.region_at(_home().pos.cell))
	assert_true(LandWindow.has_people())
	Game.core.state.regions = false
	assert_false(LandWindow.has_people())
	window.refresh()
	pass_test("it says that nobody lives there")


func test_the_bar_tells_of_people_and_ground() -> void:
	var bar: TileBar = TileBar.new()
	add_child_autofree(bar)
	bar.show_tile(_home().pos, false)
	assert_true(bar._people.visible)
	assert_false(bar._ground.visible, "a site stands there")
	var people: RegionInfo.People = RegionInfo.people(0, Game.core.state.worlds[0].regions.region_at(_home().pos.cell))
	assert_eq(people.commander, 0)
	assert_gt(people.free, 100)
	assert_eq(people.born, floori(people.free * 0.02))
	bar.show_tile(_ground_for("farm"), false)
	assert_true(bar._ground.visible)
	bar.show_tile(WorldPos.at(1, Vector2i(3, 3)), false)
	assert_false(bar._ground.visible, "nobody lives below ground")


func test_the_building_view_shows_the_ground() -> void:
	var map: RegionMap = Game.core.state.worlds[0].regions
	var picture: MapVision.Picture = MapVision.picture_job(MapVision.GROUND, 0).call()
	var field: Vector2i = _ground_for("farm").cell
	var shown: Color = picture.colors.get_pixelv(field)
	assert_almost_eq(shown.r, MapVision.building_colors()["farm"].r, 0.01)
	assert_gt(shown.a, 0.5, "the people at home obey")
	assert_eq(picture.numbers[map.tile_of(field)], map.share_at(0, map.tile_of(field)))
	assert_eq(picture.colors.get_pixelv(_home().pos.cell).a, 0.0, "a site stands there")
	assert_false(MapVision.picture_job(MapVision.GROUND, 1).is_valid())


func test_a_town_is_among_the_places_that_recruit() -> void:
	var state: GameState = Game.core.state
	var towns: Array = state.sites.values().filter(func(site: SiteState) -> bool: return site.def_id == "town")
	assert_gt(towns.size(), 0)
	var town: SiteState = towns[0]
	assert_false(RecruitWindow.recruit_sites().has(town))
	town.owner = 0
	assert_true(RecruitWindow.recruit_sites().has(town))
	var window: RecruitWindow = RecruitWindow.new()
	add_child_autofree(window)
	window.open(town.id)
	assert_eq(window.site_id, town.id)
	state.regions = false
	assert_false(RecruitWindow.recruit_sites().has(town), "only where regions have people")



func test_several_plans_on_the_map() -> void:
	var state: GameState = Game.core.state
	var army: ArmyState = state.armies_of(0)[-1]
	for good: String in state.players[0].resources:
		state.players[0].resources[good] = 900
	var map_view: MapView = MapView.new()
	add_child_autofree(map_view)
	map_view.select_army(army.id)
	map_view.start_placing(army.id, Game.content.get_site("farm"))
	var tiles: Array[Vector2i] = map_view._places.keys().slice(0, 3)
	for tile: Vector2i in tiles:
		map_view.place_building(WorldPos.at(0, tile), true)
	assert_eq(army.works.size(), 3)
	assert_eq(map_view.placing, army.id, "with Shift it goes on")
	assert_false(map_view._places.has(tiles[1]), "taken")
	map_view.place_building(WorldPos.at(0, tiles[1]), true)
	assert_eq(army.works.size(), 2, "a click on a plan drops it")
	map_view.stop_placing()
	assert_true(map_view.route_of(army.id) != null, "the way to the first is drawn")
	assert_true(map_view._drop_plan(WorldPos.at(0, tiles[0])))
	assert_false(map_view._drop_plan(WorldPos.at(0, tiles[0])))
	state.players[0].resources["gold"] = 0
	var window: LandWindow = LandWindow.new()
	add_child_autofree(window)
	window.open(army.id)
	for row: Button in _buttons(window):
		if row.flat and not row.tooltip_text.is_empty():
			assert_true(row.disabled, "greyed out without the gold")


func test_the_list_shows_how_long_a_builder_still_works() -> void:
	var state: GameState = Game.core.state
	var army: ArmyState = state.armies_of(0)[-1]
	army.pos = _ground_for("farm")
	army.rest(Game.content)
	state.players[0].resources["gold"] = 500
	state.players[0].resources["wood"] = 500
	var map_view: MapView = MapView.new()
	add_child_autofree(map_view)
	map_view.select_army(army.id)
	var list: ArmyList = ArmyList.new()
	list.map_view = map_view
	add_child_autofree(list)
	list.refresh()
	assert_false((list.rows.get_child(0) as Control).tooltip_text.contains("Being built"), "nothing to do yet")
	assert_true(Game.submit(BuildCommand.create(0, army.id, "farm")))
	assert_eq(Builders.months_left(Game.content, state.site_at(army.pos)), 3)
	list.refresh()
	assert_string_contains((list.rows.get_child(-1) as Control).tooltip_text, "Farm: Being built: 3 months left")
