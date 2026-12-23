class_name PopulationGraph
extends Control
## How many people lived in a region at the start of each of the last months ([member RegionMap.Region.history]) as a
## line; the mouse on it shows a month and its number.

const LINE: Color = Color(0.16, 0.36, 0.62)
const FILL: Color = Color(0.16, 0.36, 0.62, 0.16)
const GRID: Color = Color(0.17, 0.12, 0.08, 0.18)
const LEFT: float = 44.0
const FOOT: float = 20.0
const HEAD: float = 8.0
const FONT_SIZE: int = 12

## This month's last.
var numbers: PackedInt32Array = PackedInt32Array():
	set(value):
		numbers = value
		queue_redraw()
var _hover: int = -1


func _ready() -> void:
	mouse_exited.connect(func() -> void: _point_at(-1))


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_point_at(index_at((event as InputEventMouseMotion).position.x))


func _point_at(index: int) -> void:
	if index != _hover:
		_hover = index
		queue_redraw()


## Which month is nearest to [param x]; -1: none.
func index_at(x: float) -> int:
	if numbers.size() < 2:
		return numbers.size() - 1
	return clampi(roundi((x - LEFT) / (size.x - LEFT - 8.0) * (numbers.size() - 1)), 0, numbers.size() - 1)


## The month of [member numbers] [param index] in words.
func month_of(index: int) -> String:
	var turn: int = maxi(Game.core.state.turn - (numbers.size() - 1 - index), 0)
	return Lang.t("%s, Year %d") % [Game.content.month_for_turn(turn).name, Game.content.year_for_turn(turn)]


## The lowest and highest number the graph reaches: some room around the line, which would otherwise look steep when
## nothing much changes.
func span() -> Vector2i:
	var low: int = numbers[0]
	var high: int = numbers[0]
	for number: int in numbers:
		low = mini(low, number)
		high = maxi(high, number)
	var room: int = maxi(ceili((high - low) * 0.15), maxi(ceili(high * 0.05), 5))
	return Vector2i(maxi(low - room, 0), high + room)


func _draw() -> void:
	if numbers.is_empty():
		_write(Vector2(8, size.y * 0.5), Lang.t("Nothing is remembered yet."))
		return
	var reach: Vector2i = span()
	var area: Rect2 = Rect2(LEFT, HEAD, size.x - LEFT - 8.0, size.y - HEAD - FOOT)
	for step: int in 3:
		var y: float = area.position.y + area.size.y * step / 2.0
		draw_line(Vector2(area.position.x, y), Vector2(area.end.x, y), GRID, 1.0)
		_write(Vector2(0, y + 4.0), "%d" % roundi(lerpf(reach.y, reach.x, step / 2.0)))
	var line: PackedVector2Array = PackedVector2Array()
	for index: int in numbers.size():
		var along: float = float(index) / (numbers.size() - 1) if numbers.size() > 1 else 1.0
		line.append(Vector2(area.position.x + area.size.x * along,
			area.end.y - area.size.y * (numbers[index] - reach.x) / float(reach.y - reach.x)))
	if line.size() > 1:
		var filled: PackedVector2Array = line.duplicate()
		filled.append_array([Vector2(area.end.x, area.end.y), Vector2(area.position.x, area.end.y)])
		draw_colored_polygon(filled, FILL)
		draw_polyline(line, LINE, 2.0, true)
	var shown: int = _hover if _hover >= 0 and _hover < numbers.size() else numbers.size() - 1
	draw_line(Vector2(line[shown].x, area.position.y), Vector2(line[shown].x, area.end.y), GRID, 1.0)
	draw_circle(line[shown], 3.5, LINE)
	_write(Vector2(LEFT, size.y - 4.0), Lang.t("%s: %d people") % [month_of(shown), numbers[shown]])


func _write(at: Vector2, text: String) -> void:
	draw_string(get_theme_default_font(), at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, Parchment.INK)
