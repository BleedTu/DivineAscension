extends Node
## Main scene: builds the map view, camera and HUD, and starts a game.
##
## Command-line options (after "--"):
##   --seed=N             start with map seed N instead of a random one
##   --screenshot=PATH    save a screenshot to PATH after the first frames, then quit (for checks)

var _map_view: MapView
var _camera: MapCamera


func _ready() -> void:
	_map_view = MapView.new()
	add_child(_map_view)
	_camera = MapCamera.new()
	add_child(_camera)
	var hud: Hud = Hud.new()
	hud.map_view = _map_view
	add_child(hud)
	Game.game_started.connect(_on_game_started)

	var options: Dictionary[String, String] = _user_options()
	var game_seed: int = options["seed"].to_int() if options.has("seed") else randi()
	Game.start_new_game(Game.default_setup(game_seed))
	if options.has("screenshot"):
		await _take_screenshot(options["screenshot"])


func _on_game_started() -> void:
	_camera.bounds = Rect2(Vector2.ZERO, _map_view.world_size())
	var army: ArmyState = Game.core.state.get_army(_map_view.selected_army)
	_camera.focus(_map_view.cell_center(army.pos.cell) if army != null else _map_view.world_size() * 0.5)


func _user_options() -> Dictionary[String, String]:
	var options: Dictionary[String, String] = {}
	for argument: String in OS.get_cmdline_user_args():
		var parts: PackedStringArray = argument.trim_prefix("--").split("=", true, 1)
		options[parts[0]] = parts[1] if parts.size() > 1 else ""
	return options


func _take_screenshot(path: String) -> void:
	for _frame: int in 5:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	get_tree().quit()
