class_name BattleReplay
extends Control
## Plays back a battle from its log on its battlefield: the core has already decided it, this only shows what
## happened.
##
## The field is drawn in the overworld tile's terrain colour with its obstacles and walls. Each round plays in
## two beats: every unit steps to where the log says it moved, then every strike, shot and blow against an
## obstacle of that round flashes at once with its damage, and each unit that strikes shows its attack pose
## (units/<id>_attack.png) if it has one. The dead are crossed out, fleeing units fade.
## Sprites are drawn facing right; each side starts facing the other (attackers right, defenders left) and a
## unit turns toward where it moves and whom it strikes.
## Space skips, Esc closes, holding Tab hides the units to show the ground. Queued battles play one after another.

## The last queued battle was closed.
signal finished

const MOVE_SECONDS: float = 0.3
const FIGHT_SECONDS: float = 0.5
const PANEL: Rect2 = Rect2(40, 50, 1200, 620)
## How many squares wide a normal 64 px unit sprite is drawn on the battlefield (huge ones twice that): two,
## so the figure stands about 1.3 squares tall and neighbours in a line overlap a little.
const BATTLE_UNIT_SPRITE: float = 2.0
const ATTACK_FLASH: Color = Color(1, 0.85, 0.3)
const DEFEND_FLASH: Color = Color(0.5, 0.8, 1)

var _queue: Array[Dictionary] = []
## The battle being shown (a [method Battle.Report.to_dict] plus pos and attacker).
var _battle: Dictionary = {}
## Per unit id: def, side, hp, max_hp, from, to (Vector2 squares), face (1 right, -1 left), striking, dead,
## routed, fled.
var _units: Dictionary[int, Dictionary] = {}
## Per object id: def, cell (Vector2), hp, max_hp, destroyed.
var _objects: Dictionary[int, Dictionary] = {}
## The log split by round: entry r - 1 holds round r's actions.
var _rounds: Array[Array] = []
var _round: int = 0
## "move", "fight" or "done".
var _phase: String = "done"
var _timer: float = 0.0
## Strikes shown this beat: from, to (Vector2 squares), text, color.
var _flashes: Array[Dictionary] = []
var _speed: float = 1.0
var _field_size: Vector2i = Vector2i(28, 20)
var _cell: float = 20.0
var _origin: Vector2 = Vector2.ZERO
var _ground: Color = Color(0.4, 0.5, 0.3)
var _title: Label
var _status: Label
var _skip_button: Button
var _close_button: Button


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_title = _label(Vector2(PANEL.position.x + 20, PANEL.position.y + 10), 18)
	_status = _label(Vector2(PANEL.position.x + 20, PANEL.end.y - 42), 15)
	_skip_button = _button("Skip (Space)", Vector2(PANEL.end.x - 260, PANEL.end.y - 46), _skip)
	_close_button = _button("Close (Esc)", Vector2(PANEL.end.x - 130, PANEL.end.y - 46), _close)
	var faster: Button = _button("Speed x1", Vector2(PANEL.end.x - 390, PANEL.end.y - 46), Callable())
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
	_load_field(DictRead.get_dict(_battle, "field"))
	_units.clear()
	for unit_data: Dictionary in DictRead.get_dict_array(_battle, "units"):
		# Positions are kept as the centre of the unit's block, so large beings move and are hit at their middle.
		var footprint: int = maxi(DictRead.get_int(unit_data, "size", 1), 1)
		var start: Vector2 = Vector2(DictRead.get_float(unit_data, "x"), DictRead.get_float(unit_data, "y")) \
			+ Vector2.ONE * (footprint - 1) * 0.5
		_units[DictRead.get_int(unit_data, "uid")] = {"def": DictRead.get_string(unit_data, "def"), "size": footprint,
			"side": DictRead.get_int(unit_data, "side"), "hp": DictRead.get_int(unit_data, "hp"),
			"max_hp": DictRead.get_int(unit_data, "max_hp", 1), "from": start, "to": start,
			"face": 1 if DictRead.get_int(unit_data, "side") == Battle.ATTACKER else -1, "striking": false,
			"dead": false, "routed": false, "fled": false}
	_rounds.clear()
	for action: Dictionary in DictRead.get_dict_array(_battle, "actions"):
		var round_number: int = DictRead.get_int(action, "round", 1)
		while _rounds.size() < round_number:
			_rounds.append([])
		_rounds[round_number - 1].append(action)
	_round = 0
	_phase = "fight"
	_timer = 0.4
	_flashes.clear()
	var owners: Array = DictRead.get_array(_battle, "owners")
	_title.text = "Battle: %s (attacking) vs %s   |   %s" % [_side_name(owners, Battle.ATTACKER),
		_side_name(owners, Battle.DEFENDER), _place_name(DictRead.get_dict(_battle, "field"))]
	_status.text = ""
	_skip_button.visible = true
	_close_button.text = "Close (Esc)"
	visible = true
	queue_redraw()


func _load_field(field: Dictionary) -> void:
	_field_size = Vector2i(maxi(DictRead.get_int(field, "width", 28), 1), maxi(DictRead.get_int(field, "height", 20), 1))
	var area: Rect2 = Rect2(PANEL.position + Vector2(20, 48), PANEL.size - Vector2(40, 112))
	_cell = minf(area.size.x / _field_size.x, area.size.y / _field_size.y)
	_origin = area.position + (area.size - Vector2(_field_size) * _cell) * 0.5
	var terrain: TerrainDef = Game.content.get_terrain(DictRead.get_string(field, "terrain"))
	_ground = terrain.color.darkened(0.15) if terrain != null else Color(0.4, 0.5, 0.3)
	_objects.clear()
	for object_data: Dictionary in DictRead.get_dict_array(field, "objects"):
		var hp: int = DictRead.get_int(object_data, "hp", 1)
		_objects[DictRead.get_int(object_data, "oid")] = {"def": DictRead.get_string(object_data, "def"),
			"cell": Vector2(DictRead.get_float(object_data, "x"), DictRead.get_float(object_data, "y")),
			"hp": hp, "max_hp": maxi(hp, 1), "destroyed": false}


func _process(delta: float) -> void:
	if not visible or _phase == "done":
		return
	_timer -= delta * _speed
	if _timer <= 0.0:
		_next_beat()
	queue_redraw()


## Moves on: from a round's movement to its fighting, or from fighting to the next round's movement.
func _next_beat() -> void:
	_settle_moves()
	_end_strikes()
	if _phase == "move":
		_fight(_round)
		_phase = "fight"
		_timer = FIGHT_SECONDS
	elif _round < _rounds.size():
		_round += 1
		_start_moves(_round)
		_phase = "move"
		_timer = MOVE_SECONDS
	else:
		_show_result()


func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if not visible or key == null:
		return
	if key.physical_keycode == KEY_TAB:
		queue_redraw()
	elif key.pressed and key.physical_keycode == KEY_SPACE:
		_skip()
	elif key.pressed and key.physical_keycode == KEY_ESCAPE:
		_close()
	get_viewport().set_input_as_handled()


func _start_moves(round_number: int) -> void:
	for action: Dictionary in _rounds[round_number - 1]:
		if DictRead.get_string(action, "kind") == "move":
			var unit: Dictionary = _unit(DictRead.get_int(action, "unit"))
			if not unit.is_empty():
				unit["to"] = Vector2(DictRead.get_float(action, "x"), DictRead.get_float(action, "y")) \
					+ Vector2.ONE * (DictRead.get_int(unit, "size", 1) - 1) * 0.5
				_turn_toward(unit, unit["to"])


## Turns [param unit] to face the square [param toward] (a Vector2), if it lies to one side.
func _turn_toward(unit: Dictionary, toward: Variant) -> void:
	var cell: Vector2 = toward
	var here: Vector2 = unit["from"]
	if absf(cell.x - here.x) > 0.01:
		unit["face"] = 1 if cell.x > here.x else -1


## Clears the flashes and attack poses of the beat just shown.
func _end_strikes() -> void:
	_flashes.clear()
	for unit_id: int in _units:
		_units[unit_id]["striking"] = false


func _settle_moves() -> void:
	for unit_id: int in _units:
		var unit: Dictionary = _units[unit_id]
		unit["from"] = unit["to"]


## Applies one round's strikes, breaks and flights, and shows them as flashes.
func _fight(round_number: int) -> void:
	if round_number < 1 or round_number > _rounds.size():
		return
	for action: Dictionary in _rounds[round_number - 1]:
		match DictRead.get_string(action, "kind"):
			"strike":
				var actor: Dictionary = _unit(DictRead.get_int(action, "actor"))
				var target: Dictionary = _unit(DictRead.get_int(action, "target"))
				if actor.is_empty() or target.is_empty():
					continue
				var hit: bool = DictRead.get_bool(action, "hit")
				var damage: int = DictRead.get_int(action, "damage")
				if hit:
					target["hp"] = DictRead.get_int(target, "hp") - damage
				if DictRead.get_bool(action, "killed"):
					target["dead"] = true
				actor["striking"] = true
				_turn_toward(actor, target["to"])
				_flashes.append({"from": actor["to"], "to": target["to"], "text": ("-%d" % damage) if hit else "miss",
					"color": ATTACK_FLASH if DictRead.get_int(actor, "side") == Battle.ATTACKER else DEFEND_FLASH})
			"break":
				var breaker: Dictionary = _unit(DictRead.get_int(action, "actor"))
				var object_id: int = DictRead.get_int(action, "object")
				if breaker.is_empty() or not _objects.has(object_id):
					continue
				var object: Dictionary = _objects[object_id]
				object["hp"] = DictRead.get_int(object, "hp") - DictRead.get_int(action, "damage")
				object["destroyed"] = DictRead.get_bool(action, "destroyed")
				breaker["striking"] = true
				_turn_toward(breaker, object["cell"])
				_flashes.append({"from": breaker["to"], "to": object["cell"], "text": "-%d" % DictRead.get_int(action, "damage"),
					"color": Color(0.85, 0.75, 0.6)})
			"rout":
				var fleeing: Dictionary = _unit(DictRead.get_int(action, "unit"))
				if not fleeing.is_empty():
					fleeing["routed"] = true
			"flee":
				var gone: Dictionary = _unit(DictRead.get_int(action, "unit"))
				if not gone.is_empty():
					gone["fled"] = true


func _skip() -> void:
	_settle_moves()
	if _phase == "move":
		_fight(_round)
	while _round < _rounds.size():
		_round += 1
		_start_moves(_round)
		_settle_moves()
		_fight(_round)
	_end_strikes()
	_show_result()
	queue_redraw()


func _close() -> void:
	if _phase != "done":
		_skip()
	_start_next()


func _show_result() -> void:
	_phase = "done"
	var winner: int = DictRead.get_int(_battle, "winner")
	var owners: Array = DictRead.get_array(_battle, "owners")
	var losses: Array[int] = [0, 0]
	for unit_id: int in _units:
		var unit: Dictionary = _units[unit_id]
		if DictRead.get_bool(unit, "dead"):
			losses[DictRead.get_int(unit, "side")] += 1
	_status.text = "%s wins after %d rounds.   Losses: attacker %d, defender %d.   Hold Tab to see the ground." % [
		_side_name(owners, winner), DictRead.get_int(_battle, "rounds"), losses[0], losses[1]]
	_skip_button.visible = false
	_close_button.text = "Next (Esc)" if not _queue.is_empty() else "Close (Esc)"


func _unit(unit_id: int) -> Dictionary:
	return _units[unit_id] if _units.has(unit_id) else {}


## Screen position of the centre of square [param cell] (fractional while moving).
func _screen(cell: Vector2) -> Vector2:
	return _origin + (cell + Vector2(0.5, 0.5)) * _cell


func _draw() -> void:
	if not visible:
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.55))
	draw_rect(PANEL, Color(0.13, 0.12, 0.16, 0.97))
	draw_rect(PANEL, Color(1, 1, 1, 0.25), false, 2.0)
	var field_rect: Rect2 = Rect2(_origin, Vector2(_field_size) * _cell)
	draw_rect(field_rect, _ground)
	if _cell >= 10.0:
		for x: int in range(1, _field_size.x):
			draw_line(_origin + Vector2(x * _cell, 0), _origin + Vector2(x * _cell, field_rect.size.y), Color(0, 0, 0, 0.08))
		for y: int in range(1, _field_size.y):
			draw_line(_origin + Vector2(0, y * _cell), _origin + Vector2(field_rect.size.x, y * _cell), Color(0, 0, 0, 0.08))
	draw_rect(field_rect, Color(0, 0, 0, 0.5), false, 1.5)
	for object_id: int in _objects:
		_draw_object(_objects[object_id])
	if _round > 0:
		draw_string(ThemeDB.fallback_font, Vector2(PANEL.end.x - 140, PANEL.position.y + 30), "Round %d" % _round,
			HORIZONTAL_ALIGNMENT_RIGHT, 120, 15, Color(1, 1, 1, 0.7))
	if Input.is_physical_key_pressed(KEY_TAB):
		return
	var owners: Array = DictRead.get_array(_battle, "owners")
	var progress: float = clampf(1.0 - _timer / MOVE_SECONDS, 0.0, 1.0) if _phase == "move" else 1.0
	# Back rows first, so sprites standing lower on the field overlap the ones behind them.
	var order: Array[int] = []
	var depth: Dictionary[int, float] = {}
	for unit_id: int in _units:
		var unit: Dictionary = _units[unit_id]
		var from: Vector2 = unit["from"]
		var to: Vector2 = unit["to"]
		depth[unit_id] = from.lerp(to, progress).y - (1000.0 if DictRead.get_bool(unit, "dead") else 0.0)
		order.append(unit_id)
	order.sort_custom(func(a: int, b: int) -> bool: return depth[a] < depth[b] or (depth[a] == depth[b] and a < b))
	for unit_id: int in order:
		var unit: Dictionary = _units[unit_id]
		var side: int = DictRead.get_int(unit, "side")
		var owner_value: float = DictRead.to_float(owners[side], -1.0) if side < owners.size() else -1.0
		_draw_unit(unit, MapView.owner_color(roundi(owner_value)), progress)
	for flash: Dictionary in _flashes:
		var from_cell: Vector2 = flash["from"]
		var to_cell: Vector2 = flash["to"]
		var from: Vector2 = _screen(from_cell)
		var to: Vector2 = _screen(to_cell)
		var color: Color = flash["color"]
		draw_line(from, to, Color(color, 0.8), 1.5, true)
		draw_string(ThemeDB.fallback_font, to + Vector2(-16, -_cell * 0.5), str(flash["text"]), HORIZONTAL_ALIGNMENT_CENTER, 32,
			clampi(int(_cell * 0.6), 9, 14), color)


func _draw_object(object: Dictionary) -> void:
	if DictRead.get_bool(object, "destroyed"):
		return
	var cell: Vector2 = object["cell"]
	var def_id: String = DictRead.get_string(object, "def")
	var rect: Rect2 = Rect2(_origin + cell * _cell, Vector2(_cell, _cell)).grow(-1)
	var art: Texture2D = PlaceholderArt.texture("battle", def_id)
	if art != null:
		draw_texture_rect(art, rect, false)
		return
	var def: BattleObjectDef = Game.content.get_battle_object(def_id)
	var color: Color = def.color if def != null else Color.GRAY
	var share: float = DictRead.get_float(object, "hp") / DictRead.get_float(object, "max_hp", 1.0)
	draw_rect(rect, color.lerp(Color(0.25, 0.2, 0.15), 0.6 * (1.0 - clampf(share, 0.0, 1.0))))
	if _cell >= 12.0 and def != null:
		draw_string(ThemeDB.fallback_font, rect.position + Vector2(0, rect.size.y * 0.75), def.symbol, HORIZONTAL_ALIGNMENT_CENTER,
			rect.size.x, int(_cell * 0.6), Color(0, 0, 0, 0.6))


func _draw_unit(unit: Dictionary, color: Color, progress: float) -> void:
	if DictRead.get_bool(unit, "fled"):
		return
	var from: Vector2 = unit["from"]
	var to: Vector2 = unit["to"]
	var pos: Vector2 = _screen(from.lerp(to, progress))
	# A large being covers size x size squares; [param pos] is the centre of that block.
	var span: float = _cell * DictRead.get_int(unit, "size", 1)
	var radius: float = span * 0.4
	if DictRead.get_bool(unit, "dead"):
		var cross: Color = Color(0.8, 0.15, 0.15, 0.6)
		draw_line(pos + Vector2(-radius, -radius) * 0.7, pos + Vector2(radius, radius) * 0.7, cross, 1.5)
		draw_line(pos + Vector2(radius, -radius) * 0.7, pos + Vector2(-radius, radius) * 0.7, cross, 1.5)
		return
	var alpha: float = 0.4 if DictRead.get_bool(unit, "routed") else 1.0
	var def: UnitDef = Game.content.get_unit(DictRead.get_string(unit, "def"))
	var art: CanvasTexture = PlaceholderArt.smooth_texture("units", def.id) if def != null else null
	var pose: CanvasTexture = PlaceholderArt.attack_texture(def.id) if def != null and DictRead.get_bool(unit, "striking") else null
	if pose != null and art != null:
		art = pose
	if art != null:
		# Stands on its block: a 64 px sprite is drawn 1.5 squares wide, a 128 px large being 3 squares wide.
		var feet: Vector2 = pos + Vector2(0, span * 0.5)
		draw_set_transform(feet - Vector2(0, span * 0.12), 0.0, Vector2(1.0, 0.4))
		draw_circle(Vector2.ZERO, span * 0.4, Color(color, 0.7 * alpha))
		# Mirrored about the feet when the unit faces left.
		draw_set_transform(feet, 0.0, Vector2(DictRead.get_int(unit, "face", 1), 1.0))
		draw_texture_rect(art, PlaceholderArt.unit_rect(art.get_size(), Vector2.ZERO, _cell * BATTLE_UNIT_SPRITE),
			false, Color(1, 1, 1, alpha))
		draw_set_transform(Vector2.ZERO)
	else:
		draw_circle(pos, radius, Color(color, alpha))
		draw_circle(pos, radius, Color(color.darkened(0.6), alpha), false, 1.0)
		if radius >= 6.0 and def != null:
			draw_string(ThemeDB.fallback_font, pos + Vector2(-radius, radius * 0.45), def.symbol, HORIZONTAL_ALIGNMENT_CENTER,
				radius * 2.0, int(radius * 1.2), Color(0, 0, 0, alpha * 0.85))
	var share: float = clampf(DictRead.get_float(unit, "hp") / maxf(DictRead.get_float(unit, "max_hp", 1.0), 1.0), 0.0, 1.0)
	if share < 1.0 and radius >= 4.0:
		var bar: Rect2 = Rect2(pos + Vector2(-radius, radius + 1), Vector2(radius * 2.0, 2))
		draw_rect(bar, Color(0, 0, 0, 0.6 * alpha))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * share, bar.size.y)), Color(0.3, 0.9, 0.3, alpha))


func _side_name(owners: Array, side: int) -> String:
	var owner_id: int = roundi(DictRead.to_float(owners[side], -1.0)) if side < owners.size() else -1
	if owner_id < 0 or Game.core == null or owner_id >= Game.core.state.players.size():
		return "Independents"
	return Game.core.state.players[owner_id].name


func _place_name(field: Dictionary) -> String:
	var terrain: TerrainDef = Game.content.get_terrain(DictRead.get_string(field, "terrain"))
	var place: String = terrain.name if terrain != null else "Unknown ground"
	var layout: String = DictRead.get_string(field, "layout")
	return place if layout.is_empty() else "%s, %s" % [place, layout.capitalize()]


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
