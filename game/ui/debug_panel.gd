class_name DebugPanel
extends PanelContainer
## The debug panel (F12): cheats and test options, only while data/rules.json debug_tools is on.
##
## Responsible for: turning buttons into [DebugCommand]s (so every cheat is logged and saved), test battles,
## letting the AI play, and display switches. Tiles are picked by clicking the map after pressing a button
## ([member MapView.picking]); "the army" is the army selected on the map.
## Must never: change the game state itself; everything that changes the game goes through [method Game.submit].

const WIDTH: float = 410.0
const SPEEDS: Array[float] = [1.0, 3.0, 10.0]

var map_view: MapView
var replay: BattleReplay
var hud: Hud
## The sky and light, for the night preview and switching them off.
var world_light: WorldLight
## Shows a made-up battle: (attack spec, defend spec, terrain, layout, seed) -> armies (main.gd show_arena).
var arena: Callable
## The AI plays every side for some months (main.gd autoplay).
var autoplay: Callable

## The Units tab: what to look for, how many, the list and the unit picked in it.
var _unit_search: LineEdit
var _spawn_count: SpinBox
var _unit_rows: Array[UnitRow] = []
var _spawn_unit: String = ""
var _spawn_label: Label
var _tabs: TabContainer
var _army_label: Label
var _tile_label: Label
## What the Game Director thinks of the player: the pressure, and the rest in words.
var _pressure: ProgressBar
var _director_label: Label
var _cheat_label: Label
var _unit_pick: OptionButton
var _unit_count: SpinBox
var _item_pick: OptionButton
var _trait_pick: OptionButton
var _group_pick: OptionButton
var _owner_pick: OptionButton
var _relation_player: OptionButton
var _relation_level: OptionButton
var _worlds: VBoxContainer
var _months: SpinBox
var _attackers: LineEdit
var _defenders: LineEdit
var _arena_unit: OptionButton
var _arena_count: SpinBox
var _terrain_pick: OptionButton
var _battle_seed: SpinBox
var _last_battle: Dictionary = {}
var _fog: CheckBox
var _regions: CheckBox


func _ready() -> void:
	visible = false
	set_anchors_preset(Control.PRESET_TOP_RIGHT)
	offset_left = -WIDTH - 8.0
	offset_right = -8.0
	offset_top = 44.0
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.07, 0.09, 0.94)
	style.border_color = Color(0.85, 0.35, 0.3)
	style.set_border_width_all(2)
	style.set_corner_radius_all(4)
	style.set_content_margin_all(8)
	add_theme_stylebox_override("panel", style)
	var column: VBoxContainer = VBoxContainer.new()
	add_child(column)
	var title: Label = Label.new()
	title.text = "Debug (F12)"
	title.add_theme_color_override("font_color", Color(1.0, 0.55, 0.45))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	_army_label = Label.new()
	_army_label.clip_text = true
	column.add_child(_army_label)
	var tabs: TabContainer = TabContainer.new()
	_tabs = tabs
	tabs.custom_minimum_size = Vector2(WIDTH, 0)
	_army_label.custom_minimum_size = Vector2(WIDTH, 0)
	column.add_child(tabs)
	tabs.add_child(_cheats_tab())
	tabs.add_child(_units_tab())
	tabs.add_child(_map_tab())
	tabs.add_child(_time_tab())
	tabs.add_child(_battle_tab())
	tabs.add_child(_display_tab())
	_cheat_label = Label.new()
	_cheat_label.add_theme_color_override("font_color", Color(0.75, 0.75, 0.75))
	column.add_child(_cheat_label)
	Game.game_started.connect(_refresh)
	Game.events_happened.connect(_on_events)
	map_view.selection_changed.connect(func(_army_id: int) -> void: _refresh())
	map_view.hover_changed.connect(func(cell: Vector2i) -> void:
		_tile_label.text = "Tile under the mouse: %d, %d (world %d)" % [cell.x, cell.y, map_view.world_index + 1])


func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.echo or key.physical_keycode != KEY_F12:
		return
	if Game.content.debug_tools:
		toggle()
	else:
		hud.show_message("Debug tools are off (data/rules.json debug_tools).")
	get_viewport().set_input_as_handled()


func toggle() -> void:
	visible = not visible
	if visible:
		_refresh()


## Opens the panel on the tab called [param title] (Cheats, Units, Map, Time, Battle, Display).
func open_tab(title: String) -> void:
	visible = true
	_refresh()
	for index: int in _tabs.get_tab_count():
		if _tabs.get_tab_title(index).to_lower() == title.to_lower():
			_tabs.current_tab = index
	_refresh()


# --- Tabs -----------------------------------------------------------------------------------------------------


func _cheats_tab() -> Control:
	var tab: VBoxContainer = _tab("Cheats")
	tab.add_child(ModalPanel.header("Resources"))
	var row: HBoxContainer = HBoxContainer.new()
	tab.add_child(row)
	for amount: int in [100, 1000, 10000]:
		row.add_child(_button("+%d" % amount, func() -> void:
			var command: DebugCommand = _cheat("resources")
			command.amount = amount
			Game.submit(command)))
	row.add_child(_button("Recruit again", func() -> void: Game.submit(_cheat("refill_slots")),
		"Every site you hold can recruit its full number again this month"))
	row.add_child(_button("Finish buildings", func() -> void: Game.submit(_cheat("finish_buildings")),
		"Everything you build is finished when this month ends"))
	row.add_child(_button("Frost / thaw", func() -> void: Game.submit(_cheat("frost")),
		"The fjords in the north freeze over now, or thaw when they are frozen"))
	_fog = _check("Fog of war", true)
	_fog.tooltip_text = "Off: you see the whole map and every army. What you explored is kept"
	_fog.toggled.connect(func(on: bool) -> void:
		if Game.core != null and on != Game.core.state.fog and not Game.submit(_cheat("fog")):
			_refresh())
	tab.add_child(_fog)
	_regions = _check("Regions and control", true)
	_regions.tooltip_text = "Off: everything your sites pay reaches you, as in a game without regions"
	_regions.toggled.connect(func(on: bool) -> void:
		if Game.core != null and on != Game.core.state.regions and not Game.submit(_cheat("regions")):
			_refresh())
	tab.add_child(_regions)
	tab.add_child(ModalPanel.header("Relations"))
	tab.add_child(_button("Anger the Naga", func() -> void: Game.submit(_cheat("anger")),
		"As if you had robbed their caravans for years: when the month ends hunters gather, and warriors set out for your coast if they can reach it"))
	tab.add_child(_button("Marry the Naga Queen", func() -> void: Game.submit(_cheat("marry")),
		"All land, people, armies and stores of the Naga are yours, and they are kin. The proposal itself comes with religion"))
	var relation_row: HBoxContainer = HBoxContainer.new()
	tab.add_child(relation_row)
	_relation_player = OptionButton.new()
	_relation_player.clip_text = true
	_relation_player.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	relation_row.add_child(_relation_player)
	_relation_level = OptionButton.new()
	for level_id: String in Relations.LEVELS:
		_relation_level.add_item(level_id)
	_relation_level.select(Relations.LEVELS.find(Relations.NEUTRAL))
	relation_row.add_child(_relation_level)
	relation_row.add_child(_button("Set relation", func() -> void:
		var command: DebugCommand = _cheat("set_relation")
		command.owner = _relation_player.get_selected_id()
		command.def_id = Relations.LEVELS[_relation_level.selected]
		Game.submit(command), "Your relation to the player chosen here becomes this level"))
	var favor_row: HBoxContainer = HBoxContainer.new()
	tab.add_child(favor_row)
	for step: int in [-100, 100, 500]:
		favor_row.add_child(_button("Favor %+d" % step, func() -> void:
			var command: DebugCommand = _cheat("add_favor")
			command.amount = step
			Game.submit(command), "A subject of the Empire (the Senator) gains or loses this much favor"))
	favor_row.add_child(_button("Damage +300", func() -> void:
		var command: DebugCommand = _cheat("add_damage")
		command.amount = 300
		Game.submit(command), "Into the Senator's damage ledger: past what is tolerated, the Empire demands compensation at month end"))
	favor_row.add_child(_button("Kaiser's decree", func() -> void: Game.submit(_cheat("decree")),
		"The Kaiser issues a decree to the Senator now"))
	tab.add_child(ModalPanel.header("The selected army"))
	var units: HBoxContainer = HBoxContainer.new()
	tab.add_child(units)
	_unit_pick = _picker(Game.content.units.keys(), func(id: String) -> String: return Game.content.get_unit(id).name)
	units.add_child(_unit_pick)
	_unit_count = _spin(1, 50, 1)
	units.add_child(_unit_count)
	units.add_child(_button("Add", func() -> void:
		var command: DebugCommand = _army_cheat("add_units")
		command.def_id = _picked(_unit_pick)
		command.count = int(_unit_count.value)
		Game.submit(command)))
	var actions: HBoxContainer = HBoxContainer.new()
	tab.add_child(actions)
	actions.add_child(_button("Heal", func() -> void: Game.submit(_army_cheat("heal"))))
	actions.add_child(_button("Full move", func() -> void: Game.submit(_army_cheat("refill"))))
	actions.add_child(_button("Teleport", func() -> void:
		var command: DebugCommand = _army_cheat("teleport")
		_pick_tile("Click where the army goes", func(pos: WorldPos) -> void:
			command.pos = pos
			Game.submit(command))))
	actions.add_child(_button("Kill", func() -> void: Game.submit(_army_cheat("kill"))))
	actions.add_child(_button("People +100", func() -> void:
		var command: DebugCommand = _army_cheat("people")
		command.amount = 100
		Game.submit(command), "100 more free people in the region where the army stands"))
	actions.add_child(_button("Next level", func() -> void: Game.submit(_army_cheat("level_up"))))
	actions.add_child(_button("Madder", func() -> void:
		var command: DebugCommand = _army_cheat("madden")
		command.amount = Madness.STEP
		Game.submit(command), "One more level of madness for every unit that is not immune. At the fifth they are Lost when the month ends"))
	var people_row: HBoxContainer = HBoxContainer.new()
	tab.add_child(people_row)
	people_row.add_child(_button("Rebellion", func() -> void: Game.submit(_army_cheat("rebellion")), "The commoners of the region where the army stands rise up when this month ends"))
	people_row.add_child(_button("Slave rebellion", func() -> void:
		var command: DebugCommand = _army_cheat("rebellion")
		command.def_id = ClassesDef.SLAVES
		Game.submit(command), "Your slaves (at least 10, in regions and armies) rise up when this month ends"))
	people_row.add_child(_button("Soldier rebellion", func() -> void:
		var command: DebugCommand = _army_cheat("rebellion")
		command.def_id = ClassesDef.SOLDIERS
		Game.submit(command), "Your soldiers (at least 34) rise up when this month ends, garrisons first"))
	people_row.add_child(_button("Elite rebellion", func() -> void:
		var command: DebugCommand = _army_cheat("rebellion")
		command.def_id = ClassesDef.ELITES
		Game.submit(command), "The elites of the region where the army stands (at least 8 then) rise up when this month ends"))
	people_row.add_child(_button("Leader rebellion", func() -> void:
		var command: DebugCommand = _army_cheat("rebellion")
		command.def_id = ClassesDef.LEADERS
		Game.submit(command), "The commander of the army (not your ruler), or a new one with 30 militia, turns against you when this month ends"))
	people_row.add_child(_button("Rebellions +1 year", func() -> void:
		var command: DebugCommand = _army_cheat("rebellion")
		command.def_id = "older"
		Game.submit(command), "Every rebellion against you has lasted 12 months more: unrest spreads, they raid, and others may rise up"))
	var items: HBoxContainer = HBoxContainer.new()
	tab.add_child(items)
	_item_pick = _picker(Game.content.items.keys(), func(id: String) -> String: return Game.content.get_item(id).name)
	items.add_child(_item_pick)
	items.add_child(_button("Give item", func() -> void:
		var command: DebugCommand = _army_cheat("give_item")
		command.def_id = _picked(_item_pick)
		Game.submit(command)))
	var traits: HBoxContainer = HBoxContainer.new()
	tab.add_child(traits)
	_trait_pick = _picker(Game.content.trait_order, func(id: String) -> String: return Game.content.get_trait(id).name)
	traits.add_child(_trait_pick)
	traits.add_child(_button("Give trait (whole army)", func() -> void:
		var command: DebugCommand = _army_cheat("give_trait")
		command.def_id = _picked(_trait_pick)
		Game.submit(command)))
	return tab


## Every unit there is with its picture; the one clicked can be put on the map or into the selected army.
func _units_tab() -> Control:
	var tab: VBoxContainer = _tab("Units")
	var top: HBoxContainer = HBoxContainer.new()
	tab.add_child(top)
	_unit_search = LineEdit.new()
	_unit_search.placeholder_text = "Search"
	_unit_search.clear_button_enabled = true
	_unit_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_unit_search.text_changed.connect(func(_text: String) -> void: _filter_units())
	top.add_child(_unit_search)
	_spawn_count = _spin(1, 100, 1)
	_spawn_count.tooltip_text = "How many"
	top.add_child(_spawn_count)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(WIDTH, 380)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tab.add_child(scroll)
	var list: VBoxContainer = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 2)
	scroll.add_child(list)
	var defs: Array[UnitDef] = []
	defs.assign(Game.content.units.values())
	defs.sort_custom(func(a: UnitDef, b: UnitDef) -> bool: return a.name.naturalnocasecmp_to(b.name) < 0)
	var group: ButtonGroup = ButtonGroup.new()
	for def: UnitDef in defs:
		var row: UnitRow = UnitRow.new(def)
		row.button_group = group
		row.pressed.connect(func() -> void: _choose_unit(def.id))
		list.add_child(row)
		_unit_rows.append(row)
	_spawn_label = _caption("Click a unit")
	tab.add_child(_spawn_label)
	var actions: HBoxContainer = HBoxContainer.new()
	tab.add_child(actions)
	actions.add_child(_button("Put on the map", _spawn_on_map,
		"Then click a tile: they appear there as a new army of yours, with a commander if they have none"))
	actions.add_child(_button("Into the selected army", func() -> void:
		if _spawn_unit.is_empty():
			hud.show_message("Click a unit in the list first.")
			return
		var command: DebugCommand = _army_cheat("add_units")
		command.def_id = _spawn_unit
		command.count = int(_spawn_count.value)
		Game.submit(command), "Commanders appear beside it, each with an army of their own"))
	return tab


func _choose_unit(unit_id: String) -> void:
	_spawn_unit = unit_id
	_spawn_label.text = "Chosen: %s" % Game.content.get_unit(unit_id).name


func _spawn_on_map() -> void:
	if _spawn_unit.is_empty():
		hud.show_message("Click a unit in the list first.")
		return
	_pick_tile("Click where they appear", func(pos: WorldPos) -> void:
		var command: DebugCommand = _cheat("spawn_units")
		command.def_id = _spawn_unit
		command.count = int(_spawn_count.value)
		command.pos = pos
		Game.submit(command))


## Shows only the units whose name or id has the searched text in it.
func _filter_units() -> void:
	var wanted: String = _unit_search.text.strip_edges()
	for row: UnitRow in _unit_rows:
		row.visible = wanted.is_empty() or row.def.name.containsn(wanted) or row.def.id.containsn(wanted)


## A unit in the list: its picture (or its letter, without one) and its name.
class UnitRow:
	extends Button

	const SIDE: float = 48.0

	var def: UnitDef


	func _init(unit: UnitDef) -> void:
		def = unit
		toggle_mode = true
		focus_mode = Control.FOCUS_NONE
		custom_minimum_size = Vector2(0, SIDE + 4.0)
		mouse_filter = Control.MOUSE_FILTER_PASS
		tooltip_text = def.id


	func _draw() -> void:
		var card: Rect2 = Rect2(4.0, 2.0, SIDE, SIDE)
		draw_rect(card, Color(0.36, 0.4, 0.44))
		var art: CanvasTexture = PlaceholderArt.smooth_texture("units", def.id)
		if art != null:
			PlaceholderArt.draw_in_card(self, art, card, 1, def.draw_size / 100.0)
		else:
			draw_string(ThemeDB.fallback_font, card.position + Vector2(0, SIDE * 0.7), def.symbol, HORIZONTAL_ALIGNMENT_CENTER, SIDE, 26)
		draw_string(ThemeDB.fallback_font, Vector2(card.end.x + 10.0, size.y * 0.5 + 5.0), def.name, HORIZONTAL_ALIGNMENT_LEFT,
			size.x - card.end.x - 14.0, 15)


func _map_tab() -> Control:
	var tab: VBoxContainer = _tab("Map")
	tab.add_child(ModalPanel.header("Sites and monsters"))
	var sites: HBoxContainer = HBoxContainer.new()
	tab.add_child(sites)
	_owner_pick = OptionButton.new()
	_owner_pick.clip_text = true
	_owner_pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sites.add_child(_owner_pick)
	sites.add_child(_button("Give a site", func() -> void:
		_pick_tile("Click a site", func(pos: WorldPos) -> void:
			var command: DebugCommand = _cheat("take_site")
			command.pos = pos
			command.owner = _owner_pick.get_selected_id()
			Game.submit(command)), "Click a site on the map: it goes to the player chosen here"))
	sites.add_child(_button("Give a region", func() -> void:
		_pick_tile("Click a region", func(pos: WorldPos) -> void:
			var command: DebugCommand = _cheat("take_region")
			command.pos = pos
			command.owner = _owner_pick.get_selected_id()
			Game.submit(command)), "Click a tile on the map: its region, with all sites and full control, goes to the player chosen here"))
	var groups: HBoxContainer = HBoxContainer.new()
	tab.add_child(groups)
	_group_pick = _picker(Game.content.groups.keys(), func(id: String) -> String: return id)
	groups.add_child(_group_pick)
	groups.add_child(_button("Spawn", func() -> void:
		_pick_tile("Click where the group appears", func(pos: WorldPos) -> void:
			var command: DebugCommand = _cheat("spawn_group")
			command.pos = pos
			command.def_id = _picked(_group_pick)
			Game.submit(command))))
	tab.add_child(_button("Kill every army on a tile", func() -> void:
		_pick_tile("Click a tile to clear", func(pos: WorldPos) -> void:
			for army: ArmyState in Game.core.state.armies_at(pos):
				var command: DebugCommand = _cheat("kill")
				command.army_id = army.id
				if not Game.submit(command):
					return)))
	var nests: HBoxContainer = HBoxContainer.new()
	nests.add_theme_constant_override("separation", 8)
	tab.add_child(nests)
	nests.add_child(_button("Feed the Carapace nests: 100 food", func() -> void:
		var command: DebugCommand = _cheat("feed_nests")
		command.amount = 100
		Game.submit(command)))
	nests.add_child(_button("Every nest raids", func() -> void: Game.submit(_cheat("send_nests"))))
	nests.add_child(_button("The Dreamseers set out", func() -> void: Game.submit(_cheat("send_horde")),
		"When this month ends, one circle of Deep Ones of every Sunken City goes to take people from the Naga"))
	nests.add_child(_button("A dead giant sinks", func() -> void: Game.submit(_cheat("sink_whale")),
		"Somewhere in the Abyss; turn the fog off (Cheats) to find it"))
	var minds: CheckBox = _check("Show what bands know and want", false)
	minds.tooltip_text = "Bright patch: what a band sees. Orange line: a goal it knows. Violet, dashed: where the Director whispered there is something. Green: on its way home. Question mark: it knows of nothing"
	minds.toggled.connect(func(on: bool) -> void: map_view.minds.visible = on)
	tab.add_child(minds)
	tab.add_child(ModalPanel.header("Game Director"))
	_pressure = ProgressBar.new()
	_pressure.custom_minimum_size = Vector2(0, 22)
	_pressure.show_percentage = false
	for part: String in ["background", "fill"]:
		var bar: StyleBoxFlat = StyleBoxFlat.new()
		bar.bg_color = Color(0.8, 0.36, 0.24) if part == "fill" else Color(0.2, 0.19, 0.18)
		bar.set_corner_radius_all(3)
		_pressure.add_theme_stylebox_override(part, bar)
	_pressure.tooltip_text = "Pressure: raids, lost sites and battles, rebellions and hunger raise it, every month eases it. At its peak a breather begins"
	tab.add_child(_pressure)
	_director_label = Label.new()
	_director_label.add_theme_font_size_override("font_size", 14)
	tab.add_child(_director_label)
	tab.add_child(ModalPanel.header("Worlds"))
	_worlds = VBoxContainer.new()
	tab.add_child(_worlds)
	_tile_label = Label.new()
	tab.add_child(_tile_label)
	return tab


func _time_tab() -> Control:
	var tab: VBoxContainer = _tab("Time")
	tab.add_child(_button("End the month now", func() -> void: await Game.begin_end_turn()))
	var row: HBoxContainer = HBoxContainer.new()
	tab.add_child(row)
	_months = _spin(1, 200, 5)
	row.add_child(_months)
	row.add_child(_button("AI plays these months for you", func() -> void: autoplay.call(int(_months.value)),
		"The AI plays every side, yours too, then hands the game back"))
	return tab


func _battle_tab() -> Control:
	var tab: VBoxContainer = _tab("Battle")
	tab.add_child(ModalPanel.header("Test battle (not part of the game)"))
	tab.add_child(_caption("Attackers, then defenders: unit*count, unit*count"))
	_attackers = LineEdit.new()
	_attackers.text = "dawn_swordsman*6"
	tab.add_child(_attackers)
	_defenders = LineEdit.new()
	_defenders.text = "militia*8"
	tab.add_child(_defenders)
	var adder: HBoxContainer = HBoxContainer.new()
	tab.add_child(adder)
	_arena_unit = _picker(Game.content.units.keys(), func(id: String) -> String: return Game.content.get_unit(id).name)
	adder.add_child(_arena_unit)
	_arena_count = _spin(1, 40, 6)
	adder.add_child(_arena_count)
	adder.add_child(_button("+A", func() -> void: _add_to(_attackers), "Add to the attackers"))
	adder.add_child(_button("+D", func() -> void: _add_to(_defenders), "Add to the defenders"))
	var setting: HBoxContainer = HBoxContainer.new()
	tab.add_child(setting)
	_terrain_pick = _picker(Game.content.terrain_order, func(id: String) -> String: return Game.content.get_terrain(id).name)
	_terrain_pick.select(maxi(Array(_ids_of(_terrain_pick)).find("plains"), 0))
	setting.add_child(_terrain_pick)
	_battle_seed = _spin(1, 9999, 1)
	_battle_seed.tooltip_text = "Battle seed: the same seed fights the same battle"
	setting.add_child(_battle_seed)
	var defence: HBoxContainer = HBoxContainer.new()
	tab.add_child(defence)
	var walls: OptionButton = OptionButton.new()
	walls.focus_mode = Control.FOCUS_NONE
	for named: String in ["No wall", "Palisade (town)", "Stone wall (citadel)", "Guard tower", "Anemones (Naga city)", "Anemones (outpost)"]:
		walls.add_item(named)
	defence.add_child(walls)
	var charge: CheckBox = _check("Defenders charge from the gate", false)
	defence.add_child(charge)
	setting.add_child(_button("Fight", func() -> void:
		arena.call(_attackers.text, _defenders.text, _picked(_terrain_pick), ["", "town_palisade", "citadel_walls", "guard_tower", "anemone_garden", "anemone_belt"][walls.selected], int(_battle_seed.value),
			ArmyState.ORDER_SORTIE if charge.button_pressed else ArmyState.ORDER_AUTO)))
	tab.add_child(ModalPanel.header("Replays"))
	tab.add_child(_button("Show the last battle again", func() -> void:
		if _last_battle.is_empty():
			hud.show_message("No battle yet.")
		else:
			replay.show_battle(_last_battle)))
	var speeds: HBoxContainer = HBoxContainer.new()
	tab.add_child(speeds)
	speeds.add_child(_caption("Replay speed"))
	for speed: float in SPEEDS:
		speeds.add_child(_button("x%d" % int(speed), func() -> void: replay.set_speed(speed)))
	return tab


func _display_tab() -> Control:
	var tab: VBoxContainer = _tab("Display")
	var wind: CheckBox = _check("Trees sway in the wind", true)
	var water: CheckBox = _check("Moving water", true)
	var effects: Callable = func(_on: bool) -> void: map_view.show_effects(wind.button_pressed, water.button_pressed)
	wind.toggled.connect(effects)
	water.toggled.connect(effects)
	var grid: CheckBox = _check("Tile grid", true)
	grid.toggled.connect(map_view.show_grid)
	var fps: CheckBox = _check("Frame rate (F3)", hud.fps_shown())
	fps.toggled.connect(hud.show_fps)
	var calm: CheckBox = _check("Fewer frames while nothing moves", FrameLimit.on)
	calm.toggled.connect(FrameLimit.use)
	var light: CheckBox = _check("Sky and light", true)
	light.toggled.connect(func(on: bool) -> void:
		if world_light != null:
			world_light.set_shown(on))
	var night: CheckBox = _check("Night (preview; rituals will bring it)", false)
	night.toggled.connect(func(on: bool) -> void:
		if world_light != null:
			world_light.set_night(on))
	for box: CheckBox in [wind, water, grid, fps, calm, light, night]:
		tab.add_child(box)
	tab.add_child(_button("Reload art", func() -> void:
		PlaceholderArt.clear_cache()
		map_view.refresh_art()
		hud.show_message("Art reloaded (map decorations need a new game)."),
		"Reads changed pictures again without restarting"))
	tab.add_child(_button("Reload data", func() -> void:
		var problems: PackedStringArray = Game.reload_content()
		hud.show_message("Data reloaded." if problems.is_empty() else "Data problems: %s" % "; ".join(problems))
		map_view.refresh_art(),
		"Reads data/*.json again: changed stats and prices apply at once (new ids need a new game)"))
	return tab


# --- Helpers --------------------------------------------------------------------------------------------------


## What the [Director] remembers of the player in turn, and how many bands it lets go for them.
func _show_director(state: GameState) -> void:
	var me: int = state.current().id
	var memory: DirectorState = Director.memory_of(state, me)
	_pressure.visible = memory != null
	if memory == null:
		_director_label.text = "It paces only human players"
		return
	var def: DirectorDef = Game.content.director
	_pressure.value = memory.pressure
	var plan: Director.Plan = Director.plan_of(state)
	var lines: PackedStringArray = PackedStringArray()
	lines.append("Pressure %d of 100, a breather from %d on" % [memory.pressure, def.peak])
	lines.append("Bands after you: %d, it allows %d" % [plan.after[me] if plan.after.has(me) else 0, Director.room_for(Game.content, state, me)])
	if memory.breather > 0:
		lines.append("Breather: %d more months" % memory.breather)
	elif Director.too_calm(Game.content, state, me):
		lines.append("Too calm for %d months: it whispers precisely" % memory.calm)
	else:
		lines.append("Calm for %d months, too calm from %d on" % [memory.calm, def.calm])
	if memory.luck > 0:
		lines.append("Luck: +%d%% to find an item, %d more months" % [def.luck, memory.luck])
	_director_label.text = "\n".join(lines)


func _refresh() -> void:
	if Game.core == null or not visible:
		return
	var state: GameState = Game.core.state
	var army: ArmyState = state.get_army(map_view.selected_army)
	var leader: UnitState = army.commander() if army != null else null
	var leader_def: UnitDef = Game.content.get_unit(leader.def_id) if leader != null else null
	_army_label.text = "Army: %s (%d units, %d moves)" % [leader_def.name if leader_def != null else "troops", army.size(), army.ap] \
		if army != null else "Army: none selected"
	_fog.set_pressed_no_signal(state.fog)
	_regions.set_pressed_no_signal(state.regions)
	_cheat_label.text = "Cheats used this game: %d" % state.cheats
	_show_director(state)
	_owner_pick.clear()
	for player: PlayerState in state.players:
		_owner_pick.add_item(player.name, player.id)
	_owner_pick.select(state.current().id)
	_relation_player.clear()
	for player: PlayerState in state.players:
		if player.id != state.current().id:
			_relation_player.add_item(player.name, player.id)
	for child: Node in _worlds.get_children():
		_worlds.remove_child(child)
		child.queue_free()
	for index: int in state.worlds.size():
		var world: WorldDef = Game.content.get_world(state.worlds[index].def_id)
		_worlds.add_child(_button("Go to %s" % (world.name if world != null else "world %d" % (index + 1)),
			func() -> void: map_view.show_world(index)))


func _on_events(events: Array[GameEvent]) -> void:
	for event: GameEvent in events:
		if event.type == GameEvent.BATTLE:
			_last_battle = event.data
	_refresh()


func _cheat(action: String) -> DebugCommand:
	return DebugCommand.create(Game.core.state.current().id, action)


func _army_cheat(action: String) -> DebugCommand:
	var command: DebugCommand = _cheat(action)
	command.army_id = map_view.selected_army
	return command


func _pick_tile(hint: String, then: Callable) -> void:
	hud.show_message(hint + " (right click cancels)")
	map_view.picking = then


func _add_to(line: LineEdit) -> void:
	var part: String = "%s*%d" % [_picked(_arena_unit), int(_arena_count.value)]
	line.text = part if line.text.strip_edges().is_empty() else line.text + "," + part


func _tab(title: String) -> VBoxContainer:
	var tab: VBoxContainer = VBoxContainer.new()
	tab.name = title
	tab.add_theme_constant_override("separation", 6)
	return tab


func _button(text: String, action: Callable, tooltip: String = "") -> Button:
	var made: Button = ModalPanel.button(text, action)
	made.tooltip_text = tooltip
	return made


func _caption(text: String) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 13)
	return label


func _check(text: String, on: bool) -> CheckBox:
	var box: CheckBox = CheckBox.new()
	box.text = text
	box.button_pressed = on
	box.focus_mode = Control.FOCUS_NONE
	return box


func _spin(low: float, high: float, start: float) -> SpinBox:
	var spin: SpinBox = SpinBox.new()
	spin.min_value = low
	spin.max_value = high
	spin.value = start
	return spin


## A drop-down of [param ids], sorted by the names [param name_of] gives them; the id is kept as metadata.
func _picker(ids: Array, name_of: Callable) -> OptionButton:
	var entries: Array[PackedStringArray] = []
	for value: Variant in ids:
		var id: String = str(value)
		entries.append(PackedStringArray([str(name_of.call(id)), id]))
	entries.sort_custom(func(a: PackedStringArray, b: PackedStringArray) -> bool: return a[0].naturalnocasecmp_to(b[0]) < 0)
	var pick: OptionButton = OptionButton.new()
	pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pick.fit_to_longest_item = false
	pick.clip_text = true
	pick.custom_minimum_size = Vector2(120, 0)
	for entry: PackedStringArray in entries:
		pick.add_item(entry[0])
		pick.set_item_metadata(pick.item_count - 1, entry[1])
	return pick


func _picked(pick: OptionButton) -> String:
	return str(pick.get_item_metadata(pick.selected)) if pick.selected >= 0 else ""


func _ids_of(pick: OptionButton) -> PackedStringArray:
	var ids: PackedStringArray = PackedStringArray()
	for index: int in pick.item_count:
		ids.append(str(pick.get_item_metadata(index)))
	return ids
