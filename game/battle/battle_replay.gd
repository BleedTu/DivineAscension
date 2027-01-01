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
## Space skips, Esc closes, holding Tab hides the units to show the ground, F3 shows the frame rate (as on the map).
## Queued battles play one after another.
##
## Big battles: zoomed out below [constant FAR_CELL] px a square, each unit is a block in its army's colour
## (darker as it is hurt) with its sprite small on it, drawn in batches; closer, only the units on screen are
## drawn. Each army has its own shade of its owner's colour. Switches in the top bar ([BattleTopBar], kept between battles):
## banners with each army's commander over it (B), the numbers over strikes (N: all, only the big ones (kills,
## critical hits, spells), none) and an overview map of the whole field in the bottom left corner (M, shown
## when the field is bigger than the screen; click or drag on it to look there). Zoomed out, blows in melee
## draw no line, only shots and spells do. The ground, grid and obstacles are drawn on their own layer, only
## when the view changes. A banner shows the commander's name and how many of the army's troops are still on
## the field; clicking a commander or its banner lights up its army (click again, or elsewhere, to stop). Banners are see-through, not to
## hide the fight, but for the one under the mouse and that of a chosen army or commander. The
## middle of the top bar shows your troops against the enemy's, each side in its colour, its share of the bar
## as large as its share of the troops on the field. A strike that misses shows a small shield.
## Pause (P) stops the replay where it is; Restart (R) plays the battle again from the start; F plays it three times as fast.
##
## It also shows an army's troops ([method show_troops]): your armies on a tile lined up on its battlefield as
## they would deploy, nothing moving. The units of the chosen army are lit, the others darkened. [PlacementLayer]
## above it takes the clicks on them.

## A unit was right-clicked, to see its stats: its id, army, kind and hit points as shown. [param secret]: it is not the player's and
## wears something, which its traits here do not tell ([Onlook]).
signal unit_inspected(unit_id: int, army_id: int, def_id: String, hp: int, traits: PackedStringArray, level: int, secret: bool)
## The last queued battle was closed.
signal finished
## Esc while units are chosen in the troop view: nobody is chosen any more.
signal choice_dropped

## Trait looks ([method _trait_looks]).
const LOOK_FLYING: int = 1
const LOOK_ETHEREAL: int = 2
const MOVE_SECONDS: float = 0.3
## A round in which a ship sails to another takes as long as this.
const SAIL_SECONDS: float = 1.8
const FIGHT_SECONDS: float = 0.5
## How long a unit's flare burns ([constant TraitDef.FLARES]), and its colours from the outside in.
const FLARE_SECONDS: float = 0.45
const FLARE_COLORS: Array[Color] = [Color(1.0, 0.3, 0.08), Color(1.0, 0.6, 0.12), Color(1.0, 0.92, 0.55)]
## A shot with a picture of its own ([EffectArt]) flies this long, and longer for each square of the way, but not beyond the last.
const FLIGHT_SECONDS: float = 0.12
const FLIGHT_PER_SQUARE: float = 0.02
const FLIGHT_MOST: float = 0.35
## By the end of a skipped battle every blow has landed: so far the clock moves on.
const SKIP_SECONDS: float = 10.0
## Height of the bar at the top ([BattleTopBar]).
const BAR_HEIGHT: float = BattleTopBar.HEIGHT
## Grid lines between squares.
const GRID_LINE: Color = Color(0, 0, 0, 0.45)
## Square size when a battle opens, and the zoom limits, in pixels.
const START_CELL: float = 36.0
const MIN_CELL: float = 10.0
## The smallest square a huge field may shrink to, to fit the screen.
const MIN_FIT_CELL: float = 3.0
## Below this many px a square, units are drawn as coloured blocks with their sprite small on them.
const FAR_CELL: float = 18.0
## The overview map's largest size, in pixels.
const OVERVIEW_SIZE: Vector2 = Vector2(240, 180)
## What the numbers switch shows: every strike's number, only big ones, none.
const NUMBERS_ALL: int = 0
const NUMBERS_BIG: int = 1
const NUMBERS_OFF: int = 2
const NUMBERS_NAMES: PackedStringArray = ["all", "big", "off"]
## How much lighter the army lit up by clicking its commander is drawn.
const PICKED_LIGHT: float = 0.28
const MAX_CELL: float = 90.0
const KEY_PAN_SPEED: float = 700.0
const ATTACK_FLASH: Color = Color(1, 0.85, 0.3)
const DEFEND_FLASH: Color = Color(0.5, 0.8, 1)
const SPELL_FLASH: Color = Color(0.95, 0.6, 1.0)
const THORNS_FLASH: Color = Color(0.45, 0.95, 0.8)
## The bars of experience levels on a unit's card.
const LEVEL_GOLD: Color = Color(0.95, 0.78, 0.3)
## The mark each lasting effect shows on a unit's card: a letter on a coloured dot (placeholder icons).
const EFFECT_MARKS: Dictionary[String, Array] = {
	"burning": ["B", Color(1.0, 0.45, 0.1)], "poisoned": ["P", Color(0.45, 0.8, 0.25)],
	"chilled": ["C", Color(0.55, 0.85, 1.0)], "weakened": ["W", Color(0.6, 0.5, 0.7)],
	"stunned": ["S", Color(1.0, 0.9, 0.3)], "asleep": ["Z", Color(0.6, 0.6, 1.0)],
	"held": ["H", Color(0.75, 0.6, 0.45)], "afraid": ["F", Color(0.85, 0.85, 0.85)],
	"blessed": ["+", Color(1.0, 0.95, 0.6)], "shielded": ["A", Color(0.7, 0.75, 0.8)],
	"hasted": [">", Color(0.5, 1.0, 0.8)], "blinded": ["?", Color(0.45, 0.4, 0.6)], "drowning": ["~", Color(0.45, 0.8, 1.0)],
	"disheartened": ["v", Color(0.65, 0.65, 0.85)], "maddened": ["!", Color(0.85, 0.4, 1.0)]}

var _queue: Array[Dictionary] = []
## The battle being shown (a [method Battle.Report.to_dict] plus pos and attacker).
var _battle: Dictionary = {}
## Per unit id: def, side, hp, max_hp, from, to (Vector2 squares), face (1 right, -1 left), striking, dead,
## routed, fled.
var _units: Dictionary[int, Dictionary] = {}
## Per object id: def, cell (Vector2), hp, max_hp, destroyed.
var _objects: Dictionary[int, Dictionary] = {}
## The column of the wall (-1: none), and its pieces by row: defenders who shoot stand on it right behind a piece.
var _wall_x: int = -1
var _wall_at: Dictionary[int, int] = {}
## The room of a tower, whose people all stand above the others; no area for none.
var _tower: Rect2i = Rect2i()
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
## Pictures flying and bursting: {art, from, to (squares), begins, flight (seconds; 0: it bursts in place)}. They outlast the beat.
var _effects: Array[Dictionary] = []
## Units that flare up ([constant TraitDef.FLARES]): {at (square), size (squares), begins}.
var _flares: Array[Dictionary] = []
## Dark clouds on the field ([Battle.Murk]): {"at": middle, "size", "from": time, "until": last round}.
var _murks: Array[Dictionary] = []
## What long casts will do when they land ([method _when]): {"at": replay time, "act": Callable}.
var _pending: Array[Dictionary] = []
## Replay time this fight beat began, and until when long casts in it need it to go on.
var _fight_began: float = 0.0
var _casts_until: float = 0.0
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
var top_bar: BattleTopBar
## Room at the bottom of the screen taken by the bar under your troops ([ArmyBar]); none in a battle.
var bottom: float = 0.0:
	set(value):
		bottom = value
		if _fps != null:
			_fps.offset_bottom = -bottom - 6.0
			_fps.offset_top = -bottom - 26.0
var _fps: FpsLabel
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
## The switches in the top bar, kept between battles.
static var _show_banners: bool = true
static var _numbers: int = NUMBERS_ALL
static var _show_overview: bool = true
var _paused: bool = false
## The army lit up by clicking its commander or banner (-1: none).
var _picked_army: int = -1
## The banners drawn last frame and their armies, to click on.
var _banner_rects: Array[Rect2] = []
var _banner_rect_armies: PackedInt32Array = PackedInt32Array()
## The army whose banner the mouse is on (-1: none), and the units chosen in the troop view ([PlacementLayer]).
var _banner_under: int = -1
var chosen: Dictionary[int, bool] = {}
## How solid a banner and its text are while nobody asks for them.
const BANNER_FAINT: float = 0.3
const BANNER_TEXT_FAINT: float = 0.7
## The side shown as yours in the top bar: a human player's side, else the attacker.
var _your_side: int = Battle.ATTACKER
## Troops of each side still on the field this frame.
var _side_counts: PackedInt32Array = PackedInt32Array([0, 0])
var _snap_side: PackedInt32Array = PackedInt32Array()
## Where drawing goes: this control, or the ground layer behind it.
var _pen: CanvasItem
## The ground, grid and obstacles (and the dark around the field), drawn behind the units, only when needed.
var _ground_layer: Control
## What stands on the ground, over the water so that it stays easy to see.
var _object_layer: Control
## The water over the ground, beneath the sea.
var _water: BattleWater
var _in_water: bool = false
## Each army's colour, and its commander (unit id) for the banners.
var _army_colors: Dictionary[int, Color] = {}
var _army_leaders: Dictionary[int, int] = {}
## The overview map's picture (one pixel a square) and what it was made from.
var _overview: ImageTexture
var _overview_image: Image
var _overview_stale: bool = true
var _overview_drag: bool = false
## Once a beat, what drawing each frame needs of every unit still on the field, in packed arrays (index = slot):
## its id, where it moves from and to, its footprint, block colour, sprite alpha, facing, when it falls (INF
## while it stands), its kind of unit (an index into [member _snap_kinds]) and its banner (-1 for none).
var _snap_dirty: bool = true
var _snap_units: PackedInt32Array = PackedInt32Array()
var _snap_from: PackedVector2Array = PackedVector2Array()
var _snap_to: PackedVector2Array = PackedVector2Array()
var _snap_size: PackedInt32Array = PackedInt32Array()
var _snap_block: PackedColorArray = PackedColorArray()
var _snap_alpha: PackedFloat32Array = PackedFloat32Array()
var _snap_face: PackedInt32Array = PackedInt32Array()
var _snap_falls: PackedFloat32Array = PackedFloat32Array()
var _snap_kind: PackedInt32Array = PackedInt32Array()
var _snap_banner: PackedInt32Array = PackedInt32Array()
## For the cards close up: its army's colour, how solid it is itself, its share of health, and the
## colours of its card and of the light and dark edges of its frame.
## The squares with something that stings, and its picture ([method _draw_belt]).
var _belt: Array[Vector2] = []
var _belt_art: Texture2D = null
## A battle at sea ([Decks]): the ships by their unit's id (from and to: their top-left square; way: the squares they sail by), the planks
## between them, the last column of the shore (-1: none) and what it is, and how long this round's moves take.
var _ships: Dictionary[int, Dictionary] = {}
var _planks: Array[Rect2] = []
var _shore: int = -1
var _shore_art: Array[CanvasTexture] = []
var _shore_ground: Texture2D = null
var _shore_color: Color = Color.WHITE
var _move_time: float = MOVE_SECONDS
var _snap_color: PackedColorArray = PackedColorArray()
var _snap_solid: PackedFloat32Array = PackedFloat32Array()
## The ship that carries it away this round ([method _set_sail]); 0 for none.
var _snap_ship: PackedInt32Array = PackedInt32Array()
var _snap_share: PackedFloat32Array = PackedFloat32Array()
var _snap_back: PackedColorArray = PackedColorArray()
var _snap_light: PackedColorArray = PackedColorArray()
var _snap_dark: PackedColorArray = PackedColorArray()
## Slots sorted by kind (smallest beings first), so each kind's sprites go to the screen together.
var _snap_by_kind: PackedInt32Array = PackedInt32Array()
## The kinds of unit (def ids) and their sprites; the armies that have a banner.
var _snap_kinds: PackedStringArray = PackedStringArray()
var _kind_art: Array[CanvasTexture] = []
var _banner_armies: PackedInt32Array = PackedInt32Array()
## Each frame: the slots on screen and their centres; the middle of each banner's army.
var _seen: PackedInt32Array = PackedInt32Array()
var _centres: PackedVector2Array = PackedVector2Array()
var _banner_sums: PackedVector2Array = PackedVector2Array()
var _banner_counts: PackedInt32Array = PackedInt32Array()
## Each kind's sprite placed on a block at the current zoom: the part of the picture shown (from the feet) and
## where it is in the picture.
var _parts_cell: float = -1.0
var _kind_part: Array[Rect2] = []
var _kind_source: Array[Rect2] = []
## Close up: each kind's standing sprite placed in its card (see [method _standing_part]).
var _standing: Dictionary[String, Array] = {}


func _ready() -> void:
	# _layout() gives it the screen's size, now and whenever that changes.
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	_pen = self
	_ground_layer = Control.new()
	_ground_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ground_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ground_layer.show_behind_parent = true
	_ground_layer.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	_ground_layer.draw.connect(_draw_ground_layer)
	add_child(_ground_layer)
	_water = BattleWater.new()
	add_child(_water.below)
	_object_layer = Control.new()
	_object_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_object_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_object_layer.show_behind_parent = true
	_object_layer.draw.connect(_draw_object_layer)
	add_child(_object_layer)
	add_child(_water.above)
	_fps = FpsLabel.add_to(self, 6.0)
	top_bar = BattleTopBar.new()
	add_child(top_bar)
	top_bar.pause_pressed.connect(_toggle_pause)
	top_bar.speed_pressed.connect(_toggle_speed)
	top_bar.restart_pressed.connect(_restart)
	top_bar.skip_pressed.connect(_skip)
	top_bar.banners_pressed.connect(_toggle_banners)
	top_bar.numbers_pressed.connect(_cycle_numbers)
	top_bar.overview_pressed.connect(_toggle_overview)
	top_bar.close_pressed.connect(_close)
	_name_switches()
	get_viewport().size_changed.connect(_layout)
	_layout()


## Covers the whole screen and fits the bar and the field to it.
func _layout() -> void:
	position = Vector2.ZERO
	size = get_viewport_rect().size
	top_bar.fit(size.x)
	_clamp_view()
	queue_redraw()


## The part of the screen the field is seen in: between the bars.
func open_view() -> Rect2:
	return Rect2(0.0, BAR_HEIGHT, size.x, size.y - BAR_HEIGHT - bottom)


## Opens the view on a new field: [constant START_CELL] squares (smaller if the whole field would fit at less),
## centred on the units. Your troops are shown from top to bottom when their squares are not too small for it.
func _reset_view() -> void:
	_cell = clampf(maxf(START_CELL, _fit_cell()), _min_cell(), MAX_CELL)
	var tall: float = open_view().size.y / _field_size.y
	if _muster and tall >= FAR_CELL:
		_cell = minf(_cell, tall)
	var lo: Vector2 = Vector2(INF, INF)
	var hi: Vector2 = Vector2(-INF, -INF)
	for unit_id: int in _units:
		var at: Vector2 = _units[unit_id]["to"]
		lo = lo.min(at)
		hi = hi.max(at)
	var focus: Vector2 = (lo + hi) * 0.5 + Vector2(0.5, 0.5) if not _units.is_empty() else Vector2(_field_size) * 0.5
	_origin = open_view().get_center() - focus * _cell
	_clamp_view()


## Keeps the field on screen: a field bigger than the room between the bars always fills it; a smaller one is centred in it at
## every zoom, so zooming never shifts it sideways.
func _clamp_view() -> void:
	var seen: Rect2 = open_view()
	var field: Vector2 = Vector2(_field_size) * _cell
	for axis: int in 2:
		var room: float = seen.size[axis] - field[axis]
		if room >= 0.0:
			_origin[axis] = seen.position[axis] + room * 0.5
		else:
			_origin[axis] = clampf(_origin[axis], seen.position[axis] + room, seen.position[axis])
	if _ground_layer != null:
		_redraw_ground()


## Zooms by [param factor] keeping the point under [param anchor] (screen) still.
func _zoom_at(anchor: Vector2, factor: float) -> void:
	var before: Vector2 = (anchor - _origin) / _cell
	_cell = clampf(_cell * factor, _min_cell(), MAX_CELL)
	_origin = anchor - before * _cell
	_clamp_view()
	queue_redraw()


## Units in the battle shown (for the benchmark).
func unit_count() -> int:
	return _units.size()


## Looks at the middle of the field at [param cell] px a square (0: the whole field).
func look_at_middle(cell: float) -> void:
	_cell = clampf(cell if cell > 0.0 else _fit_cell(), _min_cell(), MAX_CELL)
	_origin = open_view().get_center() - Vector2(_field_size) * 0.5 * _cell
	_clamp_view()
	queue_redraw()


## The square size at which the whole field fits between the bars.
func _fit_cell() -> float:
	var seen: Rect2 = open_view()
	return minf(seen.size.x / _field_size.x, seen.size.y / _field_size.y)


## How far one can zoom out: [constant MIN_CELL], or less when that is needed to see the whole field.
func _min_cell() -> float:
	return clampf(_fit_cell(), MIN_FIT_CELL, MIN_CELL)


## Sets the switches in the top bar: banners, numbers ("all", "big" or "off") and the overview map.
func set_switches(banners: bool, numbers: String, overview: bool) -> void:
	_show_banners = banners
	_numbers = maxi(NUMBERS_NAMES.find(numbers), 0)
	_show_overview = overview
	_name_switches()


func _toggle_banners() -> void:
	_show_banners = not _show_banners
	_name_switches()


func _cycle_numbers() -> void:
	_numbers = (_numbers + 1) % NUMBERS_NAMES.size()
	_name_switches()


func _toggle_pause() -> void:
	_paused = not _paused
	_show_play()


func _toggle_speed() -> void:
	set_speed(3.0 if _speed == 1.0 else 1.0)


func _show_play() -> void:
	top_bar.show_play(_paused, _speed, _phase == "done", not _queue.is_empty())


## Plays the battle shown again from its first round, keeping the view.
func _restart() -> void:
	if _muster or _battle.is_empty():
		return
	_begin(true)


func _toggle_overview() -> void:
	_show_overview = not _show_overview
	_name_switches()


func _name_switches() -> void:
	top_bar.banners.lit = _show_banners
	top_bar.overview.lit = _show_overview
	top_bar.show_numbers(_numbers)
	queue_redraw()


## Queues a battle event's data to be shown.
func show_battle(battle: Dictionary) -> void:
	_queue.append(battle)
	if not visible:
		_start_next()


## Sets how fast replays play (1 = normal); the speed button then toggles between x1 and x3 again.
func set_speed(speed: float) -> void:
	_speed = maxf(speed, 0.1)
	_show_play()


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
	_effects.clear()
	_flares.clear()
	_clock += SKIP_SECONDS
	_round = stop
	if stop <= _rounds.size():
		_start_moves(stop)
		_settle_moves()
	if cell > 0.0:
		_cell = clampf(cell, _min_cell(), MAX_CELL)
	var focus: Dictionary = _unit(focus_unit) if focus_unit != 0 else {}
	if not focus.is_empty():
		var at: Vector2 = focus["to"]
		_origin = open_view().get_center() - (at + Vector2(0.5, 0.5)) * _cell
	_clamp_view()
	# After the view is set: a long cast is given time only where it can be seen.
	if stop <= _rounds.size():
		_fight(stop)
	_clock += maxf(animation_time, 0.0)
	_land_blows()
	_phase = "fight"
	_timer = INF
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
## A battle queued meanwhile plays after this is closed. Not [param with_bar]: there is no bar under them, they are not yours.
func show_troops(muster: Dictionary, lit_army: int, dim_armies: Array[int] = [],
		fresh: Array[int] = [], loose_armies: Array[int] = [], with_bar: bool = true) -> void:
	_loose_armies = loose_armies.duplicate()
	var refresh: bool = _muster and visible
	_fresh = fresh.duplicate()
	_fresh_time = 0.0
	_battle = muster
	_muster = true
	bottom = ArmyBar.HEIGHT if with_bar else 0.0
	_lit_army = lit_army
	_dim_armies = dim_armies.duplicate()
	_load_field(DictRead.get_dict(muster, "field"), refresh)
	_load_units()
	if not refresh:
		_reset_view()
	_rounds.clear()
	_round = 0
	_phase = "done"
	_flashes.clear()
	_pending.clear()
	_picked_army = -1
	_show_play()
	visible = true
	queue_redraw()


## Closes the troops shown.
func stop_showing() -> void:
	if is_showing_troops():
		_close()


func is_showing_troops() -> bool:
	return visible and _muster


func _gui_input(event: InputEvent) -> void:
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if motion != null and _overview_drag:
		_look_from_overview(motion.position)
		accept_event()
		return
	if motion != null and _dragging:
		_origin += motion.relative
		_clamp_view()
		queue_redraw()
		accept_event()
		return
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click == null:
		return
	if click.button_index == MOUSE_BUTTON_LEFT and (_overview_drag or (click.pressed and _overview_shown()
			and _overview_rect().has_point(click.position))):
		_overview_drag = click.pressed
		if click.pressed:
			_look_from_overview(click.position)
		accept_event()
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
			var secret: bool = seen.has("lent") and not _is_yours(seen)
			var lent: PackedStringArray = DictRead.get_string_array(seen, "lent") if secret else PackedStringArray()
			var known: PackedStringArray = PackedStringArray()
			for trait_id: String in DictRead.get_string_array(seen, "traits"):
				if not lent.has(trait_id):
					known.append(trait_id)
			unit_inspected.emit(looked, DictRead.get_int(seen, "army"), DictRead.get_string(seen, "def"), DictRead.get_int(seen, "hp"),
				known, DictRead.get_int(seen, "level"), secret)
			accept_event()
		return
	if click.button_index == MOUSE_BUTTON_LEFT and not _muster:
		_pick_at(click.position)
		accept_event()
		return


## Whether [param unit] fights for the current player.
func _is_yours(unit: Dictionary) -> bool:
	var owners: Array = DictRead.get_array(_battle, "owners")
	var side: int = DictRead.get_int(unit, "side")
	return Game.core != null and side >= 0 and side < owners.size() and roundi(DictRead.to_float(owners[side], -1.0)) == Game.core.state.current().id


## The units shown, by id (for the placement layer): def, size, side, army, and "to", the middle of its block in
## squares.
func shown_units() -> Dictionary[int, Dictionary]:
	return _units


## The field shown ([method Battlefield.to_dict]).
func shown_field() -> Dictionary:
	return DictRead.get_dict(_battle, "field")


## The unit drawn at [param point] on screen, or 0.
func unit_at(point: Vector2) -> int:
	return _unit_at(point)


## Whether [param point] on screen lies on the overview map.
func on_overview(point: Vector2) -> bool:
	return _overview_shown() and _overview_rect().has_point(point)


## The square under [param point] on screen.
func square_at(point: Vector2) -> Vector2i:
	return Vector2i(((point - _origin) / _cell).floor())


## The screen rectangle of [param squares] squares from [param cell] (its top-left).
func screen_rect(cell: Vector2i, squares: Vector2i) -> Rect2:
	return Rect2(_origin + Vector2(cell) * _cell, Vector2(squares) * _cell)


## The screen point of [param cell] (in squares, as a unit's "to"): the middle of that square.
func screen_of(cell: Vector2) -> Vector2:
	return _screen(cell)


## The army whose banner is drawn at [param point] on screen (-1: none).
func army_at_banner(point: Vector2) -> int:
	return _banner_at(point) if _show_banners else -1


## Lights up army [param army_id] (-1: none), as clicking its commander does.
func pick_army(army_id: int) -> void:
	_picked_army = army_id
	_snap_dirty = true
	queue_redraw()


## Lights up the army whose banner or commander is at [param point]; the same army again, or anything else,
## puts the light out.
func _pick_at(point: Vector2) -> void:
	var army_id: int = -1
	for index: int in range(_banner_rects.size() - 1, -1, -1):
		if _banner_rects[index].grow(2.0).has_point(point):
			army_id = _banner_rect_armies[index]
			break
	if army_id < 0:
		var clicked: int = _unit_at(point)
		if clicked != 0:
			var def: UnitDef = Game.content.get_unit(DictRead.get_string(_units[clicked], "def"))
			if def != null and def.commander:
				army_id = DictRead.get_int(_units[clicked], "army")
	_picked_army = -1 if army_id == _picked_army else army_id
	_snap_dirty = true
	queue_redraw()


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
	_picked_army = -1
	_begin(false)


## Starts showing [member _battle] from its first round; [param keep_view] keeps the camera where it is.
func _begin(keep_view: bool) -> void:
	_muster = false
	bottom = 0.0
	_paused = false
	_load_field(DictRead.get_dict(_battle, "field"), keep_view)
	_load_units()
	if not keep_view:
		_reset_view()
	_your_side = _human_side()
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
	_effects.clear()
	_flares.clear()
	_murks.clear()
	_pending.clear()
	var owners: Array = DictRead.get_array(_battle, "owners")
	top_bar.for_battle(PackedStringArray([_side_name(owners, _your_side), _side_name(owners, 1 - _your_side)]),
		[_side_color(owners, _your_side), _side_color(owners, 1 - _your_side)] as Array[Color])
	top_bar.show_round(0, Game.content.max_rounds)
	_show_play()
	var ambusher: int = DictRead.get_int(DictRead.get_dict(_battle, "field"), "ambusher", -1)
	var dread: Array = DictRead.get_array(DictRead.get_dict(_battle, "field"), "dread")
	var shaken: int = roundi(DictRead.to_float(dread[_your_side])) if dread.size() == 2 else 0
	top_bar.say(Lang.t("Ambush! %s strikes first.") % _side_name(owners, ambusher) if ambusher >= 0
		else (Lang.t("Hideous enemies: %d morale less for whoever has to look at them.") % shaken if shaken > 0 else ""))
	visible = true
	queue_redraw()


## The side of a human player in the battle shown, else the attacker.
func _human_side() -> int:
	var owners: Array = DictRead.get_array(_battle, "owners")
	if Game.core == null:
		return Battle.ATTACKER
	for side: int in mini(owners.size(), 2):
		var owner_id: int = roundi(DictRead.to_float(owners[side], -1.0))
		if owner_id >= 0 and owner_id < Game.core.state.players.size() and not Game.core.state.players[owner_id].is_ai:
			return side
	return Battle.ATTACKER


func _load_units() -> void:
	_snap_dirty = true
	_units.clear()
	for unit_data: Dictionary in DictRead.get_dict_array(_battle, "units"):
		_units[DictRead.get_int(unit_data, "uid")] = _card_of(unit_data)
	# At sea not every attacker stands left of the enemy.
	var ground: Battlefield = Battlefield.frame_of(DictRead.get_dict(_battle, "field"))
	if ground.among_ships():
		for unit: Dictionary in _units.values():
			var middle: Vector2 = unit["from"]
			unit["face"] = ground.decks.face_at(middle, DictRead.get_int(unit, "side"))
	_color_armies()


## What the replay knows of the unit [param unit_data] ([member Battle.Report.units]).
func _card_of(unit_data: Dictionary) -> Dictionary:
	# Positions are kept as the centre of the unit's block, so large beings move and are hit at their middle.
	var footprint: int = maxi(DictRead.get_int(unit_data, "size", 1), 1)
	var start: Vector2 = Vector2(DictRead.get_float(unit_data, "x"), DictRead.get_float(unit_data, "y")) \
		+ Vector2.ONE * (footprint - 1) * 0.5
	var card: Dictionary = {"def": DictRead.get_string(unit_data, "def"), "size": footprint,
		"side": DictRead.get_int(unit_data, "side"), "hp": DictRead.get_int(unit_data, "hp"),
		"max_hp": DictRead.get_int(unit_data, "max_hp", 1), "from": start, "to": start,
		"face": 1 if DictRead.get_int(unit_data, "side") == Battle.ATTACKER else -1, "striking": false,
		"dead": false, "routed": false, "fled": false, "army": DictRead.get_int(unit_data, "army"),
		"id": DictRead.get_int(unit_data, "uid"), "effects": {}, "traits": DictRead.get_string_array(unit_data, "traits"),
		"level": DictRead.get_int(unit_data, "level")}
	if unit_data.has("lent"):
		card["lent"] = unit_data["lent"]
	return card


## Gives each army its own shade of its owner's colour (the first army of a side the colour itself) and finds
## its commander for the banner: the one who leads it, where that is known, else its highest-ranked commander ([member
## UnitDef.command_rank]).
func _color_armies() -> void:
	_army_colors.clear()
	_army_leaders.clear()
	var owners: Array = DictRead.get_array(_battle, "owners")
	var leaders: Dictionary[int, bool] = {}
	for value: Variant in DictRead.get_array(_battle, "leaders"):
		leaders[roundi(DictRead.to_float(value))] = true
	var armies_of: Array[PackedInt32Array] = [PackedInt32Array(), PackedInt32Array()]
	var side_of: Dictionary[int, int] = {}
	for unit_id: int in _units:
		var unit: Dictionary = _units[unit_id]
		var army_id: int = DictRead.get_int(unit, "army")
		var side: int = clampi(DictRead.get_int(unit, "side"), 0, 1)
		if not side_of.has(army_id):
			side_of[army_id] = side
			armies_of[side].append(army_id)
		var def: UnitDef = Game.content.get_unit(DictRead.get_string(unit, "def"))
		if def == null or not def.commander:
			continue
		if not _army_leaders.has(army_id) or leaders.has(unit_id):
			_army_leaders[army_id] = unit_id
			continue
		if leaders.has(_army_leaders[army_id]):
			continue
		var holder: UnitDef = Game.content.get_unit(DictRead.get_string(_units[_army_leaders[army_id]], "def"))
		var held: int = holder.command_rank if holder != null else 0
		if def.command_rank > held:
			_army_leaders[army_id] = unit_id
	# Troops looked at may belong to several owners on one side.
	var owner_of: Dictionary[int, int] = {}
	var named: Dictionary = DictRead.get_dict(_battle, "army_owners")
	for army_id: int in named:
		owner_of[army_id] = roundi(DictRead.to_float(named[army_id], -1.0))
	const SHADES: Array[float] = [0.0, 0.35, -0.35, 0.6, -0.55]
	for side: int in 2:
		var ids: PackedInt32Array = armies_of[side]
		ids.sort()
		var owner_value: float = DictRead.to_float(owners[side], -1.0) if side < owners.size() else -1.0
		var side_owner: int = roundi(owner_value)
		for index: int in ids.size():
			var shade: float = SHADES[index % SHADES.size()]
			var base: Color = MapView.owner_color(owner_of[ids[index]] if owner_of.has(ids[index]) else side_owner)
			_army_colors[ids[index]] = base.lightened(shade) if shade >= 0.0 else base.darkened(-shade)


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
	_in_water = terrain != null and terrain.underwater
	_water.show_over(Game.content, terrain_id)
	_ground_variants = PlaceholderArt.terrain_variants(terrain_id)
	_ground_key = hash([terrain_id, DictRead.get_array(field, "objects").size()])
	_patches = _make_patches(_ground, terrain_id.hash()) if _ground_art == null and _ground_variants.is_empty() else null
	var stinging: Dictionary = DictRead.get_dict(field, "belt")
	_belt_art = PlaceholderArt.picture("battle", DictRead.get_string(stinging, "object")) if not stinging.is_empty() else null
	_belt.clear()
	for pair: Variant in DictRead.get_array(stinging, "cells"):
		_belt.append(DictRead.to_vector2(pair))
	_load_ships(DictRead.get_dict(field, "decks"))
	_objects.clear()
	_wall_x = DictRead.get_int(field, "wall_x", -1)
	_wall_at.clear()
	_tower = Battlefield.frame_of(field).tower
	for object_data: Dictionary in DictRead.get_dict_array(field, "objects"):
		var hp: int = DictRead.get_int(object_data, "hp", 1)
		_objects[DictRead.get_int(object_data, "oid")] = {"def": DictRead.get_string(object_data, "def"),
			"cell": Vector2(DictRead.get_float(object_data, "x"), DictRead.get_float(object_data, "y")),
			"hp": hp, "max_hp": maxi(hp, 1), "destroyed": false, "open": false}
		var wall: BattleObjectDef = Game.content.get_battle_object(DictRead.get_string(object_data, "def"))
		if wall != null and wall.wall and wall.height > 0 and _wall_x >= 0:
			_wall_at[DictRead.get_int(object_data, "y")] = DictRead.get_int(object_data, "oid")


func _load_ships(decks: Dictionary) -> void:
	_ships.clear()
	_move_time = MOVE_SECONDS
	_shore = DictRead.get_int(decks, "shore", -1)
	var shore_terrain: String = DictRead.get_string(decks, "shore_terrain")
	_shore_art = PlaceholderArt.terrain_variants(shore_terrain) if _shore >= 0 else ([] as Array[CanvasTexture])
	_shore_ground = PlaceholderArt.ground_art(Game.content, shore_terrain) if _shore >= 0 else null
	var land: TerrainDef = Game.content.get_terrain(shore_terrain)
	_shore_color = land.color if land != null else Color(0.6, 0.55, 0.4)
	for told: Dictionary in DictRead.get_dict_array(decks, "ships"):
		var at: Vector2 = Vector2(DictRead.get_float(told, "x"), DictRead.get_float(told, "y"))
		_ships[DictRead.get_int(told, "id")] = {"at": at, "way": PackedVector2Array([at]), "side": DictRead.get_int(told, "side"),
			"hp": DictRead.get_int(told, "hp"), "max_hp": DictRead.get_int(told, "max_hp", 1), "sunk": false}
	_lay_planks(DictRead.get_array(decks, "planks"))


func _lay_planks(told: Array) -> void:
	_planks.clear()
	for value: Variant in told:
		var plank: Array = value if value is Array else []
		if plank.size() == 4:
			_planks.append(Rect2(DictRead.to_float(plank[0]), DictRead.to_float(plank[1]), DictRead.to_float(plank[2]), DictRead.to_float(plank[3])))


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
	if visible and _show_banners:
		var under: int = _banner_at(get_local_mouse_position())
		if under != _banner_under:
			_banner_under = under
			queue_redraw()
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
	if _phase == "done" or _paused:
		return
	if not is_inf(_timer):
		_clock += delta * _speed
		_land_blows()
	_timer -= delta * _speed
	if _timer <= 0.0:
		_next_beat()
	if _move_time != MOVE_SECONDS:
		_object_layer.queue_redraw()
	queue_redraw()


## Moves on: from a round's movement to its fighting, or from fighting to the next round's movement.
func _next_beat() -> void:
	_settle_moves()
	_end_strikes()
	if _phase == "move":
		_fight(_round)
		_phase = "fight"
		_timer = maxf(FIGHT_SECONDS, _casts_until - _clock)
	elif _round < _rounds.size():
		_round += 1
		if _round == 3:
			top_bar.say("")
		_start_moves(_round)
		_phase = "move"
		_timer = _move_time
	else:
		_show_result()


## Esc with the mouse on an icon: the engine would only close the icon's explanation, so it goes on to the screen here.
func _input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if visible and key != null and key.pressed and key.physical_keycode == KEY_ESCAPE and IconButton.is_explaining():
		get_viewport().set_input_as_handled()
		if _muster and not chosen.is_empty():
			choice_dropped.emit()
		else:
			_close()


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
	elif key.pressed and not key.echo and key.physical_keycode == KEY_B:
		_toggle_banners()
	elif key.pressed and not key.echo and key.physical_keycode == KEY_N:
		_cycle_numbers()
	elif key.pressed and not key.echo and key.physical_keycode == KEY_M:
		_toggle_overview()
	elif key.pressed and not key.echo and key.physical_keycode == KEY_F1:
		top_bar.toggle_help()
	elif key.pressed and not key.echo and key.physical_keycode == KEY_P and not _muster and _phase != "done":
		_toggle_pause()
	elif key.pressed and not key.echo and key.physical_keycode == KEY_R and not _muster:
		_restart()
	elif key.pressed and not key.echo and key.physical_keycode == KEY_F and not _muster:
		_toggle_speed()
	elif key.pressed and not key.echo and key.physical_keycode == KEY_F3:
		FpsLabel.toggle()
	get_viewport().set_input_as_handled()


func _start_moves(round_number: int) -> void:
	_snap_dirty = true
	for action: Dictionary in _rounds[round_number - 1]:
		if DictRead.get_string(action, "kind") == "sail":
			_set_sail(action)
		elif DictRead.get_string(action, "kind") == "planks" and DictRead.get_bool(action, "early"):
			_lay_planks(DictRead.get_array(action, "planks"))
			_redraw_ground()
		elif DictRead.get_string(action, "kind") in ["move", "climb"]:
			var unit: Dictionary = _unit(DictRead.get_int(action, "unit"))
			if not unit.is_empty():
				unit["to"] = Vector2(DictRead.get_float(action, "x"), DictRead.get_float(action, "y")) \
					+ Vector2.ONE * (DictRead.get_int(unit, "size", 1) - 1) * 0.5
				_turn_toward(unit, unit["to"])
				if DictRead.get_string(action, "kind") == "climb":
					unit["wet"] = false


## A ship sails to another with everybody on it: out beyond the others, along, and in again.
func _set_sail(action: Dictionary) -> void:
	var id: int = DictRead.get_int(action, "ship")
	if not _ships.has(id):
		return
	var ship: Dictionary = _ships[id]
	var from: Vector2 = ship["at"]
	var to: Vector2 = Vector2(DictRead.get_float(action, "x"), DictRead.get_float(action, "y"))
	var out: float = from.x
	for other: int in _ships:
		var there: Vector2 = _ships[other]["at"]
		if not DictRead.get_bool(_ships[other], "sunk"):
			out = minf(out, there.x - Decks.WIDE - 1.0) if to.x + from.x < _field_size.x - Decks.WIDE else maxf(out, there.x + Decks.WIDE + 1.0)
	out = clampf(out, 0.0, float(_field_size.x - Decks.WIDE))
	ship["way"] = PackedVector2Array([from, Vector2(out, from.y), Vector2(out, to.y), to]) if from.y != to.y else PackedVector2Array([from, to])
	ship["at"] = to
	_move_time = SAIL_SECONDS
	for value: Variant in DictRead.get_array(action, "units"):
		var unit: Dictionary = _unit(roundi(DictRead.to_float(value)))
		if not unit.is_empty():
			var here: Vector2 = unit["to"]
			unit["to"] = here + to - from
			unit["ship"] = id


## Where a ship is on its way, [param progress] (0 to 1) of this round's moves gone.
static func _on_way(way: PackedVector2Array, progress: float) -> Vector2:
	var long: float = 0.0
	for index: int in range(1, way.size()):
		long += way[index].distance_to(way[index - 1])
	var gone: float = long * smoothstep(0.0, 1.0, progress)
	for index: int in range(1, way.size()):
		var part: float = way[index].distance_to(way[index - 1])
		if gone <= part and part > 0.0:
			return way[index - 1].lerp(way[index], gone / part)
		gone -= part
	return way[way.size() - 1]


## Turns [param unit] to face the square [param toward] (a Vector2), if it lies to one side.
func _turn_toward(unit: Dictionary, toward: Variant) -> void:
	var cell: Vector2 = toward
	var here: Vector2 = unit["from"]
	if absf(cell.x - here.x) > 0.01:
		unit["face"] = 1 if cell.x > here.x else -1


## Clears the flashes and attack poses of the beat just shown.
func _end_strikes() -> void:
	_land_blows(true)
	_snap_dirty = true
	_flashes.clear()
	for unit_id: int in _units:
		_units[unit_id]["striking"] = false


func _settle_moves() -> void:
	_snap_dirty = true
	for unit_id: int in _units:
		var unit: Dictionary = _units[unit_id]
		unit["from"] = unit["to"]
		unit.erase("ship")
	for id: int in _ships:
		_ships[id]["way"] = PackedVector2Array([_ships[id]["at"]])
	if _move_time != MOVE_SECONDS:
		_move_time = MOVE_SECONDS
		_redraw_ground()


## [param unit] attacks this beat: it shows its attack pose, or plays its attack animation from now on.
func _strike(unit: Dictionary, casting: bool = false) -> void:
	if not DictRead.get_bool(unit, "striking"):
		unit["struck_at"] = _clock
		unit["casting"] = casting
		unit.erase("shot_lands")
		unit["slowly"] = _has_time(unit)
		if unit["slowly"]:
			# The end of the cast may run on while the units move.
			_casts_until = maxf(_casts_until, _clock + AttackAnimation.of(DictRead.get_string(unit, "def"), casting).length(true) - MOVE_SECONDS)
	unit["striking"] = true


## Whether the fight waits for the attack of [param unit]: a long cast ([method AttackAnimation.is_long]) that can be
## seen, on screen and close enough to show it.
func _has_time(unit: Dictionary) -> bool:
	if _frozen or _cell < FAR_CELL:
		return false
	var animation: AttackAnimation = AttackAnimation.of(DictRead.get_string(unit, "def"), DictRead.get_bool(unit, "casting"))
	var at: Vector2 = unit["to"]
	return animation != null and animation.is_long() and Rect2(Vector2.ZERO, get_viewport_rect().size).has_point(_screen(at))


## Whether [param unit] still shows its blow: a quick one does not stay in its pose while a long cast goes on.
func _in_strike(unit: Dictionary) -> bool:
	return DictRead.get_bool(unit, "striking") and (DictRead.get_bool(unit, "slowly")
		or _clock - DictRead.get_float(unit, "struck_at") <= FIGHT_SECONDS)


## Does [param act] when a blow lands at replay time [param at]: at once for a quick one, later for a long cast.
func _when(at: float, act: Callable) -> void:
	if at - _clock <= AttackAnimation.RELEASE_AT:
		act.call()
	else:
		_pending.append({"at": at, "act": act})


## Does what the long casts that have landed by now do; with [param all], those still to land too.
func _land_blows(all: bool = false) -> void:
	if _pending.is_empty():
		return
	var waiting: Array[Dictionary] = []
	for blow: Dictionary in _pending:
		if all or DictRead.get_float(blow, "at") <= _clock:
			var act: Callable = blow["act"]
			act.call()
			_snap_dirty = true
		else:
			waiting.append(blow)
	_pending = waiting


## Replay time when the blow of [param unit] (striking this beat) lands: at once for a still pose, at the
## release frame of an attack animation.
func _lands_at(unit: Dictionary) -> float:
	var def: UnitDef = Game.content.get_unit(DictRead.get_string(unit, "def"))
	var animation: AttackAnimation = AttackAnimation.of(def.id, DictRead.get_bool(unit, "casting")) if def != null and not _frozen else null
	return DictRead.get_float(unit, "struck_at", _clock) + (animation.lands_after(DictRead.get_bool(unit, "slowly")) if animation != null else 0.0)


## When the strike [param action] of [param actor] on [param target] lands: a shot with a picture flies there first, from the moment the
## attack lets it go ([member _effects]).
func _send(action: Dictionary, actor: Dictionary, target: Dictionary) -> float:
	var leaves: float = _lands_at(actor)
	if _frozen:
		return leaves
	if DictRead.get_bool(action, "area") and actor.has("shot_lands"):
		# Around the one it was aimed at: struck when the shot bursts there.
		return DictRead.get_float(actor, "shot_lands")
	var lands: float = leaves
	var shot: EffectArt = EffectArt.of(DictRead.get_string(action, "shot"))
	var from: Vector2 = actor["to"]
	var to: Vector2 = target["to"]
	if shot != null:
		if shot.from != Vector2.ZERO:
			var wide: float = DictRead.get_int(actor, "size", 1)
			from += Vector2(shot.from.x * wide * (1.0 if to.x >= from.x else -1.0), shot.from.y * wide)
		if shot.beam:
			# A ray is there at once, and stays for a moment.
			_effects.append({"art": shot, "from": from, "to": to, "begins": leaves, "flight": shot.length})
			actor["shot_lands"] = lands
			return lands
		var flight: float = minf(FLIGHT_SECONDS + FLIGHT_PER_SQUARE * from.distance_to(to), FLIGHT_MOST)
		lands += flight
		actor["shot_lands"] = lands
		_effects.append({"art": shot, "from": from, "to": to, "begins": leaves, "flight": flight})
	var splash: EffectArt = EffectArt.of(DictRead.get_string(action, "splash")) if DictRead.get_bool(action, "hit") else null
	if splash != null:
		_effects.append({"art": splash, "from": to, "to": to, "begins": lands, "flight": 0.0})
	return lands


static func _effect_color(effect: String) -> Color:
	var color: Color = EFFECT_MARKS[effect][1] if EFFECT_MARKS.has(effect) else Color.WHITE
	return color


## Applies one round's strikes, effects, breaks and flights, and shows them as flashes. Kinds it does not know
## are skipped.
func _fight(round_number: int) -> void:
	_land_blows(true)
	_snap_dirty = true
	_fight_began = _clock
	_casts_until = 0.0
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
				var lands: float = _send(action, actor, target)
				# What the blow does besides follows it in the report.
				target["hit_at"] = lands
				if hit:
					_when(lands, func() -> void: target["hp"] = DictRead.get_int(target, "hp") - damage)
				if DictRead.get_bool(action, "killed"):
					target["dead"] = true
					# It falls when the blow lands (an attack animation's release frame).
					target["falls_at"] = lands
				var drained: int = DictRead.get_int(action, "drained")
				if drained != 0:
					_when(lands, func() -> void: actor["hp"] = DictRead.get_int(actor, "hp") + drained)
				_turn_toward(actor, target["to"])
				var shown: String = ("-%d" % damage) if hit else ""
				if DictRead.get_bool(action, "through"):
					shown = Lang.t("through")
				if DictRead.get_bool(action, "crit"):
					shown += "!"
				if DictRead.get_bool(action, "spell") and damage == 0:
					shown = ""
				var missed: bool = not hit and shown.is_empty() and not DictRead.get_bool(action, "spell")
				_flashes.append({"from": actor["to"], "to": target["to"], "text": shown, "miss": missed, "after": lands,
					"color": ATTACK_FLASH if DictRead.get_int(actor, "side") == Battle.ATTACKER else DEFEND_FLASH,
					"melee": not DictRead.get_bool(action, "ranged") and not DictRead.get_bool(action, "spell"),
					"seen": actor.has("shot_lands"),
					"big": DictRead.get_bool(action, "killed") or DictRead.get_bool(action, "crit") or DictRead.get_bool(action, "spell")})
			"cast":
				var caster: Dictionary = _unit(DictRead.get_int(action, "actor"))
				var aim: Dictionary = _unit(DictRead.get_int(action, "target"))
				if caster.is_empty() or aim.is_empty():
					continue
				_strike(caster, true)
				_turn_toward(caster, aim["to"])
				# The spell's name over the caster, and a line to where it lands.
				_flashes.append({"from": aim["to"], "to": caster["to"], "text": DictRead.get_string(action, "spell"),
					"color": SPELL_FLASH, "after": _lands_at(caster), "big": true, "seen": action.has("shot") and not _frozen})
			"hatch":
				var mother: Dictionary = _unit(DictRead.get_int(action, "actor"))
				var young: Dictionary = _card_of(DictRead.get_dict(action, "unit"))
				young["hatched"] = true
				if not mother.is_empty():
					young["born_at"] = _lands_at(mother)
					# Drawn from then on.
					_when(_lands_at(mother), func() -> void: _snap_dirty = true)
				_units[DictRead.get_int(young, "id")] = young
			"alarm":
				var caller: Dictionary = _unit(DictRead.get_int(action, "unit"))
				if not caller.is_empty():
					_flashes.append({"from": caller["to"], "to": caller["to"], "text": Lang.t("Alarm!"), "color": Color(1.0, 0.75, 0.3)})
			"join":
				var turned: Dictionary = _unit(DictRead.get_int(action, "unit"))
				if not turned.is_empty():
					turned["side"] = 1 - DictRead.get_int(turned, "side")
					turned["army"] = DictRead.get_int(action, "army")
					turned["face"] = -DictRead.get_int(turned, "face", 1)
					_snap_dirty = true
					_flashes.append({"from": turned["to"], "to": turned["to"], "text": Lang.t("knows him"), "color": Color(0.55, 0.95, 0.8)})
			"turn":
				var lost: Dictionary = _unit(DictRead.get_int(action, "unit"))
				if not lost.is_empty():
					lost["side"] = 1 - DictRead.get_int(lost, "side")
					lost["army"] = DictRead.get_int(action, "army")
					lost["face"] = -DictRead.get_int(lost, "face", 1)
					_when(_lands_at(lost), func() -> void:
						lost["def"] = DictRead.get_string(action, "def")
						lost["hp"] = DictRead.get_int(action, "hp")
						lost["max_hp"] = DictRead.get_int(action, "max_hp", 1)
						_snap_dirty = true)
					var over: Vector2 = lost["to"] + Vector2(0.0, -0.4)
					_flashes.append({"from": over, "to": over, "text": Lang.t("Lost to the deep"), "color": Color(0.55, 0.95, 0.8)})
			"mimic":
				var changed: Dictionary = _unit(DictRead.get_int(action, "unit"))
				if not changed.is_empty():
					var shape: String = DictRead.get_string(action, "def")
					_when(_lands_at(changed), func() -> void: changed["def"] = shape)
			"throw", "splash":
				var flung: Dictionary = _unit(DictRead.get_int(action, "unit"))
				if flung.is_empty():
					continue
				var footing: Vector2 = Vector2(DictRead.get_float(action, "x"), DictRead.get_float(action, "y")) \
					+ Vector2.ONE * (DictRead.get_int(flung, "size", 1) - 1) * 0.5
				var splash: bool = DictRead.get_string(action, "kind") == "splash"
				var hit_at: float = DictRead.get_float(flung, "hit_at")
				_when(hit_at, func() -> void:
					flung["from"] = footing
					flung["to"] = footing
					flung["wet"] = splash or DictRead.get_bool(flung, "wet")
					_snap_dirty = true)
				if splash:
					_flashes.append({"from": footing, "to": footing, "text": Lang.t("overboard"), "color": _effect_color("drowning"), "after": hit_at})
			"planks":
				if not DictRead.get_bool(action, "early"):
					_lay_planks(DictRead.get_array(action, "planks"))
					_redraw_ground()
			"taken", "hull", "sink":
				var ship_id: int = DictRead.get_int(action, "ship")
				if not _ships.has(ship_id):
					continue
				var ship: Dictionary = _ships[ship_id]
				var lies: Vector2 = ship["at"]
				var helm: Vector2 = lies + Vector2(Decks.HELM)
				match DictRead.get_string(action, "kind"):
					"taken":
						ship["side"] = DictRead.get_int(action, "side")
						_flashes.append({"from": helm, "to": helm, "text": Lang.t("ship taken"), "color": Color(1.0, 0.85, 0.45), "big": true})
					"hull":
						ship["hp"] = DictRead.get_int(ship, "hp") - DictRead.get_int(action, "damage")
						_flashes.append({"from": helm, "to": helm, "text": "-%d" % DictRead.get_int(action, "damage"), "color": Color(0.85, 0.65, 0.4)})
					"sink":
						ship["sunk"] = true
						_flashes.append({"from": helm, "to": helm, "text": Lang.t("the ship sinks"), "color": _effect_color("drowning"), "big": true})
				_redraw_ground()
			"murk":
				_murks.append({"at": Vector2(DictRead.get_float(action, "x"), DictRead.get_float(action, "y")), "size": DictRead.get_int(action, "size"),
					"from": _clock, "until": round_number + DictRead.get_int(action, "rounds") - 1})
			"flare":
				var alight: Dictionary = _unit(DictRead.get_int(action, "unit"))
				if not alight.is_empty():
					_flares.append({"at": alight["to"], "size": DictRead.get_int(alight, "size", 1), "begins": _clock})
			"thorns":
				var stung: Dictionary = _unit(DictRead.get_int(action, "unit"))
				var shell: Dictionary = _unit(DictRead.get_int(action, "actor"))
				if stung.is_empty() or shell.is_empty():
					continue
				var back: int = DictRead.get_int(action, "damage")
				var thrown: float = DictRead.get_float(shell, "hit_at")
				_when(thrown, func() -> void: stung["hp"] = DictRead.get_int(stung, "hp") - back)
				if DictRead.get_bool(action, "killed"):
					stung["dead"] = true
					stung["falls_at"] = thrown
				_flashes.append({"from": shell["to"], "to": stung["to"], "text": "-%d" % back, "color": THORNS_FLASH, "after": thrown, "melee": true,
					"big": DictRead.get_bool(action, "killed")})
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
					_flashes.append({"from": tired["to"], "to": tired["to"], "text": Lang.t("%s rests") % DictRead.get_string(action, "spell"),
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
				var after: float = DictRead.get_float(marked, "hit_at")
				if DictRead.get_string(action, "kind") == "effect":
					_when(after, func() -> void: effects[effect] = true)
					_flashes.append({"from": marked["to"], "to": marked["to"], "text": effect, "color": _effect_color(effect), "after": after})
				elif DictRead.get_string(action, "kind") == "recover":
					_when(after, func() -> void: effects.erase(effect))
				else:
					_flashes.append({"from": marked["to"], "to": marked["to"], "text": "resists", "color": Color(0.85, 0.85, 0.85), "after": after})
			"break":
				var breaker: Dictionary = _unit(DictRead.get_int(action, "actor"))
				var object_id: int = DictRead.get_int(action, "object")
				if breaker.is_empty() or not _objects.has(object_id):
					continue
				var object: Dictionary = _objects[object_id]
				_strike(breaker)
				_when(_lands_at(breaker), func() -> void:
					object["hp"] = DictRead.get_int(object, "hp") - DictRead.get_int(action, "damage")
					object["destroyed"] = DictRead.get_bool(action, "destroyed")
					_redraw_ground())
				_turn_toward(breaker, object["cell"])
				_flashes.append({"from": breaker["to"], "to": object["cell"], "text": "-%d" % DictRead.get_int(action, "damage"),
					"color": Color(0.85, 0.75, 0.6), "after": _lands_at(breaker), "melee": true,
					"big": DictRead.get_bool(action, "destroyed")})
			"gate":
				for piece_id: Variant in DictRead.get_array(action, "objects"):
					var piece: int = roundi(DictRead.to_float(piece_id))
					if _objects.has(piece):
						_objects[piece]["open"] = DictRead.get_bool(action, "open")
				_redraw_ground()
			"abandon":
				for left_id: Variant in DictRead.get_array(action, "units"):
					var left: Dictionary = _unit(roundi(DictRead.to_float(left_id)))
					if not left.is_empty():
						_flashes.append({"from": left["to"], "to": left["to"], "text": Lang.t("left outside"), "color": Color(1.0, 0.75, 0.4)})
			"surrender":
				var yielding: Dictionary = _unit(DictRead.get_int(action, "unit"))
				if not yielding.is_empty():
					yielding["routed"] = true
					yielding["fled"] = true
					_flashes.append({"from": yielding["to"], "to": yielding["to"], "text": Lang.t("gives up"), "color": Color(1, 1, 1)})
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
	_effects.clear()
	_flares.clear()
	_clock += SKIP_SECONDS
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
		if DictRead.get_bool(unit, "dead") and not DictRead.get_bool(unit, "hatched"):
			losses[DictRead.get_int(unit, "side")] += 1
	top_bar.say("")
	top_bar.show_result(_side_name(owners, winner), _side_color(owners, winner), Vector2i(losses[_your_side], losses[1 - _your_side]))
	top_bar.show_round(_round, Game.content.max_rounds)
	_show_play()


func _unit(unit_id: int) -> Dictionary:
	return _units[unit_id] if _units.has(unit_id) else {}


## Screen position of the centre of square [param cell] (fractional while moving).
func _screen(cell: Vector2) -> Vector2:
	return _origin + (cell + Vector2(0.5, 0.5)) * _cell


func _draw() -> void:
	if not visible:
		return
	_pen = self
	if not Input.is_physical_key_pressed(KEY_TAB):
		_draw_units_and_strikes()
		if _show_banners:
			_draw_banners()
	if _overview_shown():
		_draw_overview()
	if not _muster and not _units.is_empty():
		top_bar.show_counts(_side_counts[_your_side], _side_counts[1 - _your_side])
		top_bar.show_round(_round, Game.content.max_rounds)


## The layer behind everything: the dark around the field, its ground and grid.
func _draw_ground_layer() -> void:
	if not visible:
		return
	_pen = _ground_layer
	_pen.draw_rect(Rect2(Vector2.ZERO, size), Color(0.06, 0.06, 0.07))
	var field_rect: Rect2 = Rect2(_origin, Vector2(_field_size) * _cell)
	_draw_ground(field_rect)
	if _cell >= 6.0:
		for x: int in range(0, _field_size.x + 1):
			_pen.draw_line(_origin + Vector2(x * _cell, 0), _origin + Vector2(x * _cell, field_rect.size.y), GRID_LINE)
		for y: int in range(0, _field_size.y + 1):
			_pen.draw_line(_origin + Vector2(0, y * _cell), _origin + Vector2(field_rect.size.x, y * _cell), GRID_LINE)
	_water.lay(size, _origin, _cell, _field_size)
	_pen = self


## The ground and what stands on it are drawn anew.
func _redraw_ground() -> void:
	_ground_layer.queue_redraw()
	_object_layer.queue_redraw()


## The layer between the ground and the units: walls and obstacles, each kind of picture drawn together, so they go to the screen in few
## batches.
func _draw_object_layer() -> void:
	if not visible:
		return
	_pen = _object_layer
	var ids: Array[int] = []
	ids.assign(_objects.keys())
	ids.sort_custom(func(a: int, b: int) -> bool:
		var def_a: String = DictRead.get_string(_objects[a], "def")
		var def_b: String = DictRead.get_string(_objects[b], "def")
		return def_a < def_b or (def_a == def_b and a < b))
	_draw_ships()
	_draw_belt()
	for object_id: int in ids:
		_draw_object(_objects[object_id])
	_draw_walk()
	_pen = self


## The shore, the ships and the planks between them, and the grid over them.
func _draw_ships() -> void:
	if _shore >= 0:
		_draw_shore()
	var deck_art: Texture2D = PlaceholderArt.picture("battle", "ship_deck")
	var plank_art: Texture2D = PlaceholderArt.picture("battle", "ship_plank")
	for id: int in _ships:
		var ship: Dictionary = _ships[id]
		if DictRead.get_bool(ship, "sunk"):
			continue
		var way: PackedVector2Array = ship["way"]
		var at: Vector2 = _on_way(way, _progress())
		var place: Rect2 = Rect2(_origin + at * _cell, Vector2(Decks.WIDE, Decks.LONG) * _cell)
		var share: float = clampf(DictRead.get_float(ship, "hp") / maxf(DictRead.get_float(ship, "max_hp", 1.0), 1.0), 0.0, 1.0)
		if deck_art != null:
			# Half a square of the picture around it is the rail.
			_pen.draw_texture_rect(deck_art, place.grow(_cell * 0.5), false, Color.WHITE.lerp(Color(0.45, 0.4, 0.38), 1.0 - share))
		if _cell >= 6.0 and way.size() == 1:
			for y: int in Decks.LONG:
				var inset: int = Decks.SHAPE[y]
				for x: int in range(inset, Decks.WIDE - inset):
					_pen.draw_rect(Rect2(place.position + Vector2(x, y) * _cell, Vector2(_cell, _cell)), Color(0, 0, 0, 0.16), false, 1.0)
		if share < 1.0:
			var bar: Rect2 = Rect2(place.position + Vector2(_cell * 2.0, place.size.y + _cell * 0.6), Vector2(place.size.x - _cell * 4.0, maxf(_cell * 0.3, 3.0)))
			_pen.draw_rect(bar.grow(1.0), Color(0, 0, 0, 0.8))
			_pen.draw_rect(Rect2(bar.position, Vector2(bar.size.x * share, bar.size.y)), Color(0.75, 0.55, 0.3))
		# Whose it is: a pennant at the bow.
		var owners: Array = DictRead.get_array(_battle, "owners")
		var bow: Vector2 = place.position + Vector2(place.size.x * 0.5, -_cell * 0.2)
		_pen.draw_colored_polygon(PackedVector2Array([bow, bow + Vector2(_cell * 1.5, -_cell * 0.45), bow + Vector2(0, -_cell * 0.9)]), _side_color(owners, DictRead.get_int(ship, "side")))
		_pen.draw_line(bow + Vector2(0, _cell * 0.4), bow + Vector2(0, -_cell), Color(0.15, 0.1, 0.07), maxf(_cell * 0.08, 1.5))
	for plank: Rect2 in _planks:
		var board: Rect2 = Rect2(_origin + (plank.position - Vector2(0.45, 0.0)) * _cell, (plank.size + Vector2(0.9, 0.0)) * _cell)
		if plank_art != null:
			_pen.draw_texture_rect(plank_art, board, false)
		else:
			_pen.draw_rect(board, Color(0.5, 0.35, 0.2))


func _draw_shore() -> void:
	var land: Rect2 = Rect2(_origin, Vector2(_shore + 1, _field_size.y) * _cell)
	if not _shore_art.is_empty():
		var block: float = 2.0 * _cell
		for y: int in ceili(land.size.y / block):
			for x: int in ceili(land.size.x / block):
				var art: CanvasTexture = _shore_art[PlaceholderArt.pick_variant(_shore_art.size(), [x, y, "shore"], -1, -1)]
				var spot: Rect2 = Rect2(land.position + Vector2(x, y) * block, Vector2(block, block))
				var shown: Rect2 = spot.intersection(land)
				_pen.draw_texture_rect_region(art, shown, Rect2(Vector2.ZERO, shown.size * art.get_size() / block))
	elif _shore_ground != null:
		var tile_scale: float = 2.0 * _cell / maxf(PlaceholderArt.terrain_tile(_shore_ground), 1.0)
		_pen.draw_set_transform(land.position, 0.0, Vector2(tile_scale, tile_scale))
		_pen.draw_texture_rect(_shore_ground, Rect2(Vector2.ZERO, land.size / tile_scale), true)
		_pen.draw_set_transform(Vector2.ZERO)
	else:
		_pen.draw_rect(land, _shore_color)
	# Surf along its edge.
	var surf: PackedVector2Array = PackedVector2Array()
	for step: int in _field_size.y * 2 + 1:
		surf.append(Vector2(land.end.x + sin(step * 1.7) * _cell * 0.14, land.position.y + step * 0.5 * _cell))
	_pen.draw_polyline(surf, Color(0.93, 0.86, 0.66), _cell * 0.5)
	_pen.draw_polyline(surf, Color(1, 1, 1, 0.55), maxf(_cell * 0.12, 1.5))
	if _cell >= 6.0:
		for y: int in _field_size.y + 1:
			_pen.draw_line(land.position + Vector2(0, y * _cell), Vector2(land.end.x, land.position.y + y * _cell), Color(0, 0, 0, 0.2))
		for x: int in _shore + 2:
			_pen.draw_line(land.position + Vector2(x * _cell, 0), Vector2(land.position.x + x * _cell, land.end.y), Color(0, 0, 0, 0.2))


## What stings before the defenders ([member Battlefield.belt]): every other one mirrored, a little larger than its square.
func _draw_belt() -> void:
	if _belt_art == null:
		return
	for cell: Vector2 in _belt:
		var square: Rect2 = Rect2(_origin + cell * _cell, Vector2(_cell, _cell)).grow(_cell * 0.12)
		if (int(cell.x) * 7 + int(cell.y) * 3) % 2 == 0:
			square = Rect2(square.position.x, square.position.y, -square.size.x, square.size.y)
		_pen.draw_texture_rect(_belt_art, square, false)


## The walk behind every piece of wall that stands, on which the defender's archers stand.
func _draw_walk() -> void:
	if _tower.has_area():
		var room: Rect2 = Rect2(_origin + Vector2(_tower.position) * _cell, Vector2(_tower.size) * _cell)
		_pen.draw_rect(room, Color(0.4, 0.38, 0.35, 0.6))
	for y: int in _wall_at:
		var piece: Dictionary = _objects[_wall_at[y]]
		if DictRead.get_bool(piece, "destroyed") or DictRead.get_bool(piece, "open"):
			continue
		var def: BattleObjectDef = Game.content.get_battle_object(DictRead.get_string(piece, "def"))
		var square: Rect2 = Rect2(_origin + Vector2(_wall_x + 1, y) * _cell, Vector2(_cell, _cell))
		_pen.draw_rect(square, Color(def.color.darkened(0.35), 0.55))
		_pen.draw_rect(Rect2(Vector2(square.end.x - _cell * 0.12, square.position.y), Vector2(_cell * 0.12, _cell)), Color(0, 0, 0, 0.35))


## Marks everyone who stands on the wall now: a small light point up in the corner of the card.
func _draw_raised() -> void:
	if (_wall_x < 0 and not _tower.has_area()) or _cell < 14.0:
		return
	for unit_id: int in _units:
		var unit: Dictionary = _units[unit_id]
		var at: Vector2 = unit["to"]
		if _tower.has_area():
			if _tower.has_point(Vector2i(at.round())) and not _gone(unit) and not DictRead.get_bool(unit, "dead"):
				_draw_point(at, DictRead.get_int(unit, "size", 1))
			continue
		if DictRead.get_int(unit, "side") != Battle.DEFENDER or roundi(at.x) != _wall_x + 1 or DictRead.get_int(unit, "size", 1) > 1 \
				or not _wall_at.has(roundi(at.y)) or _gone(unit) or DictRead.get_bool(unit, "dead"):
			continue
		var piece: Dictionary = _objects[_wall_at[roundi(at.y)]]
		var def: UnitDef = Game.content.get_unit(DictRead.get_string(unit, "def"))
		if DictRead.get_bool(piece, "destroyed") or DictRead.get_bool(piece, "open") or def == null or not def.shoots():
			continue
		_draw_point(at, 1)


## The light point up in the corner of the card of a unit [param footprint] squares wide with its middle on [param at].
func _draw_point(at: Vector2, footprint: int) -> void:
	var corner: Vector2 = _screen(at) + Vector2(_cell * 0.28, -_cell * 0.3) + Vector2(1, -1) * (footprint - 1) * 0.5 * _cell
	var half: float = clampf(_cell * 0.13, 3.0, 9.0)
	var point: PackedVector2Array = PackedVector2Array([corner + Vector2(-half, half * 0.8), corner + Vector2(0, -half), corner + Vector2(half, half * 0.8)])
	draw_colored_polygon(point, Color(1.0, 0.95, 0.7))
	draw_polyline(PackedVector2Array([point[0], point[1], point[2], point[0]]), Color(0.1, 0.07, 0.04), 1.5)


func _draw_ground(field_rect: Rect2) -> void:
	if not _ground_variants.is_empty():
		var block: float = 2.0 * _cell
		var columns: int = ceili(field_rect.size.x / block)
		var above: PackedInt32Array = PackedInt32Array()
		above.resize(columns)
		above.fill(-1)
		# Picked block by block, then drawn picture by picture.
		var spots: Array[Array] = []
		for _variant: CanvasTexture in _ground_variants:
			spots.append([])
		for y: int in ceili(field_rect.size.y / block):
			var left: int = -1
			for x: int in columns:
				var choice: int = PlaceholderArt.pick_variant(_ground_variants.size(), [_ground_key, x, y], left, above[x])
				spots[choice].append(Rect2(field_rect.position + Vector2(x, y) * block, Vector2(block, block)))
				left = choice
				above[x] = choice
		var view: Rect2 = Rect2(Vector2.ZERO, size)
		for choice: int in _ground_variants.size():
			var art: CanvasTexture = _ground_variants[choice]
			var pixels: Vector2 = art.get_size() / block
			for spot: Rect2 in spots[choice]:
				if not spot.intersects(view):
					continue
				# A block at the field's edge shows only its part inside the field.
				var shown: Rect2 = spot.intersection(field_rect)
				_pen.draw_texture_rect_region(art, shown, Rect2((shown.position - spot.position) * pixels, shown.size * pixels))
	elif _ground_art != null:
		# The terrain's art, tiled: each tile covers 2 x 2 squares (a sheet of variants repeats as a whole).
		var tile_scale: float = 2.0 * _cell / maxf(PlaceholderArt.terrain_tile(_ground_art), 1.0)
		_pen.draw_set_transform(field_rect.position, 0.0, Vector2(tile_scale, tile_scale))
		_pen.draw_texture_rect(_ground_art, Rect2(Vector2.ZERO, field_rect.size / tile_scale), true)
		_pen.draw_set_transform(Vector2.ZERO)
	elif _patches != null:
		_pen.draw_texture_rect(_patches, field_rect, false)
	else:
		_pen.draw_rect(field_rect, _ground)


func _draw_units_and_strikes() -> void:
	if _snap_dirty:
		_make_snapshot()
	var progress: float = _progress()
	var view: Rect2 = Rect2(Vector2.ZERO, size)
	var far: bool = _cell < FAR_CELL
	_place_units(progress, view.grow(_cell * 3.0))
	if far:
		_draw_blocks()
	else:
		_draw_cards(progress)
		if _phase != "move":
			_draw_raised()
		_draw_flares()
		_draw_murks()
		_draw_effects(view)
	_draw_flashes(far, view)


## Whether [param unit] is gone from the field (fled, or dead and fallen).
func _gone(unit: Dictionary) -> bool:
	return DictRead.get_bool(unit, "fled") or (DictRead.get_bool(unit, "dead") and _clock >= DictRead.get_float(unit, "falls_at"))


## How far this beat's moves have got, 0 to 1.
func _progress() -> float:
	return clampf(1.0 - _timer / _move_time, 0.0, 1.0) if _phase == "move" else 1.0


func _army_color(unit: Dictionary) -> Color:
	var army_id: int = DictRead.get_int(unit, "army")
	return _army_colors[army_id] if _army_colors.has(army_id) else MapView.NEUTRAL_COLOR


## How solid a unit's card is in the troop view: the chosen army's solid, your other commanders' troops faint,
## troops without a commander fainter. 1 in battle.
func _card_alpha(unit: Dictionary) -> float:
	if not _muster:
		return 1.0
	var army_id: int = DictRead.get_int(unit, "army")
	if _loose_armies.has(army_id):
		return 0.3
	return 0.5 if _dim_armies.has(army_id) else 1.0


## Collects the packed arrays drawing reads every frame (see [member _snap_units]).
func _make_snapshot() -> void:
	_snap_dirty = false
	_snap_units.clear()
	_snap_size.clear()
	_snap_face.clear()
	_snap_kind.clear()
	_snap_banner.clear()
	_snap_side.clear()
	_snap_from.clear()
	_snap_to.clear()
	_snap_block.clear()
	_snap_alpha.clear()
	_snap_falls.clear()
	_snap_color.clear()
	_snap_back.clear()
	_snap_light.clear()
	_snap_dark.clear()
	_snap_solid.clear()
	_snap_ship.clear()
	_snap_share.clear()
	_banner_armies.clear()
	var kind_of: Dictionary[String, int] = {}
	var kind_size: PackedInt32Array = PackedInt32Array()
	var kinds: PackedStringArray = PackedStringArray()
	var banner_of: Dictionary[int, int] = {}
	for unit_id: int in _units:
		var unit: Dictionary = _units[unit_id]
		if DictRead.get_bool(unit, "fled") or _clock < DictRead.get_float(unit, "born_at"):
			continue
		var falls: float = INF
		if DictRead.get_bool(unit, "dead"):
			falls = DictRead.get_float(unit, "falls_at")
			if _clock >= falls:
				continue
		var def_id: String = DictRead.get_string(unit, "def")
		var footprint: int = DictRead.get_int(unit, "size", 1)
		if not kind_of.has(def_id):
			kind_of[def_id] = kinds.size()
			kinds.append(def_id)
			kind_size.append(footprint)
		var army_id: int = DictRead.get_int(unit, "army")
		var banner: int = -1
		if _army_leaders.has(army_id):
			if not banner_of.has(army_id):
				banner_of[army_id] = _banner_armies.size()
				_banner_armies.append(army_id)
			banner = banner_of[army_id]
		var alpha: float = (0.45 if DictRead.get_bool(unit, "routed") else 1.0) * _card_alpha(unit)
		var share: float = clampf(DictRead.get_float(unit, "hp") / maxf(DictRead.get_float(unit, "max_hp", 1.0), 1.0), 0.0, 1.0)
		var from: Vector2 = unit["from"]
		var to: Vector2 = unit["to"]
		_snap_units.append(unit_id)
		_snap_from.append(from)
		_snap_to.append(to)
		_snap_size.append(footprint)
		var block: Color = _army_color(unit).darkened(0.1 + 0.5 * (1.0 - share))
		if army_id == _picked_army:
			block = block.lightened(PICKED_LIGHT)
		_snap_block.append(Color(block, alpha))
		var color: Color = _army_color(unit)
		if army_id == _picked_army:
			color = color.lightened(PICKED_LIGHT)
		_snap_color.append(color)
		var wet: bool = DictRead.get_bool(unit, "wet")
		_snap_solid.append(0.45 if DictRead.get_bool(unit, "routed") or wet else 1.0)
		_snap_share.append(share)
		# In the water: only a hint of a card.
		_snap_back.append(Color(color.darkened(0.35), alpha * 0.25) if wet else Color(color.darkened(0.35), alpha))
		_snap_ship.append(DictRead.get_int(unit, "ship"))
		_snap_light.append(Color(color.lightened(0.3), alpha))
		_snap_dark.append(Color(color.darkened(0.7), alpha))
		_snap_side.append(DictRead.get_int(unit, "side"))
		_snap_alpha.append(alpha)
		_snap_face.append(DictRead.get_int(unit, "face", 1))
		_snap_falls.append(falls)
		_snap_kind.append(kind_of[def_id])
		_snap_banner.append(banner)
	# Kinds ordered smallest first, then by id; slots grouped by kind in that order.
	var order: Array[int] = []
	for index: int in kinds.size():
		order.append(index)
	order.sort_custom(func(a: int, b: int) -> bool:
		return kind_size[a] < kind_size[b] or (kind_size[a] == kind_size[b] and kinds[a] < kinds[b]))
	var rank: PackedInt32Array = PackedInt32Array()
	rank.resize(kinds.size())
	_snap_kinds.clear()
	_kind_art.clear()
	for place: int in order.size():
		rank[order[place]] = place
		_snap_kinds.append(kinds[order[place]])
		_kind_art.append(PlaceholderArt.smooth_texture("units", kinds[order[place]]))
	var buckets: Array[PackedInt32Array] = []
	for _kind: String in kinds:
		buckets.append(PackedInt32Array())
	for slot: int in _snap_units.size():
		var kind: int = rank[_snap_kind[slot]]
		_snap_kind[slot] = kind
		buckets[kind].append(slot)
	_snap_by_kind.clear()
	for bucket: PackedInt32Array in buckets:
		_snap_by_kind.append_array(bucket)
	_parts_cell = -1.0
	_overview_stale = true


## Finds the units within [param shown] (their centres on screen) and the middle of each banner's army.
func _place_units(progress: float, shown: Rect2) -> void:
	_seen.clear()
	_centres.resize(_snap_units.size())
	_banner_sums.resize(_banner_armies.size())
	_banner_sums.fill(Vector2.ZERO)
	_banner_counts.resize(_banner_armies.size())
	_banner_counts.fill(0)
	_side_counts.fill(0)
	var half: Vector2 = Vector2(0.5, 0.5)
	for slot: int in _snap_units.size():
		if _snap_falls[slot] <= _clock:
			continue
		if is_inf(_snap_falls[slot]):
			_side_counts[clampi(_snap_side[slot], 0, 1)] += 1
		var at: Vector2 = _snap_from[slot].lerp(_snap_to[slot], progress)
		if _snap_ship[slot] != 0 and _ships.has(_snap_ship[slot]):
			var way: PackedVector2Array = _ships[_snap_ship[slot]]["way"]
			at = _snap_from[slot] + _on_way(way, progress) - way[0] + (_snap_to[slot] - _snap_from[slot] - way[way.size() - 1] + way[0]) * progress
		var banner: int = _snap_banner[slot]
		if banner >= 0 and is_inf(_snap_falls[slot]):
			_banner_sums[banner] += at
			_banner_counts[banner] += 1
		var centre: Vector2 = _origin + (at + half) * _cell
		if shown.has_point(centre):
			_centres[slot] = centre
			_seen.append(slot)


## Close up: the units on screen as cards, back rows first, so sprites standing lower on the field overlap the
## ones behind them.
func _draw_cards(progress: float) -> void:
	var slots: PackedInt32Array = _by_depth(progress)
	var cards: Array[Rect2] = []
	for slot: int in slots:
		# A large being's card covers its size x size block; its centre is that of the block.
		var side: float = PlaceholderArt.battle_card(_cell, _snap_size[slot])
		cards.append(Rect2(_centres[slot] - Vector2(side, side) * 0.5, Vector2(side, side)))
	# In three layers (all cards, all sprites, then frames and health bars), so each layer goes to the screen
	# in few batches.
	for index: int in slots.size():
		_pen.draw_rect(cards[index], _snap_back[slots[index]])
	for index: int in slots.size():
		_draw_sprite(_units[_snap_units[slots[index]]], cards[index], PlaceholderArt.hp_bar_width(cards[index].size.x), _snap_solid[slots[index]])
	for index: int in slots.size():
		_draw_frame(slots[index], cards[index])


## The units on screen by how low they stand, those higher up first.
func _by_depth(progress: float) -> PackedInt32Array:
	# Pairs of numbers sort themselves. The slots go in, not the ids: such a pair cannot hold the high ids of those who hatched ([constant Battle.HATCHED]).
	var order: PackedVector2Array = PackedVector2Array()
	for slot: int in _seen:
		order.append(Vector2(_snap_from[slot].lerp(_snap_to[slot], progress).y - (0.0 if is_inf(_snap_falls[slot]) else 1000.0), slot))
	order.sort()
	var slots: PackedInt32Array = PackedInt32Array()
	for place: Vector2 in order:
		slots.append(int(place.y))
	return slots


## Zoomed out: every unit on screen as a block in its army's colour, darker as it is hurt, then the sprites
## small on them, kind by kind, so each kind goes to the screen in one batch.
func _draw_blocks() -> void:
	var gap: float = -0.5 if _cell >= 6.0 else 0.0
	var on_screen: PackedByteArray = PackedByteArray()
	on_screen.resize(_snap_units.size())
	for slot: int in _seen:
		on_screen[slot] = 1
		var span: float = _cell * _snap_size[slot]
		_pen.draw_rect(Rect2(_centres[slot] - Vector2(span, span) * 0.5, Vector2(span, span)).grow(gap), _snap_block[slot])
	_place_sprites()
	for slot: int in _snap_by_kind:
		if on_screen[slot] == 0:
			continue
		var kind: int = _snap_kind[slot]
		var art: CanvasTexture = _kind_art[kind]
		var part: Rect2 = _kind_part[kind]
		if art == null or not part.has_area():
			continue
		var feet: Vector2 = _centres[slot] + Vector2(0.0, _cell * _snap_size[slot] * 0.5 - PlaceholderArt.FOOT_SPACE)
		var tint: Color = Color(1, 1, 1, _snap_alpha[slot])
		if _snap_face[slot] >= 0:
			_pen.draw_texture_rect_region(art, Rect2(feet + part.position, part.size), _kind_source[kind], tint)
		else:
			# Mirrored: a negative width flips the picture, which still starts at the left edge given.
			_pen.draw_texture_rect_region(art, Rect2(feet.x - part.end.x, feet.y + part.position.y, -part.size.x, part.size.y),
				_kind_source[kind], tint)


## Where each kind's sprite goes on its block at this zoom (worked out again when the zoom changes).
func _place_sprites() -> void:
	if _parts_cell == _cell and _kind_part.size() == _snap_kinds.size():
		return
	_parts_cell = _cell
	_kind_part.clear()
	_kind_source.clear()
	for kind: int in _snap_kinds.size():
		var art: CanvasTexture = _kind_art[kind]
		var unit_def: UnitDef = Game.content.get_unit(_snap_kinds[kind])
		var span: float = _cell * (unit_def.size if unit_def != null else 1)
		if art == null:
			_kind_part.append(Rect2())
			_kind_source.append(Rect2())
			continue
		var art_size: Vector2 = art.get_size()
		var width: float = PlaceholderArt.card_scale(art_size, PlaceholderArt.figure_top(art), PlaceholderArt.figure_reach(art),
			Vector2(span, span)) * art_size.x
		var dest: Rect2 = PlaceholderArt.token_rect(art_size, Vector2.ZERO, width)
		var part: Rect2 = dest.intersection(Rect2(-span * 0.5, PlaceholderArt.FOOT_SPACE - span, span, span))
		var pixels: Vector2 = art_size / dest.size
		_kind_part.append(part)
		_kind_source.append(Rect2((part.position - dest.position) * pixels, part.size * pixels))


## The dark clouds, over those who stand in them; those that are gone are dropped.
func _draw_murks() -> void:
	if _murks.is_empty():
		return
	_murks = _murks.filter(func(murk: Dictionary) -> bool: return DictRead.get_int(murk, "until") >= _round)
	for murk: Dictionary in _murks:
		var at: Vector2 = murk["at"]
		var middle: Vector2 = _screen(at)
		var side: float = (DictRead.get_int(murk, "size") * 2.0 + 1.0) * _cell
		var swell: float = 1.0 + 0.04 * sin(_clock * 1.7)
		for ring: int in 3:
			var wide: float = side * (1.7 - ring * 0.35) * swell
			_pen.draw_texture_rect(ChestMarks.glow(), Rect2(middle - Vector2.ONE * wide * 0.5, Vector2.ONE * wide), false, Color(0.02, 0.07, 0.12, 0.3))


## A burst of fire around those who flare up, as wide as it burns; those that are over are dropped.
func _draw_flares() -> void:
	if _flares.is_empty():
		return
	var lasting: Array[Dictionary] = []
	for flare: Dictionary in _flares:
		var part: float = (_clock - DictRead.get_float(flare, "begins")) / FLARE_SECONDS
		if part >= 1.0:
			continue
		lasting.append(flare)
		var cell: Vector2 = flare["at"]
		var middle: Vector2 = _screen(cell)
		var wide: float = (DictRead.get_int(flare, "size", 1) + 2.0) * _cell * lerpf(0.6, 1.25, sqrt(maxf(part, 0.0)))
		for ring: int in FLARE_COLORS.size():
			var side: float = wide * (1.0 - ring * 0.3)
			_pen.draw_texture_rect(ChestMarks.glow(), Rect2(middle - Vector2.ONE * side * 0.5, Vector2.ONE * side), false, Color(FLARE_COLORS[ring], 1.0 - part))
	_flares = lasting


## The shots in flight and what bursts where they landed ([member _effects]); those that are over are dropped.
func _draw_effects(view: Rect2) -> void:
	if _effects.is_empty():
		return
	var lasting: Array[Dictionary] = []
	for effect: Dictionary in _effects:
		var art: EffectArt = effect["art"]
		var flight: float = effect["flight"]
		var since: float = _clock - DictRead.get_float(effect, "begins")
		if since >= (flight if flight > 0.0 else art.length):
			continue
		lasting.append(effect)
		if since < 0.0:
			continue
		var from_cell: Vector2 = effect["from"]
		var to_cell: Vector2 = effect["to"]
		var at: Vector2 = _screen(from_cell.lerp(to_cell, since / flight) if flight > 0.0 else to_cell)
		var side: float = art.squares * _cell
		var part: Rect2 = art.region_at(since, flight)
		if not part.has_area() or (not view.grow(side).has_point(at) and not art.beam):
			continue
		var way: Vector2 = to_cell - from_cell
		if art.beam:
			_draw_beam(art, _screen(from_cell), _screen(to_cell), side, part)
			continue
		# What flies points along its way, never upside down.
		var turned: bool = flight > 0.0 and way.x < 0.0
		_pen.draw_set_transform(at, way.angle() if flight > 0.0 else 0.0, Vector2(1.0, -1.0 if turned else 1.0))
		_pen.draw_texture_rect_region(art.texture, Rect2(Vector2(-side, -side) * 0.5, Vector2(side, side)), part)
	_pen.draw_set_transform(Vector2.ZERO)
	_effects = lasting


## A ray from [param from] to [param to] on the screen, [param side] wide: its picture [param part] again and again along the way.
func _draw_beam(art: EffectArt, from: Vector2, to: Vector2, side: float, part: Rect2) -> void:
	var length: float = from.distance_to(to)
	_pen.draw_set_transform(from, (to - from).angle())
	var done: float = 0.0
	while done < length:
		var piece: float = minf(side, length - done)
		_pen.draw_texture_rect_region(art.texture, Rect2(done, -side * 0.5, piece, side), Rect2(part.position, Vector2(part.size.x * piece / side, part.size.y)))
		done += side


## This beat's strikes: a line from striker to target and the number over the target, as the numbers switch
## allows. Zoomed out, blows in melee draw no line. Strikes off screen are left out.
func _draw_flashes(far: bool, view: Rect2) -> void:
	var font_size: int = clampi(int(_cell * 0.5), 11, 20)
	var seen: Rect2 = view.grow(_cell * 2.0)
	for flash: Dictionary in _flashes:
		# From when its blow lands, as long as in an ordinary beat, even when a long cast goes on.
		var since: float = maxf(DictRead.get_float(flash, "after"), _fight_began)
		if since > _clock or _clock > since + FIGHT_SECONDS:
			continue
		var from_cell: Vector2 = flash["from"]
		var to_cell: Vector2 = flash["to"]
		var from: Vector2 = _screen(from_cell)
		var to: Vector2 = _screen(to_cell)
		if not seen.has_point(to) and not seen.has_point(from):
			continue
		var color: Color = flash["color"]
		if not (far and DictRead.get_bool(flash, "melee")) and (far or not DictRead.get_bool(flash, "seen")):
			_pen.draw_line(from, to, Color(color, 0.8), 2.0 if not far else 1.0, true)
		var text: String = str(flash["text"])
		var missed: bool = DictRead.get_bool(flash, "miss")
		if (text.is_empty() and not missed) or _numbers == NUMBERS_OFF or (_numbers == NUMBERS_BIG and not DictRead.get_bool(flash, "big")):
			continue
		if not seen.has_point(to):
			continue
		if missed:
			var icon: Texture2D = PlaceholderArt.texture("ui", "miss")
			var side: float = clampf(_cell * 0.66, 11.0, 32.0)
			if icon != null:
				_pen.draw_texture_rect(icon, Rect2(to - Vector2(side * 0.5, _cell * 0.5 + side * 0.35), Vector2(side, side)), false)
			continue
		# Centred over the square, as wide as the text needs (a long spell name is not cut).
		var width: float = maxf(_cell * 2.0, ThemeDB.fallback_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x + 8.0)
		var at: Vector2 = to + Vector2(-width * 0.5, -_cell * 0.15)
		_pen.draw_string_outline(ThemeDB.fallback_font, at, text, HORIZONTAL_ALIGNMENT_CENTER, width, font_size, 4, Color(0, 0, 0, 0.85))
		_pen.draw_string(ThemeDB.fallback_font, at, text, HORIZONTAL_ALIGNMENT_CENTER, width, font_size, color)


## The army whose banner is at [param point] (-1: none): the one drawn last, on top.
func _banner_at(point: Vector2) -> int:
	for index: int in range(_banner_rects.size() - 1, -1, -1):
		if _banner_rects[index].grow(2.0).has_point(point):
			return _banner_rect_armies[index]
	return -1


## Whether the banner of army [param army_id] is drawn solid: under the mouse, or its army or commander chosen.
func _banner_solid(army_id: int) -> bool:
	return army_id == _picked_army or army_id == _banner_under or (_army_leaders.has(army_id) and chosen.has(_army_leaders[army_id]))


## A banner over each army with a commander: a flag in the army's colour with the commander's name and how many
## of the army's troops are still on the field (a light frame while the army is lit up), on a pole
## where the commander stands (at the middle of the army's units once the commander has fallen, the name then
## marked with a dagger). A banner stays below the top bar, and banners that would cover one another are
## stacked downward.
func _draw_banners() -> void:
	var font: Font = ThemeDB.fallback_font
	var font_size: int = 14
	var progress: float = _progress()
	var placed: Array[Rect2] = []
	_banner_rects.clear()
	_banner_rect_armies.clear()
	for banner: int in _banner_armies.size():
		if _banner_counts[banner] == 0:
			continue
		var army_id: int = _banner_armies[banner]
		var leader: Dictionary = _unit(_army_leaders[army_id])
		var fallen: bool = DictRead.get_bool(leader, "dead") or DictRead.get_bool(leader, "fled")
		var foot: Vector2 = _screen(_banner_sums[banner] / _banner_counts[banner])
		if not fallen:
			var from: Vector2 = leader["from"]
			var to: Vector2 = leader["to"]
			foot = _screen(from.lerp(to, progress)) - Vector2(0.0, _cell * 0.5 * DictRead.get_int(leader, "size", 1))
		var def: UnitDef = Game.content.get_unit(DictRead.get_string(leader, "def"))
		var title: String = def.name.trim_suffix(" (placeholder)") if def != null else Lang.t("Commander")
		if fallen:
			title = "\u2020 " + title
		title += "   %s" % grouped(_banner_counts[banner])
		var color: Color = _army_colors[army_id] if _army_colors.has(army_id) else MapView.NEUTRAL_COLOR
		var text_width: float = font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var flag: Rect2 = Rect2(foot + Vector2(0, -40), Vector2(text_width + 16.0, 22.0))
		if not Rect2(Vector2.ZERO, size).grow(60.0).has_point(foot):
			continue
		flag.position.y = maxf(flag.position.y, BAR_HEIGHT + 4.0)
		var moved: bool = true
		while moved:
			moved = false
			for other: Rect2 in placed:
				if other.grow(2.0).intersects(flag):
					flag.position.y = other.end.y + 4.0
					moved = true
		placed.append(flag)
		_banner_rects.append(flag)
		_banner_rect_armies.append(army_id)
		# The pole runs from the flag to the commander's feet.
		var high: float = minf(flag.position.y, foot.y)
		var low: float = maxf(flag.position.y, foot.y) + 3.0
		var solid: bool = _banner_solid(army_id)
		var strength: float = 1.0 if solid else BANNER_FAINT
		var ink: float = 1.0 if solid else BANNER_TEXT_FAINT
		_pen.draw_rect(Rect2(foot.x - 2.0, high, 4.0, low - high + 1.0), Color(0.1, 0.08, 0.05, 0.9 * strength))
		_pen.draw_rect(Rect2(foot.x - 1.0, high, 2.0, low - high), Color(0.75, 0.65, 0.45, strength))
		if solid:
			_pen.draw_rect(flag.grow(1.5), Color(1, 1, 1, 0.95) if army_id == _picked_army else Color(0, 0, 0, 0.8))
		_pen.draw_rect(flag, Color(color.darkened(0.25 if not fallen else 0.55), strength))
		_pen.draw_rect(Rect2(flag.position, Vector2(flag.size.x, 3.0)), Color(color.lightened(0.35), strength))
		_pen.draw_string_outline(font, flag.position + Vector2(8, 16), title, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 3, Color(0, 0, 0, 0.8 * ink))
		_pen.draw_string(font, flag.position + Vector2(8, 16), title, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size,
			Color(1, 1, 1, ink) if not fallen else Color(0.8, 0.8, 0.8, ink))


func _side_color(owners: Array, side: int) -> Color:
	var owner_value: float = DictRead.to_float(owners[side], -1.0) if side < owners.size() else -1.0
	return MapView.owner_color(roundi(owner_value))


## [param count] with commas between thousands (12,345).
static func grouped(count: int) -> String:
	var digits: String = str(absi(count))
	var out: String = ""
	while digits.length() > 3:
		out = "," + digits.substr(digits.length() - 3) + out
		digits = digits.substr(0, digits.length() - 3)
	return ("-" if count < 0 else "") + digits + out


## The overview map is shown when switched on and the field does not fit the screen.
func _overview_shown() -> bool:
	if not _show_overview or _units.is_empty():
		return false
	var field: Vector2 = Vector2(_field_size) * _cell
	return field.x > size.x + 1.0 or field.y > open_view().size.y + 1.0


func _overview_rect() -> Rect2:
	var per_square: float = minf(OVERVIEW_SIZE.x / _field_size.x, OVERVIEW_SIZE.y / _field_size.y)
	var shown: Vector2 = Vector2(_field_size) * per_square
	return Rect2(Vector2(12.0, open_view().end.y - 12.0 - shown.y), shown)


## Centres the view on the square under [param point] of the overview map.
func _look_from_overview(point: Vector2) -> void:
	var map: Rect2 = _overview_rect()
	var cell: Vector2 = (point - map.position) / map.size * Vector2(_field_size)
	_origin = open_view().get_center() - cell * _cell
	_clamp_view()
	queue_redraw()


## The whole field small in the bottom left corner: its ground, obstacles and every unit in its army's colour,
## remade once a beat, with a frame around what the screen shows.
func _draw_overview() -> void:
	if _snap_dirty:
		_make_snapshot()
	if _overview_stale or _overview == null:
		_overview_stale = false
		_make_overview()
	var map: Rect2 = _overview_rect()
	draw_rect(map.grow(3.0), Color(0, 0, 0, 0.75))
	draw_texture_rect(_overview, map, false)
	var squares: Vector2 = map.size / Vector2(_field_size)
	var seen: Rect2 = Rect2(-_origin / _cell, size / _cell).intersection(Rect2(Vector2.ZERO, Vector2(_field_size)))
	draw_rect(Rect2(map.position + seen.position * squares, seen.size * squares), Color(1, 1, 1, 0.9), false, 1.5)


func _make_overview() -> void:
	if _overview_image == null or _overview_image.get_size() != _field_size:
		_overview_image = Image.create(_field_size.x, _field_size.y, false, Image.FORMAT_RGBA8)
	_overview_image.fill(_ground.darkened(0.25))
	if _shore >= 0:
		_overview_image.fill_rect(Rect2i(0, 0, _shore + 1, _field_size.y), _shore_color.darkened(0.2))
	for id: int in _ships:
		if not DictRead.get_bool(_ships[id], "sunk"):
			var lies: Vector2 = _ships[id]["at"]
			var at: Vector2i = Vector2i(lies)
			for y: int in Decks.LONG:
				_overview_image.fill_rect(Rect2i(at.x + Decks.SHAPE[y], at.y + y, Decks.WIDE - Decks.SHAPE[y] * 2, 1), Color(0.5, 0.36, 0.22))
	for plank: Rect2 in _planks:
		_overview_image.fill_rect(Rect2i(plank), Color(0.42, 0.29, 0.17))
	for object_id: int in _objects:
		var object: Dictionary = _objects[object_id]
		if DictRead.get_bool(object, "destroyed"):
			continue
		var def: BattleObjectDef = Game.content.get_battle_object(DictRead.get_string(object, "def"))
		var cell: Vector2 = object["cell"]
		_overview_image.set_pixelv(Vector2i(cell), def.color.darkened(0.2) if def != null else Color.GRAY)
	for slot: int in _snap_units.size():
		if not is_inf(_snap_falls[slot]):
			continue
		var footprint: int = _snap_size[slot]
		var center: Vector2 = _snap_to[slot]
		var corner: Vector2i = Vector2i(roundi(center.x - (footprint - 1) * 0.5), roundi(center.y - (footprint - 1) * 0.5))
		var color: Color = Color(_snap_block[slot].lightened(0.2), 1.0)
		if footprint == 1:
			if corner.x >= 0 and corner.y >= 0 and corner.x < _field_size.x and corner.y < _field_size.y:
				_overview_image.set_pixelv(corner, color)
		else:
			_overview_image.fill_rect(Rect2i(corner, Vector2i(footprint, footprint)).intersection(Rect2i(Vector2i.ZERO, _field_size)), color)
	if _overview == null or Vector2i(_overview.get_size()) != _field_size:
		_overview = ImageTexture.create_from_image(_overview_image)
	else:
		_overview.update(_overview_image)


func _draw_object(object: Dictionary) -> void:
	if DictRead.get_bool(object, "destroyed"):
		return
	var cell: Vector2 = object["cell"]
	var def_id: String = DictRead.get_string(object, "def")
	var rect: Rect2 = Rect2(_origin + cell * _cell, Vector2(_cell, _cell)).grow(-1)
	# It darkens as it is broken down.
	var share: float = DictRead.get_float(object, "hp") / DictRead.get_float(object, "max_hp", 1.0)
	var broken: float = 0.6 * (1.0 - clampf(share, 0.0, 1.0))
	var art: Texture2D = PlaceholderArt.picture("battle", def_id)
	if DictRead.get_bool(object, "open"):
		# An open gate: only its frame.
		_pen.draw_rect(rect, Color(0, 0, 0, 0.25))
		_pen.draw_rect(Rect2(rect.position, Vector2(rect.size.x, rect.size.y * 0.12)), Color(0.45, 0.33, 0.2))
		return
	if art != null:
		_pen.draw_texture_rect(art, rect, false, Color.WHITE.lerp(Color(0.25, 0.2, 0.15), broken))
		return
	var def: BattleObjectDef = Game.content.get_battle_object(def_id)
	var color: Color = def.color if def != null else Color.GRAY
	_pen.draw_rect(rect, color.lerp(Color(0.25, 0.2, 0.15), broken))
	if _cell >= 12.0 and def != null:
		_pen.draw_string(ThemeDB.fallback_font, rect.position + Vector2(0, rect.size.y * 0.75), def.symbol, HORIZONTAL_ALIGNMENT_CENTER,
			rect.size.x, int(_cell * 0.6), Color(0, 0, 0, 0.6))


## The frame, health bar and marks of the unit in [param slot] on its [param card].
func _draw_frame(slot: int, card: Rect2) -> void:
	var unit: Dictionary = _units[_snap_units[slot]]
	var alpha: float = _snap_solid[slot]
	var hp_bar: float = PlaceholderArt.hp_bar_width(card.size.x)
	# A bevelled frame in the owner's colour, brighter while the unit strikes.
	var light: Color = _snap_light[slot]
	if _in_strike(unit):
		light = Color(_snap_color[slot].lightened(0.6), light.a)
	var dark: Color = _snap_dark[slot]
	# As thin rectangles, like the card and its health bar, so the whole layer goes to the screen in one batch.
	_pen.draw_rect(Rect2(card.position - Vector2(0.75, 0.75), Vector2(card.size.x + 1.5, 1.5)), light)
	_pen.draw_rect(Rect2(card.position - Vector2(0.75, 0.75), Vector2(1.5, card.size.y + 1.5)), light)
	_pen.draw_rect(Rect2(Vector2(card.position.x - 0.75, card.end.y - 0.75), Vector2(card.size.x + 1.5, 1.5)), dark)
	_pen.draw_rect(Rect2(Vector2(card.end.x - 0.75, card.position.y - 0.75), Vector2(1.5, card.size.y + 1.5)), dark)
	# Health: a red bar down the left edge, emptying from the top.
	var share: float = _snap_share[slot]
	var bar: Rect2 = Rect2(card.position + Vector2(1.5, 2), Vector2(hp_bar - 1.5, card.size.y - 4))
	_pen.draw_rect(bar, Color(0.05, 0.02, 0.02, 0.8 * alpha))
	var filled: float = maxf(bar.size.y * share, 0.0)
	_pen.draw_rect(Rect2(bar.position + Vector2(0, bar.size.y - filled), Vector2(bar.size.x, filled)), Color(0.85, 0.12, 0.1, alpha))
	_draw_effect_marks(unit, card)
	_draw_level_marks(unit, card)
	if _muster:
		var unit_id: int = DictRead.get_int(unit, "id")
		if _fresh.has(unit_id) and _fresh_time < FRESH_SECONDS:
			# A summoned unit appears: a dark shape that brightens, with a fading glow around it.
			var shown: float = clampf(_fresh_time / FRESH_SECONDS, 0.0, 1.0)
			_pen.draw_rect(card, Color(0, 0, 0, 0.9 * (1.0 - shown)))
			_pen.draw_rect(card.grow(2.0 + 4.0 * shown), Color(1.0, 0.9, 0.55, 0.8 * (1.0 - shown)), false, 2.0)


## [param unit]'s sprite in its card right of the health bar: its attack pose or animation while it strikes,
## mirrored when facing left; its letter when it has no art.
func _draw_sprite(unit: Dictionary, card: Rect2, hp_bar: float, alpha: float) -> void:
	var def: UnitDef = Game.content.get_unit(DictRead.get_string(unit, "def"))
	var art: CanvasTexture = PlaceholderArt.smooth_texture("units", def.id) if def != null else null
	var pose: CanvasTexture = PlaceholderArt.attack_texture(def.id) if def != null and _in_strike(unit) else null
	var spill: float = 0.0
	var frame: Rect2 = Rect2()
	var canvas: Rect2 = Rect2()
	# An attack animation plays from the strike on, into the next beat; a still pose shows while striking.
	var animation: AttackAnimation = AttackAnimation.of(def.id, DictRead.get_bool(unit, "casting")) if def != null and art != null and not _frozen else null
	if animation != null and unit.has("struck_at"):
		var shown: int = animation.frame_at(_clock - DictRead.get_float(unit, "struck_at"), DictRead.get_bool(unit, "slowly"))
		if shown >= 0:
			art = animation.texture
			frame = animation.region(shown)
			canvas = animation.canvas
			spill = PlaceholderArt.ATTACK_SPILL
	elif pose != null and art != null:
		art = pose
		spill = PlaceholderArt.ATTACK_SPILL
	# Ethereal units show faint; flying ones hover over a shadow.
	var looks: int = _trait_looks(unit)
	if looks & LOOK_ETHEREAL:
		alpha *= 0.55
	if art != null:
		# The sprite stands right of the health bar, mirrored when facing left.
		var room: Rect2 = Rect2(card.position + Vector2(hp_bar, 0), card.size - Vector2(hp_bar, 0))
		if looks & LOOK_FLYING:
			# The shadow lies flat along the bottom of the card, all of it inside.
			var wide: float = room.size.x * 0.3
			_pen.draw_set_transform(Vector2(room.get_center().x, room.end.y - wide * 0.2 - 1.0), 0.0, Vector2(1.0, 0.2))
			_pen.draw_circle(Vector2.ZERO, wide, Color(0, 0, 0, 0.35 * alpha))
			_pen.draw_set_transform(Vector2.ZERO)
			# Lifted within its card: a tall one is drawn a little smaller rather than reach over the edge.
			room.size.y *= 1.0 - PlaceholderArt.HOVER
		var face: int = DictRead.get_int(unit, "face", 1)
		if spill > 0.0:
			PlaceholderArt.draw_in_card(_pen, art, room, face, 1.0, Color(1, 1, 1, alpha), spill, frame, canvas)
			return
		# Standing: where the sprite goes is the same for every unit of its kind at this zoom.
		var placed: Array = _standing_part(def.id, art, room.size)
		var part: Rect2 = placed[0]
		var source: Rect2 = placed[1]
		var feet: Vector2 = Vector2(room.get_center().x, room.end.y - PlaceholderArt.FOOT_SPACE)
		if not part.has_area():
			return
		if face >= 0:
			_pen.draw_texture_rect_region(art, Rect2(feet + part.position, part.size), source, Color(1, 1, 1, alpha))
		else:
			_pen.draw_texture_rect_region(art, Rect2(feet.x - part.end.x, feet.y + part.position.y, -part.size.x, part.size.y),
				source, Color(1, 1, 1, alpha))
	elif def != null and _cell >= 10.0:
		_pen.draw_string(ThemeDB.fallback_font, card.position + Vector2(0, card.size.y * 0.72), def.symbol, HORIZONTAL_ALIGNMENT_CENTER,
			card.size.x, int(card.size.y * 0.55), Color(0, 0, 0, 0.7 * alpha))


## How a unit's traits change its look ([constant LOOK_FLYING], [constant LOOK_ETHEREAL]), worked out once per unit.
func _trait_looks(unit: Dictionary) -> int:
	if unit.has("looks"):
		return DictRead.get_int(unit, "looks")
	var looks: int = 0
	for trait_def: TraitDef in Game.content.traits_of(DictRead.get_string_array(unit, "traits")):
		# Who lives in the water swims over the ground there.
		if trait_def.rules.has(TraitDef.FLYING) or (_in_water and trait_def.rules.has(TraitDef.MARINE)):
			looks |= LOOK_FLYING
		if trait_def.rules.has(TraitDef.ETHEREAL):
			looks |= LOOK_ETHEREAL
	unit["looks"] = looks
	return looks


## The part of a standing sprite shown in a card's room of [param room] (from the feet) and where that part is
## in the picture, as [method PlaceholderArt.draw_in_card] places it; kept per kind and size.
func _standing_part(def_id: String, art: Texture2D, room: Vector2) -> Array:
	if _standing.has(def_id):
		var kept: Array = _standing[def_id]
		var kept_room: Vector2 = kept[2]
		if kept_room == room:
			return kept
	var art_size: Vector2 = art.get_size()
	var width: float = PlaceholderArt.card_scale(art_size, PlaceholderArt.figure_top(art), PlaceholderArt.figure_reach(art), room) * art_size.x
	var dest: Rect2 = PlaceholderArt.token_rect(art_size, Vector2.ZERO, width)
	var part: Rect2 = dest.intersection(Rect2(-room.x * 0.5, PlaceholderArt.FOOT_SPACE - room.y, room.x, room.y))
	var pixels: Vector2 = art_size / dest.size
	var placed: Array = [part, Rect2((part.position - dest.position) * pixels, part.size * pixels), room]
	_standing[def_id] = placed
	return placed


## Lasting effects as small lettered dots along the bottom of the card (strike numbers show at the top).
## Its experience level ([Experience]) as small gold bars in the card's top-right corner, one a level.
func _draw_level_marks(unit: Dictionary, card: Rect2) -> void:
	var level: int = DictRead.get_int(unit, "level")
	if level <= 0 or _cell < 14.0:
		return
	var width: float = clampf(_cell * 0.22, 4.0, 10.0)
	var thick: float = clampf(_cell * 0.05, 1.5, 3.0)
	var at: Vector2 = Vector2(card.end.x - width - 2.0, card.position.y + 2.0)
	for _bar: int in level:
		_pen.draw_rect(Rect2(at - Vector2(0.75, 0.75), Vector2(width + 1.5, thick + 1.5)), Color(0, 0, 0, 0.8))
		_pen.draw_rect(Rect2(at, Vector2(width, thick)), LEVEL_GOLD)
		at.y += thick + 1.5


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
		_pen.draw_circle(at, radius + 1.0, Color(0, 0, 0, 0.8))
		_pen.draw_circle(at, radius, color)
		var font_size: int = maxi(roundi(radius * 1.5), 7)
		_pen.draw_string(ThemeDB.fallback_font, at + Vector2(-radius, font_size * 0.35), str(mark[0]), HORIZONTAL_ALIGNMENT_CENTER,
			radius * 2.0, font_size, Color(0, 0, 0, 0.9))
		at.x -= radius * 2.0 + 2.0
		if at.x < card.position.x + radius:
			break


func _side_name(owners: Array, side: int) -> String:
	var owner_id: int = roundi(DictRead.to_float(owners[side], -1.0)) if side < owners.size() else -1
	if owner_id < 0 or Game.core == null or owner_id >= Game.core.state.players.size():
		return Lang.t("Independents")
	return Game.core.state.players[owner_id].name
