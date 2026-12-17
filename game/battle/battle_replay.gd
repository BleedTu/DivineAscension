class_name BattleReplay
extends Control
## Plays back a battle from its log on its battlefield: the core has already decided it, this only shows what
## happened.
##
## The field fills the screen: a clear grid on the overworld tile's ground (its terrain art tiled, each tile
## covering 2 x 2 squares, or patches of its colour), with its obstacles and walls. Each unit is a card on its
## square (a large being's card covers its whole block) in its owner's colour, grey for independents, with its
## sprite inside and its health as a red bar down the card's left edge, as on the world map. Each round plays in
## two beats: every unit steps to where the log says it moved, then every strike, shot and blow against an
## obstacle of that round flashes at once with its damage, and each unit that strikes shows its attack pose
## (units/<id>_attack.png) if it has one. The dead are removed, fleeing units fade.
## Sprites are drawn facing right; each side starts facing the other (attackers right, defenders left) and a
## unit turns toward where it moves and whom it strikes.
## The field is bigger than the screen: it opens at [constant START_CELL] px a square, centred on the armies;
## drag with the middle mouse button (or WASD / arrow keys) to look around and turn the wheel to zoom.
## Space skips, Esc closes, holding Tab hides the units to show the ground. Queued battles play one after another.
##
## It also shows an army's troops ([method show_troops]): your armies on a tile lined up on its battlefield as
## they would deploy, nothing moving. The units of the chosen army are lit, the others darkened; clicking a unit
## emits [signal troop_clicked].

## A unit was clicked while troops are shown.
signal troop_clicked(unit_id: int, army_id: int)
## A unit was right-clicked, to see its stats: its id, army, kind and hit points as shown.
signal unit_inspected(unit_id: int, army_id: int, def_id: String, hp: int)
## The last queued battle was closed.
signal finished

const MOVE_SECONDS: float = 0.3
const FIGHT_SECONDS: float = 0.5
## Height of the strips at the top (title) and bottom (result and buttons) laid over the field.
const BAR_HEIGHT: float = 44.0
## Grid lines between squares.
const GRID_LINE: Color = Color(0, 0, 0, 0.45)
## Square size when a battle opens, and the zoom limits, in pixels.
const START_CELL: float = 36.0
const MIN_CELL: float = 10.0
const MAX_CELL: float = 90.0
const KEY_PAN_SPEED: float = 700.0
const ATTACK_FLASH: Color = Color(1, 0.85, 0.3)
const DEFEND_FLASH: Color = Color(0.5, 0.8, 1)
const SPELL_FLASH: Color = Color(0.95, 0.6, 1.0)
## The mark each lasting effect shows on a unit's card: a letter on a coloured dot (placeholder icons).
const EFFECT_MARKS: Dictionary[String, Array] = {
	"burning": ["B", Color(1.0, 0.45, 0.1)], "poisoned": ["P", Color(0.45, 0.8, 0.25)],
	"chilled": ["C", Color(0.55, 0.85, 1.0)], "weakened": ["W", Color(0.6, 0.5, 0.7)],
	"stunned": ["S", Color(1.0, 0.9, 0.3)], "asleep": ["Z", Color(0.6, 0.6, 1.0)],
	"held": ["H", Color(0.75, 0.6, 0.45)], "afraid": ["F", Color(0.85, 0.85, 0.85)],
	"blessed": ["+", Color(1.0, 0.95, 0.6)], "shielded": ["A", Color(0.7, 0.75, 0.8)],
	"hasted": [">", Color(0.5, 1.0, 0.8)]}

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
## Replay time in seconds (follows the speed button): attack animations and late hit numbers are timed by it.
var _clock: float = 0.0
## Set by [method freeze_at]: the replay stands still, so striking units show their still attack pose.
var _frozen: bool = false
## Strikes shown this beat: from, to (Vector2 squares), text, color.
var _flashes: Array[Dictionary] = []
var _speed: float = 1.0
var _field_size: Vector2i = Vector2i(28, 20)
var _cell: float = 20.0
var _origin: Vector2 = Vector2.ZERO
var _dragging: bool = false
var _ground: Color = Color(0.4, 0.5, 0.3)
## The ground's patches: one pixel per square, drawn smoothly over the field. Null when terrain art is tiled.
var _patches: CanvasTexture
var _ground_art: Texture2D
## The terrain's whole-tile pictures, one on each block of 2 x 2 squares, picked by the block; and what picks them.
var _ground_variants: Array[CanvasTexture] = []
var _ground_key: int = 0
var _title: Label
var _status: Label
var _skip_button: Button
var _close_button: Button
var _speed_button: Button
## Showing troops (no battle): the army whose units are lit.
var _muster: bool = false
var _lit_army: int = -1
## Showing troops: your other commanders' armies (faint cards) and your troops without a commander (fainter);
## the chosen army's cards are solid, as are enemies'.
var _dim_armies: Array[int] = []
var _loose_armies: Array[int] = []
## Just summoned units, which fade in from dark over [constant FRESH_SECONDS], and how long they have been.
var _fresh: Array[int] = []
var _fresh_time: float = 0.0
const FRESH_SECONDS: float = 1.2


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	_title = _label(18)
	_status = _label(15)
	_skip_button = _button("Skip (Space)", _skip)
	_close_button = _button("Close (Esc)", _close)
	_speed_button = _button("Speed x1", Callable())
	_speed_button.pressed.connect(func() -> void:
		_speed = 3.0 if _speed == 1.0 else 1.0
		_speed_button.text = "Speed x%d" % int(_speed))
	get_viewport().size_changed.connect(_layout)
	_layout()


## Covers the whole screen, places the title, status and buttons on the strips, and fits the field to it.
func _layout() -> void:
	var area: Vector2 = get_viewport_rect().size
	position = Vector2.ZERO
	size = area
	_title.position = Vector2(16, 9)
	_status.position = Vector2(16, area.y - BAR_HEIGHT + 10)
	_close_button.position = Vector2(area.x - 130, area.y - BAR_HEIGHT + 5)
	_skip_button.position = Vector2(area.x - 260, area.y - BAR_HEIGHT + 5)
	_speed_button.position = Vector2(area.x - 390, area.y - BAR_HEIGHT + 5)
	_clamp_view()
	queue_redraw()


## Opens the view on a new field: [constant START_CELL] squares (smaller if the whole field would fit at less),
## centred on the units.
func _reset_view() -> void:
	var area: Vector2 = get_viewport_rect().size
	var fit: float = minf(area.x / _field_size.x, (area.y - BAR_HEIGHT * 2.0) / _field_size.y)
	_cell = clampf(maxf(START_CELL, fit), MIN_CELL, MAX_CELL)
	var lo: Vector2 = Vector2(INF, INF)
	var hi: Vector2 = Vector2(-INF, -INF)
	for unit_id: int in _units:
		var at: Vector2 = _units[unit_id]["to"]
		lo = lo.min(at)
		hi = hi.max(at)
	var focus: Vector2 = (lo + hi) * 0.5 + Vector2(0.5, 0.5) if not _units.is_empty() else Vector2(_field_size) * 0.5
	_origin = area * 0.5 - focus * _cell
	_clamp_view()


## Keeps the field on screen: a field bigger than the screen always fills it; a smaller one is centred.
func _clamp_view() -> void:
	var area: Vector2 = get_viewport_rect().size
	var field: Vector2 = Vector2(_field_size) * _cell
	for axis: int in 2:
		var room: float = area[axis] - field[axis]
		if room >= 0.0:
			_origin[axis] = room * 0.5
		else:
			_origin[axis] = clampf(_origin[axis], room, 0.0)


## Zooms by [param factor] keeping the point under [param anchor] (screen) still.
func _zoom_at(anchor: Vector2, factor: float) -> void:
	var before: Vector2 = (anchor - _origin) / _cell
	_cell = clampf(_cell * factor, MIN_CELL, MAX_CELL)
	_origin = anchor - before * _cell
	_clamp_view()
	queue_redraw()


## Queues a battle event's data to be shown.
func show_battle(battle: Dictionary) -> void:
	_queue.append(battle)
	if not visible:
		_start_next()


## Sets how fast replays play (1 = normal); the speed button then toggles between x1 and x3 again.
func set_speed(speed: float) -> void:
	_speed = maxf(speed, 0.1)
	_speed_button.text = "Speed x%d" % int(_speed)


func is_playing() -> bool:
	return visible


## For screenshots (main.gd --arena): stops the battle being shown in [param round_number] with that round's
## strikes on screen (attack poses, damage), at [param cell] px a square (0 = the opening zoom), centred on
## unit [param focus_unit] (0 = keep the view). 0 for [param round_number] is the first round in which a unit
## of [param striker_def] strikes or casts.
## [param animation_time] >= 0 shows attack animations that many seconds into the fight beat instead of the
## still attack poses (for checking animations).
func freeze_at(round_number: int, striker_def: String = "", cell: float = 0.0, focus_unit: int = 0,
		animation_time: float = -1.0) -> void:
	_frozen = animation_time < 0.0
	var stop: int = round_number
	if stop <= 0:
		stop = 1
		for index: int in _rounds.size():
			if _round_has_strike(_rounds[index], striker_def):
				stop = index + 1
				break
	stop = clampi(stop, 1, maxi(_rounds.size(), 1))
	for earlier: int in range(1, stop):
		_start_moves(earlier)
		_settle_moves()
		_fight(earlier)
		_end_strikes()
	_round = stop
	if stop <= _rounds.size():
		_start_moves(stop)
		_settle_moves()
		_fight(stop)
	_clock += maxf(animation_time, 0.0)
	_phase = "fight"
	_timer = INF
	if cell > 0.0:
		_cell = clampf(cell, MIN_CELL, MAX_CELL)
	var focus: Dictionary = _unit(focus_unit) if focus_unit != 0 else {}
	if not focus.is_empty():
		var at: Vector2 = focus["to"]
		_origin = get_viewport_rect().size * 0.5 - (at + Vector2(0.5, 0.5)) * _cell
	_clamp_view()
	queue_redraw()


func _round_has_strike(actions: Array, striker_def: String) -> bool:
	for action: Dictionary in actions:
		var kind: String = DictRead.get_string(action, "kind")
		if kind != "strike" and kind != "cast":
			continue
		var actor: Dictionary = _unit(DictRead.get_int(action, "actor"))
		if not actor.is_empty() and (striker_def.is_empty() or DictRead.get_string(actor, "def") == striker_def):
			return true
	return false


## Shows troops: [param muster] is a [method Battle.muster] report's data. The units of [param lit_army] are lit.
## A battle queued meanwhile plays after this is closed.
func show_troops(muster: Dictionary, lit_army: int, title: String, hint: String, dim_armies: Array[int] = [],
		fresh: Array[int] = [], loose_armies: Array[int] = []) -> void:
	_loose_armies = loose_armies.duplicate()
	var refresh: bool = _muster and visible
	_fresh = fresh.duplicate()
	_fresh_time = 0.0
	_battle = muster
	_muster = true
	_lit_army = lit_army
	_dim_armies = dim_armies.duplicate()
	# Shown again on the same tile (after a swap): every unit keeps its square, only its card changes.
	var kept: Dictionary[int, Vector2] = {}
	if refresh and DictRead.get_dict(muster, "field").hash() == DictRead.get_dict(_battle, "field").hash():
		for unit_id: int in _units:
			var was: Vector2 = _units[unit_id]["to"]
			kept[unit_id] = was
	_load_field(DictRead.get_dict(muster, "field"), refresh)
	_load_units()
	if not kept.is_empty():
		_keep_places(kept)
	if not refresh:
		_reset_view()
	_rounds.clear()
	_round = 0
	_phase = "done"
	_flashes.clear()
	_title.text = title
	_status.text = hint
	_skip_button.visible = false
	_speed_button.visible = false
	_close_button.text = "Close (Esc)"
	visible = true
	queue_redraw()


## Puts units back where [param kept] (unit id -> centre) had them; units new to the view take their own
## place, or the nearest free one when it is taken.
func _keep_places(kept: Dictionary[int, Vector2]) -> void:
	var taken: Dictionary[Vector2i, bool] = {}
	var arrivals: Array[int] = []
	for unit_id: int in _units:
		if kept.has(unit_id):
			_units[unit_id]["from"] = kept[unit_id]
			_units[unit_id]["to"] = kept[unit_id]
			_mark(taken, unit_id, true)
		else:
			arrivals.append(unit_id)
	for unit_id: int in arrivals:
		var unit: Dictionary = _units[unit_id]
		var footprint: int = DictRead.get_int(unit, "size", 1)
		var corner: Vector2 = unit["to"]
		var start: Vector2i = Vector2i(roundi(corner.x - (footprint - 1) * 0.5), roundi(corner.y - (footprint - 1) * 0.5))
		var spot: Vector2i = _free_block(taken, start, footprint)
		var center: Vector2 = Vector2(spot) + Vector2.ONE * (footprint - 1) * 0.5
		unit["from"] = center
		unit["to"] = center
		_mark(taken, unit_id, true)


func _mark(taken: Dictionary[Vector2i, bool], unit_id: int, value: bool) -> void:
	var unit: Dictionary = _units[unit_id]
	var footprint: int = DictRead.get_int(unit, "size", 1)
	var center: Vector2 = unit["to"]
	var corner: Vector2i = Vector2i(roundi(center.x - (footprint - 1) * 0.5), roundi(center.y - (footprint - 1) * 0.5))
	for dx: int in footprint:
		for dy: int in footprint:
			taken[corner + Vector2i(dx, dy)] = value


## The free [param footprint]-square block nearest [param start] on the field (itself when free).
func _free_block(taken: Dictionary[Vector2i, bool], start: Vector2i, footprint: int) -> Vector2i:
	for ring: int in maxi(_field_size.x, _field_size.y):
		for dy: int in range(-ring, ring + 1):
			for dx: int in range(-ring, ring + 1):
				if maxi(absi(dx), absi(dy)) != ring:
					continue
				var corner: Vector2i = start + Vector2i(dx, dy)
				if corner.x < 0 or corner.y < 0 or corner.x + footprint > _field_size.x or corner.y + footprint > _field_size.y:
					continue
				var free: bool = true
				for fx: int in footprint:
					for fy: int in footprint:
						if taken.has(corner + Vector2i(fx, fy)):
							free = false
				if free:
					return corner
	return start


func is_showing_troops() -> bool:
	return visible and _muster


func _gui_input(event: InputEvent) -> void:
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if motion != null and _dragging:
		_origin += motion.relative
		_clamp_view()
		queue_redraw()
		accept_event()
		return
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click == null:
		return
	if click.button_index == MOUSE_BUTTON_MIDDLE:
		_dragging = click.pressed
		accept_event()
		return
	if click.pressed and click.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		_zoom_at(click.position, 1.15 if click.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.15)
		accept_event()
		return
	if not click.pressed:
		return
	if click.button_index == MOUSE_BUTTON_RIGHT:
		var looked: int = _unit_at(click.position)
		if looked != 0:
			var seen: Dictionary = _units[looked]
			unit_inspected.emit(looked, DictRead.get_int(seen, "army"), DictRead.get_string(seen, "def"), DictRead.get_int(seen, "hp"))
			accept_event()
		return
	if not _muster or click.button_index != MOUSE_BUTTON_LEFT:
		return
	var clicked: int = _unit_at(click.position)
	if clicked != 0:
		troop_clicked.emit(clicked, DictRead.get_int(_units[clicked], "army"))
		accept_event()


## The unit drawn at [param point] on screen (still on the field), or 0.
func _unit_at(point: Vector2) -> int:
	for unit_id: int in _units:
		var unit: Dictionary = _units[unit_id]
		if DictRead.get_bool(unit, "dead") or DictRead.get_bool(unit, "fled"):
			continue
		var span: float = _cell * DictRead.get_int(unit, "size", 1)
		var cell: Vector2 = unit["to"]
		var center: Vector2 = _screen(cell)
		if Rect2(center - Vector2(span, span) * 0.5, Vector2(span, span)).has_point(point):
			return unit_id
	return 0


func _start_next() -> void:
	if _queue.is_empty():
		visible = false
		finished.emit()
		return
	_battle = _queue.pop_front()
	_muster = false
	_speed_button.visible = true
	_load_field(DictRead.get_dict(_battle, "field"))
	_load_units()
	_reset_view()
	_rounds.clear()
	for action: Dictionary in DictRead.get_dict_array(_battle, "actions"):
		var round_number: int = DictRead.get_int(action, "round", 1)
		while _rounds.size() < round_number:
			_rounds.append([])
		_rounds[round_number - 1].append(action)
	_round = 0
	_phase = "fight"
	_timer = 0.4
	_frozen = false
	_flashes.clear()
	var owners: Array = DictRead.get_array(_battle, "owners")
	_title.text = "Battle: %s (attacking) vs %s   |   %s" % [_side_name(owners, Battle.ATTACKER),
		_side_name(owners, Battle.DEFENDER), _place_name(DictRead.get_dict(_battle, "field"))]
	_status.text = ""
	_skip_button.visible = true
	_close_button.text = "Close (Esc)"
	visible = true
	queue_redraw()


func _load_units() -> void:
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
			"dead": false, "routed": false, "fled": false, "army": DictRead.get_int(unit_data, "army"),
			"id": DictRead.get_int(unit_data, "uid"), "effects": {}}


func _load_field(field: Dictionary, keep_view: bool = false) -> void:
	_field_size = Vector2i(maxi(DictRead.get_int(field, "width", 28), 1), maxi(DictRead.get_int(field, "height", 20), 1))
	if keep_view:
		_clamp_view()
	else:
		_layout()
	var terrain_id: String = DictRead.get_string(field, "terrain")
	var terrain: TerrainDef = Game.content.get_terrain(terrain_id)
	_ground = terrain.color.darkened(0.15) if terrain != null else Color(0.4, 0.5, 0.3)
	_ground_art = PlaceholderArt.ground_art(Game.content, terrain_id)
	_ground_variants = PlaceholderArt.terrain_variants(terrain_id)
	_ground_key = hash([terrain_id, DictRead.get_array(field, "objects").size()])
	_patches = _make_patches(_ground, terrain_id.hash()) if _ground_art == null and _ground_variants.is_empty() else null
	_objects.clear()
	for object_data: Dictionary in DictRead.get_dict_array(field, "objects"):
		var hp: int = DictRead.get_int(object_data, "hp", 1)
		_objects[DictRead.get_int(object_data, "oid")] = {"def": DictRead.get_string(object_data, "def"),
			"cell": Vector2(DictRead.get_float(object_data, "x"), DictRead.get_float(object_data, "y")),
			"hp": hp, "max_hp": maxi(hp, 1), "destroyed": false}


## Ground without art: patches of lighter and darker [param ground], one pixel per square, drawn smoothly.
## Only for looks; the patches come from [param pattern] (the terrain), not the game's random numbers.
func _make_patches(ground: Color, pattern: int) -> CanvasTexture:
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.seed = pattern
	noise.frequency = 0.12
	var image: Image = Image.create(_field_size.x, _field_size.y, false, Image.FORMAT_RGBA8)
	for y: int in _field_size.y:
		for x: int in _field_size.x:
			var shade: float = noise.get_noise_2d(x, y)
			image.set_pixel(x, y, ground.lightened(shade * 0.18) if shade > 0.0 else ground.darkened(-shade * 0.22))
	var patches: CanvasTexture = CanvasTexture.new()
	patches.diffuse_texture = ImageTexture.create_from_image(image)
	patches.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	return patches


func _process(delta: float) -> void:
	if not visible:
		return
	var pan: Vector2 = Vector2(
		float(Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT)) - float(Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT)),
		float(Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP)) - float(Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN)))
	if pan != Vector2.ZERO:
		_origin += pan * KEY_PAN_SPEED * delta
		_clamp_view()
		queue_redraw()
	if not _fresh.is_empty() and _fresh_time < FRESH_SECONDS:
		_fresh_time += delta
		queue_redraw()
	if _phase == "done":
		return
	if not is_inf(_timer):
		_clock += delta * _speed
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
	elif key.pressed and key.physical_keycode == KEY_SPACE and not _muster:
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


## [param unit] attacks this beat: it shows its attack pose, or plays its attack animation from now on.
func _strike(unit: Dictionary) -> void:
	if not DictRead.get_bool(unit, "striking"):
		unit["struck_at"] = _clock
	unit["striking"] = true


## Replay time when the blow of [param unit] (striking this beat) lands: at once for a still pose, at the
## release frame of an attack animation.
func _lands_at(unit: Dictionary) -> float:
	var def: UnitDef = Game.content.get_unit(DictRead.get_string(unit, "def"))
	var animation: AttackAnimation = AttackAnimation.of(def.id) if def != null and not _frozen else null
	return DictRead.get_float(unit, "struck_at", _clock) + (AttackAnimation.RELEASE_AT if animation != null else 0.0)


static func _effect_color(effect: String) -> Color:
	var color: Color = EFFECT_MARKS[effect][1] if EFFECT_MARKS.has(effect) else Color.WHITE
	return color


## Applies one round's strikes, effects, breaks and flights, and shows them as flashes. Kinds it does not know
## are skipped.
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
				_strike(actor)
				var hit: bool = DictRead.get_bool(action, "hit")
				var damage: int = DictRead.get_int(action, "damage")
				if hit:
					target["hp"] = DictRead.get_int(target, "hp") - damage
				if DictRead.get_bool(action, "killed"):
					target["dead"] = true
					# It falls when the blow lands (an attack animation's release frame).
					target["falls_at"] = _lands_at(actor)
				actor["hp"] = DictRead.get_int(actor, "hp") + DictRead.get_int(action, "drained")
				_turn_toward(actor, target["to"])
				var shown: String = ("-%d" % damage) if hit else "miss"
				if DictRead.get_bool(action, "crit"):
					shown += "!"
				if DictRead.get_bool(action, "spell") and damage == 0:
					shown = ""
				_flashes.append({"from": actor["to"], "to": target["to"], "text": shown, "after": _lands_at(actor),
					"color": ATTACK_FLASH if DictRead.get_int(actor, "side") == Battle.ATTACKER else DEFEND_FLASH})
			"cast":
				var caster: Dictionary = _unit(DictRead.get_int(action, "actor"))
				var aim: Dictionary = _unit(DictRead.get_int(action, "target"))
				if caster.is_empty() or aim.is_empty():
					continue
				_strike(caster)
				_turn_toward(caster, aim["to"])
				# The spell's name over the caster, and a line to where it lands.
				_flashes.append({"from": aim["to"], "to": caster["to"], "text": DictRead.get_string(action, "spell"),
					"color": SPELL_FLASH, "after": _lands_at(caster)})
			"heal":
				var healed: Dictionary = _unit(DictRead.get_int(action, "unit"))
				if healed.is_empty():
					continue
				healed["hp"] = DictRead.get_int(healed, "hp") + DictRead.get_int(action, "amount")
				_flashes.append({"from": healed["to"], "to": healed["to"], "text": "+%d" % DictRead.get_int(action, "amount"),
					"color": Color(0.5, 1.0, 0.5)})
			"fatigue":
				var tired: Dictionary = _unit(DictRead.get_int(action, "unit"))
				if not tired.is_empty():
					_flashes.append({"from": tired["to"], "to": tired["to"], "text": "%s rests" % DictRead.get_string(action, "spell"),
						"color": Color(0.75, 0.7, 0.85)})
			"tick":
				var hurt: Dictionary = _unit(DictRead.get_int(action, "unit"))
				if hurt.is_empty():
					continue
				hurt["hp"] = DictRead.get_int(hurt, "hp") - DictRead.get_int(action, "damage")
				if DictRead.get_bool(action, "killed"):
					hurt["dead"] = true
				_flashes.append({"from": hurt["to"], "to": hurt["to"], "text": "-%d" % DictRead.get_int(action, "damage"),
					"color": _effect_color(DictRead.get_string(action, "effect"))})
			"effect", "resist", "recover":
				var marked: Dictionary = _unit(DictRead.get_int(action, "unit"))
				if marked.is_empty():
					continue
				var effect: String = DictRead.get_string(action, "effect")
				var effects: Dictionary = marked["effects"]
				if DictRead.get_string(action, "kind") == "effect":
					effects[effect] = true
					_flashes.append({"from": marked["to"], "to": marked["to"], "text": effect, "color": _effect_color(effect)})
				elif DictRead.get_string(action, "kind") == "recover":
					effects.erase(effect)
				else:
					_flashes.append({"from": marked["to"], "to": marked["to"], "text": "resists", "color": Color(0.85, 0.85, 0.85)})
			"break":
				var breaker: Dictionary = _unit(DictRead.get_int(action, "actor"))
				var object_id: int = DictRead.get_int(action, "object")
				if breaker.is_empty() or not _objects.has(object_id):
					continue
				var object: Dictionary = _objects[object_id]
				object["hp"] = DictRead.get_int(object, "hp") - DictRead.get_int(action, "damage")
				object["destroyed"] = DictRead.get_bool(action, "destroyed")
				_strike(breaker)
				_turn_toward(breaker, object["cell"])
				_flashes.append({"from": breaker["to"], "to": object["cell"], "text": "-%d" % DictRead.get_int(action, "damage"),
					"color": Color(0.85, 0.75, 0.6), "after": _lands_at(breaker)})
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
	_muster = false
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
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.06, 0.06, 0.07))
	var field_rect: Rect2 = Rect2(_origin, Vector2(_field_size) * _cell)
	_draw_ground(field_rect)
	for x: int in range(0, _field_size.x + 1):
		draw_line(_origin + Vector2(x * _cell, 0), _origin + Vector2(x * _cell, field_rect.size.y), GRID_LINE)
	for y: int in range(0, _field_size.y + 1):
		draw_line(_origin + Vector2(0, y * _cell), _origin + Vector2(field_rect.size.x, y * _cell), GRID_LINE)
	for object_id: int in _objects:
		_draw_object(_objects[object_id])
	if not Input.is_physical_key_pressed(KEY_TAB):
		_draw_units_and_strikes()
	# Strips for the title, the result and the buttons, over the field.
	draw_rect(Rect2(0, 0, size.x, BAR_HEIGHT), Color(0, 0, 0, 0.6))
	draw_rect(Rect2(0, size.y - BAR_HEIGHT, size.x, BAR_HEIGHT), Color(0, 0, 0, 0.6))
	if _round > 0:
		draw_string(ThemeDB.fallback_font, Vector2(size.x - 156, 30), "Round %d" % _round, HORIZONTAL_ALIGNMENT_RIGHT, 140, 17,
			Color(1, 1, 1, 0.8))


func _draw_ground(field_rect: Rect2) -> void:
	if not _ground_variants.is_empty():
		var block: float = 2.0 * _cell
		var columns: int = ceili(field_rect.size.x / block)
		var above: PackedInt32Array = PackedInt32Array()
		above.resize(columns)
		above.fill(-1)
		for y: int in ceili(field_rect.size.y / block):
			var left: int = -1
			for x: int in columns:
				var choice: int = PlaceholderArt.pick_variant(_ground_variants.size(), [_ground_key, x, y], left, above[x])
				var spot: Rect2 = Rect2(field_rect.position + Vector2(x, y) * block, Vector2(block, block))
				# A block at the field's edge shows only its part inside the field.
				var shown: Rect2 = spot.intersection(field_rect)
				var art: CanvasTexture = _ground_variants[choice]
				var pixels: Vector2 = art.get_size() / block
				draw_texture_rect_region(art, shown, Rect2((shown.position - spot.position) * pixels, shown.size * pixels))
				left = choice
				above[x] = choice
	elif _ground_art != null:
		# The terrain's art, tiled: each tile covers 2 x 2 squares (a sheet of variants repeats as a whole).
		var tile_scale: float = 2.0 * _cell / maxf(PlaceholderArt.terrain_tile(_ground_art), 1.0)
		draw_set_transform(field_rect.position, 0.0, Vector2(tile_scale, tile_scale))
		draw_texture_rect(_ground_art, Rect2(Vector2.ZERO, field_rect.size / tile_scale), true)
		draw_set_transform(Vector2.ZERO)
	elif _patches != null:
		draw_texture_rect(_patches, field_rect, false)
	else:
		draw_rect(field_rect, _ground)


func _draw_units_and_strikes() -> void:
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
		if DictRead.get_float(flash, "after") > _clock:
			continue
		var from_cell: Vector2 = flash["from"]
		var to_cell: Vector2 = flash["to"]
		var from: Vector2 = _screen(from_cell)
		var to: Vector2 = _screen(to_cell)
		var color: Color = flash["color"]
		draw_line(from, to, Color(color, 0.8), 2.0, true)
		var font_size: int = clampi(int(_cell * 0.5), 11, 20)
		# Centred over the square, as wide as the text needs (a long spell name is not cut).
		var text: String = str(flash["text"])
		var width: float = maxf(_cell * 2.0, ThemeDB.fallback_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x + 8.0)
		var at: Vector2 = to + Vector2(-width * 0.5, -_cell * 0.15)
		draw_string_outline(ThemeDB.fallback_font, at, text, HORIZONTAL_ALIGNMENT_CENTER, width, font_size, 4, Color(0, 0, 0, 0.85))
		draw_string(ThemeDB.fallback_font, at, text, HORIZONTAL_ALIGNMENT_CENTER, width, font_size, color)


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
	if DictRead.get_bool(unit, "fled") or (DictRead.get_bool(unit, "dead") and _clock >= DictRead.get_float(unit, "falls_at")):
		return
	var from: Vector2 = unit["from"]
	var to: Vector2 = unit["to"]
	var pos: Vector2 = _screen(from.lerp(to, progress))
	# A large being's card covers its size x size block; [param pos] is the centre of that block.
	var side: float = PlaceholderArt.battle_card(_cell, DictRead.get_int(unit, "size", 1))
	var card: Rect2 = Rect2(pos - Vector2(side, side) * 0.5, Vector2(side, side))
	var alpha: float = 0.45 if DictRead.get_bool(unit, "routed") else 1.0
	# In the troop view the card shows whose a unit is: solid for the chosen army, faint for your other
	# commanders' troops, fainter for troops without a commander. The unit itself stays as it is.
	var card_alpha: float = alpha
	if _muster:
		var army_id: int = DictRead.get_int(unit, "army")
		if _loose_armies.has(army_id):
			card_alpha = 0.3
		elif _dim_armies.has(army_id):
			card_alpha = 0.5
	draw_rect(card, Color(color.darkened(0.35), card_alpha))
	var def: UnitDef = Game.content.get_unit(DictRead.get_string(unit, "def"))
	var art: CanvasTexture = PlaceholderArt.smooth_texture("units", def.id) if def != null else null
	var pose: CanvasTexture = PlaceholderArt.attack_texture(def.id) if def != null and DictRead.get_bool(unit, "striking") else null
	var spill: float = 0.0
	var frame: Rect2 = Rect2()
	# An attack animation plays from the strike on, into the next beat; a still pose shows while striking.
	var animation: AttackAnimation = AttackAnimation.of(def.id) if def != null and art != null and not _frozen else null
	if animation != null and unit.has("struck_at"):
		var shown: int = animation.frame_at(_clock - DictRead.get_float(unit, "struck_at"))
		if shown >= 0:
			art = animation.texture
			frame = animation.region(shown)
			spill = PlaceholderArt.ATTACK_SPILL
	elif pose != null and art != null:
		art = pose
		spill = PlaceholderArt.ATTACK_SPILL
	var hp_bar: float = PlaceholderArt.hp_bar_width(card.size.x)
	if art != null:
		# The sprite stands right of the health bar, mirrored when facing left.
		var room: Rect2 = Rect2(card.position + Vector2(hp_bar, 0), card.size - Vector2(hp_bar, 0))
		PlaceholderArt.draw_in_card(self, art, room, DictRead.get_int(unit, "face", 1), 1.0, Color(1, 1, 1, alpha), spill, frame)
	elif def != null and _cell >= 10.0:
		draw_string(ThemeDB.fallback_font, card.position + Vector2(0, card.size.y * 0.72), def.symbol, HORIZONTAL_ALIGNMENT_CENTER,
			card.size.x, int(card.size.y * 0.55), Color(0, 0, 0, 0.7 * alpha))
	# A bevelled frame in the owner's colour, brighter while the unit strikes.
	var light: Color = Color(color.lightened(0.6 if DictRead.get_bool(unit, "striking") else 0.3), card_alpha)
	var dark: Color = Color(color.darkened(0.7), card_alpha)
	draw_line(card.position, Vector2(card.end.x, card.position.y), light, 1.5)
	draw_line(card.position, Vector2(card.position.x, card.end.y), light, 1.5)
	draw_line(Vector2(card.position.x, card.end.y), card.end, dark, 1.5)
	draw_line(Vector2(card.end.x, card.position.y), card.end, dark, 1.5)
	# Health: a red bar down the left edge, emptying from the top.
	var share: float = clampf(DictRead.get_float(unit, "hp") / maxf(DictRead.get_float(unit, "max_hp", 1.0), 1.0), 0.0, 1.0)
	var bar: Rect2 = Rect2(card.position + Vector2(1.5, 2), Vector2(hp_bar - 1.5, card.size.y - 4))
	draw_rect(bar, Color(0.05, 0.02, 0.02, 0.8 * alpha))
	var filled: float = maxf(bar.size.y * share, 0.0)
	draw_rect(Rect2(bar.position + Vector2(0, bar.size.y - filled), Vector2(bar.size.x, filled)), Color(0.85, 0.12, 0.1, alpha))
	_draw_effect_marks(unit, card)
	if _muster:
		var unit_id: int = DictRead.get_int(unit, "id")
		if _fresh.has(unit_id) and _fresh_time < FRESH_SECONDS:
			# A summoned unit appears: a dark shape that brightens, with a fading glow around it.
			var shown: float = clampf(_fresh_time / FRESH_SECONDS, 0.0, 1.0)
			draw_rect(card, Color(0, 0, 0, 0.9 * (1.0 - shown)))
			draw_rect(card.grow(2.0 + 4.0 * shown), Color(1.0, 0.9, 0.55, 0.8 * (1.0 - shown)), false, 2.0)


## Lasting effects as small lettered dots along the bottom of the card (strike numbers show at the top).
func _draw_effect_marks(unit: Dictionary, card: Rect2) -> void:
	var effects: Dictionary = DictRead.get_dict(unit, "effects")
	if effects.is_empty() or _cell < 14.0:
		return
	var radius: float = clampf(_cell * 0.14, 3.5, 8.0)
	var at: Vector2 = Vector2(card.end.x - radius - 1.0, card.end.y - radius - 1.0)
	for effect: String in BattleEffects.KINDS:
		if not effects.has(effect) or not EFFECT_MARKS.has(effect):
			continue
		var mark: Array = EFFECT_MARKS[effect]
		var color: Color = mark[1]
		draw_circle(at, radius + 1.0, Color(0, 0, 0, 0.8))
		draw_circle(at, radius, color)
		var font_size: int = maxi(roundi(radius * 1.5), 7)
		draw_string(ThemeDB.fallback_font, at + Vector2(-radius, font_size * 0.35), str(mark[0]), HORIZONTAL_ALIGNMENT_CENTER,
			radius * 2.0, font_size, Color(0, 0, 0, 0.9))
		at.x -= radius * 2.0 + 2.0
		if at.x < card.position.x + radius:
			break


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


func _label(font_size: int) -> Label:
	var label: Label = Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	add_child(label)
	return label


func _button(text: String, action: Callable) -> Button:
	var button: Button = Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	if action.is_valid():
		button.pressed.connect(action)
	add_child(button)
	return button
