extends Node
## Main scene: builds the map view, camera, HUD and battle replay, and starts a game. It also runs the troop
## view: right click on your army shows your armies on its tile lined up on the battlefield, where units are
## moved between armies ([TroopSwap]) or chosen and placed ([PlacementLayer]), and put in formation ([ArmyBar]). Right click on any unit on a battlefield shows its stats. It also opens the
## commander windows (rituals, stats) from the commander panel, and after a summoning shows the army on its
## battlefield with the new units fading in.
##
## Command-line options (after "--"):
##   --seed=N             start with map seed N instead of a random one
##   --screenshot=PATH    save a screenshot to PATH after the first frames, then quit (for checks)
##   --demo-battle        play until the first battle at start and show its replay (for screenshots)
##   --world=N            show world N (1 = the starting world) at start
##   --map-zoom=2         zoom the map (0.2 to 2), for screenshots of map art
##   --map-focus=X,Y      centre the map on tile X,Y (from the top left, counted from 0)
##   --faction=ID         play faction ID (from data/factions.json)
##   --fog=off             no fog of war: the whole map shows, for screenshots of map art and measuring
##   --frost              the northern fjords freeze over (a debug cheat), for screenshots
##   --night              night has fallen (as a ritual will bring it), for screenshots of the night light
##   --debug-panel=Tab    open the debug panel (F12) at start on that page (Realm, Army, Units, World, Battle,
##                        Game), for screenshots
##   --relations          open the relations window at start, for screenshots
##   --empire             open the Senator's Empire window at start, for screenshots
##   --recruit            open the recruit window at start, for screenshots
##   --new-game           open the New game window at start, for screenshots
##   --world-type=ID      the kind of world to start on (data/world_types.json)
##   --world-info=<n>     open the window about world n (1 = the first), for screenshots
##   --troops             open the troop view of the selected army at start, for screenshots
##   --benchmark          measure how fast the map draws in several views, print it and quit ([FrameBenchmark]);
##                        with --arena, how fast the battle screen draws that battle playing
##   --autoplay=N         the AI plays your side for N months (or until the game ends), for screenshots
##   --arena=A:B          show a made-up battle, frozen when the first unit of A strikes, for checking art and
##                        effects: A and B are "unit*count,unit*count" (attacker first), e.g.
##                        --arena=dawn_swordsman*6:militia*8; "/" splits a side into armies
##                        (captain,militia*40/captain,archer*20). Also --round=N (freeze there instead),
##                        --zoom=90 (px a square; 10 to 90), --terrain=forest, --layout=town_palisade, --defend-order=sortie (or hold, advance),
##                        --banners=off, --numbers=big|off, --overview=off (the battle
##                        screen's switches), --pick=<army number> (lights up that army, counting from 1),
##                        --preview (instead: A's armies join you and wait to attack B's, and the attack preview
##                        opens, to set their battle line; this puts them into the game),
##                        --battle-seed=N, --anim-time=0.25 (show attack animations that many seconds into
##                        the strike; the hit lands at 0.25). Nothing happens to the game. With --screenshot it
##                        saves the picture.
##   --stats=UNIT         open the stats window of a made-up unit, for screenshots; traits as in --arena;
##                        --stats-level=N shows it at experience level N
##                        (dusk_shade+flying+undead); --stats-open=TRAIT opens that trait's full effects

var _map_view: MapView
var _camera: MapCamera
## The world the camera looks at, and where it looked last on each: world -> tile.
var _world_seen: int = -1
var _looked_at: Dictionary[int, Vector2i] = {}
var _hud: Hud
var _replay: BattleReplay
var _army_bar: ArmyBar
var _placement: PlacementLayer
var _swaps: TroopSwap = TroopSwap.new()
## The troop view is in Troop mode (a click moves units between armies), else in Position mode.
var _troop_mode: bool = true
## Units are changing armies: the troop view waits to redraw once.
var _giving: bool = false
## The army whose troops are shown (-1 = none).
var _troop_army: int = -1
## The tile whose foreign troops are looked at ([method _look_at]); null while the troops shown are yours.
var _looked: WorldPos
var _rituals: RitualMenu
var _stats: UnitStats
var _equipment: EquipmentWindow
var _spoils: SpoilsWindow
var _debug: DebugPanel
var _light: WorldLight
## Seconds the summoned units take to appear before the ritual menu comes back.
const SUMMON_SECONDS: float = 1.4


func _ready() -> void:
	UserSettings.load_settings()
	set_process(false)
	var loading: LoadingScreen = LoadingScreen.new()
	add_child(loading)
	var options: Dictionary[String, String] = _user_options()
	if options.has("screenshot") or options.has("benchmark"):
		FrameLimit.use(false)
	var started: GameCore = await Game.prepare_new_game(_first_setup(options))
	_map_view = MapView.new()
	add_child(_map_view)
	_camera = MapCamera.new()
	add_child(_camera)
	# The sky behind the map and the light over it, under the interface.
	_light = WorldLight.new()
	_light.map_view = _map_view
	add_child(_light)
	var hud: Hud = Hud.new()
	_hud = hud
	hud.map_view = _map_view
	hud.layer = WorldLight.LIGHT_LAYER + 2
	add_child(hud)
	var overlay: CanvasLayer = CanvasLayer.new()
	overlay.layer = 10
	add_child(overlay)
	_replay = BattleReplay.new()
	overlay.add_child(_replay)
	# Under the battle screen's buttons, over its units; the bar with your armies over both.
	_placement = PlacementLayer.new()
	_replay.add_child(_placement)
	_replay.move_child(_placement, 1)
	_army_bar = ArmyBar.new()
	_replay.add_child(_army_bar)
	var limit: FrameLimit = FrameLimit.new()
	limit.map_view = _map_view
	limit.replay = _replay
	add_child(limit)
	# The commander windows open over the map and over the troop view.
	var windows: CanvasLayer = CanvasLayer.new()
	windows.layer = 20
	add_child(windows)
	_rituals = RitualMenu.new()
	windows.add_child(_rituals)
	_stats = UnitStats.new()
	windows.add_child(_stats)
	_equipment = EquipmentWindow.new()
	windows.add_child(_equipment)
	_stats.equipment_requested.connect(_equipment.open)
	_equipment.visibility_changed.connect(func() -> void:
		# Back in the stats it was opened from: the numbers with what is worn now.
		if not _equipment.visible and _stats.visible and Game.core.state.get_army(_equipment.army_id) != null:
			_stats.open(_equipment.army_id, _equipment.unit_id))
	_spoils = SpoilsWindow.new()
	windows.add_child(_spoils)
	_spoils.equipment_requested.connect(func(army_id: int) -> void: _equipment.open(army_id))
	# The debug panel (F12) stays usable over battle replays.
	_debug = DebugPanel.new()
	_debug.map_view = _map_view
	_debug.replay = _replay
	_debug.hud = hud
	_debug.arena = show_arena
	_debug.autoplay = autoplay
	_debug.world_light = _light
	windows.add_child(_debug)
	var sign_of_month: MonthSign = MonthSign.new()
	sign_of_month.button = hud.end_turn_button
	sign_of_month.camera = _camera
	add_child(sign_of_month)
	Game.month_began.connect(_map_view.draw_farther)
	hud.commander_panel.rituals_requested.connect(_rituals.open)
	hud.commander_panel.troops_requested.connect(func(army_id: int) -> void: _show_troops(army_id))
	hud.commander_panel.stats_requested.connect(func(army_id: int) -> void: _stats.open(army_id))
	hud.commander_panel.portal_requested.connect(_map_view.go_through)
	hud.equipment_requested.connect(func(army_id: int) -> void: _equipment.open(army_id))
	_rituals.cast_requested.connect(_cast)
	hud.battle_view_requested.connect(_replay.show_battle)
	Game.game_started.connect(_on_game_started)
	_map_view.world_changed.connect(_on_world_changed)
	_map_view.look_requested.connect(_camera.focus)
	_map_view.troops_requested.connect(_show_troops)
	_map_view.onlook_requested.connect(_look_at)
	hud.onlook_requested.connect(_look_at)
	_replay.unit_inspected.connect(_inspect)
	Game.events_happened.connect(func(events: Array[GameEvent]) -> void:
		_spoils.show_for(events)
		var attacking: int = _attack_to_preview(events)
		if attacking >= 0:
			_show_troops(attacking)
			_replay.look_at_middle(0.0)
		elif _replay.is_showing_troops() and _looked != null:
			_look_at(_looked)
		elif _replay.is_showing_troops() and not _army_bar.busy and not _placement.busy and not _giving:
			_show_troops(_troop_army))
	_army_bar.changed.connect(func() -> void: _show_troops(_troop_army))
	_army_bar.before_change.connect(_placement.remember)
	_army_bar.mode_switched.connect(func() -> void:
		_troop_mode = not _troop_mode
		_placement.drop()
		_show_troops(_troop_army))
	_army_bar.swap_requested.connect(_swap)
	_placement.swap_requested.connect(_swap)
	_army_bar.swap_more_requested.connect(_swap_more)
	_placement.swap_more_requested.connect(_swap_more)
	_placement.box_swapped.connect(_swap_box)
	_army_bar.number_pressed.connect(_pick_number)
	_army_bar.number_given.connect(_give_number)
	_army_bar.army_requested.connect(func(army_id: int) -> void: _show_troops(army_id))
	_placement.changed.connect(func() -> void:
		# An army made by the change undone is gone.
		_show_troops(_troop_army if Game.core.state.get_army(_troop_army) != null else _placement.back_to))
	_placement.choice_changed.connect(func() -> void:
		_army_bar.show_choice(_placement.chosen()))
	_army_bar.units_picked.connect(_placement.choose_units)
	_placement.army_clicked.connect(func(army_id: int) -> void:
		if army_id != _troop_army:
			_show_troops(army_id))
	_army_bar.undo_requested.connect(_placement.undo)

	loading.drawn = _map_view.is_drawn
	set_process(true)
	Game.begin(started)
	if options.has("autoplay"):
		autoplay(options["autoplay"].to_int())
	if options.has("demo-battle"):
		_demo_battle()
	if options.has("arena"):
		_arena(options)
	if options.has("frost"):
		Game.submit(DebugCommand.create(Game.core.state.current().id, "frost"))
	if options.has("minds"):
		_map_view.minds.visible = true
	if options.has("night"):
		_light.set_night(true, true)
	if options.has("map-view"):
		_hud.show_vision(options["map-view"])
	if options.has("relations"):
		_hud.toggle_relations()
	if options.has("empire"):
		_hud.toggle_imperial()
	if options.has("new-game"):
		_hud.open_new_game()
	if options.has("recruit"):
		_hud.open_recruit()
	if options.has("land"):
		_hud.open_land()
	if options.has("economy"):
		_hud.open_economy(options["economy"])
	for place: String in ["region-info", "tile-info"]:
		if options.has(place):
			_hud.open_place(Game.core.state.get_site(Game.core.state.current().home_site).pos, place == "tile-info")
	if options.has("world-info"):
		_hud.open_world_info(options["world-info"].to_int() - 1)
	if options.has("look"):
		var cell: PackedStringArray = options["look"].split(",")
		_look_at(WorldPos.at(_map_view.world_index, Vector2i(cell[0].to_int(), cell[1].to_int())))
	if options.has("troops") and _map_view.selected_army >= 0:
		_show_troops(_map_view.selected_army)
	if options.has("equipment") and _map_view.selected_army >= 0:
		_equipment.demo(_map_view.selected_army, options["equipment"])
	if options.has("spoils") and _map_view.selected_army >= 0:
		_spoils.show_items(_map_view.selected_army, PackedStringArray(["shadow_dagger", "silver_ring", "hand_of_the_creator"]))
	if options.has("debug-panel"):
		_debug.open_tab(options["debug-panel"])
	if options.has("stats"):
		var named: PackedStringArray = options["stats"].split("+")
		var unit_def: UnitDef = Game.content.get_unit(named[0])
		if unit_def != null:
			var level: int = options["stats-level"].to_int() if options.has("stats-level") else 0
			var full: UnitDef = Experience.at_level(Game.content,
				unit_def.with_traits(Game.content.traits_of(named.slice(1)), Game.content.weapons, Game.content.spells), level)
			_stats.show_unit(named[0], full.hp, named.slice(1), level)
			if options.has("stats-open"):
				_stats.open_trait(options["stats-open"])
	if options.has("world"):
		_map_view.show_world(options["world"].to_int() - 1)
	if options.has("map-zoom"):
		_camera.zoom_to(options["map-zoom"].to_float())
	if options.has("map-focus"):
		var at: PackedStringArray = options["map-focus"].split(",")
		if at.size() == 2:
			_camera.focus(_map_view.cell_center(Vector2i(at[0].to_int(), at[1].to_int())))
	if options.has("screenshot"):
		await _take_screenshot(options["screenshot"])
	if options.has("benchmark") and options.has("arena"):
		var battle_benchmark: FrameBenchmark = FrameBenchmark.new()
		add_child(battle_benchmark)
		await battle_benchmark.run_battle(_replay)
	elif options.has("benchmark"):
		var benchmark: FrameBenchmark = FrameBenchmark.new()
		benchmark.map_view = _map_view
		benchmark.camera = _camera
		benchmark.world_light = _light
		add_child(benchmark)
		for _frame: int in 10:
			await get_tree().process_frame
		await benchmark.run()


## The game the program begins with, as the command line asks for it.
func _first_setup(options: Dictionary[String, String]) -> GameSetup:
	var game_seed: int = options["seed"].to_int() if options.has("seed") else randi()
	var setup: GameSetup = Game.default_setup(game_seed, options["faction"] if options.has("faction") else "",
		options["map-size"].to_int() if options.has("map-size") else -1)
	setup.world_type = options["world-type"] if options.has("world-type") else ""
	setup.fog = not options.has("fog") or options["fog"] != "off"
	setup.regions = not options.has("regions") or options["regions"] != "off"
	setup.roaming = not options.has("roaming") or options["roaming"] != "off"
	return setup


func _process(_delta: float) -> void:
	_camera.paused = _replay.visible or ModalPanel.any_open(get_tree())


## Casts a ritual chosen in the ritual menu. A summoning shows the army on its battlefield with the new units
## fading in, then brings the menu back; other rituals just close it.
## The player picks on the map the region a dreaming ritual shows; it is cast then.
func _choose_dream(asked: CastRitualCommand) -> void:
	_rituals.close()
	_hud.show_message(Lang.t("Click any region on the map, even one you do not know: you see it through the dreams of its people. A right click cancels."))
	_map_view.pick_among({}, func(to: WorldPos) -> void:
		var command: CastRitualCommand = CastRitualCommand.create(asked.player, asked.army_id, asked.ritual_id)
		command.place = to
		if Game.submit(command):
			_map_view.go_to(to))


func _cast(command: CastRitualCommand) -> void:
	if command.asking:
		_choose_dream(command)
		return
	var cast: Array[GameEvent] = []
	var once: Callable = func(events: Array[GameEvent]) -> void: cast.append_array(events)
	Game.events_happened.connect(once)
	var done: bool = Game.submit(command)
	Game.events_happened.disconnect(once)
	if not done:
		_rituals.refresh()
		return
	_rituals.close()
	for event: GameEvent in cast:
		if event.type == GameEvent.RITUAL_CAST and event.data.has("to"):
			# A travel ritual: follow the army to its new world.
			var army: ArmyState = Game.core.state.get_army(command.army_id)
			if army != null:
				_map_view.show_world(army.pos.world)
				_map_view.select_army(army.id)
				_camera.focus(_map_view.cell_center(army.pos.cell))
		if event.type != GameEvent.RITUAL_CAST or not event.data.has("units"):
			continue
		var fresh: Array[int] = []
		for unit_id: Variant in DictRead.get_array(event.data, "units"):
			fresh.append(roundi(DictRead.to_float(unit_id, 0.0)))
		var unit: UnitDef = Game.content.get_unit(DictRead.get_string(event.data, "unit"))
		_show_troops(command.army_id, Lang.t("Summoned: %d x %s.") % [fresh.size(), unit.name if unit != null else "units"], fresh)
		await get_tree().create_timer(SUMMON_SECONDS).timeout
		if _replay.is_showing_troops() and _troop_army == command.army_id:
			_rituals.open(command.army_id)


func _on_game_started() -> void:
	_world_seen = -1
	_looked_at.clear()
	_on_world_changed(_map_view.world_index)


## Fits the camera to the shown world and centres it on the selected army when it is there, else where the player finds their way ([Bearings]).
func _on_world_changed(world: int) -> void:
	if Game.core == null:
		return
	var from: Vector2i = Vector2i((_camera.position / MapView.TILE).floor())
	if _world_seen >= 0:
		_looked_at[_world_seen] = from
	_camera.bounds = Rect2(Vector2.ZERO, _map_view.world_size())
	var army: ArmyState = Game.core.state.get_army(_map_view.selected_army)
	var on_this_world: bool = army != null and army.pos.world == world
	var cell: Vector2i = army.pos.cell if on_this_world else Bearings.landing(Game.content, Game.core.state, world, _world_seen, from if _world_seen >= 0 else Bearings.NOWHERE,
		_looked_at[world] if _looked_at.has(world) else Bearings.NOWHERE)
	_world_seen = world
	_camera.focus(_map_view.cell_center(cell))


## Shows [param army_id]'s troops with your other armies on its tile, lined up on the tile's battlefield.
func _show_troops(army_id: int, hint: String = "", fresh: Array[int] = []) -> void:
	var state: GameState = Game.core.state
	var lead: ArmyState = state.get_army(army_id)
	if lead == null:
		_troop_army = -1
		return
	_looked = null
	var armies: Array[ArmyState] = _armies_with(lead)
	if not _replay.is_showing_troops():
		_troop_mode = true
		_swaps.forget()
		if lead.leaderless():
			# A commander there can take them in.
			for army: ArmyState in armies:
				lead = army if lead.leaderless() and TroopSwap.can_lead(army) else lead
			army_id = lead.id
	if lead.attack_target != null:
		_troop_mode = false
	if army_id != _troop_army:
		_swaps.forget()
	_troop_army = army_id
	# Where the battle would be: the tile attacked, or your own tile. Attacking, your armies stand on the left
	# and whoever holds the tile on the right; at home your armies defend on the right, facing anyone who has
	# ordered an attack on them.
	var at: WorldPos = MapView.shown_pos(lead)
	var attackers: Array[ArmyState] = []
	var defenders: Array[ArmyState] = []
	if lead.attack_target != null:
		attackers = armies
		defenders = ConquestRules.hostile_armies_at(Game.content, state, at, lead.owner)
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
	var muster: Dictionary = _muster_at(at, attackers, defenders)
	var dim: Array[int] = []
	var loose: Array[int] = []
	for army: ArmyState in armies:
		if army.id != lead.id:
			(loose if army.leaderless() else dim).append(army.id)
	var foes: Array[ArmyState] = defenders if lead.attack_target != null else attackers
	var count: int = 0
	for foe: ArmyState in foes:
		count += foe.size()
	var mine: Array[ArmyState] = attackers if lead.attack_target != null else defenders
	var locked: bool = lead.attack_target == null and SetFormationCommand.under_attack(state, lead)
	if hint.is_empty() and not locked:
		var displaced: int = 0
		var placed: Dictionary[int, bool] = {}
		for army: ArmyState in mine:
			for unit: UnitState in army.units:
				placed[unit.id] = true
		for unit_id: Variant in DictRead.get_array(DictRead.get_dict(muster, "field"), "displaced"):
			displaced += 1 if placed.has(roundi(DictRead.to_float(unit_id))) else 0
		if displaced > 0:
			hint = Lang.t("%d of your units had no room where you placed them: they stand on the nearest free squares.") % displaced
	if hint.is_empty() and locked and not _troop_mode:
		hint = Lang.t("Attacked: nobody can be placed any more.")
	var own: int = 0
	for army: ArmyState in mine:
		own += army.size()
	_map_view.select_army(army_id)
	var leaders: Array[int] = []
	for army: ArmyState in attackers + defenders:
		leaders.append(army.leader_id)
	muster["leaders"] = leaders
	_replay.show_troops(muster, army_id, dim, fresh, loose)
	_replay.top_bar.for_troops(lead.attack_target != null, own, mine.filter(func(army: ArmyState) -> bool: return not army.leaderless()).size(), count, _troop_mode)
	_replay.top_bar.say(hint)
	var joining: Dictionary[int, bool] = {}
	if _troop_mode:
		joining = TroopSwap.joining(mine, lead)
	_placement.show_for(mine, Battle.ATTACKER if lead.attack_target != null else Battle.DEFENDER, locked, army_id, _troop_mode, joining)
	_army_bar.show_for(mine, lead.attack_target != null, locked, army_id, _placement.chosen(), _placement.can_undo(),
		_troop_mode, joining)


## How [param attackers] and [param defenders] line up on the battlefield of [param at] ([method Battle.muster]).
func _muster_at(at: WorldPos, attackers: Array[ArmyState], defenders: Array[ArmyState]) -> Dictionary:
	# Its own random numbers, from the tile, so the same tile always looks the same and the game is untouched.
	var rng: GameRng = GameRng.from_seed(hash([at.world, at.cell.x, at.cell.y]))
	return Battle.muster(Game.content, rng, attackers, defenders, Battle.Setting.at(Game.content, Game.core.state, at, attackers)).to_dict()


## Shows the troops on [param pos] that are not yours, lined up as they would defend, to look at only ([Onlook]). Closes the view when
## nobody is in sight there any more.
func _look_at(pos: WorldPos) -> void:
	var state: GameState = Game.core.state
	var seen: Array[ArmyState] = Onlook.at(Game.content, state, state.current().id, pos)
	if seen.is_empty():
		if _looked != null and _replay.is_showing_troops():
			_replay.stop_showing()
		_looked = null
		return
	_troop_army = -1
	_looked = pos.duplicate_pos()
	var muster: Dictionary = _muster_at(pos, [], seen)
	var leaders: Array[int] = []
	var owners: Dictionary[int, int] = {}
	var names: PackedStringArray = PackedStringArray()
	var units: int = 0
	var led: int = 0
	var strength: float = 0.0
	for army: ArmyState in seen:
		owners[army.id] = army.owner
		units += army.size()
		strength += ConquestBot.army_power(Game.content, army)
		if not army.leaderless():
			leaders.append(army.leader_id)
			led += 1
		var named: String = RegionInfo.owner_name(army.owner) if army.owner >= 0 else RegionInfo.army_name(army)
		if not names.has(named):
			names.append(named)
	muster["leaders"] = leaders
	muster["army_owners"] = owners
	_placement.stop()
	_army_bar.stop()
	_replay.show_troops(muster, -1, [], [], [], false)
	_replay.top_bar.for_look(", ".join(names), MapView.owner_color(seen[0].owner).lightened(0.35), units, led, roundi(strength))
	_replay.top_bar.say("")


## The preview of an attack you just ordered: the army ordered; -1 when none was, or the player turned the
## preview off ([member UserSettings.preview_attacks]).
func _attack_to_preview(events: Array[GameEvent]) -> int:
	if not UserSettings.preview_attacks:
		return -1
	var state: GameState = Game.core.state
	for event: GameEvent in events:
		if event.type != GameEvent.ATTACK_ORDERED:
			continue
		var army: ArmyState = state.get_army(DictRead.get_int(event.data, "army"))
		var owner_id: int = DictRead.get_int(event.data, "owner")
		if army == null or army.attack_target == null or owner_id < 0 or owner_id >= state.players.size() \
				or state.players[owner_id].is_ai:
			continue
		return army.id
	return -1


## Your armies shown on the same tile as [param lead], in id order.
func _armies_with(lead: ArmyState) -> Array[ArmyState]:
	var found: Array[ArmyState] = []
	var at: WorldPos = MapView.shown_pos(lead)
	for army_id: int in Game.core.state.army_ids_sorted():
		var army: ArmyState = Game.core.state.armies[army_id]
		if army.owner == lead.owner and MapView.shown_pos(army).equals(at):
			found.append(army)
	return found


## Troop mode: the player clicked [param unit_id], who joins the gold army or leaves it ([TroopSwap]). When nobody can lead the
## gold army, a click on a commander makes theirs the gold one.
func _swap(unit_id: int) -> void:
	var gold: ArmyState = Game.core.state.get_army(_troop_army)
	if gold == null:
		return
	var armies: Array[ArmyState] = _armies_with(gold)
	if not TroopSwap.can_lead(gold):
		for army: ArmyState in armies:
			if army.leader_id == unit_id and TroopSwap.can_lead(army):
				_show_troops(army.id)
				return
	_swapping(func() -> void: _swaps.click(unit_id, gold, armies), false)


## Troop mode, the double click: all others of that kind do the same.
func _swap_more() -> void:
	_swapping(func() -> void: _swaps.more(Game.core.state.get_army(_troop_army)), true)


func _swap_box(picked: Dictionary[int, bool]) -> void:
	var gold: ArmyState = Game.core.state.get_army(_troop_army)
	if gold != null and not picked.is_empty():
		_swapping(func() -> void: _swaps.box(picked, gold, _armies_with(gold)), false)


## The player pressed the number of the armies [param army_ids]: the first is the gold one, pressed again the next of the group.
## In Position mode all their troops are chosen too.
func _pick_number(army_ids: Array[int]) -> void:
	var at: int = army_ids.find(_troop_army)
	if not _troop_mode:
		_placement.choose_armies(army_ids)
	_show_troops(army_ids[(at + 1) % army_ids.size()])


## The gold commander gets [param number], alone or [param together] with whoever has it ([Hotkeys]).
func _give_number(number: int, together: bool) -> void:
	var state: GameState = Game.core.state
	var lead: ArmyState = state.get_army(_troop_army)
	if lead == null:
		return
	var highest: int = 0
	for army: ArmyState in state.armies_of(lead.owner, true):
		highest = maxi(highest, army.group)
	var given: Dictionary[int, Vector2i] = Hotkeys.assigned(Game.content, _armies_with(lead), lead.id, number, together, highest + 1)
	if given.is_empty():
		_replay.top_bar.say(Lang.t("Troops without a commander have no number."))
	else:
		Game.submit(SetHotkeysCommand.create(state.current().id, given))


func _swapping(change: Callable, more: bool) -> void:
	_swaps.begin()
	_giving = true
	change.call()
	_giving = false
	if _swaps.done > 0:
		_placement.remember_swaps(_swaps.done, _troop_army, more)
		_show_troops(_troop_army, _swaps.hint)
	elif not _swaps.hint.is_empty():
		_replay.top_bar.say(_swaps.hint)


## Opens the stats of a unit right-clicked on a battlefield: as it is now when it is in one of the game's
## armies, otherwise as it was shown (a past battle, a garrison).
func _inspect(unit_id: int, army_id: int, def_id: String, hp: int, traits: PackedStringArray, level: int, secret: bool) -> void:
	var army: ArmyState = Game.core.state.get_army(army_id)
	if army != null and army.has_unit(unit_id) and not (_replay.visible and not _replay.is_showing_troops()):
		_stats.open(army_id, unit_id)
	else:
		_stats.show_unit(def_id, hp, traits, level, secret)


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


## For screenshots: a battle between made-up armies (see --arena above), shown frozen.
func _arena(options: Dictionary[String, String]) -> void:
	var sides: PackedStringArray = options["arena"].split(":")
	if options.has("preview"):
		_preview_arena(sides[0], sides[1] if sides.size() > 1 else "militia*6")
		return
	var armies: Array[ArmyState] = show_arena(sides[0], sides[1] if sides.size() > 1 else "militia*6",
		options["terrain"] if options.has("terrain") else "plains", options["layout"] if options.has("layout") else "",
		options["battle-seed"].to_int() if options.has("battle-seed") else 1, options["defend-order"] if options.has("defend-order") else "auto")
	_replay.set_switches(not options.has("banners") or options["banners"] != "off",
		options["numbers"] if options.has("numbers") else "all", not options.has("overview") or options["overview"] != "off")
	if options.has("pick"):
		var picked: int = options["pick"].to_int() - 1
		if picked >= 0 and picked < armies.size():
			_replay.pick_army(armies[picked].id)
	if options.has("benchmark"):
		return
	var striker: String = armies[0].units[0].def_id if not armies[0].is_empty() else ""
	var focus: int = armies[0].units[0].id if not armies[0].is_empty() else 0
	_replay.freeze_at(options["round"].to_int() if options.has("round") else 0, striker,
		options["zoom"].to_float() if options.has("zoom") else 0.0, focus,
		options["anim-time"].to_float() if options.has("anim-time") else -1.0)


## Shows a battle between made-up armies, [param attack] against [param defend] (each "unit*count,unit*count")
## on [param terrain]. The game is not touched: the armies are not added to it and the battle uses its own
## random numbers ([param battle_seed]). Returns the two armies. Unknown units are left out.
func show_arena(attack: String, defend: String, terrain: String = "plains", layout: String = "", battle_seed: int = 1, defend_order: String = "auto") -> Array[ArmyState]:
	var sides: PackedStringArray = [attack, defend]
	var ids: Array[int] = [1000000]
	var armies: Array[ArmyState] = []
	var by_side: Array[Array] = [[], []]
	for index: int in 2:
		for army_text: String in sides[index].split("/", false):
			var army: ArmyState = _arena_army(army_text, index, ids)
			if index == 1 and ArmyState.ORDERS.has(defend_order):
				army.battle_order = defend_order
			armies.append(army)
			by_side[index].append(army)
	var attackers: Array[ArmyState] = []
	attackers.assign(by_side[0])
	var defenders: Array[ArmyState] = []
	defenders.assign(by_side[1])
	var setting: Battle.Setting = Battle.Setting.of(terrain, layout)
	var rng: GameRng = GameRng.from_seed(battle_seed)
	var report: Battle.Report = Battle.fight(Game.content, rng, attackers, defenders, setting)
	var data: Dictionary = report.to_dict()
	data["pos"] = WorldPos.at(0, Vector2i.ZERO).to_dict()
	data["attacker"] = attackers[0].id
	var attacker_ids: Array[int] = []
	var leaders: Array[int] = []
	for army: ArmyState in armies:
		if army.owner == 0:
			attacker_ids.append(army.id)
		leaders.append(army.leader_id)
	data["attackers"] = attacker_ids
	data["leaders"] = leaders
	data["spoils"] = []
	_replay.show_battle(data)
	return armies


## --arena with --preview: the armies of [param attack] join you beside your first army and wait to attack those
## of [param defend], neutral on the next tile; then the attack preview opens. Unlike the arena alone, this puts
## the armies into the game (for checks only).
func _preview_arena(attack: String, defend: String) -> void:
	var state: GameState = Game.core.state
	var own: Array[ArmyState] = state.armies_of(state.current().id)
	if own.is_empty():
		return
	var at: WorldPos = own[0].pos
	var map: WorldMap = state.worlds[at.world]
	var target: WorldPos = null
	for direction: Vector2i in Pathfinder.STRAIGHT:
		var cell: Vector2i = at.cell + direction
		var terrain: TerrainDef = Game.content.get_terrain(map.terrain_at(cell)) if map.in_bounds(cell) else null
		if terrain != null and terrain.passable and state.site_at(WorldPos.at(at.world, cell)) == null:
			target = WorldPos.at(at.world, cell)
			break
	if target == null:
		return
	var ids: Array[int] = [1000000]
	var first: int = -1
	for index: int in 2:
		for army_text: String in (attack if index == 0 else defend).split("/", false):
			var army: ArmyState = _arena_army(army_text, index, ids)
			if index == 0:
				army.owner = state.current().id
				army.pos = at.duplicate_pos()
				army.attack_target = target.duplicate_pos()
				army.attack_order = state.new_id()
				first = army.id if first < 0 else first
			else:
				army.owner = GameState.NEUTRAL
				army.pos = target.duplicate_pos()
			state.armies[army.id] = army
	_show_troops(first)
	_replay.look_at_middle(0.0)


## One army for the arena from "unit*count,unit*count", on [param side]; [param ids] holds the next free id.
func _arena_army(text: String, side: int, ids: Array[int]) -> ArmyState:
	var army: ArmyState = ArmyState.new()
	army.id = ids[0]
	army.owner = side if side < Game.core.state.players.size() else GameState.NEUTRAL
	ids[0] += 1
	# unit*count, or unit+trait+trait*count for units with traits (data/traits.json); a "trait" that names an
	# experience level (veteran) gives the unit that level instead.
	for part: String in text.split(",", false):
		var bits: PackedStringArray = part.split("*")
		var named: PackedStringArray = bits[0].split("+")
		var def: UnitDef = Game.content.get_unit(named[0])
		if def == null:
			push_error("--arena: no unit %s" % named[0])
			continue
		for _i: int in (bits[1].to_int() if bits.size() > 1 else 1):
			var unit: UnitState = UnitState.create(ids[0], def)
			ids[0] += 1
			for trait_id: String in named.slice(1):
				var level: int = _level_named(trait_id)
				if level > 0:
					unit.xp = Experience.needed(Game.content, def, level)
				elif Game.content.get_trait(trait_id) == null:
					push_error("--arena: no trait %s" % trait_id)
				else:
					Traits.grant_unit(Game.content, army, unit, trait_id, Traits.FOREVER)
			army.units.append(unit)
			var full: UnitDef = Traits.fighting_def(Game.content, army, unit)
			unit.hp = full.hp
			if def.commander and army.leader_id == 0:
				army.leader_id = unit.id
	return army


## The experience level with id [param level_id] (1: the first), or 0.
static func _level_named(level_id: String) -> int:
	for index: int in Game.content.xp_levels.size():
		if Game.content.xp_levels[index].id == level_id:
			return index + 1
	return 0


## The AI plays every side for [param months] months or until someone wins (--autoplay, the debug panel).
func autoplay(months: int) -> void:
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
	while Game.loading:
		await get_tree().process_frame
	for _frame: int in 40:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	get_tree().quit()
