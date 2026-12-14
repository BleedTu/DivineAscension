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
	for cell: Vector2i in reach.costs:
		if reach.can_reach(cell):
			targets.append(cell)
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
