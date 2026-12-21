class_name ResourceIcon
extends Control
## A resource's icon: assets/resources/<resource id>.png when it exists, else a placeholder drawn here (a coin,
## a sheaf, a log, a rock, an ingot, gems in their colours, a dark moon for umbra; a gem for anything else).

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
		"food":
			# A sheaf: three stalks with grains.
			for stalk: int in 3:
				var top: Vector2 = middle + Vector2((stalk - 1) * radius * 0.6, -radius)
				draw_line(middle + Vector2(0, radius), top, outline, 3.2, true)
				draw_line(middle + Vector2(0, radius), top, Color(0.8, 0.62, 0.22), 1.6, true)
				for grain: int in 3:
					draw_circle(top.lerp(middle + Vector2(0, radius), grain * 0.17), radius * 0.28, outline)
					draw_circle(top.lerp(middle + Vector2(0, radius), grain * 0.17), radius * 0.2, Color(0.97, 0.82, 0.38))
		"wood":
			draw_line(middle + Vector2(-radius * 0.75, radius * 0.35), middle + Vector2(radius * 0.5, -radius * 0.35), outline, radius * 1.05, true)
			draw_line(middle + Vector2(-radius * 0.75, radius * 0.35), middle + Vector2(radius * 0.5, -radius * 0.35), Color(0.5, 0.32, 0.16), radius * 0.85, true)
			draw_circle(middle + Vector2(radius * 0.5, -radius * 0.35), radius * 0.46, Color(0.86, 0.68, 0.42))
			draw_arc(middle + Vector2(radius * 0.5, -radius * 0.35), radius * 0.22, 0.0, TAU, 12, Color(0.5, 0.32, 0.16), 1.0, true)
		"stone":
			var rock: PackedVector2Array = PackedVector2Array([middle + Vector2(-radius, radius * 0.6), middle + Vector2(-radius * 0.7, -radius * 0.3),
				middle + Vector2(-radius * 0.05, -radius * 0.8), middle + Vector2(radius * 0.75, -radius * 0.35), middle + Vector2(radius, radius * 0.6)])
			draw_colored_polygon(rock, Color(0.68, 0.66, 0.62))
			draw_line(rock[2], middle + Vector2(radius * 0.1, radius * 0.1), Color(0.48, 0.46, 0.43), 1.2, true)
			draw_line(middle + Vector2(radius * 0.1, radius * 0.1), rock[4], Color(0.48, 0.46, 0.43), 1.2, true)
			rock.append(rock[0])
			draw_polyline(rock, outline, 1.2, true)
		"red_gems":
			_draw_gem(middle, radius, Color(0.88, 0.16, 0.2), outline)
		"green_gems":
			_draw_gem(middle, radius, Color(0.16, 0.74, 0.36), outline)
		"blue_gems":
			_draw_gem(middle, radius, Color(0.22, 0.48, 0.95), outline)
		"white_gems":
			_draw_gem(middle, radius, Color(0.9, 0.94, 1.0), outline)
		"umbra":
			draw_circle(middle, radius, Color(0.45, 0.25, 0.6))
			draw_circle(middle + Vector2(radius * 0.4, -radius * 0.25), radius * 0.8, Color(0.12, 0.06, 0.18))
			draw_arc(middle, radius, 0.0, TAU, 24, outline, 1.0, true)
		_:
			# A gem in a colour picked by the name, the same each time.
			_draw_gem(middle, radius, Color.from_hsv(float(hash(resource_id) & 0xffff) / 0xffff, 0.65, 0.9), outline)


## A cut gem: a flat top, a point below, its left side lit.
func _draw_gem(middle: Vector2, radius: float, colour: Color, outline: Color) -> void:
	var gem: PackedVector2Array = PackedVector2Array([middle + Vector2(-radius * 0.55, -radius * 0.8), middle + Vector2(radius * 0.55, -radius * 0.8),
		middle + Vector2(radius, -radius * 0.15), middle + Vector2(0, radius), middle + Vector2(-radius, -radius * 0.15)])
	draw_colored_polygon(gem, colour)
	draw_colored_polygon(PackedVector2Array([gem[0], middle + Vector2(-radius * 0.2, -radius * 0.15), gem[3], gem[4]]), colour.lightened(0.35))
	draw_line(gem[4], gem[2], colour.darkened(0.3), 1.0, true)
	gem.append(gem[0])
	draw_polyline(gem, outline, 1.2, true)
