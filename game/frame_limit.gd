class_name FrameLimit
extends Node
## Draws only as many frames as there is something to see, to spare the processor and the graphics card: as many as the
## screen shows while the camera moves, armies walk or a battle is on the screen; [constant CALM] while the map stands
## still (wind and water still move smoothly); [constant AWAY] while the player is in another program. At 144 frames a
## second a still map cost more than twice the power. Off for measuring and screenshots, and in the debug panel.

const CALM: int = 60
const AWAY: int = 15
## Seconds full speed goes on after the last movement.
const LINGER: float = 0.5

static var on: bool = true

var map_view: MapView
var replay: BattleReplay
var _view: Transform2D = Transform2D()
var _moving: float = 0.0
var _away: bool = false


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_away = true
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_away = false


## Whoever moves the mouse or presses a key here is here, whatever the window says (inside the editor it may not tell).
func _input(_event: InputEvent) -> void:
	_away = false


func _process(delta: float) -> void:
	if not on:
		return
	var view: Transform2D = get_viewport().get_canvas_transform()
	_moving = maxf(_moving - delta, 0.0)
	if view != _view or map_view.is_moving() or replay.visible:
		_view = view
		_moving = LINGER
	var limit: int = limit_for(_away, _moving > 0.0)
	if Engine.max_fps != limit:
		Engine.max_fps = limit


## The most frames a second (0: as many as the screen shows).
static func limit_for(away: bool, moving: bool) -> int:
	if away:
		return AWAY
	return 0 if moving else CALM


## Switches the limit on or off, for as long as the program runs.
static func use(limited: bool) -> void:
	on = limited
	Engine.max_fps = 0
