extends GutTest
## The month's end is worked out on another thread while the picture goes on ([method Game.begin_end_turn]): what comes of it is the same, and
## nobody can touch the game meanwhile.


func _kinds(events: Array[GameEvent]) -> Array:
	return events.map(func(event: GameEvent) -> String: return event.type)


func test_the_months_are_the_same_as_at_once() -> void:
	var setup: GameSetup = Game.default_setup(51, "", 64)
	var told: Array[Array] = []
	var hear: Callable = func(events: Array[GameEvent]) -> void: told.append(_kinds(events))
	Game.start_new_game(setup)
	Game.events_happened.connect(hear)
	var at_once: Array[String] = []
	for _month: int in 4:
		assert_true(Game.end_turn())
		at_once.append(Game.core.state.checksum())
	Game.start_new_game(setup)
	for month: int in 4:
		assert_true(await Game.begin_end_turn())
		assert_eq(Game.core.state.checksum(), at_once[month], "month %d" % month)
	Game.events_happened.disconnect(hear)
	assert_eq(told.slice(4), told.slice(0, 4), "and the same news")


func test_nobody_touches_the_game_meanwhile() -> void:
	Game.start_new_game(Game.default_setup(52, "", 64))
	var order: Array[String] = []
	var began: Callable = func() -> void: order.append("began")
	var done: Callable = func() -> void: order.append("done")
	var news: Callable = func(_events: Array[GameEvent]) -> void: order.append("news")
	Game.month_began.connect(began)
	Game.month_worked_out.connect(done)
	Game.events_happened.connect(news)
	Game.call("begin_end_turn")
	assert_true(Game.busy)
	assert_true(get_tree().paused, "everything stands still")
	assert_false(Game.end_turn(), "not twice")
	assert_false(await Game.begin_end_turn(), "not twice")
	assert_false(Game.submit(EndTurnCommand.create(0)))
	assert_false(await Game.begin_new_game(Game.default_setup(53, "", 64)), "no other game now")
	assert_eq(Game.core.state.turn, 0)
	await Game.events_happened
	Game.month_began.disconnect(began)
	Game.month_worked_out.disconnect(done)
	Game.events_happened.disconnect(news)
	assert_eq(order, ["began", "done", "news"] as Array[String])
	assert_eq(Game.core.state.turn, 1)
	assert_false(Game.busy)
	assert_false(get_tree().paused)
	assert_true(Game.end_turn(), "and on it goes")


func test_an_hourglass_shows_and_only_the_map_can_be_moved() -> void:
	Game.start_new_game(Game.default_setup(54, "", 64))
	var camera: MapCamera = MapCamera.new()
	add_child_autofree(camera)
	var glass: MonthSign = MonthSign.new()
	glass.camera = camera
	add_child_autofree(glass)
	assert_false(glass.visible)
	Game.month_began.emit()
	assert_true(glass.visible)
	assert_false(glass._glass.visible, "a short month needs no hourglass")
	assert_eq(glass._cover.mouse_filter, Control.MOUSE_FILTER_STOP, "no click gets through")
	assert_eq(camera.process_mode, Node.PROCESS_MODE_ALWAYS)
	var wheel: InputEventMouseButton = InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	var near: float = camera.zoom.x
	glass._cover.gui_input.emit(wheel)
	assert_gt(camera.zoom.x, near, "but the wheel still zooms")
	glass._process(MonthSign.DELAY + 0.01)
	assert_true(glass._glass.visible)
	Game.month_worked_out.emit()
	assert_false(glass.visible)
	assert_eq(camera.process_mode, Node.PROCESS_MODE_INHERIT)


func test_the_sand_runs_through_and_then_the_glass_turns() -> void:
	assert_eq(MonthSign.state_at(0.0), Vector2(0.0, 0.0))
	assert_almost_eq(MonthSign.state_at(MonthSign.RUNS * 0.5).x, 0.5, 0.001)
	assert_almost_eq(MonthSign.state_at(MonthSign.RUNS + MonthSign.TURNS * 0.5).y, 0.5, 0.001)
	assert_eq(MonthSign.state_at(MonthSign.RUNS + MonthSign.TURNS * 0.5).x, 1.0)
	assert_almost_eq(MonthSign.state_at(MonthSign.RUNS + MonthSign.TURNS + 0.001).x, 0.0, 0.01, "and from the start")


func test_the_lit_sites_are_found_by_world() -> void:
	Game.start_new_game(Game.default_setup(55, "", 64))
	var state: GameState = Game.core.state
	var found: Array[Array] = LightMap.glows_by_world(Game.content, state)
	assert_eq(found.size(), state.worlds.size())
	var lit: int = 0
	for site: SiteState in state.sites.values():
		var glow: Color = Game.content.get_site(site.def_id).glow
		if glow.a > 0.0:
			lit += 1
			assert_true(found[site.pos.world].has([site.pos.cell, glow]))
	var all: int = 0
	for here: Array in found:
		all += here.size()
	assert_eq(all, lit)
	assert_gt(lit, 0)
	var home: SiteState = state.get_site(state.players[0].home_site)
	state.remove_site(home.id)
	assert_false(LightMap.glows_by_world(Game.content, state)[0].has([home.pos.cell, Game.content.get_site(home.def_id).glow]), "one that is gone lights nothing")
