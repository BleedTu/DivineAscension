class_name FormationPanel
extends PanelContainer
## The panel beside your troops in the troop view (and the preview of an attack). From the top: what is chosen on
## the field ([PlacementLayer]) and the buttons giving it to a commander or leaving it on the tile ([signal
## give_requested]); the formations ([FormationButton], [ArrangeArmyCommand]) for the armies of the chosen units,
## or for all when nobody is chosen; and the armies top to bottom as they will stand ([method Battle.formation]),
## each with its commander, command rank and troops. A click on a name shows that army in numbers. Up / Down move
## a band, Behind puts it in a second line behind the front (Front brings it back), Merge puts its armies in the
## one band of the side's merged armies (Split gives them their own again); Auto lets the battle order them
## (highest command rank in the middle) in plain lines. Every change is made of commands, so the field redraws as
## it will be. Units placed by hand stand where they were put; the band buttons, formations and Auto put them
## back in their bands, and Undo takes back any of it. Each band also has its orders ([SetBattleOrderCommand]):
## Auto, Advance, Hit and run or Hold, and the kind of enemy it prefers. A defender's line and orders are locked
## once an attack on it is ordered.

## The line was changed (after its commands): the troop view redraws with the units on their new squares.
signal changed
## The line is about to change: how the armies stand now can be remembered.
signal before_change
## The player asked to undo the last change.
signal undo_requested
## The player gives the chosen units to this army ([constant TransferUnitsCommand.LEAVE]: leaves them on the tile).
signal give_requested(to_army: int)
## The player wants to see this army in numbers.
signal army_requested(army_id: int)

const FONT: int = 14
const BACKGROUND: Color = Color(0.05, 0.05, 0.06, 0.82)
const WIDTH: float = 426.0
## More armies than this scroll.
const ARMIES_SHOWN: int = 4
const ARMY_HEIGHT: float = 62.0

var _armies: Array[ArmyState] = []
var _attacking: bool = false
var _groups: Array[PackedInt32Array] = []
## Each army's line and merging as the panel will send them (the game's own change only by command).
var _line: Dictionary[int, int] = {}
var _merged: Dictionary[int, bool] = {}
var _rows: VBoxContainer
## What is chosen, who can take it, and the formations: rebuilt when the choice changes.
var _choice_rows: VBoxContainer
var _chosen: Dictionary[int, bool] = {}
var _lead: int = 0
var _locked: bool = false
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
## already, shown but not changed. [param lead]: the army shown in numbers; [param chosen]: the units chosen, by id;
## [param can_undo]: a change can be undone.
func show_for(armies: Array[ArmyState], attacking: bool, locked: bool, lead: int, chosen: Dictionary[int, bool], can_undo: bool) -> void:
	_armies = armies.duplicate()
	_attacking = attacking
	_locked = locked
	_lead = lead
	_groups = Battle.formation(Game.content, _armies)
	_line.clear()
	_merged.clear()
	for army: ArmyState in _armies:
		_line[army.id] = army.band_line
		_merged[army.id] = army.merged
	for child: Node in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	_choice_rows = VBoxContainer.new()
	_choice_rows.add_theme_constant_override("separation", 4)
	_rows.add_child(_choice_rows)
	show_choice(chosen)
	var header: HBoxContainer = HBoxContainer.new()
	header.add_theme_constant_override("separation", 4)
	header.add_child(_text(Lang.t("Armies, top to bottom") + ("" if attacking else Lang.t(" (defending)")), Color(0.95, 0.88, 0.62)))
	var spacer: Control = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)
	var undo: Button = _button(Lang.t("Undo"), undo_requested.emit, locked or not can_undo)
	undo.tooltip_text = Lang.t("Undo the last change of places, formation or line (Ctrl+Z).")
	header.add_child(undo)
	var auto: Button = _button(Lang.t("Auto"), _auto, locked or not (_any_placed() or _by_hand()))
	auto.tooltip_text = Lang.t("Let the battle place everything: plain lines, the highest command rank in the middle.")
	header.add_child(auto)
	_rows.add_child(header)
	var bands: VBoxContainer = VBoxContainer.new()
	bands.add_theme_constant_override("separation", 4)
	if _groups.size() > ARMIES_SHOWN:
		var scroll: ScrollContainer = ScrollContainer.new()
		scroll.custom_minimum_size = Vector2(0, ARMY_HEIGHT * ARMIES_SHOWN)
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.add_child(bands)
		_rows.add_child(scroll)
	else:
		_rows.add_child(bands)
	for index: int in _groups.size():
		bands.add_child(_row(index, locked))
		if not Builders.leads(Game.content, _army(_groups[index][0])):
			bands.add_child(_orders_row(index, locked))
	if _by_hand() and not locked:
		var hand: Label = _text(Lang.t("Placed by hand: a formation or Auto puts the units back in their ranks."), Color(0.8, 0.85, 1.0))
		hand.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hand.custom_minimum_size = Vector2(WIDTH, 0)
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
		note.custom_minimum_size = Vector2(WIDTH, 0)
		_rows.add_child(note)
	visible = _groups.size() > 0
	reset_size()
	var left: float = 12.0
	if attacking:
		left = get_parent_area_size().x - get_combined_minimum_size().x - 12.0
	position = Vector2(left, BattleReplay.BAR_HEIGHT + 10.0)


## Shows what is chosen ([param chosen]: unit ids), where it can go, and the formations.
func show_choice(chosen: Dictionary[int, bool]) -> void:
	_chosen = chosen
	for child: Node in _choice_rows.get_children():
		_choice_rows.remove_child(child)
		child.queue_free()
	var counts: Dictionary[String, int] = {}
	for army: ArmyState in _armies:
		for unit: UnitState in _army(army.id).units:
			if _chosen.has(unit.id):
				counts[unit.def_id] = (counts[unit.def_id] if counts.has(unit.def_id) else 0) + 1
	var kinds: Array[String] = []
	kinds.assign(counts.keys())
	kinds.sort_custom(func(a: String, b: String) -> bool: return counts[a] > counts[b] or (counts[a] == counts[b] and a < b))
	var names: PackedStringArray = PackedStringArray()
	for def_id: String in kinds:
		var def: UnitDef = Game.content.get_unit(def_id)
		names.append("%d %s" % [counts[def_id], def.name if def != null else def_id])
	var what: Label = _text(Lang.t("Chosen: %s") % ", ".join(names) if not names.is_empty() else Lang.t("Click units to choose them, double click for all of a kind."),
		Color(1, 1, 1, 0.95) if not names.is_empty() else Color(1, 1, 1, 0.6))
	what.clip_text = true
	what.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	what.custom_minimum_size = Vector2(WIDTH, 0)
	what.mouse_filter = Control.MOUSE_FILTER_PASS
	what.tooltip_text = "\n".join(names)
	_choice_rows.add_child(what)
	_add_flow(_give_items())
	var formations: Array[Control] = []
	var arranged: Array[ArmyState] = _to_arrange()
	var whose: PackedStringArray = PackedStringArray()
	for army: ArmyState in arranged:
		whose.append(_name_of(army, false))
	var title: Label = _text(Lang.t("Formation") if _armies.size() < 2 else (Lang.t("Formation of all armies here") if arranged.size() == _armies.size()
		else Lang.t("Formation of %s") % ", ".join(whose)), Color(0.95, 0.88, 0.62))
	title.clip_text = true
	title.custom_minimum_size = Vector2(WIDTH, 0)
	_choice_rows.add_child(title)
	for shape: String in ArmyState.SHAPES:
		if shape == ArmyState.SHAPES[5]:
			var defending: Label = _text(Lang.t("Made for defending:"), Color(1, 1, 1, 0.7))
			defending.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			defending.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			defending.custom_minimum_size = Vector2(FormationButton.SIZE.x * 2.0 + 4.0, FormationButton.SIZE.y)
			formations.append(defending)
		var current: bool = not arranged.is_empty() and arranged.all(func(army: ArmyState) -> bool:
			return army.shape == shape and not army.units.any(func(unit: UnitState) -> bool: return unit.has_spot()))
		formations.append(FormationButton.make(shape, _attacking, current, _locked, _arrange.bind(shape)))
	_add_flow(formations)
	reset_size()


## Adds [param items] in as many rows as the panel's width needs.
func _add_flow(items: Array[Control]) -> void:
	var row: HBoxContainer = null
	var used: float = 0.0
	for item: Control in items:
		var wide: float = 0.0
		if row != null:
			row.add_child(item)
			wide = item.get_combined_minimum_size().x
		if row == null or used + wide > WIDTH + 0.5:
			if row != null:
				row.remove_child(item)
			row = HBoxContainer.new()
			row.add_theme_constant_override("separation", 4)
			_choice_rows.add_child(row)
			row.add_child(item)
			wide = item.get_combined_minimum_size().x
			used = 0.0
		used += wide + 4.0


## "Give to:" and a button for each commander here with its leadership, and one for leaving the units on the tile.
func _give_items() -> Array[Control]:
	var row: Array[Control] = [_text(Lang.t("Give to:"), Color(1, 1, 1, 0.8))]
	var waiting: bool = not _armies.is_empty() and _army(_armies[0].id).attack_target != null
	for army: ArmyState in _armies:
		var held: ArmyState = _army(army.id)
		if _armies.size() < 2 or held.leaderless() or Builders.leads(Game.content, held):
			continue
		var button: Button = _button("%s  %d/%d" % [_name_of(held, false), Leadership.used(Game.content, held), Leadership.of(Game.content, held)],
			give_requested.emit.bind(held.id), waiting or not _movable(held.id))
		button.tooltip_text = _give_tip(waiting, Lang.t("The chosen units join this army, as many as it can still lead, and stand with their own kind there."))
		row.append(button)
	var leave: Button = _button(Lang.t("Leave here"), give_requested.emit.bind(TransferUnitsCommand.LEAVE), waiting or not _movable(TransferUnitsCommand.LEAVE))
	leave.tooltip_text = _give_tip(waiting, Lang.t("The chosen units stay on this tile without a commander."))
	row.append(leave)
	return row


func _give_tip(waiting: bool, tip: String) -> String:
	return Lang.t("An army waiting to attack cannot swap units.") if waiting else tip


## Whether any chosen unit can go to army [param to_army]: none that leads an army, and none already there.
func _movable(to_army: int) -> bool:
	for army: ArmyState in _armies:
		var held: ArmyState = _army(army.id)
		if held.id == to_army or (to_army == TransferUnitsCommand.LEAVE and held.leaderless()):
			continue
		for unit: UnitState in held.units:
			if _chosen.has(unit.id) and unit.id != held.leader_id:
				return true
	return false


## The armies a formation button is for: those with chosen units (and whoever is merged with them), or all.
func _to_arrange() -> Array[ArmyState]:
	var found: Array[ArmyState] = []
	for group: PackedInt32Array in _groups:
		var wanted: bool = false
		for army_id: int in group:
			wanted = wanted or _army(army_id).units.any(func(unit: UnitState) -> bool: return _chosen.has(unit.id))
		if wanted or _chosen.is_empty():
			for army_id: int in group:
				found.append(_army(army_id))
	return found


func _arrange(shape: String) -> void:
	before_change.emit()
	busy = true
	for army: ArmyState in _to_arrange():
		Game.submit(ArrangeArmyCommand.create(Game.core.state.current().id, army.id, shape))
	busy = false
	changed.emit()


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
	var look: Button = _button(what, func() -> void: army_requested.emit(group[0]), false)
	look.flat = true
	look.add_theme_color_override("font_color", Color(1.0, 0.92, 0.55) if group.has(_lead) else Color(1, 1, 1, 0.9))
	look.clip_text = true
	look.alignment = HORIZONTAL_ALIGNMENT_LEFT
	look.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	look.tooltip_text = Lang.t("Show this army in numbers.")
	row.add_child(look)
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


## "Captain (4)": the army's highest-ranked commander and ([param ranked]) its command rank.
func _name_of(army: ArmyState, ranked: bool = true) -> String:
	var best: UnitDef = null
	for unit: UnitState in army.units:
		var def: UnitDef = Game.content.get_unit(unit.def_id)
		if def != null and def.commander and (best == null or def.command_rank > best.command_rank):
			best = def
	if best == null:
		return Lang.t("Leaderless troops")
	return "%s (%d)" % [best.name, best.command_rank] if ranked else best.name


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
	before_change.emit()
	var commands: Array[SetFormationCommand] = []
	var player: int = Game.core.state.current().id
	for place: int in _groups.size():
		for army_id: int in _groups[place]:
			commands.append(SetFormationCommand.create(player, army_id, place, _line[army_id], _merged[army_id]))
	_apply(commands)


func _auto() -> void:
	before_change.emit()
	busy = true
	for army: ArmyState in _armies:
		Game.submit(ArrangeArmyCommand.create(Game.core.state.current().id, army.id, ArmyState.SHAPE_LINE))
	busy = false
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
		if army.band_order >= 0 or army.shape != ArmyState.SHAPE_LINE:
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


func _button(text: String, action: Callable, disabled: bool) -> Button:
	var button: Button = Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", FONT - 1)
	button.disabled = disabled
	button.pressed.connect(action)
	return button
