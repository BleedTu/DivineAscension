extends GutTest
## The overview map in the corner of the map ([OverviewMap]).

var view: MapView
var map: OverviewMap


func before_each() -> void:
	Game.start_new_game(Game.default_setup(7, "sunken_cult", 64))
	view = MapView.new()
	add_child_autofree(view)
	map = OverviewMap.new()
	map.map_view = view
	map.size = Vector2(192, 192)
	add_child_autofree(map)
	map.refresh()


func after_all() -> void:
	Game.start_new_game(Game.default_setup(1, "", 64))


func test_it_shows_the_own_on_the_world_shown() -> void:
	var state: GameState = Game.core.state
	var count: Callable = func(world: int) -> int: return Bearings.own_places(state, world).filter(func(pos: WorldPos) -> bool:
		return state.site_at(pos) != null or state.armies_at(pos).any(func(army: ArmyState) -> bool: return not army.leaderless())).size()
	assert_gt(map._dots.size(), 0)
	var sea: int = state.world_index_of("underwater")
	view.show_world(sea)
	map.refresh()
	assert_eq(map._dots.size(), 2, "the two pens")
	var hits: int = count.call(sea)
	assert_eq(hits, 2)


func test_a_click_looks_there() -> void:
	watch_signals(view)
	map.look_at_point(Vector2(96, 30))
	assert_signal_emitted_with_parameters(view, "look_requested", [view.cell_center(Vector2i(32, 10))])
	map.look_at_point(Vector2(500, -20))
	assert_signal_emitted_with_parameters(view, "look_requested", [view.cell_center(Vector2i(63, 0))])


func test_its_size_follows_the_screen_and_the_map() -> void:
	assert_eq(OverviewMap.size_for(720.0, Vector2i(64, 64)), Vector2(202, 202))
	assert_eq(OverviewMap.size_for(2160.0, Vector2i(256, 256)), Vector2(300, 300), "never too large")
	assert_eq(OverviewMap.size_for(400.0, Vector2i(64, 32)), Vector2(160, 80))
