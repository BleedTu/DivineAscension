extends Node
## Main scene: builds the map view, camera, HUD and battle replay, and starts a game.
##
## Command-line options (after "--"):
##   --seed=N             start with map seed N instead of a random one
##   --screenshot=PATH    save a screenshot to PATH after the first frames, then quit (for checks)
##   --demo-battle        attack the nearest guard at start, so the screenshot shows the battle replay
##   --world=N            show world N (1 = the starting world) at start
##   --faction=ID         play faction ID (from data/factions.json)
##   --autoplay=N         the AI plays your side for N months (or until the game ends), for screenshots

var _map_view: MapView
var _camera: MapCamera
var _replay: BattleReplay


func _ready() -> void:
	_map_view = MapView.new()
	add_child(_map_view)
	_camera = MapCamera.new()
	add_child(_camera)
	var hud: Hud = Hud.new()
	hud.map_view = _map_view
	add_child(hud)
	var overlay: CanvasLayer = CanvasLayer.new()
	overlay.layer = 10
	add_child(overlay)
	_replay = BattleReplay.new()
	overlay.add_child(_replay)
	Game.game_started.connect(_on_game_started)
	Game.events_happened.connect(_on_events)
	_map_view.world_changed.connect(_on_world_changed)

	var options: Dictionary[String, String] = _user_options()
	var game_seed: int = options["seed"].to_int() if options.has("seed") else randi()
	Game.start_new_game(Game.default_setup(game_seed, options["faction"] if options.has("faction") else ""))
	if options.has("autoplay"):
		_autoplay(options["autoplay"].to_int())
	if options.has("demo-battle"):
		_demo_battle()
	if options.has("world"):
		_map_view.show_world(options["world"].to_int() - 1)
	if options.has("screenshot"):
		await _take_screenshot(options["screenshot"])


func _on_game_started() -> void:
	_on_world_changed(_map_view.world_index)


## Fits the camera to the shown world and centres it on the selected army when it is there.
func _on_world_changed(world: int) -> void:
	if Game.core == null:
		return
	_camera.bounds = Rect2(Vector2.ZERO, _map_view.world_size())
	var army: ArmyState = Game.core.state.get_army(_map_view.selected_army)
	var on_this_world: bool = army != null and army.pos.world == world
	_camera.focus(_map_view.cell_center(army.pos.cell) if on_this_world else _map_view.world_size() * 0.5)


## Shows the battles a human player fought (attacking or defending).
func _on_events(events: Array[GameEvent]) -> void:
	for event: GameEvent in events:
		if event.type != GameEvent.BATTLE:
			continue
		for owner_value: Variant in DictRead.get_array(event.data, "owners"):
			var owner_id: int = roundi(DictRead.to_float(owner_value, -1.0))
			if owner_id >= 0 and owner_id < Game.core.state.players.size() and not Game.core.state.players[owner_id].is_ai:
				_replay.show_battle(event.data)
				break


## For screenshots: let the bot play the human's turns until it fights a battle, then show that battle.
func _demo_battle() -> void:
	for _turn: int in 30:
		var events: Array[GameEvent] = ConquestBot.play_turn(Game.core, Game.core.state.current().id)
		events.append_array(ConquestBot.run_ai_turns(Game.core))
		Game.events_happened.emit(events)
		for event: GameEvent in events:
			if event.type == GameEvent.BATTLE:
				return


## For screenshots: the AI plays every side for [param months] months or until someone wins.
func _autoplay(months: int) -> void:
	var events: Array[GameEvent] = []
	var until: int = Game.core.state.turn + months
	while Game.core.state.turn < until and not Game.core.state.is_over():
		events.append_array(ConquestBot.play_turn(Game.core, Game.core.state.current().id, true))
		events.append_array(ConquestBot.run_ai_turns(Game.core))
	var own: Array[ArmyState] = Game.core.state.armies_of(Game.core.state.current().id)
	if not own.is_empty():
		_map_view.select_army(own[0].id)
	# Skip the battle replays of the months played, so the map can be seen.
	var shown: Array[GameEvent] = []
	for event: GameEvent in events:
		if event.type != GameEvent.BATTLE:
			shown.append(event)
	Game.events_happened.emit(shown)


func _user_options() -> Dictionary[String, String]:
	var options: Dictionary[String, String] = {}
	for argument: String in OS.get_cmdline_user_args():
		var parts: PackedStringArray = argument.trim_prefix("--").split("=", true, 1)
		options[parts[0]] = parts[1] if parts.size() > 1 else ""
	return options


func _take_screenshot(path: String) -> void:
	for _frame: int in 40:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	get_tree().quit()
