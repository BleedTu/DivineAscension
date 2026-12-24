class_name FormationPanel
extends PanelContainer
## The battle line of your armies in the troop view (and the preview of an attack): their bands top to bottom
## as they will stand ([method Battle.formation]), each with its commander, command rank and troops. Up / Down
## move a band, Behind puts it in a second line behind the front (Front brings it back), Merge puts its armies
## in the one band of the side's merged armies (Split gives them their own again); Auto lets the battle order
## them (highest command rank in the middle). Every change is a [SetFormationCommand] for each army, so the
## field redraws as it will be. Units placed by hand ([PlacementLayer]) stand where they were put; the band
## buttons and Auto put them back in their bands. Its first row switches the troop view between Troops (moving
## units between armies) and Positions (placing them), and undoes the last placing. Each band also has its
## orders ([SetBattleOrderCommand]): Auto, Advance, Hit and run or Hold, and the kind of enemy it prefers. A
## defender's line and orders are locked once an attack on it is ordered.

## The line was changed (after its commands): the troop view redraws with the units on their new squares.
signal changed
## The player switched between Troops and Positions.
signal mode_toggled
## The player asked to undo the last placing.
signal undo_requested

const FONT: int = 14
const BACKGROUND: Color = Color(0.05, 0.05, 0.06, 0.82)

var _armies: Array[ArmyState] = []
var _attacking: bool = false
var _groups: Array[PackedInt32Array] = []
## Each army's line and merging as the panel will send them (the game's own change only by command).
var _line: Dictionary[int, int] = {}
var _merged: Dictionary[int, bool] = {}
var _rows: VBoxContainer
## While the panel's commands go in: the troop view waits for [signal changed] to redraw once.
var busy: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = BACKGROUND
	style.set_corner_radius_all(4)
	style.set_content_margin_all(8)
	add_theme_stylebox_override("panel", style)
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 4)
	add_child(_rows)
	visible = false


## Shows the line of [param armies] (your armies in one battle), over the enemy's side of the screen (the right
## when [param attacking], else the left) so it never hides your own line. [param locked]: a defender attacked
## already, shown but not changed. [param placing]: the troop view is in Positions mode; [param can_undo]: a
## placing can be undone.
func show_for(armies: Array[ArmyState], attacking: bool, locked: bool, placing: bool = false, can_undo: bool = false) -> void:
	_armies = armies.duplicate()
	_attacking = attacking
	_groups = Battle.formation(Game.content, _armies)
	_line.clear()
	_merged.clear()
	for army: ArmyState in _armies:
		_line[army.id] = army.band_line
		_merged[army.id] = army.merged
	for child: Node in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	var modes: HBoxContainer = HBoxContainer.new()
	modes.add_theme_constant_override("separation", 4)
	var troops: Button = _mode_button(Lang.t("Troops"), not placing)
	troops.tooltip_text = Lang.t("Click units to move them between your armies here.")
	modes.add_child(troops)
	var positions: Button = _mode_button(Lang.t("Positions"), placing)
	positions.tooltip_text = Lang.t("Place units: click one, then a square. Shift+click adds, double-click a commander for its army, drag a box.")
	modes.add_child(positions)
	if placing:
		var undo: Button = _button(Lang.t("Undo"), undo_requested.emit, locked or not can_undo)
		undo.tooltip_text = Lang.t("Undo the last placing (Ctrl+Z).")
		modes.add_child(undo)
	_rows.add_child(modes)
	var header: HBoxContainer = HBoxContainer.new()
	header.add_child(_text(Lang.t("Battle line, top to bottom") + ("" if attacking else Lang.t(" (defending)")), Color(0.95, 0.88, 0.62)))
	var spacer: Control = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)
	var auto: Button = _button(Lang.t("Auto"), _auto, locked or not (_any_placed() or _by_hand()))
	auto.tooltip_text = Lang.t("Let the battle place everything: bands, the highest command rank in the middle.")
	header.add_child(auto)
	_rows.add_child(header)
	for index: int in _groups.size():
		_rows.add_child(_row(index, locked))
		_rows.add_child(_orders_row(index, locked))
	if _by_hand() and not locked:
		var hand: Label = _text(Lang.t("Placed by hand: the buttons above put the units back in their bands."), Color(0.8, 0.85, 1.0))
		hand.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hand.custom_minimum_size = Vector2(380, 0)
		_rows.add_child(hand)
	if attacking:
		var always: CheckBox = CheckBox.new()
		always.text = Lang.t("Show this when I order an attack")
		always.button_pressed = UserSettings.preview_attacks
		always.focus_mode = Control.FOCUS_NONE
		always.add_theme_font_size_override("font_size", FONT - 1)
		always.tooltip_text = Lang.t("Off: attacks are ordered without this view; right click the army to open it.")
		always.toggled.connect(func(on: bool) -> void:
			UserSettings.preview_attacks = on
			UserSettings.save_settings())
		_rows.add_child(always)
	if locked:
		var note: Label = _text(Lang.t("An attack on these armies is ordered: they defend in the line set before."), Color(1.0, 0.72, 0.5))
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		note.custom_minimum_size = Vector2(380, 0)
		_rows.add_child(note)
	visible = _groups.size() > 0
	reset_size()
	var left: float = 12.0
	if attacking:
		left = get_parent_area_size().x - get_combined_minimum_size().x - 12.0
	position = Vector2(left, BattleReplay.BAR_HEIGHT + 10.0)


func _process(_delta: float) -> void:
	var replay: BattleReplay = get_parent() as BattleReplay
	if visible and replay != null and not replay.is_showing_troops():
		visible = false


func _row(index: int, locked: bool) -> HBoxContainer:
	var group: PackedInt32Array = _groups[index]
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	row.add_child(_button(Lang.t("Up"), _move.bind(index, -1), locked or index == 0))
	row.add_child(_button(Lang.t("Down"), _move.bind(index, 1), locked or index == _groups.size() - 1))
	var behind: bool = _line[group[0]] == 1
	var line: Button = _button(Lang.t("Front") if behind else Lang.t("Behind"), _set_line.bind(index, 0 if behind else 1), locked)
	line.tooltip_text = Lang.t("Stand in the front line.") if behind else Lang.t("Stand in a second line behind the front.")
	row.add_child(line)
	var merged: bool = _merged[group[0]]
	var merge: Button = _button(Lang.t("Split") if merged else Lang.t("Merge"), _set_merged.bind(index, not merged), locked)
	merge.tooltip_text = Lang.t("Give these armies a band each.") if merged else Lang.t("Stand in one band with the side's other merged armies.")
	row.add_child(merge)
	var names: PackedStringArray = PackedStringArray()
	var troops: int = 0
	for army_id: int in group:
		var army: ArmyState = _army(army_id)
		names.append(_name_of(army))
		troops += army.units.size()
	var what: String = "%s   %d" % [" + ".join(names), troops]
	if behind:
		what += Lang.t("   (behind)")
	row.add_child(_text(what, Color(1, 1, 1, 0.9)))
	return row


## Under a band's row: its orders and the kind of enemy it prefers.
func _orders_row(index: int, locked: bool) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	var indent: Control = Control.new()
	indent.custom_minimum_size = Vector2(24, 0)
	row.add_child(indent)
	var lead: ArmyState = _army(_groups[index][0])
	var hold: String = Lang.t("Hold") if not _attacking else Lang.t("Hold (when defending)")
	var sortie: String = Lang.t("Charge from the gate") if not _attacking else Lang.t("Charge from the gate (when defending)")
	row.add_child(_list(ArmyState.ORDERS, [Lang.t("Auto"), Lang.t("Advance"), Lang.t("Hit and run"), hold, sortie] as Array[String], lead.battle_order, locked,
		Lang.t("Auto: advance; when defending a wall, hold behind it.\nAdvance: go for the enemy at once.\n")
		+ Lang.t("Hit and run: charging units fall back after %d rounds of melee and charge again; archers keep their distance.\n") % Game.content.run_melee_rounds
		+ Lang.t("Hold (defenders): keep your places until the attackers are weak, or round %d. Once the wall is breached, melee units meet the enemy; archers keep their places.") % Game.content.hold_rounds
		+ Lang.t("\nCharge from the gate (defenders behind a wall): hold, but melee units charge out when enemies come near the gate, and it closes behind them. When %d%% of them are lost the others run back; whoever is too slow is left outside.") % Game.content.sortie_losses,
		func(order: String) -> void: _send_orders(index, order, lead.battle_focus)))
	row.add_child(_list(ArmyState.FOCUSES, [Lang.t("Any foe"), Lang.t("Front foes"), Lang.t("Middle foes"), Lang.t("Back foes")] as Array[String], lead.battle_focus, locked,
		Lang.t("The kind of enemy this band prefers when it has a choice (after whoever struck at it), ")
		+ Lang.t("and walks a little further to reach. Front: front-line troops; Back: archers, mages and the like."),
		func(focus: String) -> void: _send_orders(index, lead.battle_order, focus)))
	return row


## A list of [param texts] for [param values], showing [param current]; picking one calls [param action] with its
## value.
func _list(values: PackedStringArray, texts: Array[String], current: String, locked: bool, tip: String, action: Callable) -> OptionButton:
	var list: OptionButton = OptionButton.new()
	list.focus_mode = Control.FOCUS_NONE
	list.add_theme_font_size_override("font_size", FONT - 1)
	for index: int in values.size():
		list.add_item(texts[index], index)
	list.select(maxi(values.find(current), 0))
	list.disabled = locked
	list.tooltip_text = tip
	list.item_selected.connect(func(item: int) -> void: action.call(values[item]))
	return list


## Gives every army of band [param index] the same orders.
func _send_orders(index: int, order: String, focus: String) -> void:
	busy = true
	var player: int = Game.core.state.current().id
	for army_id: int in _groups[index]:
		Game.submit(SetBattleOrderCommand.create(player, army_id, order, focus))
	busy = false
	changed.emit()


## "Captain (4)": the army's highest-ranked commander and its command rank.
func _name_of(army: ArmyState) -> String:
	var best: UnitDef = null
	for unit: UnitState in army.units:
		var def: UnitDef = Game.content.get_unit(unit.def_id)
		if def != null and def.commander and (best == null or def.command_rank > best.command_rank):
			best = def
	return Lang.t("Leaderless troops") if best == null else "%s (%d)" % [best.name, best.command_rank]


func _move(index: int, step: int) -> void:
	var other: int = index + step
	if other < 0 or other >= _groups.size():
		return
	var moved: PackedInt32Array = _groups[index]
	_groups[index] = _groups[other]
	_groups[other] = moved
	_submit()


func _set_line(index: int, line: int) -> void:
	for army_id: int in _groups[index]:
		_line[army_id] = line
	_submit()


func _set_merged(index: int, merge: bool) -> void:
	if merge:
		# Into the side's merged band, if there is one, at its place and in its line (else this band becomes it).
		var target: int = -1
		for other: int in _groups.size():
			if other != index and _merged[_groups[other][0]]:
				target = other
				break
		if target < 0:
			for army_id: int in _groups[index]:
				_merged[army_id] = true
		else:
			var joined: PackedInt32Array = _groups[target]
			var line: int = _line[joined[0]]
			joined.append_array(_groups[index])
			for army_id: int in joined:
				_merged[army_id] = true
				_line[army_id] = line
			_groups[target] = joined
			_groups.remove_at(index)
	else:
		var parts: Array[PackedInt32Array] = []
		for army_id: int in _groups[index]:
			_merged[army_id] = false
			parts.append(PackedInt32Array([army_id]))
		_groups.remove_at(index)
		for offset: int in parts.size():
			_groups.insert(index + offset, parts[offset])
	_submit()


## Gives every army its band's place, line and merging, one command each; the troop view then redraws.
func _submit() -> void:
	var commands: Array[SetFormationCommand] = []
	var player: int = Game.core.state.current().id
	for place: int in _groups.size():
		for army_id: int in _groups[place]:
			commands.append(SetFormationCommand.create(player, army_id, place, _line[army_id], _merged[army_id]))
	_apply(commands)


func _auto() -> void:
	var commands: Array[SetFormationCommand] = []
	var player: int = Game.core.state.current().id
	for army: ArmyState in _armies:
		commands.append(SetFormationCommand.create(player, army.id, -1, _line[army.id], _merged[army.id]))
	_apply(commands)


func _apply(commands: Array[SetFormationCommand]) -> void:
	busy = true
	for command: SetFormationCommand in commands:
		Game.submit(command)
	# Back in their bands: no unit keeps a place set by hand.
	var ids: Array[int] = []
	var spots: Array[Vector2i] = []
	for army: ArmyState in _armies:
		var held: ArmyState = Game.core.state.get_army(army.id)
		for unit: UnitState in (held.units if held != null else army.units):
			if unit.has_spot():
				ids.append(unit.id)
				spots.append(UnitState.NO_SPOT)
	if not ids.is_empty():
		Game.submit(PlaceUnitsCommand.create(Game.core.state.current().id, ids, spots))
	busy = false
	changed.emit()


## Whether any of the armies' units were placed by hand.
func _by_hand() -> bool:
	for army: ArmyState in _armies:
		var held: ArmyState = Game.core.state.get_army(army.id)
		for unit: UnitState in (held.units if held != null else army.units):
			if unit.has_spot():
				return true
	return false


func _any_placed() -> bool:
	for army: ArmyState in _armies:
		if army.band_order >= 0:
			return true
	return false


## The army as the game holds it now (the list shown may be older than the last command).
func _army(army_id: int) -> ArmyState:
	var army: ArmyState = Game.core.state.get_army(army_id)
	if army != null:
		return army
	for shown: ArmyState in _armies:
		if shown.id == army_id:
			return shown
	return ArmyState.new()


func _text(text: String, color: Color) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", FONT)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


## One of the two mode buttons, held down when [param active]; pressing the other one switches.
func _mode_button(text: String, active: bool) -> Button:
	var button: Button = Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.toggle_mode = true
	button.button_pressed = active
	button.add_theme_font_size_override("font_size", FONT - 1)
	button.toggled.connect(func(_on: bool) -> void:
		if active:
			button.set_pressed_no_signal(true)
		else:
			mode_toggled.emit())
	return button


func _button(text: String, action: Callable, disabled: bool) -> Button:
	var button: Button = Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", FONT - 1)
	button.disabled = disabled
	button.pressed.connect(action)
	return button
