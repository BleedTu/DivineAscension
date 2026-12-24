class_name RegionPicture
extends Control
## A small map of one region and the land around it, darker: its sites framed in their holder's colour, as far as the
## current player knows. The tile under the mouse has a frame and its name; a click on it asks for it.

signal tile_pressed(cell: Vector2i)

const BACK: Color = Color(0.07, 0.07, 0.085)
const OUTLINE: Color = Color(0.95, 0.85, 0.55, 0.9)

var _world: int = 0
var _region: int = -1
## The tiles shown.
var _part: Rect2i = Rect2i()
var _hover: Vector2i = Vector2i(-1, -1)


func _ready() -> void:
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mouse_exited.connect(func() -> void: _point_at(Vector2i(-1, -1)))


func show_region(world: int, region: int) -> void:
	_world = world
	_region = region
	var map: RegionMap = Game.core.state.worlds[world].regions
	var first: bool = true
	for tile: int in map.tiles_of(region):
		var cell: Rect2i = Rect2i(tile % map.width, floori(float(tile) / map.width), 1, 1)
		_part = cell if first else _part.merge(cell)
		first = false
	_part = _part.grow(1).intersection(Rect2i(0, 0, Game.core.state.worlds[world].width, Game.core.state.worlds[world].height))
	queue_redraw()


## How wide a tile is here, and where the first one starts.
func _side() -> float:
	return maxf(floorf(minf(size.x / _part.size.x, size.y / _part.size.y)), 1.0)


func _rect_of(cell: Vector2i) -> Rect2:
	var side: float = _side()
	var corner: Vector2 = ((size - Vector2(_part.size) * side) * 0.5).floor()
	return Rect2(corner + Vector2(cell - _part.position) * side, Vector2(side, side))


## The tile at [param point]; (-1, -1) outside the map shown.
func cell_at(point: Vector2) -> Vector2i:
	var from: Vector2 = _rect_of(_part.position).position
	var cell: Vector2i = _part.position + Vector2i(((point - from) / _side()).floor())
	return cell if _part.has_point(cell) else Vector2i(-1, -1)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_point_at(cell_at((event as InputEventMouseMotion).position))
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		var cell: Vector2i = cell_at(click.position)
		if cell.x >= 0:
			accept_event()
			tile_pressed.emit(cell)


func _point_at(cell: Vector2i) -> void:
	if cell != _hover:
		_hover = cell
		queue_redraw()


func _get_tooltip(at: Vector2) -> String:
	var cell: Vector2i = cell_at(at)
	var state: GameState = Game.core.state
	var pos: WorldPos = WorldPos.at(_world, cell)
	if cell.x < 0 or not Sight.explored(state, state.current().id, pos):
		return ""
	var site: SiteState = _known_site(pos)
	return TownNames.with_kind(Game.content, site) if site != null else Game.content.get_terrain(state.worlds[_world].terrain_at(cell)).name


func _known_site(pos: WorldPos) -> SiteState:
	var state: GameState = Game.core.state
	var site: SiteState = state.site_at(pos)
	return site if site != null and Sight.known_owner(Game.content, state, state.current().id, site) != Sight.UNKNOWN else null


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BACK)
	if _region < 0 or _part.size.x <= 0:
		return
	var state: GameState = Game.core.state
	var map: RegionMap = state.worlds[_world].regions
	for y: int in range(_part.position.y, _part.end.y):
		for x: int in range(_part.position.x, _part.end.x):
			_draw_tile(state, map, Vector2i(x, y))
	for y: int in range(_part.position.y, _part.end.y):
		for x: int in range(_part.position.x, _part.end.x):
			_draw_edges(map, Vector2i(x, y))
	for site: SiteState in RegionControl.sites_in(Game.content, state, _world, _region):
		if _known_site(site.pos) == site:
			_draw_site(state, site)
	if _hover.x >= 0:
		draw_rect(_rect_of(_hover), Color.WHITE, false, 2.0)


## How bright [param cell] is: the land around the region is darker.
func _light_of(map: RegionMap, cell: Vector2i) -> Color:
	return Color.WHITE if map.region_at(cell) == _region else Color(0.4, 0.4, 0.42)


## [param decorated]: with its woods, hills and the like.
func _draw_tile(state: GameState, map: RegionMap, cell: Vector2i, decorated: bool = true) -> void:
	if not Sight.explored(state, state.current().id, WorldPos.at(_world, cell)):
		return
	var rect: Rect2 = _rect_of(cell)
	var light: Color = _light_of(map, cell)
	var terrain: String = state.worlds[_world].terrain_at(cell)
	var ground: Texture2D = PlaceholderArt.ground_art(Game.content, terrain)
	if ground != null:
		draw_texture_rect_region(ground, rect, PlaceholderArt.terrain_region(ground, cell), light)
	else:
		draw_rect(rect, Game.content.get_terrain(terrain).color * light)
	var decor: Array[Texture2D] = PlaceholderArt.decor(terrain)
	if decorated and not decor.is_empty():
		draw_texture_rect(decor[posmod(cell.x * 7 + cell.y * 13, decor.size())], rect, false, light)


## The border of the region, along the sides of [param cell] where it ends.
func _draw_edges(map: RegionMap, cell: Vector2i) -> void:
	if map.region_at(cell) != _region:
		return
	var rect: Rect2 = _rect_of(cell)
	for side: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		if _part.has_point(cell + side) and map.region_at(cell + side) == _region:
			continue
		var from: Vector2 = Vector2(rect.end.x if side.x > 0 else rect.position.x, rect.end.y if side.y > 0 else rect.position.y)
		var to: Vector2 = Vector2(rect.position.x if side.x < 0 else rect.end.x, rect.position.y if side.y < 0 else rect.end.y)
		draw_line(from, to, OUTLINE, 2.0)


func _draw_site(state: GameState, site: SiteState) -> void:
	var rect: Rect2 = _rect_of(site.pos.cell).grow(-1.0)
	var art: Texture2D = PlaceholderArt.picture("sites", site.def_id)
	if art == null or PlaceholderArt.is_placeholder("sites", site.def_id):
		draw_rect(rect, MapView.site_ground(Game.content.get_site(site.def_id)))
	if art != null:
		draw_texture_rect(art, rect, false)
	var holder: int = Sight.known_owner(Game.content, state, state.current().id, site)
	draw_rect(rect, MapView.owner_color(holder) if holder >= 0 else Color(0, 0, 0, 0.6), false, 2.0)
