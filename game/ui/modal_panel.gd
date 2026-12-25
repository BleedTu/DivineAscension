class_name ModalPanel
extends Control
## A window in the middle of the screen over a field of stars that hides the map ([Starfield]): the map cannot be
## clicked, scrolled or zoomed while it is open. Escape and Enter close it. Subclasses fill [member body].

## The group every window is in ([method any_open]).
const GROUP: String = "modal_panels"

## Largest size of a window with [member fixed_size]; it takes less on a small screen.
const MAX_FIXED: Vector2 = Vector2(1150, 820)
## Share of the screen a window with [member fixed_size] takes at most.
const SCREEN_SHARE: float = 0.92

## The window's column of contents.
var body: VBoxContainer
## When set before the window enters the tree: it keeps one size (most of the screen, at most
## [constant MAX_FIXED]) whatever it shows, its body scrolls, and the title and [member footer] stay in place.
var fixed_size: bool = false
## Below the scrolling body of a window with [member fixed_size] (its buttons); null otherwise.
var footer: HBoxContainer
var _title: Label
var _panel: PanelContainer
var _scroll: ScrollContainer


func _ready() -> void:
	visible = false
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_to_group(GROUP)
	add_child(Starfield.new())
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
	_panel = panel
	body = VBoxContainer.new()
	body.add_theme_constant_override("separation", 8)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 24)
	_title.add_theme_color_override("font_color", Color(0.93, 0.86, 0.68))
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if not fixed_size:
		panel.add_child(body)
		body.add_child(_title)
		return
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	panel.add_child(column)
	column.add_child(_title)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_scroll)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(body)
	footer = HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_CENTER
	footer.add_theme_constant_override("separation", 16)
	column.add_child(footer)
	get_viewport().size_changed.connect(_fit)
	_fit()


## Sizes a window with [member fixed_size] to the screen.
func _fit() -> void:
	var screen: Vector2 = get_viewport_rect().size
	_panel.custom_minimum_size = Vector2(minf(MAX_FIXED.x, screen.x * SCREEN_SHARE), minf(MAX_FIXED.y, screen.y * SCREEN_SHARE))


## Whether a window is open: the map's camera stays still meanwhile.
static func any_open(tree: SceneTree) -> bool:
	for node: Node in tree.get_nodes_in_group(GROUP):
		var window: CanvasItem = node as CanvasItem
		if window != null and window.is_visible_in_tree():
			return true
	return false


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


## Removes everything below the title (and the footer's buttons), back at the top.
func clear_body() -> void:
	for child: Node in body.get_children():
		if child != _title:
			body.remove_child(child)
			child.queue_free()
	if footer != null:
		for child: Node in footer.get_children():
			footer.remove_child(child)
			child.queue_free()
	if _scroll != null:
		_scroll.scroll_vertical = 0


## Adds [param inside], [param wide] pixels wide, which scrolls when the window would not fit the screen.
func add_scrolled(inside: Control, wide: float) -> ScrollContainer:
	inside.custom_minimum_size = Vector2(wide, 0)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.add_child(inside)
	body.add_child(scroll)
	_fit_scroll(scroll, inside, wide)
	# Texts of several lines know their height only once laid out.
	inside.minimum_size_changed.connect(_fit_scroll.bind(scroll, inside, wide))
	return scroll


## The title and the buttons take about 140 px.
func _fit_scroll(scroll: ScrollContainer, inside: Control, wide: float) -> void:
	var room: float = maxf(get_viewport_rect().size.y - 140.0, 200.0)
	scroll.custom_minimum_size = Vector2(wide + 14.0, minf(inside.get_combined_minimum_size().y + 4.0, room))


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


## The button that closes a window.
static func exit_button(action: Callable) -> Button:
	var made: Button = button(Lang.t("Exit (Esc)"), action)
	made.custom_minimum_size = Vector2(150, 38)
	solid(made)
	return made


## Makes [param of] look like a button to press: a brown plate with a light edge, lighter under the mouse.
static func solid(of: Button) -> void:
	of.flat = false
	for state: String in ["normal", "hover", "pressed", "disabled"]:
		var plate: StyleBoxFlat = StyleBoxFlat.new()
		plate.bg_color = {"normal": Color("5a4a30"), "hover": Color("75603c"), "pressed": Color("43361f"), "disabled": Color("332c22")}[state]
		plate.border_color = Color("5c5140") if state == "disabled" else Color("d8bf82")
		plate.set_border_width_all(2)
		plate.set_corner_radius_all(5)
		plate.set_content_margin_all(6)
		of.add_theme_stylebox_override(state, plate)
	of.add_theme_color_override("font_color", Color("f2e6c4"))
	of.add_theme_color_override("font_hover_color", Color.WHITE)
	of.add_theme_color_override("icon_disabled_color", Color(1, 1, 1, 0.3))
