class_name ModeButton
extends IconButton
## The switch at the left of the bar under your troops ([ArmyBar]): one button with the icons of both modes, the one you are in
## lit gold. Troop mode: a click moves units between your armies; Position mode: a click chooses units and places them.

const SIZE: Vector2 = Vector2(94, 46)
const ICONS: PackedStringArray = ["mode_troops", "mode_positions"]

## Whether Troop mode is on.
var troops: bool = true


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


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BACKDROP)
	for index: int in 2:
		var half: Rect2 = Rect2(size.x * 0.5 * index, 0.0, size.x * 0.5, size.y)
		var on: bool = troops == (index == 0)
		if on:
			draw_rect(half, BACKDROP.lerp(GOLD, 0.18))
		var art: Texture2D = PlaceholderArt.texture("ui", ICONS[index])
		if art != null:
			var side: float = minf(half.size.x, half.size.y) - 9.0
			draw_texture_rect(art, Rect2(half.get_center() - Vector2.ONE * side * 0.5, Vector2.ONE * side), false,
				Color(1, 1, 1, 1.0 if on else (0.18 if disabled else (0.75 if is_hovered() else 0.42))))
		if on:
			draw_rect(half.grow(-1.0), GOLD, false, 2.0)
	draw_rect(Rect2(Vector2.ZERO, size).grow(-0.5), EDGE.lightened(0.25), false, 1.0)
	_draw_badge(key, size + Vector2(2.0, 3.0), KEY_FONT, GOLD)
