class_name RebellionBars
extends HBoxContainer
## The bars of all rebellions the player fights ([RebellionBar]) side by side, the oldest at the right, beside the inspector.

signal goto_requested(pos: WorldPos)
## The window about the rebels of seat [param seat] is wanted.
signal window_requested(seat: int)

var _bars: Array[RebellionBar] = []


func _ready() -> void:
	add_theme_constant_override("separation", 4)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func refresh() -> void:
	var seats: Array[PlayerState] = Rebellions.all_against(Game.core.state, Game.core.state.current().id)
	while _bars.size() < seats.size():
		var bar: RebellionBar = RebellionBar.new()
		_bars.append(bar)
		add_child(bar)
		move_child(bar, 0)
		bar.goto_requested.connect(func(pos: WorldPos) -> void: goto_requested.emit(pos))
		bar.window_requested.connect(func() -> void: window_requested.emit(bar.seat))
	for index: int in _bars.size():
		_bars[index].seat = seats[index].id if index < seats.size() else RebellionBar.NONE
		_bars[index].refresh()
	visible = not seats.is_empty()
