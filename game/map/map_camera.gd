class_name MapCamera
extends Camera2D
## Pans and zooms over the map: WASD or arrow keys, middle-mouse drag, mouse wheel zoom.

const PAN_SPEED: float = 700.0
const ZOOM_STEP: float = 1.15
const MIN_ZOOM: float = 0.2
const MAX_ZOOM: float = 2.0

## Area the camera centre may move in (the world's size in pixels).
var bounds: Rect2 = Rect2()
var _dragging: bool = false
## While another screen or a window covers the map (a battle, the recruit window), neither the keys nor the
## mouse move the camera.
var paused: bool = false


func focus(point: Vector2) -> void:
	position = point
	_clamp()


func _process(delta: float) -> void:
	if paused:
		return
	var direction: Vector2 = Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		direction.x -= 1
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		direction.x += 1
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		direction.y -= 1
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		direction.y += 1
	if direction != Vector2.ZERO:
		position += direction.normalized() * PAN_SPEED * delta / zoom.x
		_clamp()


func _unhandled_input(event: InputEvent) -> void:
	# The wheel over a panel or a window scrolls it (or nothing), never the map behind it.
	if event is InputEventMouseButton and get_viewport().gui_get_hovered_control() != null and not _dragging and not paused:
		return
	take(event)


## Moves by [param event] of the mouse: its wheel zooms, its middle button drags.
func take(event: InputEvent) -> void:
	if paused:
		_dragging = false
		return
	if event is InputEventMouseButton:
		var button: InputEventMouseButton = event
		match button.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				_zoom_by(ZOOM_STEP)
			MOUSE_BUTTON_WHEEL_DOWN:
				_zoom_by(1.0 / ZOOM_STEP)
			MOUSE_BUTTON_MIDDLE:
				_dragging = button.pressed
	elif event is InputEventMouseMotion and _dragging:
		var motion: InputEventMouseMotion = event
		position -= motion.relative / zoom.x
		_clamp()


func _zoom_by(factor: float) -> void:
	zoom_to(zoom.x * factor)


## Zooms to [param level] (1 = a map pixel a screen pixel), within the allowed range.
func zoom_to(level: float) -> void:
	var clamped: float = clampf(level, MIN_ZOOM, MAX_ZOOM)
	zoom = Vector2(clamped, clamped)


func _clamp() -> void:
	if bounds.size != Vector2.ZERO:
		position = position.clamp(bounds.position, bounds.end)
