class_name PlacesMap
extends RegionPicture
## A small map of the land the player has discovered, in the recruit window ([RecruitWindow]): it shows where the chosen place is and
## glides to it when another one is chosen. The player's places that recruit have a white frame, the chosen one a gold one with
## corners; a click on one chooses it. Drag to look around, turn the wheel to zoom.

## A place that recruits was clicked.
signal place_chosen(site_id: int)

const GOLD: Color = Color(1.0, 0.8, 0.25)
const SIDES: PackedFloat32Array = [5.0, 8.0, 12.0, 18.0, 26.0, 36.0]
## Below this many pixels a tile, woods and hills are left out.
const PLAIN_BELOW: float = 12.0
## How long it takes to glide to another place, in seconds.
const GLIDE: float = 0.35
const DRAG_FROM: float = 4.0

## Kept while the game runs: the window makes the map anew at every change, and it goes on from where it was.
static var _zoom: int = 3
static var _seen_world: int = -1
static var _seen_middle: Vector2 = Vector2.ZERO

var _places: Array[SiteState] = []
var _chosen: SiteState
## The point in the middle, in tiles, and where it is going.
var _middle: Vector2 = Vector2.ZERO
var _from: Vector2 = Vector2.ZERO
var _goal: Vector2 = Vector2.ZERO
var _way: float = 1.0
var _press: Vector2 = Vector2(-1, -1)
var _dragged: bool = false


## Shows the world of [param chosen] with [param places], the player's sites that recruit.
func show_places(places: Array[SiteState], chosen: SiteState) -> void:
	_places = places
	_chosen = chosen
	_world = chosen.pos.world
	_region = 0
	var map: WorldMap = Game.core.state.worlds[_world]
	_part = Rect2i(0, 0, map.width, map.height)
	clip_contents = true
	_goal = Vector2(chosen.pos.cell) + Vector2(0.5, 0.5)
	_middle = _seen_middle if _seen_world == _world else _goal
	_seen_middle = _middle
	_seen_world = _world
	_from = _middle
	_way = 0.0 if _middle != _goal else 1.0
	queue_redraw()


func _process(delta: float) -> void:
	if _way < 1.0 and is_visible_in_tree():
		_way = minf(_way + minf(delta, 1.0 / 30.0) / GLIDE, 1.0)
		_look_at(_from.lerp(_goal, _way * _way * (3.0 - 2.0 * _way)))


## Puts [param middle] (in tiles) in the middle, as long as that is on the map.
func _look_at(middle: Vector2) -> void:
	_middle = middle.clamp(Vector2.ZERO, Vector2(_part.size))
	_seen_middle = _middle
	_seen_world = _world
	queue_redraw()


func _side() -> float:
	return SIDES[_zoom]


func _rect_of(cell: Vector2i) -> Rect2:
	var side: float = _side()
	return Rect2((size * 0.5 + (Vector2(cell) - _middle) * side).round(), Vector2(side, side))


func _gui_input(event: InputEvent) -> void:
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if motion != null and _press.x >= 0.0:
		_dragged = _dragged or motion.position.distance_to(_press) >= DRAG_FROM
		if _dragged:
			_way = 1.0
			_look_at(_middle - motion.relative / _side())
			accept_event()
			return
	if motion != null:
		_point_at(cell_at(motion.position))
		return
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click == null:
		return
	if click.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		if click.pressed:
			_zoom_at(click.position, 1 if click.button_index == MOUSE_BUTTON_WHEEL_UP else -1)
		accept_event()
	elif click.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		if click.pressed:
			_press = click.position
			_dragged = false
			return
		_press = Vector2(-1, -1)
		var place: SiteState = _place_at(cell_at(click.position)) if not _dragged else null
		if place != null and place != _chosen:
			place_chosen.emit(place.id)


## Zooms one step in or out; the tile under [param point] stays there.
func _zoom_at(point: Vector2, step: int) -> void:
	var to: int = clampi(_zoom + step, 0, SIDES.size() - 1)
	if to == _zoom:
		return
	var off: Vector2 = point - size * 0.5
	var tile: Vector2 = _middle + off / _side()
	_zoom = to
	_way = 1.0
	_look_at(tile - off / _side())


## The place that recruits on [param cell] of the world shown, or null.
func _place_at(cell: Vector2i) -> SiteState:
	for place: SiteState in _places:
		if place.pos.world == _world and place.pos.cell == cell:
			return place
	return null


func _light_of(_map: RegionMap, _cell: Vector2i) -> Color:
	return Color.WHITE


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BACK)
	if _chosen == null or Game.core == null:
		return
	var state: GameState = Game.core.state
	var reach: Vector2 = size * 0.5 / _side()
	var seen: Rect2i = Rect2i(Vector2i((_middle - reach).floor()), Vector2i((reach * 2.0).ceil()) + Vector2i(2, 2)).intersection(_part)
	for y: int in range(seen.position.y, seen.end.y):
		for x: int in range(seen.position.x, seen.end.x):
			_draw_tile(state, state.worlds[_world].regions, Vector2i(x, y), _side() >= PLAIN_BELOW)
	for site_id: int in state.site_ids_sorted():
		var site: SiteState = state.sites[site_id]
		if site.pos.world == _world and seen.has_point(site.pos.cell) and _known_site(site.pos) == site:
			_draw_site(state, site)
	for place: SiteState in _places:
		if place.pos.world == _world and place != _chosen:
			draw_rect(_rect_of(place.pos.cell).grow(1.0), Color.WHITE, false, 2.0)
	_draw_chosen(_rect_of(_chosen.pos.cell).grow(3.0))
	if _hover.x >= 0:
		draw_rect(_rect_of(_hover), Color(1, 1, 1, 0.7), false, 1.0)


## A gold frame with strong corners, so the chosen place stands out among many.
func _draw_chosen(rect: Rect2) -> void:
	draw_rect(rect.grow(1.0), Color(0, 0, 0, 0.8), false, 4.0)
	draw_rect(rect, GOLD, false, 2.0)
	var arm: float = maxf(rect.size.x * 0.4, 6.0)
	for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)] as Array[Vector2]:
		var out: Vector2 = corner * 2.0 - Vector2.ONE
		var at: Vector2 = rect.position + rect.size * corner + out * 4.0
		for arm_way: Vector2 in [Vector2(-out.x, 0), Vector2(0, -out.y)] as Array[Vector2]:
			draw_line(at - arm_way * 1.5, at + arm_way * arm, Color(0, 0, 0, 0.8), 5.0)
		for arm_way: Vector2 in [Vector2(-out.x, 0), Vector2(0, -out.y)] as Array[Vector2]:
			draw_line(at - arm_way * 1.5, at + arm_way * arm, GOLD, 3.0)
