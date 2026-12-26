extends GutTest
## The map's interface: the world bar's planets (the first world in the middle, subworlds beside their parent,
## a click shows the world), the recruit window (recruiting from it), and the commander cards' troops x / max.

var view: MapView
var hud: Hud


func before_each() -> void:
	view = MapView.new()
	add_child_autofree(view)
	hud = Hud.new()
	hud.map_view = view
	add_child_autofree(hud)
	Game.start_new_game(Game.default_setup(4242, "", 128))


func test_the_first_world_stands_in_the_middle_with_its_subworlds_beside_it() -> void:
	var state: GameState = Game.core.state
	var mortal: int = state.world_index_of("mortal_realm")
	var cloud: int = state.world_index_of("cloud_realm")
	var under: int = state.world_index_of("underworld")
	var hell: int = state.world_index_of("hell")
	var order: Array[int] = WorldPlanet.bar_order(Game.content, state, [mortal, cloud, under, hell])
	assert_eq(order, [cloud, mortal, under, hell] as Array[int], "above on the left, beneath on the right, Hell to its side")
	assert_eq(WorldPlanet.bar_order(Game.content, state, [cloud]), [cloud] as Array[int], "a subworld alone stands alone")
	assert_eq(WorldPlanet.bar_order(Game.content, state, [] as Array[int]), [] as Array[int])


func test_the_bar_shows_a_planet_for_each_world_and_a_click_goes_there() -> void:
	var bar: WorldBar = hud._world_bar
	bar.refresh()
	var planets: Array[WorldBar.Planet] = []
	for child: Node in bar._row.get_children():
		if child is WorldBar.Planet:
			planets.append(child)
	assert_eq(planets.size(), MapView.shown_worlds().size())
	var under: int = Game.core.state.world_index_of("underworld")
	for planet: WorldBar.Planet in planets:
		assert_not_null(planet.texture, "every world has a planet")
		if planet.world == under:
			var click: InputEventMouseButton = InputEventMouseButton.new()
			click.button_index = MOUSE_BUTTON_LEFT
			click.pressed = true
			planet.gui_input.emit(click)
	assert_eq(view.world_index, under)
	assert_string_contains(bar.tooltip_of(under), "Beneath")


func test_recruiting_from_the_window() -> void:
	var state: GameState = Game.core.state
	var player: PlayerState = state.current()
	player.resources["gold"] = 1000
	player.resources["iron"] = 100
	var before: int = _units_of(state, player.id)
	hud.open_recruit()
	var window: RecruitWindow = hud._recruit_window
	assert_true(window.visible)
	assert_true(RecruitWindow.recruit_sites().has(state.get_site(window.site_id)))
	var bought: bool = false
	for row: Button in _rows(window.body):
		if not row.disabled and not bought:
			row.pressed.emit()
			bought = true
	assert_true(bought, "something can be recruited with money to spare")
	assert_gt(_units_of(state, player.id), before, "recruits joined, or a new army came")


func test_ten_units_are_in_sight_in_the_recruit_window() -> void:
	var player: PlayerState = Game.core.state.current()
	player.offers = PackedStringArray()
	for offer: MercenaryDef in Game.content.mercenaries_for(player.faction_id):
		player.offers.append(offer.id)
	hud.open_recruit()
	var window: RecruitWindow = hud._recruit_window
	await wait_process_frames(3)
	var scroll: ScrollContainer = window.body.find_children("*", "ScrollContainer", true, false)[0]
	var seen: int = 0
	for row: Button in _rows(scroll):
		assert_lte(row.get_combined_minimum_size().x, RecruitWindow.WIDTH, "nothing sticks out")
		seen += 1 if scroll.get_global_rect().encloses(row.get_global_rect()) else 0
	assert_gte(seen, 10, "of %d" % _rows(scroll).size())
	assert_lte(window._panel.size.y, window.get_viewport_rect().size.y, "and the window fits the screen")
	# With few or many to recruit it has one size, and the list ends level with the map.
	var tall: float = window._panel.size.y
	player.offers = PackedStringArray()
	window.refresh()
	await wait_process_frames(3)
	assert_eq(window._panel.size.y, tall)
	var map: Control = window.body.find_children("*", "PlacesMap", true, false)[0]
	scroll = window.body.find_children("*", "ScrollContainer", true, false)[0]
	assert_almost_eq((map.get_parent() as Control).get_global_rect().end.y, (scroll.get_parent().get_parent() as Control).get_global_rect().end.y, 0.5)
	window.close()


func test_a_commander_card_shows_troops_of_its_leadership() -> void:
	var state: GameState = Game.core.state
	var army: ArmyState = state.armies_of(state.current().id)[0]
	view.select_army(army.id)
	var list: ArmyList = hud._army_list
	var text: String = ""
	for label: Label in _labels(list):
		text += label.text
	assert_string_contains(text, "%d / %d" % [Leadership.used(Game.content, army), Leadership.of(Game.content, army)])


func test_the_map_does_not_zoom_while_a_window_is_open() -> void:
	var camera: MapCamera = MapCamera.new()
	add_child_autofree(camera)
	var wheel: InputEventMouseButton = InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	assert_false(ModalPanel.any_open(get_tree()))
	hud.open_recruit()
	assert_true(ModalPanel.any_open(get_tree()), "the recruit window counts as open")
	camera.paused = ModalPanel.any_open(get_tree())
	var before: Vector2 = camera.zoom
	camera._unhandled_input(wheel)
	assert_eq(camera.zoom, before, "the wheel scrolls the window, not the map")
	hud._recruit_window.close()
	assert_false(ModalPanel.any_open(get_tree()))


func test_the_controls_help_is_hidden_until_asked_for() -> void:
	var was: bool = UserSettings.show_controls
	hud.show_controls(false, false)
	assert_false(hud._help.visible)
	hud.show_controls(true, false)
	assert_true(hud._help.visible)
	UserSettings.show_controls = was


func _units_of(state: GameState, player_id: int) -> int:
	var count: int = 0
	for army: ArmyState in state.armies_of(player_id):
		count += army.units.size()
	return count


func _rows(node: Node) -> Array[Button]:
	var found: Array[Button] = []
	for child: Node in node.get_children():
		if child is Button and (child as Button).flat:
			found.append(child)
		found.append_array(_rows(child))
	return found


func _labels(node: Node) -> Array[Label]:
	var found: Array[Label] = []
	for child: Node in node.get_children():
		if child is Label:
			found.append(child)
		found.append_array(_labels(child))
	return found


func test_the_game_fills_a_window_of_any_shape() -> void:
	assert_eq(str(ProjectSettings.get_setting("display/window/stretch/aspect")), "expand", "no black bars at the sides")
