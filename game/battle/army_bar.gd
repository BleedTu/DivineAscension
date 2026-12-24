class_name ArmyBar
extends PanelContainer
## The bar under your troops in the troop view (and the preview of an attack), in icons; every one says what it does when the
## mouse rests on it. From the left: your armies here from top to bottom as they will stand ([method Battle.formation]), each a
## commander's card, one for each commander serving under them and one for each kind of its soldiers ([TroopCard]); armies merged into one band share a frame. A click
## on a commander makes it the one the bar is about (gold), a click on soldiers chooses all of them. Then: give the chosen units
## to the gold commander (G), leave them on the tile (L), undo (Z); the formations ([FormationButton], [ArrangeArmyCommand]) for
## the armies of the chosen units, else the gold one's, with Shift for all; and for the gold commander's band its place (up,
## down, second line, merge), its orders and the kind of enemy it prefers ([SetBattleOrderCommand]).
##
## Every change is made of commands, so the field redraws as it will be. Units placed by hand stand where they were put; a
## formation or a band's new place puts them back in their ranks, and undo takes back any of it. A defender's line and orders are
## locked once an attack on it is ordered.

## The line was changed (after its commands): the troop view redraws with the units on their new squares.
signal changed
## The line is about to change: how the armies stand now can be remembered.
signal before_change
## The player asked to undo the last change.
signal undo_requested
## The player gives the chosen units to this army ([constant TransferUnitsCommand.LEAVE]: leaves them on the tile).
signal give_requested(to_army: int)
## The player clicked this army's commander: the bar is about it now.
signal army_requested(army_id: int)
## The player clicked a card: these units are chosen, besides the others when [param adding].
signal units_picked(unit_ids: Array[int], adding: bool)

const HEIGHT: float = 67.0
const BUTTON: float = 44.0
const SMALL: float = 25.0
const ORDER_ICONS: PackedStringArray = ["order_auto", "order_advance", "order_hit_and_run", "order_hold", "order_sortie"]
const FOCUS_ICONS: PackedStringArray = ["any_foe", "front_foes", "middle_foes", "back_foes"]

var _armies: Array[ArmyState] = []
var _attacking: bool = false
var _groups: Array[PackedInt32Array] = []
## Each army's line and merging as the bar will send them (the game's own change only by command).
var _line: Dictionary[int, int] = {}
var _merged: Dictionary[int, bool] = {}
var _row: HBoxContainer
var _scroll: ScrollContainer
var _chosen: Dictionary[int, bool] = {}
var _lead: int = 0
var _locked: bool = false
var _can_undo: bool = false
var _give: IconButton
var _leave: IconButton
## While the bar's commands go in: the troop view waits for [signal changed] to redraw once.
var busy: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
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
## [param can_undo]: a change can be undone.
func show_for(armies: Array[ArmyState], attacking: bool, locked: bool, lead: int, chosen: Dictionary[int, bool], can_undo: bool) -> void:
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


## Shows the bar with [param chosen] (unit ids) chosen.
func show_choice(chosen: Dictionary[int, bool]) -> void:
	_chosen = chosen
	var scrolled: int = _scroll.scroll_horizontal if _scroll != null else 0
	for child: Node in _row.get_children():
		_row.remove_child(child)
		child.queue_free()
	_scroll = ScrollContainer.new()
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_row.add_child(_scroll)
	var cards: HBoxContainer = HBoxContainer.new()
	cards.add_theme_constant_override("separation", 8)
	_scroll.add_child(cards)
	for group: PackedInt32Array in _groups:
		cards.add_child(_band_cards(group))
	_row.add_child(VSeparator.new())
	_add_giving()
	_row.add_child(VSeparator.new())
	_add_formations()
	var group_index: int = _lead_group()
	if group_index >= 0:
		_row.add_child(VSeparator.new())
		_add_place(group_index)
		_row.add_child(VSeparator.new())
		_add_orders(group_index)
	_keep_scroll.call_deferred(_scroll, scrolled)


func _keep_scroll(scroll: ScrollContainer, to: int) -> void:
	if is_instance_valid(scroll):
		scroll.scroll_horizontal = to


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
	match key.physical_keycode:
		KEY_G:
			if not _give.disabled:
				give_requested.emit(_lead)
		KEY_L:
			if not _leave.disabled:
				give_requested.emit(TransferUnitsCommand.LEAVE)
		KEY_Z:
			if _can_undo and not _locked:
				undo_requested.emit()
		_:
			return
	get_viewport().set_input_as_handled()


## The cards of the armies in one band, in one frame when there are more than one.
func _band_cards(group: PackedInt32Array) -> Control:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	for army_id: int in group:
		_add_army_cards(row, _army(army_id))
	if group.size() < 2:
		return row
	var frame: PanelContainer = PanelContainer.new()
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(1, 1, 1, 0.05)
	style.border_color = Color(0.7, 0.6, 0.35)
	style.set_border_width_all(1)
	style.content_margin_left = 3.0
	style.content_margin_right = 3.0
	frame.add_theme_stylebox_override("panel", style)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(row)
	return frame


func _add_army_cards(row: HBoxContainer, army: ArmyState) -> void:
	var leader: UnitState = army.commander()
	var kinds: Array[String] = []
	var units: Dictionary[String, Array] = {}
	var serving: Array[UnitState] = []
	for unit: UnitState in army.units:
		if unit == leader:
			continue
		if Game.content.get_unit(unit.def_id).commander:
			serving.append(unit)
			continue
		if not units.has(unit.def_id):
			units[unit.def_id] = []
			kinds.append(unit.def_id)
		units[unit.def_id].append(unit.id)
	kinds.sort_custom(func(a: String, b: String) -> bool: return units[a].size() > units[b].size() or (units[a].size() == units[b].size() and a < b))
	var all: Array[int] = []
	for unit: UnitState in army.units:
		all.append(unit.id)
	var head: TroopCard = TroopCard.of(leader.def_id if leader != null else "", army.units.size() - serving.size() - (1 if leader != null else 0), 0,
		TroopCard.LEAD_SIZE, army_requested.emit.bind(army.id))
	head.chosen = 1 if leader != null and _chosen.has(leader.id) else 0
	head.whole = true
	head.lit = army.id == _lead
	head.double_action = func() -> void: units_picked.emit(all, false)
	if Leadership.limited(army) and Leadership.of(Game.content, army) > 0:
		head.used = float(Leadership.used(Game.content, army)) / Leadership.of(Game.content, army)
	head.explain(_name_of(army), _about_army(army))
	row.add_child(head)
	for unit: UnitState in serving:
		var own: Array[int] = [unit.id]
		var under: TroopCard = TroopCard.of(unit.def_id, -1, 1 if _chosen.has(unit.id) else 0, TroopCard.KIND_SIZE,
			func() -> void: units_picked.emit(own, Input.is_key_pressed(KEY_SHIFT)))
		var named: UnitDef = Game.content.get_unit(unit.def_id)
		under.explain(named.name, Lang.t("Serves under %s: adds %d leadership and takes over if they fall.") % [_name_of(army), named.leadership]
			+ "\n" + Lang.t("Click to choose, then L: an army of their own again."))
		row.add_child(under)
	for def_id: String in kinds:
		var ids: Array[int] = []
		ids.assign(units[def_id])
		var picked: int = 0
		for unit_id: int in ids:
			picked += 1 if _chosen.has(unit_id) else 0
		var def: UnitDef = Game.content.get_unit(def_id)
		var card: TroopCard = TroopCard.of(def_id, ids.size(), picked, TroopCard.KIND_SIZE,
			func() -> void: units_picked.emit(ids, Input.is_key_pressed(KEY_SHIFT)))
		card.explain(def.name if def != null else def_id, Lang.t("Click: choose them. Shift: add to the choice."))
		row.add_child(card)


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
	lines.append(Lang.t("Click: this army. Double click: choose all of it."))
	return "\n".join(lines)


## Give, leave and undo.
func _add_giving() -> void:
	var waiting: bool = not _armies.is_empty() and _army(_armies[0].id).attack_target != null
	var taker: ArmyState = _army(_lead)
	var units: int = 0
	var points: int = 0
	var gained: int = 0
	for army: ArmyState in _armies:
		var held: ArmyState = _army(army.id)
		for unit: UnitState in (movers(held, _chosen, false) if held.id != _lead else [] as Array[UnitState]):
			var def: UnitDef = Game.content.get_unit(unit.def_id)
			units += 1
			points += Leadership.points_of(def)
			gained += def.leadership if def.commander else 0
	var leads: bool = not taker.leaderless() and not Builders.leads(Game.content, taker)
	_give = IconButton.make("give", BUTTON, func() -> void: give_requested.emit(_lead))
	_give.disabled = waiting or units == 0 or not leads
	_give.ready_to_go = true
	var tip: String = Lang.t("Choose units of another army, then give them to the gold commander.")
	if waiting:
		tip = Lang.t("An army waiting to attack cannot swap units.")
	elif not leads:
		tip = Lang.t("Click a commander who can lead troops first.")
	elif units == 0 and _armies.any(func(army: ArmyState) -> bool: return army.id != _lead and _chosen.has(_army(army.id).leader_id)):
		tip = Lang.t("A commander joins only with the whole army: double click to choose all of it. A builder joins nobody.")
	elif units > 0:
		tip = Lang.n("%d unit joins.", "%d units join.", units) % units + "\n" + Lang.t("Leadership %d / %d") % [
			Leadership.used(Game.content, taker) + points, Leadership.of(Game.content, taker) + gained]
	_give.explain(Lang.t("Give to %s") % _name_of(taker) if leads else Lang.t("Give"), tip, "G")
	_row.add_child(_give)
	_leave = IconButton.make("leave_here", BUTTON, func() -> void: give_requested.emit(TransferUnitsCommand.LEAVE))
	_leave.disabled = waiting or not _movable()
	_leave.explain(Lang.t("Leave here"), Lang.t("An army waiting to attack cannot swap units.") if waiting
		else (Lang.t("The chosen commander gets an army of their own, with as many of the chosen troops as they can lead.") if _serving_chosen()
		else Lang.t("The chosen units stay on this tile without a commander.")), "L")
	_row.add_child(_leave)
	var undo: IconButton = IconButton.make("undo", BUTTON, undo_requested.emit)
	undo.disabled = _locked or not _can_undo
	undo.explain(Lang.t("Undo"), Lang.t("Take back the last change of places or formation."), "Z")
	_row.add_child(undo)


## Who of [param army] goes when the units in [param picked] are given away, or with [param leaving] left on the tile: its
## leader only to another army and with everyone in it, a builder to none.
static func movers(army: ArmyState, picked: Dictionary[int, bool], leaving: bool) -> Array[UnitState]:
	var all: bool = not leaving and army.units.all(func(unit: UnitState) -> bool: return picked.has(unit.id))
	return army.units.filter(func(unit: UnitState) -> bool:
		return picked.has(unit.id) and (all or unit.id != army.leader_id) and (leaving or not Game.content.get_unit(unit.def_id).builder))


## Whether a commander who serves under another is chosen.
func _serving_chosen() -> bool:
	for army: ArmyState in _armies:
		if movers(_army(army.id), _chosen, true).any(func(unit: UnitState) -> bool: return Game.content.get_unit(unit.def_id).commander):
			return true
	return false


## Whether any chosen unit can be left on the tile: none that leads an army, and none there already.
func _movable() -> bool:
	for army: ArmyState in _armies:
		var held: ArmyState = _army(army.id)
		if not held.leaderless() and not movers(held, _chosen, true).is_empty():
			return true
	return false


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
		else Lang.t("Stand as one with the next army, or with those merged already. Shift: with all armies here."))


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
func _send_orders(index: int, order: String, focus: String) -> void:
	busy = true
	var player: int = Game.core.state.current().id
	for army_id: int in _groups[index]:
		Game.submit(SetBattleOrderCommand.create(player, army_id, order, focus))
	busy = false
	changed.emit()


## The army's commander by name.
func _name_of(army: ArmyState) -> String:
	var leader: UnitState = army.commander()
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


## Merges band [param index] with the armies standing as one already, else with the next band ([param all]: with every army here),
## in their line; or gives each of its armies a band of its own again.
func _set_merged(index: int, merge: bool, all: bool = false) -> void:
	var line: int = _line[_groups[index][0]]
	var alone: PackedInt32Array = PackedInt32Array()
	for army: ArmyState in _armies:
		if Builders.leads(Game.content, _army(army.id)):
			alone.append(army.id)
	for group: PackedInt32Array in _groups:
		if merge and group.size() > 1:
			line = _line[group[0]]
	_groups = merged_groups(_groups, index, all, alone) if merge else split_groups(_groups, index)
	for group: PackedInt32Array in _groups:
		for army_id: int in group:
			_merged[army_id] = group.size() > 1
			if group.size() > 1:
				_line[army_id] = line
	_submit()


## The bands [param groups] with band [param index] merged as [method _set_merged] says; armies in [param alone] never are.
static func merged_groups(groups: Array[PackedInt32Array], index: int, all: bool, alone: PackedInt32Array) -> Array[PackedInt32Array]:
	var free: Array[int] = []
	var target: int = -1
	for other: int in groups.size():
		if alone.has(groups[other][0]):
			continue
		free.append(other)
		if other != index and groups[other].size() > 1:
			target = other
	var going: Array[int] = [index]
	if all:
		going = free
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
	var place: int = target if target >= 0 and not all else going[0]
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
