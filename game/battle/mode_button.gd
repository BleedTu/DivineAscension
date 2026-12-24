class_name ModeButton
extends IconButton
## The switch at the left of the bar under your troops ([ArmyBar]): one rounded button with the icons of both modes and a line
## between them. A gold light lies on the mode you are in and slides over to the other when it is switched, while the icon it
## leaves turns grey. Troop mode: a click moves units between your armies; Position mode: a click chooses units and places them.

const SIZE: Vector2 = Vector2(94, 46)
const ROUND: float = 11.0
## How long the light takes from one side to the other, in seconds.
const SLIDE: float = 0.2
## Not drawn for so long (the screen was closed), the light is where it belongs at once.
const FORGET: float = 0.4
const ICONS: PackedStringArray = ["mode_troops", "mode_positions"]

## Whether Troop mode is on.
var troops: bool = true

## Where the light is: 0 on the left, 1 on the right; and when it was drawn last. Shared, as the bar makes its buttons anew at
## every change.
static var _light: float = 0.0
static var _seen: int = -100000
static var _grey: Dictionary[String, ImageTexture] = {}


## [param troop_mode]: Troop mode is on; [param able]: it can be switched.
static func of(troop_mode: bool, able: bool, action: Callable) -> ModeButton:
	var button: ModeButton = ModeButton.new()
	button.troops = troop_mode
	button.setup(SIZE, action)
	button.disabled = not able
	if not able:
		button.explain(Lang.t("Position mode"), Lang.t("An army waiting to attack cannot swap units."), Lang.t("Space"))
	elif troop_mode:
		button.explain(Lang.t("Troop mode"), Lang.t("A click moves units into the gold army or out of it.") + "\n"
			+ Lang.t("Press to choose where they stand."), Lang.t("Space"))
	else:
		button.explain(Lang.t("Position mode"), Lang.t("Click units to choose them, then a square to place them.") + "\n"
			+ Lang.t("Press to move units between armies."), Lang.t("Space"))
	return button


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	var goal: float = 0.0 if troops else 1.0
	if Time.get_ticks_msec() - _seen > roundi(FORGET * 1000.0) and _light != goal:
		_light = goal
		queue_redraw()
	if _light != goal:
		# Switching remakes the field: that one long frame must not swallow the slide.
		_light = move_toward(_light, goal, minf(delta, 1.0 / 30.0) / SLIDE)
		queue_redraw()
	_seen = Time.get_ticks_msec()


func _draw() -> void:
	var whole: Rect2 = Rect2(Vector2.ZERO, size)
	var at: float = _light * _light * (3.0 - 2.0 * _light)
	draw_style_box(_box(BACKDROP, EDGE.lightened(0.25), 1, ROUND, ROUND), whole)
	# The light has the button's round corners only on the side it lies on.
	var half: float = size.x * 0.5
	draw_style_box(_box(BACKDROP.lerp(GOLD, 0.3), GOLD, 2, lerpf(ROUND, 2.0, at), lerpf(2.0, ROUND, at)), Rect2(half * at, 0.0, half, size.y))
	draw_rect(Rect2(half - 0.5, 1.0, 1.0, size.y - 2.0), EDGE.lightened(0.25))
	for index: int in 2:
		var on: float = 1.0 - at if index == 0 else at
		var middle: Vector2 = Vector2(half * (index + 0.5), size.y * 0.5)
		var side: float = lerpf(30.0, 37.0, on)
		var box: Rect2 = Rect2(middle - Vector2.ONE * side * 0.5, Vector2.ONE * side)
		var grey: Texture2D = _greyed(ICONS[index])
		if grey != null and on < 1.0:
			draw_texture_rect(grey, box, false, Color(1, 1, 1, (0.2 if disabled else (0.75 if is_hovered() else 0.5)) * (1.0 - on)))
		var art: Texture2D = PlaceholderArt.texture("ui", ICONS[index])
		if art != null and on > 0.0:
			draw_texture_rect(art, box, false, Color(1, 1, 1, on))
	# The key in the middle, under the line, where it covers no icon.
	var wide: float = get_theme_default_font().get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, KEY_FONT).x + 5.0
	_draw_badge(key, Vector2(half + wide * 0.5, size.y + 4.0), KEY_FONT, GOLD)


static func _box(back: Color, edge: Color, wide: int, left: float, right: float) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = back
	box.border_color = edge
	box.set_border_width_all(wide)
	box.corner_radius_top_left = roundi(left)
	box.corner_radius_bottom_left = roundi(left)
	box.corner_radius_top_right = roundi(right)
	box.corner_radius_bottom_right = roundi(right)
	return box


## The icon [param icon_name] without its colours.
static func _greyed(icon_name: String) -> Texture2D:
	if not _grey.has(icon_name):
		var art: Texture2D = PlaceholderArt.texture("ui", icon_name)
		if art == null:
			return null
		var image: Image = art.get_image()
		if image.is_compressed():
			image.decompress()
		image.clear_mipmaps()
		image.convert(Image.FORMAT_RGBA8)
		image.adjust_bcs(0.9, 1.0, 0.0)
		image.generate_mipmaps()
		_grey[icon_name] = ImageTexture.create_from_image(image)
	return _grey[icon_name]
