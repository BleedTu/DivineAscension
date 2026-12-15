class_name MiniIcon
extends Control
## A small drawn icon: crossed swords (a battle, kills) or a grave (the fallen), until real icons are drawn.

enum Kind { SWORDS, GRAVE }

var kind: Kind = Kind.SWORDS
var color: Color = Color(0.85, 0.85, 0.8)


static func make(icon: Kind, size_px: float = 18.0, tint: Color = Color(0.85, 0.85, 0.8)) -> MiniIcon:
	var made: MiniIcon = MiniIcon.new()
	made.kind = icon
	made.color = tint
	made.custom_minimum_size = Vector2(size_px, size_px)
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return made


func _draw() -> void:
	draw_icon(self, kind, Rect2(Vector2.ZERO, size), color)


## Draws icon [param icon] into [param rect] of [param item].
static func draw_icon(item: CanvasItem, icon: Kind, rect: Rect2, tint: Color) -> void:
	var s: float = minf(rect.size.x, rect.size.y)
	var o: Vector2 = rect.get_center() - Vector2(s, s) * 0.5
	var line: float = maxf(1.5, s * 0.09)
	var shade: Color = Color(0, 0, 0, 0.7)
	match icon:
		Kind.SWORDS:
			for flip: float in [0.0, 1.0]:
				var tip: Vector2 = o + Vector2(lerpf(0.1, 0.9, flip), 0.1) * s
				var hilt: Vector2 = o + Vector2(lerpf(0.82, 0.18, flip), 0.82) * s
				var along: Vector2 = (hilt - tip).normalized()
				var across: Vector2 = Vector2(-along.y, along.x)
				var guard: Vector2 = hilt - along * s * 0.16
				item.draw_line(tip, hilt, shade, line + 2.0)
				item.draw_line(tip, guard, tint, line)
				item.draw_line(guard - across * s * 0.13, guard + across * s * 0.13, Color(0.75, 0.55, 0.3), line)
				item.draw_line(guard, hilt + along * s * 0.06, Color(0.5, 0.33, 0.2), line)
		Kind.GRAVE:
			item.draw_arc(o + Vector2(0.5, 1.02) * s, s * 0.42, PI, TAU, 12, tint.darkened(0.3), line * 1.4)
			item.draw_line(o + Vector2(0.5, 0.12) * s, o + Vector2(0.5, 0.78) * s, tint, line)
			item.draw_line(o + Vector2(0.3, 0.32) * s, o + Vector2(0.7, 0.32) * s, tint, line)
