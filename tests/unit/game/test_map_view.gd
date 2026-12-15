extends GutTest
## The map view turns clicks into commands: select your army, click a reachable tile, the army moves.

var view: MapView


func before_each() -> void:
	view = MapView.new()
	add_child_autofree(view)
	Game.start_new_game(Game.default_setup(4242))


func test_new_game_selects_the_players_army() -> void:
	var army: ArmyState = Game.core.state.get_army(view.selected_army)
	assert_not_null(army)
	assert_eq(army.owner, Game.core.state.current().id)


func test_clicking_a_reachable_tile_moves_the_army() -> void:
	var army: ArmyState = Game.core.state.get_army(view.selected_army)
	var reach: Pathfinder.Reach = Game.core.reach_of(army.id)
	var targets: Array[Vector2i] = []
	for place: Vector3i in reach.costs:
		if reach.can_reach(place) and place.z == view.world_index:
			targets.append(Vector2i(place.x, place.y))
	targets.sort()
	view._click(targets[0])
	assert_eq(army.pos.cell, targets[0])
	assert_eq(view.selected_army, army.id, "the army stays selected after moving")


func test_clicking_an_unreachable_tile_does_nothing() -> void:
	var army: ArmyState = Game.core.state.get_army(view.selected_army)
	var start: Vector2i = army.pos.cell
	var enemy: ArmyState = Game.core.state.armies_of(1)[0]
	view._click(enemy.pos.cell)
	assert_eq(army.pos.cell, start)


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
			assert_eq(Game.core.command_log.size(), before + 1, "the click sent a command")
			var move: MoveCommand = Game.core.command_log[before] as MoveCommand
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


func test_right_click_stacks_armies_and_shift_click_selects_them_together() -> void:
	var army: ArmyState = Game.core.state.get_army(view.selected_army)
	var reach: Pathfinder.Reach = Game.core.reach_of(army.id)
	var targets: Array[Vector2i] = []
	for place: Vector3i in reach.costs:
		if reach.can_reach(place) and place.z == view.world_index and Game.core.state.site_at(Pathfinder.pos_of(place)) == null:
			targets.append(Vector2i(place.x, place.y))
	targets.sort()
	var other: ArmyState = TestFixtures.add_army(Game.core, army.owner, targets[0], {"dawn_herald": 1})
	view.select_army(army.id)
	view._click(targets[0])
	assert_eq(view.selected_army, other.id, "a left click on your own army selects it")
	view.select_army(army.id)
	view._right_click(targets[0])
	assert_eq(army.pos.cell, targets[0], "a right click moves onto your own army")
	view._click(targets[0])
	assert_eq(view.selected_army, other.id, "clicking the tile again picks the next army on it")
	view._shift_click(targets[0])
	var chosen: Array[int] = view.selected_armies()
	chosen.sort()
	assert_eq(chosen, [army.id, other.id] if army.id < other.id else [other.id, army.id], "Shift+click selects both")


func test_right_click_on_the_selected_army_asks_for_its_troops() -> void:
	var army: ArmyState = Game.core.state.get_army(view.selected_army)
	watch_signals(view)
	view._right_click(army.pos.cell)
	assert_signal_emitted_with_parameters(view, "troops_requested", [army.id])


func test_a_moving_army_slides_and_an_attacker_is_shown_on_its_target() -> void:
	var army: ArmyState = Game.core.state.get_army(view.selected_army)
	var reach: Pathfinder.Reach = Game.core.reach_of(army.id)
	var targets: Array[Vector2i] = []
	for place: Vector3i in reach.costs:
		if reach.can_reach(place) and place.z == view.world_index and Vector2i(place.x, place.y) != army.pos.cell:
			targets.append(Vector2i(place.x, place.y))
	targets.sort()
	view._click(targets[0])
	assert_true(view._slides.has(army.id), "the card slides to its new tile")
	army.attack_target = WorldPos.at(0, Vector2i(1, 1))
	assert_true(MapView.shown_pos(army).equals(army.attack_target), "an army waiting to attack is shown in the battle")
	army.attack_target = null
