class_name ResourceIcon
extends Control
## A resource's icon: assets/resources/<resource id>.png when it exists, else a placeholder drawn here (a coin for
## gold, an ingot for iron, a sun for radiance, a dark moon for umbra, a star for divinity, a gem for anything else).

const ART_KIND: String = "resources"

var resource_id: String = ""


static func make(id: String, side: float = 22.0) -> ResourceIcon:
	var icon: ResourceIcon = ResourceIcon.new()
	icon.resource_id = id
	icon.custom_minimum_size = Vector2(side, side)
	icon.mouse_filter = Control.MOUSE_FILTER_PASS
	icon.tooltip_text = Economy.resource_name(id).capitalize()
	return icon


## A row of amounts, each an icon and its number ("[coin] 35  [ingot] 4"); "free" when there are none.
static func amounts(costs: Dictionary[String, int], ink: Color, font_size: int = 16, side: float = 20.0) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for id: String in costs:
		if costs[id] == 0:
			continue
		row.add_child(make(id, side))
		var number: Label = Parchment.label("%d" % costs[id], ink, font_size)
		number.custom_minimum_size = Vector2(30, 0)
		row.add_child(number)
	if row.get_child_count() == 0:
		row.add_child(Parchment.label(Lang.t("free"), ink, font_size))
	return row


func _draw() -> void:
	var art: Texture2D = PlaceholderArt.texture(ART_KIND, resource_id)
	var box: Rect2 = Rect2(Vector2.ZERO, size)
	if art != null:
		draw_texture_rect(art, box, false)
		return
	var middle: Vector2 = size * 0.5
	var radius: float = minf(size.x, size.y) * 0.42
	var outline: Color = Color(0.12, 0.08, 0.05, 0.85)
	match resource_id:
		"gold":
			draw_circle(middle, radius, Color(0.95, 0.78, 0.25))
			draw_circle(middle, radius * 0.68, Color(0.85, 0.64, 0.12))
			draw_arc(middle, radius, 0.0, TAU, 24, outline, 1.2, true)
		"iron":
			var ingot: PackedVector2Array = PackedVector2Array([middle + Vector2(-radius, radius * 0.45),
				middle + Vector2(radius, radius * 0.45), middle + Vector2(radius * 0.6, -radius * 0.45),
				middle + Vector2(-radius * 0.6, -radius * 0.45)])
			draw_colored_polygon(ingot, Color(0.62, 0.65, 0.7))
			ingot.append(ingot[0])
			draw_polyline(ingot, outline, 1.2, true)
		"radiance":
			for ray: int in 8:
				var angle: float = ray * TAU / 8.0
				draw_line(middle + Vector2.from_angle(angle) * radius * 0.55, middle + Vector2.from_angle(angle) * radius * 1.1,
					Color(1.0, 0.85, 0.35), 1.6, true)
			draw_circle(middle, radius * 0.55, Color(1.0, 0.95, 0.6))
		"umbra":
			draw_circle(middle, radius, Color(0.45, 0.25, 0.6))
			draw_circle(middle + Vector2(radius * 0.4, -radius * 0.25), radius * 0.8, Color(0.12, 0.06, 0.18))
			draw_arc(middle, radius, 0.0, TAU, 24, outline, 1.0, true)
		"divinity":
			var star: PackedVector2Array = PackedVector2Array()
			for point: int in 10:
				var reach: float = radius * (1.1 if point % 2 == 0 else 0.45)
				star.append(middle + Vector2.from_angle(point * TAU / 10.0 - PI * 0.5) * reach)
			draw_colored_polygon(star, Color(0.95, 0.95, 1.0))
			star.append(star[0])
			draw_polyline(star, Color(0.4, 0.45, 0.7), 1.0, true)
		_:
			# A gem in a colour picked by the name, the same each time.
			var hue: float = float(hash(resource_id) & 0xffff) / 0xffff
			var gem: PackedVector2Array = PackedVector2Array([middle + Vector2(0, -radius), middle + Vector2(radius, -radius * 0.2),
				middle + Vector2(0, radius), middle + Vector2(-radius, -radius * 0.2)])
			draw_colored_polygon(gem, Color.from_hsv(hue, 0.65, 0.9))
			gem.append(gem[0])
			draw_polyline(gem, outline, 1.2, true)
