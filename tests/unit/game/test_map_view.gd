extends GutTest
## The map view turns clicks into commands: right click selects, left click draws the way, a second one goes it.

var view: MapView


func before_each() -> void:
	view = MapView.new()
	add_child_autofree(view)
	Game.start_new_game(Game.default_setup(4242, "", 128))


func test_new_game_selects_the_players_army() -> void:
	var army: ArmyState = Game.core.state.get_army(view.selected_army)
	assert_not_null(army)
	assert_eq(army.owner, Game.core.state.current().id)


## The tiles of the world shown [param army] can walk to this month, in order.
func _reachable(army: ArmyState) -> Array[Vector2i]:
	var reach: Pathfinder.Reach = Game.core.reach_of(army.id)
	var found: Array[Vector2i] = []
	for place: Vector3i in reach.costs:
		if reach.can_reach(place) and place.z == view.world_index and Game.core.state.site_at(Pathfinder.pos_of(place)) == null:
			found.append(Vector2i(place.x, place.y))
	found.sort()
	return found


func test_the_first_click_draws_the_way_and_the_second_goes_it() -> void:
	var army: ArmyState = Game.core.state.get_army(view.selected_army)
	var reach: Pathfinder.Reach = Game.core.reach_of(army.id)
	var targets: Array[Vector2i] = []
	for place: Vector3i in reach.costs:
		if reach.can_reach(place) and place.z == view.world_index:
			targets.append(Vector2i(place.x, place.y))
	targets.sort()
	var home: Vector2i = army.pos.cell
	watch_signals(view)
	view._click(targets[0])
	assert_eq(army.pos.cell, home, "one click only shows the way")
	assert_signal_emitted(view, "routes_changed")
	assert_true(view.has_route())
	assert_eq(view.route_of(army.id).cost, reach.cost_to(Vector3i(targets[0].x, targets[0].y, 0)))
	view._click(targets[0])
	assert_eq(army.pos.cell, targets[0])
	assert_false(view.has_route(), "it arrived")
	assert_eq(view.selected_army, army.id, "the army stays selected after moving")


func test_clicking_an_unreachable_tile_does_not_move_there() -> void:
	var army: ArmyState = Game.core.state.get_army(view.selected_army)
	var start: Vector2i = army.pos.cell
	var enemy: ArmyState = Game.core.state.armies_of(1)[0]
	view._click(enemy.pos.cell)
	assert_eq(army.pos.cell, start)
	assert_false(view.has_route(), "nobody knows the way through unexplored land")


func test_right_click_style_deselect() -> void:
	view.select_army(-1)
	assert_eq(view.selected_army, -1)
	view.select_next_army()
	assert_ne(view.selected_army, -1, "Tab selects an army again")


func test_clicking_a_guarded_site_in_range_attacks_it() -> void:
	var army: ArmyState = Game.core.state.get_army(view.selected_army)
	for _month: int in 12:
		var reach: Pathfinder.Reach = Game.core.reach_of(army.id)
		var targets: Array[Vector2i] = []
		for place: Vector3i in reach.attack_from:
			if place.z == view.world_index:
				targets.append(Vector2i(place.x, place.y))
		if not targets.is_empty():
			targets.sort()
			var before: int = Game.core.command_log.size()
			view._click(targets[0])
			view._click(targets[0])
			assert_eq(Game.core.command_log.size(), before + 2, "the first click planned the way, the second sent a command")
			var move: MoveCommand = Game.core.command_log[before + 1] as MoveCommand
			assert_not_null(move)
			assert_eq(move.target.cell, targets[0])
			return
		# Walk toward the nearest guard: the bot's choice of path is good enough here.
		ConquestBot.play_turn(Game.core, Game.core.state.current().id)
		ConquestBot.run_ai_turns(Game.core)
		army = Game.core.state.armies_of(0)[0]
		view.select_army(army.id)
	fail_test("no attack came into range")


func test_owner_colors_are_grey_for_neutrals() -> void:
	assert_eq(MapView.owner_color(GameState.NEUTRAL), MapView.NEUTRAL_COLOR)
	assert_ne(MapView.owner_color(0), MapView.NEUTRAL_COLOR)


func test_right_click_selects_and_left_click_goes_onto_your_own_army() -> void:
	var army: ArmyState = Game.core.state.get_army(view.selected_army)
	var target: Vector2i = _reachable(army)[0]
	var other: ArmyState = TestFixtures.add_army(Game.core, army.owner, target, {"dawn_herald": 1})
	watch_signals(view)
	view._right_click(target)
	assert_eq(view.selected_army, other.id, "a right click selects another army")
	assert_signal_not_emitted(view, "troops_requested")
	view._right_click(target)
	assert_signal_emitted_with_parameters(view, "troops_requested", [other.id])
	view._right_click(army.pos.cell)
	view._click(target)
	view._click(target)
	assert_eq(army.pos.cell, target, "it joins the other one")
	view._shift_click(target)
	var chosen: Array[int] = view.selected_armies()
	chosen.sort()
	assert_eq(chosen, [army.id, other.id] if army.id < other.id else [other.id, army.id], "Shift+click selects both")


func test_right_click_on_the_ground_drops_the_way_then_the_selection() -> void:
	var army: ArmyState = Game.core.state.get_army(view.selected_army)
	var targets: Array[Vector2i] = _reachable(army)
	view._click(targets[0])
	view._right_click(targets[1])
	assert_false(view.has_route())
	assert_eq(view.selected_army, army.id)
	view._right_click(targets[1])
	assert_eq(view.selected_army, -1)


func test_a_left_click_focuses_any_tile_and_a_right_click_lets_go() -> void:
	var army: ArmyState = Game.core.state.get_army(view.selected_army)
	var ground: Vector2i = _reachable(army)[0]
	view.select_army(-1)
	view._click(ground)
	assert_eq(view.focused.cell if view.focused != null else Vector2i(-1, -1), ground)
	assert_eq(view.selected_army, -1)
	view._right_click(ground)
	assert_null(view.focused, "the status bar follows the mouse again")
	view.select_army(army.id)
	view._click(ground)
	assert_eq(view.focused.cell, ground, "drawing a way there focuses it too")
	assert_true(view.has_route())


func test_a_right_click_on_a_site_asks_for_all_about_it() -> void:
	var state: GameState = Game.core.state
	var home: SiteState = state.get_site(state.current().home_site)
	for army: ArmyState in state.armies_at(home.pos):
		state.armies.erase(army.id)
	view.select_army(-1)
	watch_signals(view)
	view._right_click(home.pos.cell)
	assert_signal_emit_count(view, "tile_requested", 1)
	assert_eq(view.focused.cell, home.pos.cell)
	for site: SiteState in state.sites_on(0):
		if not Sight.explored(state, state.current().id, site.pos):
			view._right_click(site.pos.cell)
			break
	assert_signal_emit_count(view, "tile_requested", 1, "a site nobody told you of stays secret")


func test_a_long_way_is_walked_month_by_month() -> void:
	Game.core.state.fog = false
	var army: ArmyState = Game.core.state.get_army(view.selected_army)
	var target: WorldPos = null
	var route: Route = null
	for x: int in 12:
		target = WorldPos.at(0, army.pos.cell + Vector2i(x - 6, 6))
		if Game.core.state.worlds[0].in_bounds(target.cell) and Game.core.state.site_at(target) == null and Game.core.state.armies_at(target).is_empty():
			route = Route.find(Game.content, Game.core.state, army, target)
		if route != null and route.length() > 1:
			break
	assert_not_null(route)
	view._click(target.cell)
	view._click(target.cell)
	var stop: Vector3i = route.start
	for index: int in route.steps.size():
		if route.months[index] == 1:
			stop = route.steps[index]
	assert_eq(Pathfinder.node(army.pos), stop, "as far as this month goes")
	assert_true(view.has_route(), "the rest stays planned")
	watch_signals(Game)
	army.ap = 0
	view._refresh_reach()
	view.advance()
	assert_signal_emitted(Game, "command_refused")
	assert_true(view.has_route())
	army.ap = 1000
	view._refresh_reach()
	view.advance()
	assert_true(army.pos.equals(target))
	assert_false(view.has_route())


func test_troops_without_a_commander_are_not_in_the_list_and_plan_no_way() -> void:
	var army: ArmyState = Game.core.state.get_army(view.selected_army)
	var guard: ArmyState = TestFixtures.add_army(Game.core, army.owner, army.pos.cell, {"dawn_archer": 4})
	var list: ArmyList = ArmyList.new()
	list.map_view = view
	add_child_autofree(list)
	list.refresh()
	assert_eq(list.rows.get_child_count(), 2, "the commander and the builder only")
	var target: Vector2i = _reachable(army)[0]
	guard.pos = WorldPos.at(0, target)
	view._right_click(target)
	assert_eq(view.selected_army, guard.id, "they can still be picked on the map")
	list.refresh()
	assert_eq(list.rows.get_child_count(), 0)
	view._click(target + Vector2i(1, 0))
	assert_false(view.has_route())


func _press(row: Control, button: MouseButton, twice: bool = false) -> void:
	var click: InputEventMouseButton = InputEventMouseButton.new()
	click.button_index = button
	click.pressed = true
	click.double_click = twice
	row.gui_input.emit(click)


func test_double_click_in_the_list_shows_the_army_wherever_it_is_and_right_click_its_troops() -> void:
	var army: ArmyState = Game.core.state.get_army(view.selected_army)
	var list: ArmyList = ArmyList.new()
	list.map_view = view
	add_child_autofree(list)
	list.refresh()
	view.show_world(1)
	watch_signals(view)
	_press(list.rows.get_child(0) as Control, MOUSE_BUTTON_LEFT, true)
	assert_eq(view.world_index, army.pos.world)
	assert_signal_emitted_with_parameters(view, "look_requested", [view.cell_center(army.pos.cell)])
	_press(list.rows.get_child(0) as Control, MOUSE_BUTTON_RIGHT)
	assert_signal_emitted_with_parameters(view, "troops_requested", [army.id])


func test_the_building_under_the_mouse_blinks_but_is_never_fainter_than_before() -> void:
	for fits: bool in [true, false]:
		var least: float = 1.0
		var most: float = 0.0
		for step: int in 200:
			var alpha: float = MapView.ghost_alpha(fits, step * 0.05)
			least = minf(least, alpha)
			most = maxf(most, alpha)
		assert_almost_eq(least, 0.8 if fits else 0.35, 0.01, "as faint as it always was at the least")
		assert_almost_eq(most, 1.0 if fits else 0.7, 0.01)


func test_the_list_shows_eight_commanders_and_the_wheel_scrolls_the_others() -> void:
	var army: ArmyState = Game.core.state.get_army(view.selected_army)
	var list: ArmyList = ArmyList.new()
	list.map_view = view
	add_child_autofree(list)
	list.refresh()
	var two: float = list.size.y
	var last: ArmyState = null
	for _i: int in 10:
		last = TestFixtures.add_army(Game.core, army.owner, army.pos.cell, {"captain": 1})
	list.refresh()
	assert_eq(list.rows.get_child_count(), 12)
	await wait_physics_frames(3)
	# The selected one, the first, is higher: it shows what its commander wears.
	var tops: Array[float] = []
	for card: Node in list.rows.get_children():
		tops.append((card as Control).position.y)
	var row: float = tops[2] - tops[1]
	assert_gt(tops[1], row)
	assert_almost_eq(list.size.y, tops[8] - ArmyList.GAP, 1.0, "as high as eight")
	assert_almost_eq(two, tops[2] - ArmyList.GAP, 1.0, "or as all there are")
	var wheel: InputEventMouseButton = InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	assert_true(list.wheel(wheel))
	assert_eq(list.scroll_vertical, roundi(row), "one notch is one commander")
	for _i: int in 10:
		assert_true(list.wheel(wheel), "at the end it still keeps the wheel to itself")
	assert_almost_eq(float(list.scroll_vertical), row * 4.0, 1.0)
	assert_false(list.mouse_force_pass_scroll_events, "nothing goes through to the map")
	list.refresh()
	await wait_physics_frames(3)
	assert_almost_eq(float(list.scroll_vertical), row * 4.0, 1.0, "it stays where it was scrolled")
	view.select_army(army.id)
	list.scroll_vertical = 0
	view.select_army(last.id)
	list.refresh()
	await wait_physics_frames(3)
	var card: Control = list.rows.get_child(11)
	assert_almost_eq(list.scroll_vertical + list.size.y, card.position.y + card.size.y, 1.0, "the one just selected is in sight")
	wheel.button_index = MOUSE_BUTTON_LEFT
	assert_false(list.wheel(wheel))


func test_chests_show_where_items_lie_and_hop_now_and_then() -> void:
	var state: GameState = Game.core.state
	var army: ArmyState = state.get_army(view.selected_army)
	var free: WorldPos = WorldPos.at(army.pos.world, army.pos.cell + Vector2i(1, 0))
	state.drop(army.pos, [ItemState.create(state.new_id(), "iron_helm")] as Array[ItemState])
	state.drop(free, [ItemState.create(state.new_id(), "iron_helm"), ItemState.create(state.new_id(), "copper_ring")] as Array[ItemState])
	view._drawn = Rect2i(army.pos.cell - Vector2i(4, 4), Vector2i(9, 9))
	view._lay_chests()
	assert_eq(view._chests.marks.size(), 2)
	var small: ChestMarks.Mark = null
	var large: ChestMarks.Mark = null
	for mark: ChestMarks.Mark in view._chests.marks:
		if view._inner(army.pos.cell).encloses(mark.rect):
			small = mark
		elif view._inner(free.cell).encloses(mark.rect):
			large = mark
	assert_not_null(small)
	assert_not_null(large)
	if small != null and large != null:
		assert_lt(small.rect.size.x, large.rect.size.x, "small in the corner of an army's card")
		assert_eq([small.count, large.count], [0, 2])
	assert_eq(ChestMarks.hop(0.0), 0.0)
	assert_gt(ChestMarks.hop(ChestMarks.HOP * 0.3), 0.15)
	assert_eq(ChestMarks.hop(2.0), 0.0, "still most of the time")
	state.ground.clear()
	view._lay_chests()
	assert_true(view._chests.marks.is_empty())


func test_a_moving_army_slides_and_an_attacker_is_shown_on_its_target() -> void:
	var army: ArmyState = Game.core.state.get_army(view.selected_army)
	var reach: Pathfinder.Reach = Game.core.reach_of(army.id)
	var targets: Array[Vector2i] = []
	for place: Vector3i in reach.costs:
		if reach.can_reach(place) and place.z == view.world_index and Vector2i(place.x, place.y) != army.pos.cell:
			targets.append(Vector2i(place.x, place.y))
	targets.sort()
	view._click(targets[0])
	view._click(targets[0])
	assert_true(view._slides.has(army.id), "the card slides to its new tile")
	army.attack_target = WorldPos.at(0, Vector2i(1, 1))
	assert_true(MapView.shown_pos(army).equals(army.attack_target), "an army waiting to attack is shown in the battle")
	army.attack_target = null


func test_the_reach_of_the_home_shows_only_when_its_tile_is_clicked() -> void:
	var home: SiteState = Game.core.state.get_site(Game.core.state.current().home_site)
	view.focus(null)
	view.select_army(Game.core.state.armies_of(0)[0].id)
	assert_eq(view.selected_site, home.id, "the hero stands in it")
	assert_null(view.reaching_site())
	view.focus(home.pos)
	assert_eq(view.reaching_site(), home)
	view.focus(null)
	view.select_army(-1)
	view.select_site(home.id)
	assert_eq(view.reaching_site(), home)
	view.select_army(Game.core.state.armies_of(0)[0].id)
	home.def_id = "guard_tower"
	Game.core.state.current().home_site = -1
	assert_eq(view.reaching_site(), home, "a tower shows it with its soldiers selected")
