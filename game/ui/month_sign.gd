class_name MonthSign
extends CanvasLayer
## While the month is worked out on another thread ([signal Game.month_began]): an hourglass turns in the place of the End turn button, and nothing can be
## clicked or asked about, for the armies and places are changing. Only the map can still be moved and zoomed.

## Above every window, under the loading screen.
const LAYER: int = 90
## Seconds before the hourglass shows: a short month needs none.
const DELAY: float = 0.15
## Seconds its sand takes to run through, and then to turn it over.
const RUNS: float = 0.9
const TURNS: float = 0.35
const GOLD: Color = Color(0.93, 0.86, 0.68)

## The button it stands for; unset: in the upper right corner.
var button: Control = null
var camera: MapCamera = null
var _cover: Control
var _glass: Control
## Seconds since the month began.
var _time: float = 0.0


func _ready() -> void:
	layer = LAYER
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	_cover = Control.new()
	_cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_cover.mouse_filter = Control.MOUSE_FILTER_STOP
	_cover.mouse_default_cursor_shape = Control.CURSOR_BUSY
	_cover.gui_input.connect(_on_input)
	add_child(_cover)
	_glass = Control.new()
	_glass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_glass.draw.connect(_draw_glass)
	add_child(_glass)
	Game.month_began.connect(_on_began)
	Game.month_worked_out.connect(_on_worked_out)


func _on_began() -> void:
	_time = 0.0
	_glass.visible = false
	var place: Rect2 = button.get_global_rect() if button != null else Rect2(_cover.get_viewport_rect().size.x - 80.0, 0.0, 80.0, 32.0)
	_glass.position = place.position
	_glass.size = place.size
	visible = true
	if camera != null:
		camera.process_mode = Node.PROCESS_MODE_ALWAYS


func _on_worked_out() -> void:
	visible = false
	if camera != null:
		camera.process_mode = Node.PROCESS_MODE_INHERIT


func _on_input(event: InputEvent) -> void:
	if camera != null:
		camera.take(event)


func _process(delta: float) -> void:
	if not visible:
		return
	_time += delta
	_glass.visible = _time >= DELAY
	_glass.queue_redraw()


## How much of the sand has run through (0 to 1), and how far the glass is turned (0 to 1: once over).
static func state_at(time: float) -> Vector2:
	var into: float = fmod(maxf(time, 0.0), RUNS + TURNS)
	return Vector2(minf(into / RUNS, 1.0), smoothstep(0.0, 1.0, (into - RUNS) / TURNS))


func _draw_glass() -> void:
	var plate: Rect2 = Rect2(Vector2.ZERO, _glass.size)
	_glass.draw_rect(plate, Color(0.08, 0.075, 0.07))
	var now: Vector2 = state_at(_time - DELAY)
	var tall: float = plate.size.y * 0.36
	var wide: float = tall * 0.72
	_glass.draw_set_transform(plate.get_center(), now.y * PI, Vector2.ONE)
	# The sand: what is left above the neck, and what lies on the ground.
	var left: float = 1.0 - now.x
	if left > 0.02:
		_glass.draw_colored_polygon(PackedVector2Array([Vector2(-wide * left, -tall * left), Vector2(wide * left, -tall * left), Vector2.ZERO]), Color("d9a93f"))
	if now.x > 0.02:
		var top: float = 1.0 - now.x
		_glass.draw_colored_polygon(PackedVector2Array([Vector2(-wide, tall), Vector2(-wide * top, tall * top), Vector2(wide * top, tall * top), Vector2(wide, tall)]),
			Color("d9a93f"))
	_glass.draw_polyline(PackedVector2Array([Vector2(-wide, -tall), Vector2(wide, -tall), Vector2(-wide, tall), Vector2(wide, tall), Vector2(-wide, -tall)]), GOLD, 1.5, true)
	for side: float in [-1.0, 1.0] as Array[float]:
		_glass.draw_line(Vector2(-wide * 1.25, tall * side), Vector2(wide * 1.25, tall * side), GOLD, 2.0, true)
