class_name WheelScroll
extends ScrollContainer
## A menu that scrolls with the mouse wheel wherever the mouse is on it, also on its cards and between them. The wheel never goes
## through it to the map or the battlefield, which would zoom: not at the end of the menu either, nor when all of it fits.

## How far one notch of the wheel goes, in pixels.
var step: float = 60.0
## It scrolls sideways, else up and down.
var sideways: bool = false


## A menu scrolling [param to_the_side] or up and down, [param by] pixels a notch.
func setup(to_the_side: bool, by: float) -> void:
	sideways = to_the_side
	step = by
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_force_pass_scroll_events = false
	if to_the_side:
		vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	else:
		horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED


func _gui_input(event: InputEvent) -> void:
	if wheel(event):
		accept_event()


## Scrolls when [param event] is a turn of the wheel; false for anything else.
func wheel(event: InputEvent) -> bool:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click == null:
		return false
	var way: int = 0
	match click.button_index:
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_LEFT:
			way = -1
		MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_RIGHT:
			way = 1
		_:
			return false
	if click.pressed:
		var by: int = roundi(way * step * (click.factor if click.factor > 0.0 else 1.0))
		if sideways:
			scroll_horizontal += by
		else:
			scroll_vertical += by
	return true


## Goes back to [param to] (as it was before its cards were made anew; below 0: stays), then as far as needed to show [param card]
## (null: none), once the cards have their places, which takes the containers in it [param later] turns.
func settle(to: int, card: Control, later: int = 3) -> void:
	_settle_later.call_deferred(to, card.get_instance_id() if card != null else 0, later)


func _settle_later(to: int, card_id: int, later: int) -> void:
	if later > 1:
		_settle_later.call_deferred(to, card_id, later - 1)
		return
	var card: Control = instance_from_id(card_id) as Control if is_instance_id_valid(card_id) else null
	if to >= 0 and sideways:
		scroll_horizontal = to
	elif to >= 0:
		scroll_vertical = to
	if card != null and is_ancestor_of(card):
		ensure_control_visible(card)
