class_name BattleReplay
extends Control
## Plays back a battle from its log: the core has already decided it, this only shows what happened.
##
## Attackers stand on the left, defenders on the right, each in a back and a front rank. Every strike draws a
## line from attacker to target with the damage; the dead are crossed out, the fleeing fade.
## Space or the button skips to the end; Esc or Close dismisses it. Queued battles play one after another.

## The last queued battle was closed.
signal finished

const STEP_SECONDS: float = 0.14
const MAX_ROUND_PAUSE: float = 0.35
const PANEL: Rect2 = Rect2(40, 60, 1200, 600)

var _queue: Array[Dictionary] = []
## The battle being shown (a [method Battle.Report.to_dict] plus pos and attacker).
var _battle: Dictionary = {}
## Per unit id: {def, side, rank, hp, max_hp, dead, routed, pos}
var _units: Dictionary[int, Dictionary] = {}
var _actions: Array[Dictionary] = []
var _next_action: int = 0
var _timer: float = 0.0
var _round: int = 0
## The strike being shown: {from, to, text, color}.
var _flash: Dictionary = {}
var _speed: float = 1.0
var _title: Label
var _status: Label
var _skip_button: Button
var _close_button: Button


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_title = _label(Vector2(PANEL.position.x + 20, PANEL.position.y + 12), 20)
	_status = _label(Vector2(PANEL.position.x + 20, PANEL.end.y - 44), 16)
	_skip_button = _button("Skip (Space)", Vector2(PANEL.end.x - 260, PANEL.end.y - 48), _skip)
	_close_button = _button("Close (Esc)", Vector2(PANEL.end.x - 130, PANEL.end.y - 48), _close)
	var faster: Button = _button("Speed x1", Vector2(PANEL.end.x - 390, PANEL.end.y - 48), Callable())
	faster.pressed.connect(func() -> void:
		_speed = 3.0 if _speed == 1.0 else 1.0
		faster.text = "Speed x%d" % int(_speed))


## Queues a battle event's data to be shown.
func show_battle(battle: Dictionary) -> void:
	_queue.append(battle)
	if not visible:
		_start_next()


func is_playing() -> bool:
	return visible


func _start_next() -> void:
	if _queue.is_empty():
		visible = false
		finished.emit()
		return
	_battle = _queue.pop_front()
	_actions.assign(DictRead.get_array(_battle, "actions"))
	_next_action = 0
	_timer = 0.3
	_round = 0
	_flash = {}
	_units.clear()
	for unit_data: Dictionary in DictRead.get_dict_array(_battle, "units"):
		var copy: Dictionary = unit_data.duplicate()
		copy["dead"] = false
		copy["routed"] = false
		_units[DictRead.get_int(unit_data, "uid")] = copy
	_layout()
	var owners: Array = DictRead.get_array(_battle, "owners")
	_title.text = "Battle: %s (attacking) vs %s" % [_side_name(DictRead.to_float(owners[0])), _side_name(DictRead.to_float(owners[1]))]
	_status.text = ""
	_skip_button.visible = true
	_close_button.text = "Close (Esc)"
	visible = true
	queue_redraw()


func _process(delta: float) -> void:
	if not visible or _next_action >= _actions.size():
		return
	_timer -= delta * _speed
	while _timer <= 0.0 and _next_action < _actions.size():
		_play(_actions[_next_action])
		_next_action += 1
		_timer += STEP_SECONDS
		if _next_action < _actions.size() and DictRead.get_int(_actions[_next_action], "round") != _round:
			_timer += MAX_ROUND_PAUSE
	if _next_action >= _actions.size():
		_show_result()
	queue_redraw()


func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if not visible or key == null or not key.pressed:
		return
	if key.physical_keycode == KEY_SPACE:
		_skip()
	elif key.physical_keycode == KEY_ESCAPE:
		_close()
	get_viewport().set_input_as_handled()


func _play(action: Dictionary) -> void:
	_round = DictRead.get_int(action, "round")
	if action.has("routed"):
		var fled: Dictionary = _unit(DictRead.get_int(action, "routed"))
		fled["routed"] = true
		_flash = {}
		return
	var actor: Dictionary = _unit(DictRead.get_int(action, "actor"))
	var target: Dictionary = _unit(DictRead.get_int(action, "target"))
	var hit: bool = DictRead.get_bool(action, "hit")
	var damage: int = DictRead.get_int(action, "damage")
	if hit:
		target["hp"] = DictRead.get_int(target, "hp") - damage
	if DictRead.get_bool(action, "killed"):
		target["dead"] = true
	var color: Color = Color(1, 0.85, 0.3) if DictRead.get_int(actor, "side") == Battle.ATTACKER else Color(0.5, 0.8, 1)
	_flash = {"from": actor.get("pos", Vector2.ZERO), "to": target.get("pos", Vector2.ZERO),
		"text": ("-%d" % damage) if hit else "miss", "color": color}


func _skip() -> void:
	while _next_action < _actions.size():
		_play(_actions[_next_action])
		_next_action += 1
	_flash = {}
	_show_result()
	queue_redraw()


func _close() -> void:
	if _next_action < _actions.size():
		_skip()
	_start_next()


func _show_result() -> void:
	var winner: int = DictRead.get_int(_battle, "winner")
	var owners: Array = DictRead.get_array(_battle, "owners")
	var losses: Array[int] = [0, 0]
	for unit_id: int in _units:
		var unit: Dictionary = _units[unit_id]
		if DictRead.get_bool(unit, "dead"):
			losses[DictRead.get_int(unit, "side")] += 1
	_status.text = "%s wins after %d rounds.   Losses: attacker %d, defender %d" % [
		_side_name(DictRead.to_float(owners[winner])), DictRead.get_int(_battle, "rounds"), losses[0], losses[1]]
	_skip_button.visible = false
	_close_button.text = "Next (Esc)" if not _queue.is_empty() else "Close (Esc)"


func _unit(unit_id: int) -> Dictionary:
	return _units[unit_id] if _units.has(unit_id) else {}


## Places every unit: attackers left (back rank outermost), defenders right, each rank in a grid.
func _layout() -> void:
	var area_top: float = PANEL.position.y + 60
	var area_height: float = PANEL.size.y - 130
	var columns_x: Array[float] = [PANEL.position.x + 70, PANEL.position.x + 330, PANEL.end.x - 330, PANEL.end.x - 70]
	for side: int in 2:
		for rank: String in [UnitDef.BACK, UnitDef.FRONT]:
			var ids: Array[int] = []
			for unit_id: int in _units:
				var unit: Dictionary = _units[unit_id]
				if DictRead.get_int(unit, "side") == side and DictRead.get_string(unit, "rank") == rank:
					ids.append(unit_id)
			ids.sort()
			var column: int = (0 if rank == UnitDef.BACK else 1) if side == Battle.ATTACKER else (3 if rank == UnitDef.BACK else 2)
			var spacing: float = clampf(sqrt(220.0 * area_height / maxf(ids.size(), 1.0)), 9.0, 40.0)
			var per_column: int = maxi(int(area_height / spacing), 1)
			var columns: int = ceili(float(ids.size()) / per_column)
			var direction: float = -1.0 if side == Battle.ATTACKER else 1.0
			for i: int in ids.size():
				var col: int = floori(float(i) / per_column)
				var row: int = i % per_column
				var rows_here: int = mini(per_column, ids.size() - col * per_column)
				var y: float = area_top + area_height * 0.5 + (row - (rows_here - 1) * 0.5) * spacing
				var x: float = columns_x[column] + direction * (col - (columns - 1) * 0.5) * spacing
				_units[ids[i]]["pos"] = Vector2(x, y)
				_units[ids[i]]["size"] = spacing * 0.42


func _draw() -> void:
	if not visible:
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.55))
	draw_rect(PANEL, Color(0.13, 0.12, 0.16, 0.97))
	draw_rect(PANEL, Color(1, 1, 1, 0.25), false, 2.0)
	draw_line(Vector2(PANEL.get_center().x, PANEL.position.y + 50), Vector2(PANEL.get_center().x, PANEL.end.y - 60), Color(1, 1, 1, 0.08), 2.0)
	if _round > 0:
		draw_string(ThemeDB.fallback_font, Vector2(PANEL.get_center().x - 60, PANEL.position.y + 34), "Round %d" % _round, HORIZONTAL_ALIGNMENT_CENTER, 120, 16, Color(1, 1, 1, 0.7))
	var owners: Array = DictRead.get_array(_battle, "owners")
	for unit_id: int in _units:
		var unit: Dictionary = _units[unit_id]
		var side_owner: int = roundi(DictRead.to_float(owners[DictRead.get_int(unit, "side")])) if owners.size() == 2 else -1
		_draw_unit(unit, MapView.owner_color(side_owner))
	if not _flash.is_empty():
		var from: Vector2 = _flash["from"]
		var to: Vector2 = _flash["to"]
		var color: Color = _flash["color"]
		draw_line(from, to, color, 2.0, true)
		draw_string(ThemeDB.fallback_font, to + Vector2(-20, -14), str(_flash["text"]), HORIZONTAL_ALIGNMENT_CENTER, 40, 15, color)


func _draw_unit(unit: Dictionary, color: Color) -> void:
	if not unit.has("pos"):
		return
	var pos: Vector2 = unit["pos"]
	var radius: float = DictRead.get_float(unit, "size", 8.0)
	var def: UnitDef = Game.content.get_unit(DictRead.get_string(unit, "def"))
	var dead: bool = DictRead.get_bool(unit, "dead")
	var routed: bool = DictRead.get_bool(unit, "routed")
	var alpha: float = 0.25 if dead or routed else 1.0
	draw_circle(pos, radius, Color(color, alpha))
	draw_circle(pos, radius, Color(color.darkened(0.6), alpha), false, 1.5)
	if radius >= 7.0 and def != null:
		draw_string(ThemeDB.fallback_font, pos + Vector2(-radius, radius * 0.4), def.symbol, HORIZONTAL_ALIGNMENT_CENTER, radius * 2.0, int(radius * 1.1), Color(0, 0, 0, alpha * 0.85))
	if dead:
		draw_line(pos + Vector2(-radius, -radius), pos + Vector2(radius, radius), Color(0.9, 0.2, 0.2), 2.0)
		draw_line(pos + Vector2(radius, -radius), pos + Vector2(-radius, radius), Color(0.9, 0.2, 0.2), 2.0)
		return
	var max_hp: float = maxf(DictRead.get_float(unit, "max_hp", 1.0), 1.0)
	var share: float = clampf(DictRead.get_float(unit, "hp") / max_hp, 0.0, 1.0)
	var bar: Rect2 = Rect2(pos + Vector2(-radius, radius + 2), Vector2(radius * 2.0, 3))
	draw_rect(bar, Color(0, 0, 0, 0.6 * alpha))
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * share, bar.size.y)), Color(0.3, 0.9, 0.3, alpha))


func _side_name(owner_value: float) -> String:
	var player_id: int = roundi(owner_value)
	if player_id < 0 or Game.core == null or player_id >= Game.core.state.players.size():
		return "Independents"
	return Game.core.state.players[player_id].name


func _label(at: Vector2, font_size: int) -> Label:
	var label: Label = Label.new()
	label.position = at
	label.add_theme_font_size_override("font_size", font_size)
	add_child(label)
	return label


func _button(text: String, at: Vector2, action: Callable) -> Button:
	var button: Button = Button.new()
	button.text = text
	button.position = at
	button.focus_mode = Control.FOCUS_NONE
	if action.is_valid():
		button.pressed.connect(action)
	add_child(button)
	return button
