extends Node
## Main scene: builds the map view, camera, HUD and battle replay, and starts a game. It also runs the troop
## view: right click on your army shows your armies on its tile lined up on the battlefield; clicking a unit of
## another army there takes it into the chosen army, clicking one of the chosen army's troops hands it to the
## next commander there, and clicking another commander chooses that army ([TransferUnitsCommand]).
##
## Command-line options (after "--"):
##   --seed=N             start with map seed N instead of a random one
##   --screenshot=PATH    save a screenshot to PATH after the first frames, then quit (for checks)
##   --demo-battle        play until the first battle at start and show its replay (for screenshots)
##   --world=N            show world N (1 = the starting world) at start
##   --faction=ID         play faction ID (from data/factions.json)
##   --autoplay=N         the AI plays your side for N months (or until the game ends), for screenshots

var _map_view: MapView
var _camera: MapCamera
var _replay: BattleReplay
## The army whose troops are shown (-1 = none).
var _troop_army: int = -1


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
	hud.battle_view_requested.connect(_replay.show_battle)
	Game.game_started.connect(_on_game_started)
	_map_view.world_changed.connect(_on_world_changed)
	_map_view.look_requested.connect(_camera.focus)
	_map_view.troops_requested.connect(_show_troops)
	_replay.troop_clicked.connect(_on_troop_clicked)
	Game.events_happened.connect(func(_events: Array[GameEvent]) -> void:
		if _replay.is_showing_troops():
			_show_troops(_troop_army))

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


func _process(_delta: float) -> void:
	_camera.paused = _replay.visible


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


## Shows [param army_id]'s troops with your other armies on its tile, lined up on the tile's battlefield.
func _show_troops(army_id: int, hint: String = "") -> void:
	var state: GameState = Game.core.state
	var lead: ArmyState = state.get_army(army_id)
	if lead == null:
		_troop_army = -1
		return
	_troop_army = army_id
	var armies: Array[ArmyState] = _armies_with(lead)
	# Where the battle would be: the tile attacked, or your own tile. Attacking, your armies stand on the left
	# and whoever holds the tile on the right; at home your armies defend on the right, facing anyone who has
	# ordered an attack on them.
	var at: WorldPos = MapView.shown_pos(lead)
	var attackers: Array[ArmyState] = []
	var defenders: Array[ArmyState] = []
	if lead.attack_target != null:
		attackers = armies
		defenders = ConquestRules.hostile_armies_at(state, at, lead.owner)
		var garrison: ArmyState = ConquestRules.garrison_army(Game.content, state, state.site_at(at), lead.owner, true)
		if garrison != null:
			defenders.append(garrison)
	else:
		defenders = armies
		# Only one player's attack can be shown at a time: the first to order it.
		var first: ArmyState = null
		for other_id: int in state.army_ids_sorted():
			var enemy: ArmyState = state.armies[other_id]
			if enemy.owner != lead.owner and enemy.attack_target != null and enemy.attack_target.equals(at):
				if first == null or enemy.attack_order < first.attack_order:
					first = enemy
		for other_id: int in state.army_ids_sorted():
			var enemy: ArmyState = state.armies[other_id]
			if first != null and enemy.owner == first.owner and enemy.attack_target != null and enemy.attack_target.equals(at):
				attackers.append(enemy)
	# Its own random numbers, from the tile, so the same tile always looks the same and the game is untouched.
	var rng: GameRng = GameRng.from_seed(hash([at.world, at.cell.x, at.cell.y]))
	var muster: Dictionary = Battle.muster(Game.content, rng, attackers, defenders, Battle.Setting.at(Game.content, state, at)).to_dict()
	var dim: Array[int] = []
	for army: ArmyState in armies:
		if army.id != lead.id:
			dim.append(army.id)
	var leader: UnitState = lead.commander()
	var def: UnitDef = Game.content.get_unit(leader.def_id) if leader != null else null
	var title: String = "Troops of %s (%d)   |   %d of your armies here" % [def.name if def != null else "the army", lead.units.size(), armies.size()]
	var foes: Array[ArmyState] = defenders if lead.attack_target != null else attackers
	if not foes.is_empty():
		var count: int = 0
		for foe: ArmyState in foes:
			count += foe.units.size()
		title += "   |   against %d %s" % [count, "defenders" if lead.attack_target != null else "attackers"]
	if hint.is_empty():
		if lead.attack_target != null:
			hint = "Waiting to attack: troops cannot change armies until the battle is over."
		elif armies.size() > 1:
			hint = "Lit: this army.  Click a dark unit to take it in, a lit one to hand it to the next commander, a commander to choose that army."
		else:
			hint = "No other army here to swap units with."
	_map_view.select_army(army_id)
	_replay.show_troops(muster, army_id, title, hint, dim)


## Your armies shown on the same tile as [param lead], in id order.
func _armies_with(lead: ArmyState) -> Array[ArmyState]:
	var found: Array[ArmyState] = []
	var at: WorldPos = MapView.shown_pos(lead)
	for army_id: int in Game.core.state.army_ids_sorted():
		var army: ArmyState = Game.core.state.armies[army_id]
		if army.owner == lead.owner and MapView.shown_pos(army).equals(at):
			found.append(army)
	return found


func _on_troop_clicked(unit_id: int, army_id: int) -> void:
	var state: GameState = Game.core.state
	var lead: ArmyState = state.get_army(_troop_army)
	var holder: ArmyState = state.get_army(army_id)
	if lead == null or holder == null or holder.owner != lead.owner:
		return
	if holder.id != lead.id:
		if unit_id == holder.leader_id:
			_show_troops(holder.id)
		elif not Game.submit(TransferUnitsCommand.create(state.current().id, holder.id, lead.id, [unit_id])):
			_show_troops(lead.id, "That unit cannot join this army now.")
		return
	if unit_id == lead.leader_id:
		return
	var next: ArmyState = null
	for army: ArmyState in _armies_with(lead):
		if army.id != lead.id and next == null:
			next = army
	if next == null:
		_show_troops(lead.id, "No other commander here to take that unit.")
	elif not Game.submit(TransferUnitsCommand.create(state.current().id, lead.id, next.id, [unit_id])):
		_show_troops(lead.id, "That unit cannot leave this army now.")


## For screenshots: let the bot play the human's turns until it fights a battle, then show that battle.
func _demo_battle() -> void:
	for _turn: int in 30:
		var events: Array[GameEvent] = ConquestBot.play_turn(Game.core, Game.core.state.current().id)
		events.append_array(ConquestBot.run_ai_turns(Game.core))
		Game.events_happened.emit(events)
		for event: GameEvent in events:
			if event.type == GameEvent.BATTLE:
				_replay.show_battle(event.data)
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
	# Skip the reports of the months played, so the map can be seen.
	var shown: Array[GameEvent] = []
	for event: GameEvent in events:
		if event.type != GameEvent.BATTLE and event.type != GameEvent.MONTH_STARTED:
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
