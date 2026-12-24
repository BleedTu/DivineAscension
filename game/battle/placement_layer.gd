class_name PlacementLayer
extends Control
## Choosing and placing units in the troop view ([method show_for]), over the battle screen it belongs to. A click
## chooses a unit, or takes a chosen one out again; a double click does the same with all of its kind, on a
## commander with its whole army; Shift keeps the units chosen before, and dragging draws a box. What is chosen
## can be given to another commander or put in formation ([ArmyBar]), or placed: click a square, and the
## unit clicked last (or the commander, or the unit nearest where the box began) lands there and the others keep
## their places around it. A unit that cannot stand where it would land (outside the zone, on another unit) takes
## the nearest free square. Right click on the ground or Esc clears the choice; Z undoes the last change.
##
## A move saves the spot of every unit of yours shown ([PlaceUnitsCommand]), so the rest stays exactly where it
## stands. It draws the zones (yours bright, the strip between dark), the chosen units, and where they would land.

## A move was saved: the troop view redraws with the units on their new squares.
signal changed
## Other units are chosen.
signal choice_changed
## The player clicked a commander of this army.
signal army_clicked(army_id: int)

## How far the mouse must move with the button down before it draws a box.
const BOX_START: float = 6.0
const ZONE_COLOR: Color = Color(1.0, 0.92, 0.55, 0.08)
const ZONE_EDGE: Color = Color(1.0, 0.92, 0.55, 0.55)
const STRIP_COLOR: Color = Color(0.0, 0.0, 0.0, 0.28)
const CHOSEN_COLOR: Color = Color(1.0, 1.0, 1.0, 0.95)
const LAND_COLOR: Color = Color(0.45, 1.0, 0.45, 0.7)
const MOVED_COLOR: Color = Color(1.0, 0.6, 0.25, 0.75)

## While its command goes in: the troop view waits for [signal changed] to redraw once.
var busy: bool = false

var _replay: BattleReplay
var _side: int = 0
var _mine: Dictionary[int, bool] = {}
var _locked: bool = false
var _chosen: Dictionary[int, bool] = {}
var _anchor: int = 0
var _press_at: Vector2 = Vector2.ZERO
var _pressed: bool = false
var _boxing: bool = false
var _box_adds: bool = false
## The unit clicked last (0: the ground), and whether it was chosen before that click: a double click on it goes on from there.
var _clicked: int = 0
var _clicked_was_chosen: bool = false
var _armies: Array[int] = []
## How your armies stood before each change, the last one last, for undo.
var _undo: Array[Step] = []


## How armies and their units stood before a change.
class Step:
	var armies: Array[SetFormationCommand] = []
	var shapes: Array[ArrangeArmyCommand] = []
	var ids: Array[int] = []
	var spots: Array[Vector2i] = []


func _ready() -> void:
	_replay = get_parent() as BattleReplay
	_replay.choice_dropped.connect(drop)
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


## Shows [param armies]' units (yours, on [param side] of the field shown); [param locked]: a defender attacked already,
## its units can be chosen but not moved. Shown again, the choice stays.
func show_for(armies: Array[ArmyState], side: int, locked: bool) -> void:
	_side = side
	_locked = locked
	_mine.clear()
	_armies.clear()
	for army: ArmyState in armies:
		_armies.append(army.id)
		for unit: UnitState in army.units:
			_mine[unit.id] = true
	for unit_id: int in _chosen.keys():
		if not _mine.has(unit_id):
			_chosen.erase(unit_id)
	visible = true
	mouse_filter = Control.MOUSE_FILTER_PASS
	position = Vector2.ZERO
	size = _replay.size
	queue_redraw()


func stop() -> void:
	visible = false
	if _replay != null:
		_replay.chosen = {}
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chosen.clear()
	_undo.clear()
	_clicked = 0
	_boxing = false
	_pressed = false


## The chosen units, by id.
func chosen() -> Dictionary[int, bool]:
	return _chosen


func _process(_delta: float) -> void:
	if visible and (_replay == null or not _replay.is_showing_troops()):
		stop()
	elif visible:
		if _replay.chosen != _chosen:
			_replay.chosen = _chosen.duplicate()
			_replay.queue_redraw()
		# The battle screen sets its own size, so its layers follow it here.
		position = Vector2.ZERO
		size = _replay.size
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if _replay == null:
		return
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if motion != null and _pressed and not _boxing and motion.position.distance_to(_press_at) >= BOX_START:
		_boxing = true
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click == null:
		return
	if click.button_index == MOUSE_BUTTON_RIGHT and click.pressed and not _chosen.is_empty() and _replay.unit_at(click.position) == 0:
		drop()
		accept_event()
		return
	if click.button_index != MOUSE_BUTTON_LEFT:
		return
	if click.pressed and (not _replay.open_view().has_point(click.position) or _replay.on_overview(click.position)):
		return
	if not click.pressed and not _pressed:
		return
	accept_event()
	if click.pressed:
		_pressed = true
		_boxing = false
		_box_adds = click.shift_pressed
		_press_at = click.position
		if click.double_click and _clicked != 0 and _replay.unit_at(click.position) == _clicked:
			_choose_kind(_clicked, not _clicked_was_chosen)
			_pressed = false
		return
	_pressed = false
	if _boxing:
		_boxing = false
		_choose_box(Rect2(_press_at, Vector2.ZERO).expand(click.position), _box_adds)
		return
	var clicked: int = _replay.unit_at(click.position)
	if clicked != 0 and _mine.has(clicked):
		_choose(clicked, click.shift_pressed)
		return
	_clicked = 0
	if clicked == 0 and not _chosen.is_empty() and not _locked:
		_move_to(_replay.square_at(click.position))


## A click on [param unit_id]: chosen, alone or with [param adding] besides the others; a chosen one is taken out again.
func _choose(unit_id: int, adding: bool) -> void:
	_clicked = unit_id
	_clicked_was_chosen = _chosen.has(unit_id)
	if _clicked_was_chosen:
		_chosen.erase(unit_id)
	else:
		if not adding:
			_chosen.clear()
		_chosen[unit_id] = true
		_anchor = unit_id
	choice_changed.emit()
	var unit: Dictionary = _replay.shown_units()[unit_id]
	var def: UnitDef = Game.content.get_unit(DictRead.get_string(unit, "def"))
	if def != null and def.commander and _leads(unit_id, DictRead.get_int(unit, "army")):
		army_clicked.emit(DictRead.get_int(unit, "army"))


func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if not visible or key == null or not key.pressed or key.echo:
		return
	if key.physical_keycode == KEY_ESCAPE and not _chosen.is_empty():
		drop()
		get_viewport().set_input_as_handled()


## Nobody is chosen any more.
func drop() -> void:
	_chosen.clear()
	choice_changed.emit()


## Remembers how your armies stand, before a change that can be undone.
func remember() -> void:
	var step: Step = Step.new()
	var player: int = Game.core.state.current().id
	for army_id: int in _armies:
		var army: ArmyState = Game.core.state.get_army(army_id)
		if army == null:
			continue
		step.armies.append(SetFormationCommand.create(player, army.id, army.band_order, army.band_line, army.merged))
		step.shapes.append(ArrangeArmyCommand.create(player, army.id, army.shape))
		for unit: UnitState in army.units:
			step.ids.append(unit.id)
			step.spots.append(unit.spot)
	_undo.append(step)


## Troops changed armies: what was before cannot be put back.
func forget() -> void:
	_undo.clear()


## Puts everything back as it was before the last change.
func undo() -> void:
	if _undo.is_empty() or _locked:
		return
	var last: Step = _undo.pop_back()
	busy = true
	for command: Command in last.armies:
		Game.submit(command)
	# A formation takes the places set by hand, so they come after it.
	for command: Command in last.shapes:
		Game.submit(command)
	Game.submit(PlaceUnitsCommand.create(Game.core.state.current().id, last.ids, last.spots))
	busy = false
	changed.emit()


func can_undo() -> bool:
	return not _undo.is_empty() and not _locked


## Chooses [param unit_ids] (your units), besides the others when [param adding]; units all chosen already are let go.
func choose_units(unit_ids: Array[int], adding: bool) -> void:
	var all: bool = unit_ids.all(func(unit_id: int) -> bool: return _chosen.has(unit_id))
	if not adding:
		_chosen.clear()
	for unit_id: int in unit_ids:
		if all:
			_chosen.erase(unit_id)
		elif _mine.has(unit_id):
			_chosen[unit_id] = true
			_anchor = unit_id
	choice_changed.emit()


## Chooses all of your units here of [param unit_id]'s kind (a commander: its whole army), or takes them out of the choice.
func _choose_kind(unit_id: int, choosing: bool) -> void:
	var units: Dictionary[int, Dictionary] = _replay.shown_units()
	if not _mine.has(unit_id) or not units.has(unit_id):
		return
	var def_id: String = DictRead.get_string(units[unit_id], "def")
	var army_id: int = DictRead.get_int(units[unit_id], "army")
	var def: UnitDef = Game.content.get_unit(def_id)
	var whole: bool = def != null and def.commander and _leads(unit_id, army_id)
	for other_id: int in units:
		if not _mine.has(other_id):
			continue
		if DictRead.get_int(units[other_id], "army") == army_id if whole else DictRead.get_string(units[other_id], "def") == def_id:
			if choosing:
				_chosen[other_id] = true
			else:
				_chosen.erase(other_id)
	if choosing:
		_anchor = unit_id
	choice_changed.emit()


## Whether [param unit_id] leads army [param army_id] (another commander in it only serves there).
static func _leads(unit_id: int, army_id: int) -> bool:
	var army: ArmyState = Game.core.state.get_army(army_id)
	return army != null and army.leader_id == unit_id


## Your units whose middle lies in [param box] (screen), added to the choice when [param adding].
func _choose_box(box: Rect2, adding: bool) -> void:
	if not adding:
		_chosen.clear()
	var units: Dictionary[int, Dictionary] = _replay.shown_units()
	var nearest: float = INF
	for unit_id: int in units:
		if not _mine.has(unit_id):
			continue
		var cell: Vector2 = units[unit_id]["to"]
		var middle: Vector2 = _replay.screen_of(cell)
		if box.has_point(middle):
			_chosen[unit_id] = true
			var distance: float = middle.distance_squared_to(box.position)
			if distance < nearest:
				nearest = distance
				_anchor = unit_id
	choice_changed.emit()


## Where each chosen unit lands when the anchor goes to [param square] (top-left squares, by unit id), each
## that cannot stand there on the nearest free square; [param moved] gets those.
func _landing(square: Vector2i, moved: Dictionary[int, bool]) -> Dictionary[int, Vector2i]:
	var frame: Battlefield = Battlefield.frame_of(_replay.shown_field())
	var units: Dictionary[int, Dictionary] = _replay.shown_units()
	var taken: Dictionary[Vector2i, bool] = {}
	for unit_id: int in units:
		if not _chosen.has(unit_id) and not _gone(units[unit_id]):
			var footprint: int = DictRead.get_int(units[unit_id], "size", 1)
			for dx: int in footprint:
				for dy: int in footprint:
					taken[_top_left(units[unit_id]) + Vector2i(dx, dy)] = true
	if not _chosen.has(_anchor):
		_anchor = _chosen.keys()[0]
	var shift: Vector2i = square - _top_left(units[_anchor])
	var ids: Array[int] = []
	ids.assign(_chosen.keys())
	ids.sort()
	var landed: Dictionary[int, Vector2i] = {}
	for unit_id: int in ids:
		var footprint: int = DictRead.get_int(units[unit_id], "size", 1)
		var target: Vector2i = _top_left(units[unit_id]) + shift
		var cell: Vector2i = target
		if not frame.fits(target, footprint, _side, taken):
			cell = frame.nearest_free(target, footprint, _side, taken)
			moved[unit_id] = true
		landed[unit_id] = cell
		for dx: int in footprint:
			for dy: int in footprint:
				taken[cell + Vector2i(dx, dy)] = true
	return landed


## Moves the chosen units so the anchor lands on [param square]: every unit of yours gets its spot saved.
func _move_to(square: Vector2i) -> void:
	var moved: Dictionary[int, bool] = {}
	var landed: Dictionary[int, Vector2i] = _landing(square, moved)
	var frame: Battlefield = Battlefield.frame_of(_replay.shown_field())
	var units: Dictionary[int, Dictionary] = _replay.shown_units()
	var ids: Array[int] = []
	var spots: Array[Vector2i] = []
	for unit_id: int in units:
		if not _mine.has(unit_id) or _gone(units[unit_id]):
			continue
		var footprint: int = DictRead.get_int(units[unit_id], "size", 1)
		ids.append(unit_id)
		spots.append(frame.spot_of(landed[unit_id] if landed.has(unit_id) else _top_left(units[unit_id]), footprint, _side))
	if ids.is_empty():
		return
	remember()
	busy = true
	Game.submit(PlaceUnitsCommand.create(Game.core.state.current().id, ids, spots))
	busy = false
	changed.emit()


func _top_left(unit: Dictionary) -> Vector2i:
	var middle: Vector2 = unit["to"]
	var footprint: int = DictRead.get_int(unit, "size", 1)
	return Vector2i((middle - Vector2.ONE * (footprint - 1) * 0.5).round())


func _gone(unit: Dictionary) -> bool:
	return DictRead.get_bool(unit, "dead") or DictRead.get_bool(unit, "fled")


func _draw() -> void:
	if _replay == null:
		return
	var field: Dictionary = _replay.shown_field()
	var frame: Battlefield = Battlefield.frame_of(field)
	var tall: int = frame.height
	# Between the bars at the top and bottom of the screen only.
	var view: Rect2 = _replay.open_view()
	# The zones: yours lit with an edge, the strip between them darker.
	var strip_from: int = frame.zones[0].y + 1
	draw_rect(_replay.screen_rect(Vector2i(strip_from, 0), Vector2i(frame.zones[1].x - strip_from, tall)).intersection(view), STRIP_COLOR)
	var zone: Rect2 = _replay.screen_rect(Vector2i(frame.zones[_side].x, 0), Vector2i(frame.zones[_side].y - frame.zones[_side].x + 1, tall))
	draw_rect(zone.intersection(view), ZONE_COLOR)
	draw_rect(zone.intersection(view), ZONE_EDGE, false, 2.0)
	var units: Dictionary[int, Dictionary] = _replay.shown_units()
	for unit_id: int in _chosen:
		if units.has(unit_id):
			var footprint: int = DictRead.get_int(units[unit_id], "size", 1)
			draw_rect(_replay.screen_rect(_top_left(units[unit_id]), Vector2i.ONE * footprint), CHOSEN_COLOR, false, 2.0)
	# Where the chosen units would land, under the mouse.
	var mouse: Vector2 = get_local_mouse_position()
	if not _locked and not _chosen.is_empty() and not _boxing and Rect2(Vector2.ZERO, size).has_point(mouse) and _replay.unit_at(mouse) == 0:
		var moved: Dictionary[int, bool] = {}
		var landed: Dictionary[int, Vector2i] = _landing(_replay.square_at(mouse), moved)
		for unit_id: int in landed:
			var footprint: int = DictRead.get_int(units[unit_id], "size", 1)
			draw_rect(_replay.screen_rect(landed[unit_id], Vector2i.ONE * footprint).grow(-1.0),
				MOVED_COLOR if moved.has(unit_id) else LAND_COLOR, false, 1.5)
	if _boxing:
		var box: Rect2 = Rect2(_press_at, Vector2.ZERO).expand(mouse)
		draw_rect(box, Color(1, 1, 1, 0.12))
		draw_rect(box, Color(1, 1, 1, 0.8), false, 1.0)
