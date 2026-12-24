extends GutTest
## The map in the recruit window ([PlacesMap]): the chosen place in the middle, a glide to another one, and choosing by a click.

var map: PlacesMap
var places: Array[SiteState] = []


func before_each() -> void:
	var rows: PackedStringArray = PackedStringArray()
	for _i: int in 30:
		rows.append("p".repeat(30))
	Game.core = TestFixtures.arena(rows, 1)
	places = [TestFixtures.add_site(Game.core, "citadel", Vector2i(5, 5), 0), TestFixtures.add_site(Game.core, "town", Vector2i(11, 7), 0),
		TestFixtures.add_site(Game.core, "town", Vector2i(25, 25), 0)]
	PlacesMap._seen_world = -1
	PlacesMap._zoom = 3
	map = PlacesMap.new()
	add_child_autofree(map)
	map.size = Vector2(340, 170)
	map.show_places(places, places[0])


func after_each() -> void:
	Game.core = null


func _click(at: Vector2, down: bool, button: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = button
	event.pressed = down
	event.position = at
	map._gui_input(event)


func test_the_chosen_place_is_in_the_middle_and_the_map_glides_to_the_next() -> void:
	assert_eq(map.cell_at(map.size * 0.5), Vector2i(5, 5))
	map.show_places(places, places[2])
	map._process(0.03)
	assert_ne(map.cell_at(map.size * 0.5), Vector2i(25, 25), "on its way")
	for _i: int in 20:
		map._process(0.03)
	assert_eq(map.cell_at(map.size * 0.5), Vector2i(25, 25))


func test_a_click_on_a_place_chooses_it_and_a_drag_does_not() -> void:
	watch_signals(map)
	var there: Vector2 = map._rect_of(Vector2i(11, 7)).get_center()
	_click(there, true)
	_click(there, false)
	assert_signal_emitted_with_parameters(map, "place_chosen", [places[1].id])
	var before: Vector2 = map._middle
	_click(there, true)
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = there + Vector2(-36, 0)
	motion.relative = Vector2(-36, 0)
	map._gui_input(motion)
	_click(motion.position, false)
	assert_signal_emit_count(map, "place_chosen", 1)
	assert_almost_eq(map._middle.x, before.x + 2.0, 0.01, "two tiles further")


func test_the_wheel_zooms_around_the_mouse() -> void:
	var at: Vector2 = Vector2(60, 40)
	var cell: Vector2i = map.cell_at(at)
	_click(at, true, MOUSE_BUTTON_WHEEL_UP)
	assert_eq(PlacesMap._zoom, 4)
	assert_eq(map.cell_at(at), cell)
	for _i: int in 9:
		_click(at, true, MOUSE_BUTTON_WHEEL_DOWN)
	assert_eq(PlacesMap._zoom, 0, "and stops at the smallest")
