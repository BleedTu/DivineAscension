class_name Hud
extends CanvasLayer
## The on-screen interface: month and player bar, turn and save buttons, the selected army panel, messages
## and the key help. Built in code so it needs no hand-made scene while everything is placeholder.

const MESSAGE_SECONDS: float = 2.5

var map_view: MapView
var _status: Label
var _army_info: Label
var _message: Label
var _message_time: float = 0.0


func _ready() -> void:
	_build()
	Game.game_started.connect(_refresh)
	Game.events_happened.connect(_on_events)
	Game.command_refused.connect(show_message)
	map_view.selection_changed.connect(_on_selection_changed)


func show_message(text: String) -> void:
	_message.text = text
	_message.reset_size()
	_message.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 96)
	_message.visible = true
	_message_time = MESSAGE_SECONDS


func _process(delta: float) -> void:
	if _message_time > 0.0:
		_message_time -= delta
		if _message_time <= 0.0:
			_message.visible = false


func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	match key.physical_keycode:
		KEY_ENTER, KEY_KP_ENTER:
			_end_turn()
		KEY_TAB:
			map_view.select_next_army()
		KEY_F5:
			_save()
		KEY_F9:
			_load()
		_:
			return
	get_viewport().set_input_as_handled()


func _build() -> void:
	var root: Control = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	var top: PanelContainer = PanelContainer.new()
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	root.add_child(top)
	var bar: HBoxContainer = HBoxContainer.new()
	bar.add_theme_constant_override("separation", 8)
	top.add_child(bar)
	_status = Label.new()
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(_status)
	bar.add_child(_button("New game", _new_game))
	bar.add_child(_button("Save (F5)", _save))
	bar.add_child(_button("Load (F9)", _load))
	bar.add_child(_button("End turn (Enter)", _end_turn))

	var army_panel: PanelContainer = PanelContainer.new()
	root.add_child(army_panel)
	_army_info = Label.new()
	_army_info.custom_minimum_size = Vector2(260, 0)
	army_panel.add_child(_army_info)
	army_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	army_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 8)

	var help: Label = Label.new()
	help.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	help.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	help.grow_vertical = Control.GROW_DIRECTION_BEGIN
	help.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	help.add_theme_color_override("font_color", Color(1, 1, 1, 0.75))
	help.add_theme_color_override("font_outline_color", Color.BLACK)
	help.add_theme_constant_override("outline_size", 4)
	help.text = "Left click: select / move   Right click: deselect   Tab: next army\nWASD / arrows / middle drag: pan   Wheel: zoom"
	root.add_child(help)
	help.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 8)

	_message = Label.new()
	_message.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_message.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_message.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_message.add_theme_font_size_override("font_size", 20)
	_message.add_theme_color_override("font_outline_color", Color.BLACK)
	_message.add_theme_constant_override("outline_size", 6)
	_message.visible = false
	root.add_child(_message)
	_message.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 96)


func _button(text: String, action: Callable) -> Button:
	var button: Button = Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(action)
	return button


func _refresh() -> void:
	if Game.core == null:
		return
	var state: GameState = Game.core.state
	var player: PlayerState = state.current()
	var month: ContentDB.Month = Game.content.month_for_turn(state.turn)
	var faction: FactionDef = Game.content.get_faction(player.faction_id)
	var stock: PackedStringArray = PackedStringArray()
	for resource_id: String in player.resources:
		stock.append("%s %d" % [resource_id.capitalize(), player.resources[resource_id]])
	_status.text = "  %s, Year %d   |   %s (%s)   |   %s" % [
		month.name, Game.content.year_for_turn(state.turn), player.name,
		faction.name if faction != null else player.faction_id, "   ".join(stock)]
	_on_selection_changed(map_view.selected_army)


func _on_events(events: Array[GameEvent]) -> void:
	_refresh()
	for event: GameEvent in events:
		if event.type == GameEvent.MONTH_STARTED:
			var turn: int = DictRead.get_int(event.data, "turn")
			show_message("%s, Year %d" % [Game.content.month_for_turn(turn).name, Game.content.year_for_turn(turn)])


func _on_selection_changed(army_id: int) -> void:
	var army: ArmyState = Game.core.state.get_army(army_id) if Game.core != null else null
	if army == null:
		_army_info.text = "No army selected"
		return
	var counts: Dictionary[String, int] = {}
	for unit: UnitState in army.units:
		counts[unit.def_id] = (counts[unit.def_id] if counts.has(unit.def_id) else 0) + 1
	var lines: PackedStringArray = PackedStringArray()
	var leader: UnitDef = Game.content.get_unit(army.commander().def_id)
	lines.append("Commander: %s" % (leader.name if leader != null else "?"))
	lines.append("Movement: %d / %d" % [army.ap, army.max_ap(Game.content)])
	lines.append("Troops:")
	for def_id: String in counts:
		var def: UnitDef = Game.content.get_unit(def_id)
		lines.append("  %d x %s" % [counts[def_id], def.name if def != null else def_id])
	_army_info.text = "\n".join(lines)


func _end_turn() -> void:
	if Game.core != null:
		Game.end_turn()


func _new_game() -> void:
	Game.start_new_game(Game.default_setup(randi()))


func _save() -> void:
	var error: String = Game.save_game()
	show_message(error if not error.is_empty() else "Game saved.")


func _load() -> void:
	var error: String = Game.load_game()
	show_message(error if not error.is_empty() else "Game loaded.")
