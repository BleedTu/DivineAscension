class_name ArmyBar
extends PanelContainer
## The bar under your troops in the troop view (and the preview of an attack), in icons; every one says what it does when the
## mouse rests on it. At the left the switch between its two modes ([ModeButton], Space), then your armies here in the order of
## their number keys ([Hotkeys]), each a commander's card, one for each commander serving under them and one for each kind of its
## soldiers ([TroopCard]); the cards of armies merged into one band have a small sign. A click on a commander, or their number,
## makes it the one the bar is about (gold). Ctrl and a number give it that number, Shift and a number put it in a group with
## whoever has it: a group shares a frame and its number a colour, and the number goes through it one by one (in Position mode it
## also chooses all their troops).
##
## Troop mode: a click on a card moves one of those units into the gold army, or out of it ([TroopSwap]), a double click all of
## them; the bar then shows the gold army's leadership and undo (Z). Position mode: a click on a card chooses the units, and the
## bar has undo, the formations ([FormationButton], [ArrangeArmyCommand]) for the armies of the chosen units, else the gold
## one's, with Shift for all; and for the gold commander's band its place (up, down, second line, merge), its orders and the
## kind of enemy it prefers ([SetBattleOrderCommand]).
##
## Every change is made of commands, so the field redraws as it will be. Units placed by hand stand where they were put; a
## formation or a band's new place puts them back in their ranks, and undo takes back any of it. A defender's line and orders are
## locked once an attack on it is ordered, and an army waiting to attack cannot swap units.

## The line was changed (after its commands): the troop view redraws with the units on their new squares.
signal changed
## The line is about to change: how the armies stand now can be remembered.
signal before_change
## The player asked to undo the last change.
signal undo_requested
## The player switched to the other mode.
signal mode_switched
## Troop mode: the player clicked a card, for this unit; and double clicked, for all of its kind.
signal swap_requested(unit_id: int)
signal swap_more_requested
## The player pressed the number of these armies; and gave the gold commander a number, alone or in a group.
signal number_pressed(army_ids: Array[int])
signal number_given(number: int, together: bool)
## The player clicked this army's commander: the bar is about it now.
signal army_requested(army_id: int)
## The player clicked a card: these units are chosen, besides the others when [param adding].
signal units_picked(unit_ids: Array[int], adding: bool)

const HEIGHT: float = 67.0
const BUTTON: float = 44.0
const SMALL: float = 25.0
## How far the cards go with one notch of the wheel: about two of them.
const WHEEL_STEP: float = 90.0
## The colour of a group of commanders, by its number.
const GROUP_COLORS: Array[Color] = [Color(0.95, 0.38, 0.33), Color(0.36, 0.8, 0.95), Color(0.56, 0.88, 0.36), Color(0.83, 0.52, 0.98),
	Color(1.0, 0.62, 0.25), Color(0.3, 0.88, 0.7), Color(0.98, 0.55, 0.78), Color(0.55, 0.62, 1.0), Color(0.85, 0.85, 0.85)]
const FLANK_ICONS: PackedStringArray = ["flank_both", "flank_left", "flank_right"]
const ORDER_ICONS: PackedStringArray = ["order_auto", "order_advance", "order_hit_and_run", "order_hold", "order_sortie"]
const FOCUS_ICONS: PackedStringArray = ["any_foe", "front_foes", "middle_foes", "back_foes"]

var _armies: Array[ArmyState] = []
var _attacking: bool = false
var _groups: Array[PackedInt32Array] = []
## Each army's line and merging as the bar will send them (the game's own change only by command).
var _line: Dictionary[int, int] = {}
var _merged: Dictionary[int, bool] = {}
var _row: HBoxContainer
var _scroll: WheelScroll
var _chosen: Dictionary[int, bool] = {}
var _lead: int = 0
var _locked: bool = false
var _can_undo: bool = false
## Troop mode is on, and can be switched on and off.
var _troops: bool = false
var _able: bool = false
## Troop mode: the units a click brings into the gold army, by id.
var _joining: Dictionary[int, bool] = {}
## The number key of each army with a commander, and the card of the gold one.
var _numbers: Dictionary[int, int] = {}
var _gold_card: Control
var _shown_lead: int = -1
## While the bar's commands go in: the troop view waits for [signal changed] to redraw once.
var busy: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_force_pass_scroll_events = false
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = BattleTopBar.BACK
	style.border_color = BattleTopBar.RIM
	style.border_width_top = 1
	style.content_margin_left = 10.0
	style.content_margin_right = 10.0
	style.content_margin_top = 4.0
	style.content_margin_bottom = 4.0
	add_theme_stylebox_override("panel", style)
	_row = HBoxContainer.new()
	_row.add_theme_constant_override("separation", 5)
	add_child(_row)
	visible = false


## Shows [param armies] (your armies in one battle). [param attacking]: the enemy is on the right. [param locked]: a defender
## attacked already, shown but not changed. [param lead]: the army the bar is about; [param chosen]: the units chosen, by id;
## [param can_undo]: a change can be undone; [param troops]: in Troop mode, with [param joining] the units that can join.
func show_for(armies: Array[ArmyState], attacking: bool, locked: bool, lead: int, chosen: Dictionary[int, bool], can_undo: bool,
		troops: bool, joining: Dictionary[int, bool]) -> void:
	_troops = troops
	_joining = joining
	_able = not attacking
	_armies = armies.duplicate()
	_attacking = attacking
	_locked = locked
	_lead = lead
	_can_undo = can_undo
	_groups = Battle.formation(Game.content, _armies)
	_line.clear()
	_merged.clear()
	for army: ArmyState in _armies:
		_line[army.id] = army.band_line
		_merged[army.id] = army.merged
	visible = _groups.size() > 0
	show_choice(chosen)
	_fit()


## No bar: the troops shown are not yours.
func stop() -> void:
	visible = false
	_groups.clear()


## Shows the bar with [param chosen] (unit ids) chosen.
func show_choice(chosen: Dictionary[int, bool]) -> void:
	_chosen = chosen
	var scrolled: int = _scroll.scroll_horizontal if _scroll != null else 0
	for child: Node in _row.get_children():
		_row.remove_child(child)
		child.queue_free()
	_row.add_child(ModeButton.of(_troops, _able, mode_switched.emit))
	_row.add_child(VSeparator.new())
	_scroll = WheelScroll.new()
	_scroll.setup(true, WHEEL_STEP)
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_row.add_child(_scroll)
	var cards: HBoxContainer = HBoxContainer.new()
	cards.add_theme_constant_override("separation", 8)
	cards.custom_minimum_size.y = TroopCard.LEAD_SIZE.y
	_scroll.add_child(cards)
	_numbers = Hotkeys.numbers(Game.content, _armies)
	_gold_card = null
	var together: Array[ArmyState] = []
	var led: bool = false
	for army: ArmyState in Hotkeys.sorted(Game.content, _armies):
		if army.is_empty():
			continue
		if army.leaderless() and led:
			# Troops without a commander stand apart from those above, behind a line.
			if not together.is_empty():
				cards.add_child(_cards_of(together))
				together = []
			cards.add_child(VSeparator.new())
		led = not army.leaderless()
		if not together.is_empty() and _number_of(together[0]) != _number_of(army):
			cards.add_child(_cards_of(together))
			together = []
		if _number_of(army) == 0:
			cards.add_child(_cards_of([army]))
		else:
			together.append(army)
	if not together.is_empty():
		cards.add_child(_cards_of(together))
	_row.add_child(VSeparator.new())
	if _troops:
		_row.add_child(LeadBar.of(_army(_lead), _name_of(_army(_lead))))
		_add_undo()
		_keep_scroll(scrolled)
		return
	_add_undo()
	_row.add_child(VSeparator.new())
	_add_formations()
	var group_index: int = _lead_group()
	if group_index >= 0:
		_row.add_child(VSeparator.new())
		_add_place(group_index)
		_row.add_child(VSeparator.new())
		_add_orders(group_index)
	_keep_scroll(scrolled)


## Puts the cards back to where they were, and the gold army's in sight when another one is gold.
func _keep_scroll(to: int) -> void:
	_scroll.settle(to, _gold_card if _shown_lead != _lead else null)
	_shown_lead = _lead


## The wheel on the bar, also beside the cards, scrolls them and never zooms the field behind.
func _gui_input(event: InputEvent) -> void:
	if _scroll != null and _scroll.wheel(event):
		accept_event()


func _process(_delta: float) -> void:
	var replay: BattleReplay = get_parent() as BattleReplay
	if visible and replay != null and not replay.is_showing_troops():
		visible = false
	elif visible:
		_fit()


func _fit() -> void:
	var area: Vector2 = get_parent_area_size()
	size = Vector2(area.x, HEIGHT)
	position = Vector2(0.0, area.y - HEIGHT)


func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if not visible or key == null or not key.pressed or key.echo:
		return
	var number: int = _number_key(key.physical_keycode)
	if number > 0:
		if key.ctrl_pressed or key.shift_pressed:
			number_given.emit(number, key.shift_pressed)
		else:
			var ids: Array[int] = []
			for army: ArmyState in Hotkeys.sorted(Game.content, _armies):
				if _number_of(army) == number:
					ids.append(army.id)
			if not ids.is_empty():
				number_pressed.emit(ids)
	elif key.physical_keycode == KEY_SPACE:
		if _able:
			mode_switched.emit()
	elif letter_of(key) == KEY_Z:
		if _can_undo:
			undo_requested.emit()
	else:
		return
	get_viewport().set_input_as_handled()


## The number on a key of the row of numbers or the number pad; 0 for any other key.
static func _number_key(code: Key) -> int:
	if code >= KEY_1 and code <= KEY_9:
		return code - KEY_0
	return code - KEY_KP_0 if code >= KEY_KP_1 and code <= KEY_KP_9 else 0


## The letter printed on [param key], wherever it is: Z is not in the same place on every keyboard. On keyboards without our
## letters the one that is there on an American keyboard.
static func letter_of(key: InputEventKey) -> Key:
	return key.keycode if key.keycode >= KEY_A and key.keycode <= KEY_Z else key.physical_keycode


## The number key of [param army]; 0 for none.
func _number_of(army: ArmyState) -> int:
	return _numbers[army.id] if _numbers.has(army.id) else 0


## The armies here in the same group as army [param army_id], itself included; none when it has no group.
func _group_of(army_id: int) -> PackedInt32Array:
	var found: PackedInt32Array = PackedInt32Array()
	if _numbers.has(army_id) and _is_group(_numbers[army_id]):
		for other: int in _numbers:
			if _numbers[other] == _numbers[army_id]:
				found.append(other)
	return found


## Whether a group has number [param number]: more than one army here.
func _is_group(number: int) -> bool:
	return number > 0 and _numbers.values().count(number) > 1


## The cards of [param armies]: one army, or a group in a frame of its colour.
func _cards_of(armies: Array[ArmyState]) -> Control:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	for army: ArmyState in armies:
		_add_army_cards(row, _army(army.id))
	if armies.size() < 2:
		return row
	var color: Color = GROUP_COLORS[_number_of(armies[0]) - 1]
	var frame: PanelContainer = PanelContainer.new()
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(color, 0.13)
	style.border_color = color
	style.set_border_width_all(2)
	style.set_corner_radius_all(4)
	style.content_margin_left = 4.0
	style.content_margin_right = 4.0
	style.content_margin_top = 1.0
	style.content_margin_bottom = 1.0
	frame.add_theme_stylebox_override("panel", style)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	frame.add_child(row)
	return frame


func _add_army_cards(row: HBoxContainer, army: ArmyState) -> void:
	# Troops without a commander have only the cards of their kinds.
	var leader: UnitState = army.commander() if not army.leaderless() else null
	var kinds: Array[String] = []
	var units: Dictionary[String, Array] = {}
	var serving: Array[UnitState] = []
	for unit: UnitState in army.units:
		if unit == leader:
			continue
		if leader != null and Game.content.get_unit(unit.def_id).commander:
			serving.append(unit)
			continue
		if not units.has(unit.def_id):
			units[unit.def_id] = []
			kinds.append(unit.def_id)
		units[unit.def_id].append(unit.id)
	kinds.sort_custom(func(a: String, b: String) -> bool: return units[a].size() > units[b].size() or (units[a].size() == units[b].size() and a < b))
	if leader != null:
		_add_head(row, army, leader, serving.size())
	for unit: UnitState in serving:
		var own: Array[int] = [unit.id]
		var under: TroopCard = TroopCard.of(unit.def_id, -1, 1 if _chosen.has(unit.id) else 0, TroopCard.KIND_SIZE,
			_card_action(own))
		_for_swaps(under, own)
		var named: UnitDef = Game.content.get_unit(unit.def_id)
		under.explain(named.name, Lang.t("Serves under %s: adds %d leadership and takes over if they fall.") % [_name_of(army), named.leadership]
			+ "\n" + (_swap_text(army, own, true) if _troops else Lang.t("Click: choose them. Shift: add to the choice.")))
		row.add_child(under)
	for def_id: String in kinds:
		var ids: Array[int] = []
		ids.assign(units[def_id])
		var picked: int = 0
		for unit_id: int in ids:
			picked += 1 if _chosen.has(unit_id) else 0
		var def: UnitDef = Game.content.get_unit(def_id)
		var card: TroopCard = TroopCard.of(def_id, ids.size(), picked, TroopCard.KIND_SIZE,
			_card_action(ids, army.id if leader == null else -1))
		_for_swaps(card, ids)
		if leader == null and army.id == _lead and not _troops:
			card.lit = true
			_gold_card = card
		card.explain(def.name if def != null else def_id, _swap_text(army, ids, false) if _troops else Lang.t("Click: choose them. Shift: add to the choice."))
		row.add_child(card)


## The card of [param leader], who leads [param army], with [param serving] commanders under them.
func _add_head(row: HBoxContainer, army: ArmyState, leader: UnitState, serving: int) -> void:
	var all: Array[int] = []
	for unit: UnitState in army.units:
		all.append(unit.id)
	var head: TroopCard = TroopCard.of(leader.def_id, army.size() - serving - 1, 0,
		TroopCard.LEAD_SIZE, army_requested.emit.bind(army.id))
	head.chosen = 1 if _chosen.has(leader.id) else 0
	head.whole = true
	head.lit = army.id == _lead
	head.double_action = swap_more_requested.emit if _troops else func() -> void: units_picked.emit(all, false)
	if Leadership.limited(army) and Leadership.of(Game.content, army) > 0:
		head.used = float(Leadership.used(Game.content, army)) / Leadership.of(Game.content, army)
	head.number = _number_of(army)
	if _is_group(head.number):
		head.number_color = GROUP_COLORS[head.number - 1]
	for group: PackedInt32Array in _groups:
		head.merged = head.merged or (group.size() > 1 and group.has(army.id))
	head.explain(_name_of(army), _about_army(army), str(head.number) if head.number > 0 else "")
	if army.id == _lead:
		_gold_card = head
	row.add_child(head)


## What a click on the card of the units [param ids] does; those of troops without a commander ([param band], their army; else -1)
## also make these the ones the bar is about in Position mode, as they have no commander's card for it.
func _card_action(ids: Array[int], band: int = -1) -> Callable:
	if _troops:
		return func() -> void: swap_requested.emit(ids[-1])
	if band >= 0:
		return func() -> void:
			units_picked.emit(ids, Input.is_key_pressed(KEY_SHIFT))
			army_requested.emit(band)
	return func() -> void: units_picked.emit(ids, Input.is_key_pressed(KEY_SHIFT))


## Troop mode: the plus on a card whose units can join, and the double click for all of them.
func _for_swaps(card: TroopCard, ids: Array[int]) -> void:
	if _troops:
		card.joins = _joining.has(ids[-1])
		card.double_action = swap_more_requested.emit


## Troop mode: what a click on the units [param ids] of [param army] does, in words.
func _swap_text(army: ArmyState, ids: Array[int], serving: bool) -> String:
	if army.id == _lead:
		if army.leaderless():
			return TroopSwap.no_taker(_armies)
		return Lang.t("Click: an army of their own again.") if serving else Lang.t("Click: one leaves this army. Double click: all of them.")
	if not _joining.has(ids[-1]):
		return Lang.t("%s cannot lead more.") % _name_of(_army(_lead)) if TroopSwap.can_lead(_army(_lead)) else TroopSwap.no_taker(_armies)
	return Lang.t("Click: joins %s.") % _name_of(_army(_lead)) if serving else Lang.t("Click: one joins %s. Double click: all of them.") % _name_of(_army(_lead))


## What the card of [param army] says: its numbers, wounds and items, and what a click does.
func _about_army(army: ArmyState) -> String:
	var lines: PackedStringArray = PackedStringArray()
	if Leadership.limited(army):
		lines.append(Lang.t("Leadership %d / %d") % [Leadership.used(Game.content, army), Leadership.of(Game.content, army)])
	lines.append(Lang.t("Movement %d / %d") % [army.ap, army.max_ap(Game.content)])
	lines.append(Lang.t("Strength %d") % roundi(ConquestBot.army_power(Game.content, army)))
	var wounds: Dictionary[String, int] = Wounds.count(army, Game.content)
	for trait_id: String in wounds:
		var wound: TraitDef = Game.content.get_trait(trait_id)
		lines.append(Lang.t("Wounded: %d %s") % [wounds[trait_id], wound.name if wound != null else trait_id])
	for item: ItemState in army.items:
		var item_def: ItemDef = Game.content.get_item(item.def_id)
		var named: String = item_def.name if item_def != null else item.def_id
		lines.append(Lang.t("Item: %s (baggage)") % named if item.bearer == ItemState.BAGGAGE else Lang.t("Item: %s") % named)
	lines.append(Lang.t("Click: this is the army you change.") if _troops else Lang.t("Click: this army. Double click: choose all of it."))
	lines.append(Lang.t("Ctrl + number: its new key. Shift + number: a group with that key."))
	return "\n".join(lines)


func _add_undo() -> void:
	var undo: IconButton = IconButton.make("undo", BUTTON, undo_requested.emit)
	undo.disabled = not _can_undo
	undo.explain(Lang.t("Undo"), Lang.t("Take back the last change: units moved, places or formation."), "Z")
	_row.add_child(undo)


func _add_formations() -> void:
	var arranged: Array[ArmyState] = _to_arrange()
	for shape: String in ArmyState.SHAPES:
		if shape == ArmyState.SHAPE_TURTLE:
			_row.add_child(VSeparator.new())
		var button: FormationButton = FormationButton.of(shape, _attacking,
			func() -> void: _arrange(shape, Input.is_key_pressed(KEY_SHIFT)))
		button.lit = not arranged.is_empty() and arranged.all(func(army: ArmyState) -> bool:
			return army.shape == shape and not army.units.any(func(unit: UnitState) -> bool: return unit.has_spot()))
		button.disabled = _locked
		_row.add_child(button)


## The armies a formation button is for: those with chosen units (and whoever is merged with them), else the gold one's.
func _to_arrange() -> Array[ArmyState]:
	var found: Array[ArmyState] = []
	for group: PackedInt32Array in _groups:
		var wanted: bool = _chosen.is_empty() and group.has(_lead)
		for army_id: int in group:
			wanted = wanted or _army(army_id).units.any(func(unit: UnitState) -> bool: return _chosen.has(unit.id))
		if wanted:
			for army_id: int in group:
				found.append(_army(army_id))
	return found


## Puts the armies in [param shape]; [param all]: every army here, and in a plain line also the bands in the order the battle
## would give them.
func _arrange(shape: String, all: bool) -> void:
	before_change.emit()
	busy = true
	var player: int = Game.core.state.current().id
	for army: ArmyState in (_armies if all else _to_arrange()):
		Game.submit(ArrangeArmyCommand.create(player, army.id, shape))
	busy = false
	if all and shape == ArmyState.SHAPE_LINE:
		var commands: Array[SetFormationCommand] = []
		for army: ArmyState in _armies:
			commands.append(SetFormationCommand.create(player, army.id, -1, _line[army.id], _merged[army.id]))
		_apply(commands)
		return
	changed.emit()


## The band of the army the bar is about (-1: none).
func _lead_group() -> int:
	for index: int in _groups.size():
		if _groups[index].has(_lead):
			return index
	return -1


## Where the band stands: up, down, in a second line, merged with others.
func _add_place(index: int) -> void:
	var group: PackedInt32Array = _groups[index]
	var grid: GridContainer = _grid(2)
	var up: IconButton = _small(grid, "army_up", _move.bind(index, -1), index == 0)
	up.explain(Lang.t("Up"), Lang.t("This army stands one place higher."))
	var behind: bool = _line[group[0]] == 1
	var line: IconButton = _small(grid, "second_line", _set_line.bind(index, 0 if behind else 1), false)
	line.lit = behind
	line.explain(Lang.t("Second line"), Lang.t("On: this army stands behind the others."))
	var down: IconButton = _small(grid, "army_down", _move.bind(index, 1), index == _groups.size() - 1)
	down.explain(Lang.t("Down"), Lang.t("This army stands one place lower."))
	var merged: bool = _is_merged(index)
	var partners: int = 0
	for army: ArmyState in _armies:
		partners += 0 if Builders.leads(Game.content, _army(army.id)) else 1
	var merge: IconButton = _small(grid, "merge", func() -> void: _set_merged(index, not merged, Input.is_key_pressed(KEY_SHIFT)),
		partners < 2 or Builders.leads(Game.content, _army(group[0])))
	merge.lit = merged
	merge.explain(Lang.t("Merge"), Lang.t("These armies stand as one. Click: each by itself again.") if merged
		else (Lang.t("The whole group stands as one. Shift: all armies here.") if not _group_of(_lead).is_empty()
		else Lang.t("Stand as one with the next army, or with those merged already. Shift: with all armies here.")))


## The orders of the band and the kind of enemy it prefers.
func _add_orders(index: int) -> void:
	var lead: ArmyState = _army(_groups[index][0])
	if Builders.leads(Game.content, lead):
		return
	var rows: VBoxContainer = VBoxContainer.new()
	rows.add_theme_constant_override("separation", 4)
	rows.alignment = BoxContainer.ALIGNMENT_CENTER
	_row.add_child(rows)
	var orders: Array[PackedStringArray] = [
		PackedStringArray([Lang.t("Auto"), Lang.t("Attack; behind a wall, hold it.")]),
		PackedStringArray([Lang.t("Advance"), Lang.t("Go for the enemy at once.")]),
		PackedStringArray([Lang.t("Hit and run"), Lang.t("Charge, fall back after %d rounds, charge again. Archers keep their distance.") % Game.content.run_melee_rounds]),
		PackedStringArray([Lang.t("Hold"), Lang.t("Defending: keep your places until the attackers are weak, or round %d.") % Game.content.hold_rounds]),
		PackedStringArray([Lang.t("Charge from the gate"), Lang.t("Defending a wall: strike at enemies near the gate, then back inside. Slow units may be left outside.")])]
	var first: HBoxContainer = HBoxContainer.new()
	first.add_theme_constant_override("separation", 4)
	rows.add_child(first)
	for at: int in ArmyState.ORDERS.size():
		var order: String = ArmyState.ORDERS[at]
		var button: IconButton = _small(first, ORDER_ICONS[at], _send_orders.bind(index, order, lead.battle_focus), false)
		button.lit = lead.battle_order == order
		button.explain(orders[at][0], orders[at][1])
	var foes: Array[PackedStringArray] = [
		PackedStringArray([Lang.t("Any enemy"), Lang.t("Strike whoever is nearest.")]),
		PackedStringArray([Lang.t("Front enemies"), Lang.t("Prefer their front soldiers.")]),
		PackedStringArray([Lang.t("Middle enemies"), Lang.t("Prefer their middle line, where commanders mostly stand.")]),
		PackedStringArray([Lang.t("Back enemies"), Lang.t("Prefer their archers and mages.")])]
	var second: HBoxContainer = HBoxContainer.new()
	second.add_theme_constant_override("separation", 4)
	rows.add_child(second)
	for at: int in ArmyState.FOCUSES.size():
		var focus: String = ArmyState.FOCUSES[at]
		var button: IconButton = _small(second, FOCUS_ICONS[at], _send_orders.bind(index, lead.battle_order, focus), false)
		button.lit = lead.battle_focus == focus
		button.explain(foes[at][0], foes[at][1])
	if not _swims_at_sea(lead):
		return
	var sides: Array[PackedStringArray] = [
		PackedStringArray([Lang.t("Both sides"), Lang.t("They swim at the enemy's ship from the left and the right.")]),
		PackedStringArray([Lang.t("From the left"), Lang.t("They all swim at the enemy's ship from the left.")]),
		PackedStringArray([Lang.t("From the right"), Lang.t("They all swim at the enemy's ship from the right.")])]
	var third: HBoxContainer = HBoxContainer.new()
	third.add_theme_constant_override("separation", 4)
	rows.add_child(third)
	for at: int in ArmyState.FLANKS.size():
		var flank: String = ArmyState.FLANKS[at]
		var button: IconButton = _small(third, FLANK_ICONS[at], _send_side.bind(index, flank), false)
		button.lit = lead.flank == flank
		button.explain(sides[at][0], sides[at][1])


## Whether [param army] is in the sea without a ship: then it can choose from which side it comes ([Decks]).
static func _swims_at_sea(army: ArmyState) -> bool:
	return Ships.on_water(Game.content, Game.core.state, army.pos) and Ships.places(Game.content, army) == 0


func _grid(columns: int) -> GridContainer:
	var grid: GridContainer = GridContainer.new()
	grid.columns = columns
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	grid.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_row.add_child(grid)
	return grid


func _small(parent: Control, icon: String, action: Callable, disabled: bool) -> IconButton:
	var button: IconButton = IconButton.make(icon, SMALL, action)
	button.disabled = disabled or _locked
	parent.add_child(button)
	return button


## Gives every army of band [param index] the same orders.
func _send_orders(index: int, order: String, focus: String, flank: String = "-") -> void:
	busy = true
	var player: int = Game.core.state.current().id
	for army_id: int in _groups[index]:
		Game.submit(SetBattleOrderCommand.create(player, army_id, order, focus, _army(army_id).flank if flank == "-" else flank))
	busy = false
	changed.emit()


## Every army of band [param index] comes from [param flank] in a battle at sea: who was placed by hand gives up that place.
func _send_side(index: int, flank: String) -> void:
	var ids: Array[int] = []
	var spots: Array[Vector2i] = []
	for army_id: int in _groups[index]:
		for unit: UnitState in _army(army_id).units:
			if unit.spot_at_sea():
				ids.append(unit.id)
				spots.append(UnitState.NO_SPOT)
	busy = true
	if not ids.is_empty():
		Game.submit(PlaceUnitsCommand.create(Game.core.state.current().id, ids, spots))
	busy = false
	var lead: ArmyState = _army(_groups[index][0])
	_send_orders(index, lead.battle_order, lead.battle_focus, flank)


## The army's commander by name.
func _name_of(army: ArmyState) -> String:
	var leader: UnitState = army.commander() if not army.leaderless() else null
	var def: UnitDef = Game.content.get_unit(leader.def_id) if leader != null else null
	return def.name if def != null else Lang.t("Leaderless troops")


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


## Whether the armies of band [param index] stand with others as one: an army marked for merging whose partners are gone
## stands alone.
func _is_merged(index: int) -> bool:
	return _groups[index].size() > 1


## Merges band [param index] with the other commanders of its group ([Hotkeys]), else with the armies standing as one already, else
## with the next band ([param all]: with every army here), in their line; or gives each of its armies a band of its own again.
func _set_merged(index: int, merge: bool, all: bool = false) -> void:
	var line: int = _line[_groups[index][0]]
	var alone: PackedInt32Array = PackedInt32Array()
	for army: ArmyState in _armies:
		if Builders.leads(Game.content, _army(army.id)):
			alone.append(army.id)
	for group: PackedInt32Array in _groups:
		if merge and group.size() > 1:
			line = _line[group[0]]
	_groups = merged_groups(_groups, index, all, alone, _group_of(_lead)) if merge else split_groups(_groups, index)
	for group: PackedInt32Array in _groups:
		for army_id: int in group:
			_merged[army_id] = group.size() > 1
			if group.size() > 1:
				_line[army_id] = line
	_submit()


## The bands [param groups] with band [param index] merged as [method _set_merged] says; armies in [param alone] never are;
## [param wanted]: the armies it merges with, when there are any.
static func merged_groups(groups: Array[PackedInt32Array], index: int, all: bool, alone: PackedInt32Array,
		wanted: PackedInt32Array = PackedInt32Array()) -> Array[PackedInt32Array]:
	var free: Array[int] = []
	var target: int = -1
	for other: int in groups.size():
		if alone.has(groups[other][0]):
			continue
		free.append(other)
		if other != index and groups[other].size() > 1:
			target = other
	var going: Array[int] = [index]
	var called: Array[int] = free.filter(func(other: int) -> bool:
		return other != index and Array(groups[other]).any(func(army_id: int) -> bool: return wanted.has(army_id)))
	if all:
		going = free
	elif not called.is_empty():
		going.append_array(called)
	elif target >= 0:
		going.append(target)
	else:
		# The next band below, for the last one the next above.
		var at: int = free.find(index)
		if at >= 0 and free.size() > 1:
			going.append(free[at + 1] if at + 1 < free.size() else free[at - 1])
	going.sort()
	var joined: PackedInt32Array = PackedInt32Array()
	for other: int in going:
		joined.append_array(groups[other])
	var place: int = target if target >= 0 and not all and going.has(target) else going[0]
	var made: Array[PackedInt32Array] = []
	for other: int in groups.size():
		if other == place:
			made.append(joined)
		elif not going.has(other):
			made.append(groups[other])
	return made


## The bands [param groups] with each army of band [param index] in one of its own.
static func split_groups(groups: Array[PackedInt32Array], index: int) -> Array[PackedInt32Array]:
	var made: Array[PackedInt32Array] = []
	for other: int in groups.size():
		if other != index:
			made.append(groups[other])
			continue
		for army_id: int in groups[index]:
			made.append(PackedInt32Array([army_id]))
	return made


## Gives every army its band's place, line and merging, one command each; the troop view then redraws.
func _submit() -> void:
	before_change.emit()
	var commands: Array[SetFormationCommand] = []
	var player: int = Game.core.state.current().id
	for place: int in _groups.size():
		for army_id: int in _groups[place]:
			commands.append(SetFormationCommand.create(player, army_id, place, _line[army_id], _merged[army_id]))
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


## The army as the game holds it now (the list shown may be older than the last command).
func _army(army_id: int) -> ArmyState:
	var army: ArmyState = Game.core.state.get_army(army_id)
	if army != null:
		return army
	for shown: ArmyState in _armies:
		if shown.id == army_id:
			return shown
	return ArmyState.new()


## The gold army's leadership in Troop mode: a bar with its commander's name and how much of it the troops take.
class LeadBar:
	extends Control

	const WIDE: Vector2 = Vector2(230, 46)

	var _label: String = ""
	var _used: int = 0
	var _of: int = 0

	static func of(army: ArmyState, named: String) -> LeadBar:
		var bar: LeadBar = LeadBar.new()
		bar.custom_minimum_size = WIDE
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar._label = named.trim_suffix(" (placeholder)")
		if TroopSwap.can_lead(army):
			bar._used = Leadership.used(Game.content, army)
			bar._of = Leadership.of(Game.content, army)
		bar.tooltip_text = Lang.t("The army you change, and how much of its leadership the troops take.")
		return bar

	func _draw() -> void:
		var art: Texture2D = PlaceholderArt.texture("ui", "leader")
		if art != null:
			draw_texture_rect(art, Rect2(4, 9, 28, 28), false)
		var bar: Rect2 = Rect2(40, 8, size.x - 46.0, 12)
		if _of > 0:
			draw_rect(bar.grow(1.0), Color(0, 0, 0, 0.8))
			var share: float = float(_used) / _of
			draw_rect(Rect2(bar.position, Vector2(bar.size.x * minf(share, 1.0), bar.size.y)), TroopCard.LEAD_USED if share < 0.999 else TroopCard.LEAD_FULL)
		var font: Font = ThemeDB.fallback_font
		var count: String = "%d / %d" % [_used, _of] if _of > 0 else ""
		var wide: float = font.get_string_size(count, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		draw_string(font, Vector2(40, 38), _label, HORIZONTAL_ALIGNMENT_LEFT, size.x - 54.0 - wide, 14, IconButton.GOLD)
		draw_string(font, Vector2(size.x - 6.0 - wide, 38), count, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, IconButton.GOLD)
