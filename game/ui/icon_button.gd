class_name IconButton
extends Button
## A small square button with an icon instead of words: what it does is said when the mouse rests on it (its name, its key and
## one or two short sentences). Lit gold while what it stands for is on. Icons are "ui" pictures ([PlaceholderArt]).

const BACKDROP: Color = Color(0.165, 0.153, 0.137, 0.95)
const EDGE: Color = Color(0.29, 0.26, 0.22)
const GOLD: Color = Color(0.945, 0.784, 0.294)
const GREEN: Color = Color(0.44, 0.86, 0.42)
const KEY_FONT: int = 9
## How wide the explanation may be.
const TIP_WIDTH: float = 260.0

## The explanation made last.
static var _shown: Control

var icon_id: String = ""
## Its name, its key ("" for none) and what it does.
var title: String = ""
var key: String = ""
var about: String = ""
var lit: bool = false:
	set(value):
		lit = value
		queue_redraw()
## Offered now: framed green, the next thing one would press.
var ready_to_go: bool = false:
	set(value):
		ready_to_go = value
		queue_redraw()
## A word in its corner ("x3").
var mark: String = "":
	set(value):
		mark = value
		queue_redraw()


## A button with icon [param icon_name], [param side] wide, calling [param action].
static func make(icon_name: String, side: float, action: Callable) -> IconButton:
	var button: IconButton = IconButton.new()
	button.icon_id = icon_name
	button.setup(Vector2.ONE * side, action)
	return button


func setup(at_size: Vector2, action: Callable) -> void:
	custom_minimum_size = at_size
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	focus_mode = Control.FOCUS_NONE
	for style: String in ["normal", "hover", "pressed", "disabled", "hover_pressed", "focus"]:
		add_theme_stylebox_override(style, StyleBoxEmpty.new())
	if action.is_valid():
		pressed.connect(action)


## Sets what is shown when the mouse rests on it: [param named], the key and [param explained] in a sentence.
func explain(named: String, explained: String, with_key: String = "") -> IconButton:
	title = named
	about = explained
	key = with_key
	tooltip_text = "%s\n%s" % [named, explained]
	queue_redraw()
	return self


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_ENTER or what == NOTIFICATION_MOUSE_EXIT:
		queue_redraw()


func _draw() -> void:
	var box: Rect2 = Rect2(Vector2.ZERO, size)
	var edge: Color = GREEN if ready_to_go and not disabled else (GOLD if lit else EDGE)
	draw_rect(box, BACKDROP.lerp(edge, 0.18) if lit or (ready_to_go and not disabled) else BACKDROP)
	_draw_picture(box.grow(-4.0), 0.35 if disabled else 1.0)
	if is_hovered() and not disabled:
		draw_rect(box, Color(1, 1, 1, 0.1))
	draw_rect(box.grow(-1.0), edge if not is_hovered() or disabled or lit else edge.lightened(0.4), false, 2.0 if lit or ready_to_go else 1.0)
	if not key.is_empty():
		_draw_badge(key, box.end + Vector2(2.0, 3.0), KEY_FONT, GOLD)
	if not mark.is_empty():
		_draw_badge(mark, Vector2(box.end.x + 2.0, 10.0), KEY_FONT, Color.WHITE)


## Draws what it stands for into [param box], [param solid] faint when it cannot be pressed.
func _draw_picture(box: Rect2, solid: float) -> void:
	var art: Texture2D = PlaceholderArt.texture("ui", icon_id)
	if art != null:
		var side: float = minf(box.size.x, box.size.y)
		draw_texture_rect(art, Rect2(box.get_center() - Vector2.ONE * side * 0.5, Vector2.ONE * side), false, Color(1, 1, 1, solid))


## [param words] on a dark label whose bottom right corner is [param corner].
func _draw_badge(words: String, corner: Vector2, font_size: int, color: Color) -> void:
	var font: Font = get_theme_default_font()
	var wide: float = font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x + 5.0
	var badge: Rect2 = Rect2(corner - Vector2(wide, font_size + 2.0), Vector2(wide, font_size + 2.0))
	draw_rect(badge, Color(0, 0, 0, 0.9))
	draw_string(font, badge.position + Vector2(2.5, font_size - 0.5), words, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(color, 0.45 if disabled else 1.0))


func _make_custom_tooltip(_for_text: String) -> Object:
	return tip(title, about, key)


## The box that explains something: [param named], [param explained] and the key [param with_key] ("" for none).
static func tip(named: String, explained: String, with_key: String = "") -> Control:
	var rows: VBoxContainer = VBoxContainer.new()
	rows.add_theme_constant_override("separation", 2)
	var head: HBoxContainer = HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	head.add_child(_line(named, 15, Color(0.95, 0.92, 0.85)))
	if not with_key.is_empty():
		head.add_child(_line(with_key, 15, GOLD))
	rows.add_child(head)
	if not explained.is_empty():
		var told: Label = _line(explained, 13, Color(0.8, 0.77, 0.68))
		var wide: float = 0.0
		for part: String in explained.split("\n"):
			wide = maxf(wide, ThemeDB.fallback_font.get_string_size(part, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 2.0)
		told.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		told.custom_minimum_size = Vector2(minf(wide, TIP_WIDTH), 0)
		rows.add_child(told)
	# On a solid ground of its own: it may lie over other icons.
	var panel: PanelContainer = PanelContainer.new()
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.09, 0.085, 0.08)
	style.border_color = Color(0.45, 0.38, 0.24)
	style.set_border_width_all(1)
	style.content_margin_left = 9.0
	style.content_margin_right = 9.0
	style.content_margin_top = 5.0
	style.content_margin_bottom = 6.0
	panel.add_theme_stylebox_override("panel", style)
	panel.add_child(rows)
	_shown = panel
	return panel


## Whether an icon is being explained right now.
static func is_explaining() -> bool:
	return is_instance_valid(_shown) and _shown.is_visible_in_tree()


## A small green plus on [param item], [param side] wide, its middle at [param middle]: this unit can join.
static func draw_plus(item: CanvasItem, middle: Vector2, side: float) -> void:
	var arm: float = side * 0.36
	for grown: float in [1.5, 0.0] as Array[float]:
		var color: Color = Color(0.1, 0.08, 0.05) if grown > 0.0 else Color(0.44, 0.9, 0.42)
		item.draw_rect(Rect2(middle - Vector2(side, arm) * 0.5, Vector2(side, arm)).grow(grown), color)
		item.draw_rect(Rect2(middle - Vector2(arm, side) * 0.5, Vector2(arm, side)).grow(grown), color)


static func _line(words: String, font_size: int, color: Color) -> Label:
	var label: Label = Label.new()
	label.text = words
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label
