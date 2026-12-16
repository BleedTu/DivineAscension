class_name Parchment
extends RefCounted
## Shared looks for the commander windows (rituals, stats): parchment sections with dark ink, like an old
## ledger. Placeholder styling until the creative lead's UI art exists.

const PAPER: Color = Color(0.85, 0.78, 0.62)
const INK: Color = Color(0.17, 0.12, 0.08)
const FADED_INK: Color = Color(0.45, 0.4, 0.33)
const BAND: Color = Color(0.86, 0.56, 0.46)


## A parchment box holding [param content].
static func box(content: Control) -> PanelContainer:
	var panel: PanelContainer = PanelContainer.new()
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = PAPER
	style.border_color = Color(0.55, 0.46, 0.32)
	style.set_border_width_all(1)
	style.set_corner_radius_all(3)
	style.set_content_margin_all(8)
	panel.add_theme_stylebox_override("panel", style)
	panel.add_child(content)
	return panel


static func label(text: String, color: Color = INK, font_size: int = 16) -> Label:
	var made: Label = Label.new()
	made.text = text
	made.add_theme_color_override("font_color", color)
	made.add_theme_font_size_override("font_size", font_size)
	return made


## A coloured band across a list, naming the group below it.
static func band(text: String) -> PanelContainer:
	var panel: PanelContainer = PanelContainer.new()
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = BAND
	style.content_margin_left = 4
	style.content_margin_top = 1
	style.content_margin_bottom = 1
	panel.add_theme_stylebox_override("panel", style)
	panel.add_child(label(text, Color(0.35, 0.08, 0.04)))
	return panel


## A small portrait of unit [param unit_id] (its sprite, or nothing until art exists).
static func portrait(unit_id: String, side: float = 64.0) -> TextureRect:
	var picture: TextureRect = TextureRect.new()
	picture.texture = PlaceholderArt.smooth_texture("units", unit_id)
	picture.custom_minimum_size = Vector2(side, side)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return picture
