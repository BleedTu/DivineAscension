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
	assert_eq(farm_rows.size(), 1, "only the farm stands on this ground")
	farm_rows[0].pressed.emit()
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
