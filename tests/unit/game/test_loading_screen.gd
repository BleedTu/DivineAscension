extends GutTest
## The screen that covers everything while a game is made on another thread.

var screen: LoadingScreen


func before_each() -> void:
	screen = LoadingScreen.new()
	add_child_autofree(screen)


func test_it_shows_until_the_game_is_there_and_the_map_is_drawn() -> void:
	var drawn: Array[bool] = [false]
	screen.drawn = func() -> bool: return drawn[0]
	assert_false(screen.visible)
	var steps: Dictionary[String, bool] = {}
	var began: int = Time.get_ticks_msec()
	Game.call("begin_new_game", Game.default_setup(41, "", 64))
	assert_true(screen.visible)
	var last: float = 0.0
	while Game.loading and Time.get_ticks_msec() - began < 20000:
		steps[screen._doing.text] = true
		assert_true(screen._bar.value >= last, "the bar never goes back")
		last = screen._bar.value
		await get_tree().process_frame
	assert_true(steps.has(Game.content.get_world(Game.content.world_order[0]).name), "it says which world is being made")
	screen._process(0.1)
	assert_true(screen.visible, "the map is not drawn yet")
	assert_eq(screen._doing.text, "The map")
	drawn[0] = true
	screen._process(0.1)
	assert_false(screen.visible)


func test_it_goes_at_last_even_when_the_map_never_says_so() -> void:
	screen.drawn = func() -> bool: return false
	Game.loading_started.emit(Progress.of_reading())
	assert_eq(screen._title.text, "Loading the game")
	Game.loading_ended.emit()
	screen._process(LoadingScreen.PATIENCE - 1.0)
	assert_true(screen.visible)
	screen._process(2.0)
	assert_false(screen.visible)


func test_progress_only_goes_up() -> void:
	var progress: Progress = Progress.new()
	progress.worlds = PackedStringArray(["a", "b", "c", "d"])
	var last: int = -1
	for world: int in progress.worlds.size():
		progress.reach(Progress.WORLD, world)
		assert_gt(progress.done, last)
		last = progress.done
	for step: int in [Progress.GATES, Progress.REGIONS, Progress.SEABED, Progress.MAP] as Array[int]:
		progress.reach(step)
		assert_gt(progress.done, last)
		last = progress.done
