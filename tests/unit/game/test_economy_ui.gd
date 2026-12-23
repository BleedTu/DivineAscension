extends GutTest
## The focused tile and the economy on the screen: the status bar's two halves ([TileBar]), the windows about a tile
## ([TileWindow]), a region ([RegionWindow], [RegionPicture], [PopulationGraph]) and the economy ([EconomyWindow]).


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


func _buttons(under: Node, text: String) -> Array[Button]:
	var found: Array[Button] = []
	for child: Node in under.get_children():
		if child is Button and (child as Button).text == text:
			found.append(child as Button)
		found.append_array(_buttons(child, text))
	return found


func _click(on: Control, at: Vector2 = Vector2(2, 2)) -> void:
	var click: InputEventMouseButton = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = at
	on.gui_input.emit(click)


func test_the_halves_of_the_bar_stand_in_line_and_explain_themselves() -> void:
	var bar: TileBar = TileBar.new()
	add_child_autofree(bar)
	bar.show_tile(_home().pos, true)
	await wait_process_frames(2)
	var grids: Array[GridContainer] = [bar._facts, bar._goods, bar._people, bar._region_goods, bar._reasons]
	for grid: GridContainer in grids:
		assert_eq(grid.get_child_count() % TileBar.COLUMNS, 0)
		for column: int in TileBar.COLUMNS:
			var cell: Control = grid.get_child(column)
			assert_almost_eq(cell.global_position.x, (bar._goods.get_child(column) as Control).global_position.x, 1.0, "column %d of %s" % [column, grid.name])
			if cell is HBoxContainer:
				assert_ne(cell.tooltip_text, "", "every symbol says what it means")
	assert_string_contains(bar._ring.tooltip_text, "You")


func test_the_halves_open_their_windows() -> void:
	var bar: TileBar = TileBar.new()
	add_child_autofree(bar)
	bar.show_tile(_home().pos, false)
	watch_signals(bar)
	_click(bar._region)
	assert_signal_emitted_with_parameters(bar, "region_pressed", [0, _region()])
	_click(bar._region.get_parent().get_child(0) as Control)
	assert_signal_emit_count(bar, "tile_pressed", 1)


func test_the_tile_window_shows_every_kind_of_tile_and_sends_workers_home() -> void:
	var window: TileWindow = TileWindow.new()
	add_child_autofree(window)
	var state: GameState = Game.core.state
	for site: SiteState in state.sites.values():
		window.open(site.pos)
	for cell: int in range(0, 64, 5):
		window.open(WorldPos.at(0, Vector2i(cell, cell)))
		window.open(WorldPos.at(1, Vector2i(cell, cell)))
	var worked: Array = state.sites.values().filter(func(site: SiteState) -> bool: return site.worker_count() > 0 and site.pos.world == 0)
	assert_gt(worked.size(), 0)
	var mine: SiteState = worked[0]
	mine.owner = 0
	window.open(mine.pos)
	assert_eq(_buttons(window, "Close").size(), 1)
	_buttons(window, "Close")[0].pressed.emit()
	assert_eq(mine.worker_count(), 0)
	state.fog = true
	for player: PlayerState in state.players:
		player.explored.clear()
	window.open(mine.pos)
	assert_eq(window._title.text, "Unexplored")
	assert_eq(_buttons(window, "Region").size(), 0, "nothing is told of unexplored land")


func test_the_region_window_shows_every_region() -> void:
	var window: RegionWindow = RegionWindow.new()
	add_child_autofree(window)
	var map: RegionMap = Game.core.state.worlds[0].regions
	for region: int in map.list.size():
		window.open(0, region)
	Game.core.state.fog = true
	window.open(0, _region())
	assert_eq(window._title.text, RegionInfo.name_of(0, _region()))
	assert_true(window.visible)
	window.close()
	window.open(1, 0)
	assert_false(window.visible, "no regions below ground")


func test_a_click_on_the_small_map_finds_the_tile() -> void:
	var picture: RegionPicture = RegionPicture.new()
	picture.size = Vector2(420, 330)
	add_child_autofree(picture)
	picture.show_region(0, _region())
	var home: Vector2i = _home().pos.cell
	assert_eq(picture.cell_at(picture._rect_of(home).get_center()), home)
	assert_eq(picture.cell_at(Vector2(-5, 3)), Vector2i(-1, -1))
	assert_eq(picture._get_tooltip(picture._rect_of(home).get_center()), Game.content.get_site(_home().def_id).name)


func test_the_graph_points_at_months() -> void:
	var graph: PopulationGraph = PopulationGraph.new()
	graph.size = Vector2(400, 150)
	add_child_autofree(graph)
	assert_eq(graph.index_at(100.0), -1, "nothing to point at")
	Game.core.state.turn = 2
	graph.numbers = PackedInt32Array([290, 296, 301])
	assert_eq(graph.index_at(PopulationGraph.LEFT), 0)
	assert_eq(graph.index_at(400.0), 2)
	var now: String = Lang.t("%s, Year %d") % [Game.content.month_for_turn(2).name, Game.content.year_for_turn(2)]
	assert_eq(graph.month_of(2), now)
	var span: Vector2i = graph.span()
	assert_true(span.x < 290 and span.y > 301)


func test_the_economy_lists_your_regions_and_sorts_them() -> void:
	var state: GameState = Game.core.state
	var map: RegionMap = state.worlds[0].regions
	for site: SiteState in state.sites_on(0):
		if map.region_at(site.pos.cell) != _region() and not map.list[map.region_at(site.pos.cell)].ocean:
			site.owner = 0
	var window: EconomyWindow = EconomyWindow.new()
	add_child_autofree(window)
	window.open()
	assert_eq(window.lines()[0].place, Vector2i(0, _region()), "home comes first")
	assert_gt(window.lines().size(), 2)
	window.sort_by(2)
	var free: Array[int] = []
	for line: EconomyWindow.Line in window.lines():
		free.append(line.numbers[1])
	var ordered: Array[int] = free.duplicate()
	ordered.sort()
	ordered.reverse()
	assert_eq(free, ordered, "the most people first")
	window.sort_by(2)
	assert_eq(window.lines()[0].numbers[1], ordered[-1], "again: the other way round")
	window.sort_by(0)
	assert_lte(window.lines()[0].named, window.lines()[1].named)


func _sliders(under: Node) -> Array[HSlider]:
	var found: Array[HSlider] = []
	for child: Node in under.get_children():
		if child is HSlider:
			found.append(child as HSlider)
		found.append_array(_sliders(child))
	return found


func test_the_food_page_sets_who_gets_how_much() -> void:
	var state: GameState = Game.core.state
	var me: PlayerState = state.players[0]
	var army: ArmyState = state.armies_of(0)[0]
	army.units[0].fed = 40
	var window: EconomyWindow = EconomyWindow.new()
	add_child_autofree(window)
	window.open(EconomyWindow.FOOD)
	var sliders: Array[HSlider] = _sliders(window)
	assert_eq(sliders.map(func(slider: HSlider) -> float: return slider.max_value), [105.0, 105.0, 105.0, 130.0, 130.0], "all armies, one, all regions, one")
	sliders[0].value = 80
	sliders[0].drag_ended.emit(true)
	assert_eq(me.shares[Provision.ARMIES], Vector2i(80, Provision.EQUAL))
	window.refresh()
	assert_eq(_sliders(window)[1].value, 80.0, "one with no setting of its own follows")
	assert_eq(_buttons(window, "×").filter(func(button: Button) -> bool: return button.visible).size(), 0)
	_buttons(window, "Equal")[1].pressed.emit()
	assert_eq(me.shares[Provision.army_key(army.id)], Vector2i(Provision.AS_ALL, Provision.FIRST))
	window.refresh()
	for button: Button in _buttons(window, "×"):
		if button.visible:
			button.pressed.emit()
	assert_false(me.shares.has(Provision.army_key(army.id)), "back to what is set for all")
	assert_eq(EconomyWindow._next_rank(Provision.LAST, true), Provision.FIRST)
	assert_eq(EconomyWindow._next_rank(Provision.LAST, false), Provision.AS_ALL)


func test_the_upkeep_page_lists_the_buildings_that_need_it() -> void:
	var window: EconomyWindow = EconomyWindow.new()
	add_child_autofree(window)
	window.open(EconomyWindow.UPKEEP)
	assert_eq(_sliders(window).size(), 1, "none yet, but for all of them it can be set")
	var worked: Array = Game.core.state.sites.values().filter(func(site: SiteState) -> bool: return site.worker_count() > 0 and site.pos.world == 0)
	var mine: SiteState = worked[0]
	mine.owner = 0
	mine.kept = 0
	window.refresh()
	assert_eq(_sliders(window).size(), 2)
	assert_eq(RegionInfo.unpaid_text(mine), "Its upkeep was not paid: it makes only 50%")
	var bar: TileBar = TileBar.new()
	add_child_autofree(bar)
	bar.show_tile(mine.pos, false)
	watch_signals(bar)
	for cell: Node in bar._facts.get_children():
		if cell is HBoxContainer and (cell as HBoxContainer).tooltip_text.begins_with("Upkeep"):
			_click(cell as Control)
	assert_signal_emitted_with_parameters(bar, "economy_pressed", [EconomyWindow.UPKEEP])


func test_a_region_whose_people_obey_you_is_yours_without_a_site() -> void:
	var state: GameState = Game.core.state
	var map: RegionMap = state.worlds[0].regions
	_home().owner = GameState.NOBODY
	var levels: PackedByteArray = PackedByteArray()
	levels.resize(map.tiles.size())
	for tile: int in map.tiles_of(_region()):
		levels[tile] = 100
	map.set_strength(0, levels)
	assert_true(RegionInfo.own_regions().has(Vector2i(0, _region())))


func test_the_population_page_shows_the_classes_and_sets_their_taxes() -> void:
	var state: GameState = Game.core.state
	var window: EconomyWindow = EconomyWindow.new()
	add_child_autofree(window)
	window.open(EconomyWindow.PEOPLE)
	var page: PopulationPage = window.find_children("*", "PopulationPage", true, false)[0]
	assert_eq(page.rows.map(func(row: PopulationPage.Row) -> String: return row.kind.id), Array(ClassesDef.ORDER))
	assert_eq(page.rows[0].people, 1, "the hero rules")
	assert_eq(page.rows[4].people, Classes.commoners_in(Game.content, state, Vector2i(0, _region())))
	assert_eq(page.class_id, ClassesDef.COMMONERS)
	var sliders: Array[Node] = page.find_children("*", "HSlider", true, false)
	assert_eq(sliders.size(), ClassesDef.TAXED.size())
	var slider: HSlider = sliders[3]
	slider.value = 80
	slider.drag_ended.emit(true)
	assert_eq(state.players[0].taxes, {"commoners": 80} as Dictionary[String, int])
	page.chosen.emit(ClassesDef.COMMONERS, Vector2i(0, _region()))
	page = window.find_children("*", "PopulationPage", true, false)[-1]
	assert_eq(page.place, Vector2i(0, _region()))
	assert_eq(page.rows[3].people, 0, "soldiers belong to no region")
	var causes: Array = page.rows[4].reasons.map(func(reason: Classes.Reason) -> String: return reason.cause)
	assert_has(causes, Classes.TAX)


func test_every_class_can_be_looked_at_and_an_empty_throne_is_filled() -> void:
	var state: GameState = Game.core.state
	var army: ArmyState = state.armies_of(0)[0]
	var leader: UnitState = UnitState.create(state.new_id(), Game.content.get_unit("captain"))
	army.units.append(leader)
	army.units.append(UnitState.create(state.new_id(), Game.content.get_unit("slave")))
	state.worlds[0].regions.list[_region()].elites["human"] = 4
	for class_id: String in ClassesDef.ORDER:
		for place: Vector2i in [Classes.ALL, Vector2i(0, _region())] as Array[Vector2i]:
			var page: PopulationPage = PopulationPage.make(class_id, place)
			add_child_autofree(page)
			assert_gt(page.get_child_count(), 4, class_id)
	state.players[0].ruler = 0
	var home: Vector2i = Classes.regions_of(Game.content, Game.core.state, 0)[0]
	var angry: ClassMood = Classes.fresh(Game.content, "", ClassesDef.COMMONERS)
	angry.happiness = 10
	angry.rebellion = 5000
	Game.core.state.worlds[home.x].regions.list[home.y].moods[ClassesDef.COMMONERS] = angry
	var angry_page: PopulationPage = PopulationPage.make(ClassesDef.COMMONERS, home)
	add_child_autofree(angry_page)
	var unrest: String = _texts(angry_page)
	assert_string_contains(unrest, "Loyalty -1 a month")
	assert_string_contains(unrest, "Rebellion grows by 8.0% a month: complete in 7 months")
	Game.core.state.worlds[home.x].regions.list[home.y].moods.clear()
	var throne: PopulationPage = PopulationPage.make("", Classes.ALL)
	add_child_autofree(throne)
	assert_eq(throne.class_id, ClassesDef.RULER, "an empty throne comes first")
	var crowns: Array[Button] = _buttons(throne, "Crown")
	assert_eq(crowns.size(), 2)
	crowns[1].pressed.emit()
	assert_eq(state.players[0].ruler, leader.id)


func test_a_hamlet_grows_from_its_window() -> void:
	var state: GameState = Game.core.state
	var region: int = _region()
	var free: Vector2i = Vector2i(-1, -1)
	var map: RegionMap = state.worlds[0].regions
	for tile: int in map.tiles_of(region):
		var cell: Vector2i = Vector2i(tile % map.width, floori(float(tile) / map.width))
		if free.x < 0 and state.site_at(WorldPos.at(0, cell)) == null:
			free = cell
	var hamlet: SiteState = SiteState.create(state.new_id(), Game.content.get_site("hamlet"), WorldPos.at(0, free))
	hamlet.owner = 0
	state.sites[hamlet.id] = hamlet
	for resource_id: String in ["gold", "wood", "stone"]:
		state.players[0].resources[resource_id] = 500
	var window: TileWindow = TileWindow.new()
	add_child_autofree(window)
	window.open(hamlet.pos)
	var grow: Array[Button] = _buttons(window, "Grow")
	assert_eq(grow.size(), 1)
	assert_false(grow[0].disabled, grow[0].tooltip_text)
	grow[0].pressed.emit()
	assert_eq(hamlet.growing, 5)
	window.refresh()
	assert_true(_buttons(window, "Grow")[0].disabled)
	assert_string_contains(RegionInfo.site_status(hamlet), "Village")
	var land: LandWindow = LandWindow.new()
	add_child_autofree(land)
	land.open(-1, hamlet.id)
	assert_gt(_buttons(land, "Grow").size(), 0, "the land window lists it too")


## All the words shown under [param node].
func _texts(node: Node) -> String:
	var said: String = (node as Label).text + "\n" if node is Label else ""
	for child: Node in node.get_children():
		said += _texts(child)
	return said
