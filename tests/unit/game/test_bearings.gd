extends GutTest
## Where the camera lands on another world ([Bearings]), and the cards that point to what the player has ([WayPointers]).

var state: GameState
var sea: int


func before_each() -> void:
	Game.start_new_game(Game.default_setup(7, "sunken_cult", 64))
	state = Game.core.state
	sea = state.world_index_of("underwater")


func after_all() -> void:
	Game.start_new_game(Game.default_setup(1, "", 64))


func _forget(world: int) -> void:
	state.players[0].explored[world].fill(0)


func _mark(world: int, cell: Vector2i) -> void:
	state.players[0].explored[world][cell.y * state.worlds[world].width + cell.x] = 1


func _land(world: int, from: int, cell: Vector2i, last: Vector2i = Bearings.NOWHERE) -> Vector2i:
	return Bearings.landing(Game.content, state, world, from, cell, last)


func test_straight_beneath_when_that_is_known() -> void:
	assert_true(Bearings.stacked(Game.content, state, 0, sea))
	_forget(sea)
	_mark(sea, Vector2i(20, 20))
	assert_eq(_land(sea, 0, Vector2i(22, 21), Vector2i(40, 40)), Vector2i(22, 21))


func test_else_where_they_looked_last_then_to_their_own() -> void:
	_forget(sea)
	_mark(sea, Vector2i(40, 40))
	assert_eq(_land(sea, 0, Vector2i(5, 60), Vector2i(41, 40)), Vector2i(41, 40))
	var place: WorldPos = Bearings.nearest(Bearings.own_places(state, sea), Vector2i(5, 60))
	assert_not_null(place, "the pens")
	assert_eq(_land(sea, 0, Vector2i(5, 60)), place.cell)


func test_else_to_the_nearest_land_they_know() -> void:
	var hell: int = state.world_index_of("hell")
	_forget(hell)
	assert_eq(_land(hell, 0, Vector2i(3, 3)), Vector2i(state.worlds[hell].width >> 1, state.worlds[hell].height >> 1), "nobody was ever there")
	_mark(hell, Vector2i(9, 4))
	assert_eq(_land(hell, 0, Vector2i(3, 3)), Vector2i(9, 4))


func test_cards_point_to_what_is_out_of_sight() -> void:
	var view: MapView = MapView.new()
	add_child_autofree(view)
	var army: ArmyState = state.armies_of(0)[0]
	view.select_army(army.id)
	var at: Vector2 = view.cell_center(army.pos.cell)
	assert_true(WayPointers.aims_of(view, at, Vector2(800, 600)).is_empty(), "it is on the screen")
	var aims: Array[WayPointers.Aim] = WayPointers.aims_of(view, view.cell_center(Vector2i(2, 62)), Vector2(400, 300))
	assert_eq(aims.size(), 1)
	assert_true(aims[0].pos.equals(army.pos))
	assert_eq(aims[0].tiles, Bearings.gap(army.pos.cell, Vector2i(2, 62)))
	view.select_army(-1)
	aims = WayPointers.aims_of(view, view.cell_center(Vector2i(2, 62)), Vector2(400, 300))
	assert_gt(aims.size(), 0, "the nearest of their own")


func test_the_way_back_to_the_own() -> void:
	var view: MapView = MapView.new()
	add_child_autofree(view)
	var army: ArmyState = state.armies_of(0)[0]
	view.select_army(army.id)
	view.show_world(sea)
	view.find_own()
	assert_eq(view.world_index, army.pos.world, "to the selected army, wherever it is")
	assert_false(WorldBar.own_text(sea).is_empty(), "the pens beneath the sea")
