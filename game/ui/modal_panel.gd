class_name ModalPanel
extends Control
## A window in the middle of the screen over a dimmed map: the map cannot be clicked while it is open. Escape
## and Enter close it. Subclasses fill [member body].

## The window's column of contents.
var body: VBoxContainer
var _title: Label


func _ready() -> void:
	visible = false
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim: ColorRect = ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var panel: PanelContainer = PanelContainer.new()
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.075, 0.07, 0.97)
	style.border_color = Color(0.72, 0.64, 0.5)
	style.set_border_width_all(3)
	style.set_corner_radius_all(4)
	style.set_content_margin_all(16)
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)
	body = VBoxContainer.new()
	body.add_theme_constant_override("separation", 8)
	panel.add_child(body)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 24)
	_title.add_theme_color_override("font_color", Color(0.93, 0.86, 0.68))
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(_title)


func set_title(text: String) -> void:
	_title.text = text


func close() -> void:
	visible = false


func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if not visible or key == null or not key.pressed or key.echo:
		return
	if key.physical_keycode in [KEY_ESCAPE, KEY_ENTER, KEY_KP_ENTER]:
		close()
		get_viewport().set_input_as_handled()


## Removes everything below the title.
func clear_body() -> void:
	for child: Node in body.get_children():
		if child != _title:
			body.remove_child(child)
			child.queue_free()


## A section header: a dark bar with centred text.
static func header(text: String, color: Color = Color(0.93, 0.86, 0.68)) -> PanelContainer:
	var bar: PanelContainer = PanelContainer.new()
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.2, 0.19, 0.18)
	style.set_corner_radius_all(4)
	style.set_content_margin_all(4)
	bar.add_theme_stylebox_override("panel", style)
	var label: Label = Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 18)
	label.add_theme_color_override("font_color", color)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bar.add_child(label)
	return bar


static func button(text: String, action: Callable) -> Button:
	var made: Button = Button.new()
	made.text = text
	made.focus_mode = Control.FOCUS_NONE
	made.pressed.connect(action)
	return made
