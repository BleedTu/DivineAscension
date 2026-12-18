class_name TraitIcon
extends Button
## One trait as an icon in the stats window: its picture (assets/traits/<icon>.png), or until one exists a
## lettered placeholder; framed green for a boon, red for a flaw, and the months left in the corner for a trait
## held for a time. Hovering shows its name and description; pressing it is handled by the window (it opens the
## trait's full effects).

const SIDE: float = 36.0
const BOON: Color = Color(0.45, 0.8, 0.4)
const FLAW: Color = Color(0.92, 0.4, 0.35)

var trait_def: TraitDef
var months: int = 0
var _art: Texture2D


static func create(def: TraitDef, months_left: int) -> TraitIcon:
	var made: TraitIcon = TraitIcon.new()
	made.trait_def = def
	made.months = months_left
	made._art = PlaceholderArt.texture("traits", def.icon)
	made.custom_minimum_size = Vector2(SIDE, SIDE)
	made.flat = true
	made.toggle_mode = true
	made.focus_mode = Control.FOCUS_NONE
	made.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var tip: String = def.name
	if months_left > Traits.FOREVER:
		tip += " " + Lang.n("(%d month left)", "(%d months left)", months_left) % months_left
	if not def.description.is_empty():
		tip += "\n" + def.description
	made.tooltip_text = tip + "\n" + Lang.t("Click for its full effects.")
	return made


func _draw() -> void:
	var box: Rect2 = Rect2(Vector2.ZERO, size)
	var edge: Color = BOON if trait_def.good else FLAW
	draw_rect(box, Color(0.1, 0.09, 0.08, 0.9))
	if _art != null:
		draw_texture_rect(_art, box.grow(-3.0), false)
	else:
		draw_rect(box.grow(-3.0), edge.darkened(0.6))
		var font: Font = get_theme_default_font()
		var letters: String = _initials(trait_def.name)
		var font_size: int = 15
		var width: float = font.get_string_size(letters, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		draw_string(font, Vector2((size.x - width) * 0.5, size.y * 0.5 + font_size * 0.36), letters,
			HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, edge.lightened(0.45))
	var lit: bool = button_pressed or is_hovered()
	draw_rect(box.grow(-1.0), edge.lightened(0.35) if lit else edge, false, 2.0 if lit else 1.5)
	if months > Traits.FOREVER:
		var font_small: Font = get_theme_default_font()
		var count: String = str(months)
		var text_size: Vector2 = font_small.get_string_size(count, HORIZONTAL_ALIGNMENT_LEFT, -1, 12)
		var badge: Rect2 = Rect2(size.x - text_size.x - 5.0, size.y - 15.0, text_size.x + 5.0, 15.0)
		draw_rect(badge, Color(0, 0, 0, 0.75))
		draw_string(font_small, Vector2(badge.position.x + 2.5, size.y - 3.0), count, HORIZONTAL_ALIGNMENT_LEFT, -1, 12,
			Color(0.95, 0.9, 0.7))


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_ENTER or what == NOTIFICATION_MOUSE_EXIT:
		queue_redraw()


## "FS" for Forest stride, "Fl" for Flying (two letters, so Flying and Fearless differ).
static func _initials(words_of: String) -> String:
	var words: PackedStringArray = words_of.split(" ", false)
	if words.size() == 1:
		return words[0].left(1).to_upper() + words[0].substr(1, 1).to_lower()
	var letters: String = ""
	for word: String in words.slice(0, 2):
		letters += word.left(1).to_upper()
	return letters
