class_name OverviewMap
extends Control
## The whole world shown, small, in the lower left corner of the map: the land the player has discovered, their armies (gold) and sites (the colour of
## their faction), and a frame around what is on the screen. A click or a drag looks there. N or the button in its corner hides it and shows it again
## ([member UserSettings.overview_map]).

const SHADER: Shader = preload("res://game/ui/overview_map.gdshader")
## Its longer side: a part of the screen's height, within limits.
const SHARE: float = 0.28
const LEAST: float = 160.0
const MOST: float = 300.0
const EDGE: Color = Color(0.45, 0.38, 0.26)
const GOLD: Color = Color(1.0, 0.85, 0.4)

var map_view: MapView
var _land: ColorRect
var _marks: Control
var _dragging: bool = false
## The tiles the picture was made of, to make it anew only when they changed, and what the camera saw last.
var _painted: PackedByteArray = PackedByteArray()
var _framed: Rect2 = Rect2()
var _dots: Array[Dot] = []

## Something of the player's.
class Dot:
	var at: Vector2
	var color: Color
	var size: float


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = false
	_land = ColorRect.new()
	_land.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_land.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var look: ShaderMaterial = ShaderMaterial.new()
	look.shader = SHADER
	_land.material = look
	add_child(_land)
	_marks = Control.new()
	_marks.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_marks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marks.clip_contents = true
	_marks.draw.connect(_draw_marks)
	add_child(_marks)


## How big it is on a screen [param height] high, for a map of [param tiles].
static func size_for(height: float, tiles: Vector2i) -> Vector2:
	var side: float = clampf(height * SHARE, LEAST, MOST)
	return (Vector2(tiles) * side / maxf(maxi(tiles.x, tiles.y), 1.0)).round()


## Shows the world on the map as the player knows it now.
func refresh() -> void:
	if not visible or Game.core == null or map_view == null or not is_node_ready():
		return
	var state: GameState = Game.core.state
	var world: int = map_view.world_index
	var map: WorldMap = state.worlds[world]
	var me: PlayerState = state.current()
	var look: ShaderMaterial = _land.material
	if map.tiles != _painted:
		_painted = map.tiles.duplicate()
		look.set_shader_parameter("tiles", _picture(map, map.tiles))
	var colors: Image = Image.create_empty(256, 1, false, Image.FORMAT_RGBA8)
	for index: int in map.palette.size():
		var terrain: TerrainDef = Game.content.get_terrain(map.palette[index])
		colors.set_pixel(index, 0, terrain.color if terrain != null else Color.BLACK)
	look.set_shader_parameter("colors", ImageTexture.create_from_image(colors))
	var fogged: bool = Sight.fogged(state, me.id)
	look.set_shader_parameter("fogged", fogged)
	if fogged:
		look.set_shader_parameter("known", _picture(map, Sight.explored_mask(state, me.id, world)))
	_dots.clear()
	var own: Color = MapView.owner_color(me.id).lightened(0.25)
	for site: SiteState in state.sites_of(me.id):
		if site.pos.world == world:
			_dots.append(_dot(site.pos, own, 2.5))
	for army: ArmyState in state.armies_of(me.id):
		if army.pos.world == world:
			_dots.append(_dot(army.pos, GOLD, 3.0))
	_marks.queue_redraw()


static func _picture(map: WorldMap, bytes: PackedByteArray) -> ImageTexture:
	return ImageTexture.create_from_image(Image.create_from_data(map.width, map.height, false, Image.FORMAT_R8, bytes))


static func _dot(pos: WorldPos, color: Color, radius: float) -> Dot:
	var dot: Dot = Dot.new()
	dot.at = Vector2(pos.cell) + Vector2(0.5, 0.5)
	dot.color = color
	dot.size = radius
	return dot


func _process(_delta: float) -> void:
	if not is_visible_in_tree() or Game.core == null:
		return
	var seen: Rect2 = _seen()
	if seen != _framed:
		_framed = seen
		_marks.queue_redraw()


## What the camera sees, in tiles.
func _seen() -> Rect2:
	var camera: Camera2D = get_viewport().get_camera_2d()
	if camera == null or map_view == null:
		return Rect2()
	var half: Vector2 = get_viewport_rect().size * 0.5 / camera.zoom
	return Rect2((map_view.to_local(camera.global_position) - half) / MapView.TILE, half * 2.0 / MapView.TILE)


## How many pixels a tile is.
func _scale() -> float:
	return size.x / maxf(map_view.map_size_tiles().x, 1.0)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size).grow(2.0), EDGE)


func _draw_marks() -> void:
	if map_view == null or Game.core == null:
		return
	var tile: float = _scale()
	var frame: Rect2 = Rect2(_framed.position * tile, _framed.size * tile).intersection(Rect2(Vector2.ONE, size - Vector2.ONE * 2.0))
	if frame.has_area():
		_marks.draw_rect(frame, Color.BLACK, false, 3.0)
		_marks.draw_rect(frame, Color.WHITE, false, 1.0)
	# Over the frame, which is small on a big map.
	for dot: Dot in _dots:
		_marks.draw_circle(dot.at * tile, dot.size + 1.0, Color.BLACK)
		_marks.draw_circle(dot.at * tile, dot.size, dot.color)


func _gui_input(event: InputEvent) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click != null and click.button_index == MOUSE_BUTTON_LEFT:
		_dragging = click.pressed
		if click.pressed:
			look_at_point(click.position)
		accept_event()
		return
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if motion != null and _dragging:
		look_at_point(motion.position)
		accept_event()


## The map looks at the tile under [param point] of this picture.
func look_at_point(point: Vector2) -> void:
	var tiles: Vector2i = map_view.map_size_tiles()
	var cell: Vector2i = Vector2i((point / _scale()).floor()).clamp(Vector2i.ZERO, tiles - Vector2i.ONE)
	map_view.look_requested.emit(map_view.cell_center(cell))
