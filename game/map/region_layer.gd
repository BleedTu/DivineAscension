class_name RegionLayer
extends Node2D
## The regions of the world shown ([RegionMap]) over the land and the sites, under the fog, the paths and the army
## cards: each outlined in the colour of whoever controls it most, their names, and the map view chosen ([MapVision],
## [method show_vision]), whose picture is made on another thread. In a map view a diamond marks each region's main tile.
## Draws nothing while regions are off or on a world without them. Unexplored regions have no name; who controls a
## region the player cannot know about ([method RegionControl.known_to]) is not shown.

const SHADER: Shader = preload("res://game/map/region_layer.gdshader")
const NAME_COLOR: Color = Color(1.0, 0.95, 0.82, 0.92)
const NAME_SHADE: Color = Color(0.09, 0.06, 0.03, 0.75)
## The names' size on the screen; close up they fade away, and one wider than its region is left out.
const NAME_SIZE: int = 19
const FADE_FROM: float = 1.1
const FADE_TO: float = 1.8
## Half the size of a main tile's diamond, on the screen.
const MARK_SIZE: float = 5.0

## The map view chosen, one of [method MapVision.ids].
var vision: String = MapVision.LAND
var _map: RegionMap
var _world: int = -1
var _look: ShaderMaterial
var _ground: Node2D
var _names: Node2D
var _font: Font
## The camera's zoom the names were drawn for.
var _zoom: float = 0.0
## The map view's picture being made: the task (-1: none), where it puts it, and whether it is out of date already.
var _task: int = -1
var _made: Array[Image] = []
var _again: bool = false


func _ready() -> void:
	_look = ShaderMaterial.new()
	_look.shader = SHADER
	_look.set_shader_parameter("tile", float(MapView.TILE))
	_ground = Node2D.new()
	_ground.material = _look
	_ground.draw.connect(_draw_ground)
	add_child(_ground)
	_names = Node2D.new()
	_names.draw.connect(_draw_names)
	add_child(_names)


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


## Shows the regions of world [param world] as they are now, their names in [param font].
func refresh(world: int, font: Font) -> void:
	_font = font
	var state: GameState = Game.core.state
	var map: RegionMap = RegionControl.on(state, world)
	visible = map != null
	if map == null:
		_map = null
		return
	if map != _map or world != _world:
		_map = map
		_world = world
		_look.set_shader_parameter("regions", _region_picture(state.worlds[world]))
		# The old world's picture does not fit; the new one's comes in a moment.
		_look.set_shader_parameter("picture_shown", 0.0)
		_ground.queue_redraw()
	_look.set_shader_parameter("outlines", _outline_picture(state))
	_names.queue_redraw()
	_paint()


## Shows map view [param id].
func show_vision(id: String) -> void:
	vision = id
	_look.set_shader_parameter("picture_shown", 0.0)
	_names.queue_redraw()
	_paint()


## Starts making the map view's picture; one still being made is finished first.
func _paint() -> void:
	if _task >= 0:
		_again = true
		return
	var job: Callable = MapVision.picture_job(vision, _world) if _map != null else Callable()
	if not job.is_valid():
		return
	_made = [null]
	var into: Array[Image] = _made
	_task = WorkerThreadPool.add_task(func() -> void: into[0] = job.call(), false, "map view")


func _process(_delta: float) -> void:
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		if _again:
			_again = false
			_paint()
		else:
			_look.set_shader_parameter("picture", ImageTexture.create_from_image(_made[0]))
			_look.set_shader_parameter("picture_shown", 1.0)
	var camera: Camera2D = get_viewport().get_camera_2d()
	if not visible or camera == null:
		return
	if absf(camera.zoom.x - _zoom) > _zoom * 0.02:
		_zoom = camera.zoom.x
		_names.queue_redraw()
	_names.modulate.a = 1.0 - smoothstep(FADE_FROM, FADE_TO, camera.zoom.x)


## Every tile's region number, a pixel each.
func _region_picture(world: WorldMap) -> ImageTexture:
	var pixels: PackedByteArray = PackedByteArray()
	pixels.resize(_map.tiles.size() * 2)
	for tile: int in _map.tiles.size():
		pixels[tile * 2] = _map.tiles[tile] & 255
		pixels[tile * 2 + 1] = _map.tiles[tile] >> 8
	return ImageTexture.create_from_image(Image.create_from_data(world.width, world.height, false, Image.FORMAT_RG8, pixels))


## The colour of whoever controls each region most (as far as the player knows), a pixel each.
func _outline_picture(state: GameState) -> ImageTexture:
	var picture: Image = Image.create_empty(_map.list.size(), 1, false, Image.FORMAT_RGBA8)
	for region: int in _map.list.size():
		var strongest: Array[int] = RegionControl.strongest(Game.content, state, state.current().id, _world, region)
		if not strongest.is_empty():
			picture.set_pixel(region, 0, Color(MapView.owner_color(strongest[0]), 1.0))
	return ImageTexture.create_from_image(picture)


func _draw_ground() -> void:
	if _map != null:
		var size: Vector2 = Vector2(Game.core.state.worlds[_world].width, Game.core.state.worlds[_world].height)
		_ground.draw_rect(Rect2(Vector2.ZERO, size * MapView.TILE), Color.WHITE)


func _draw_names() -> void:
	if _map == null or _zoom <= 0.0:
		return
	var state: GameState = Game.core.state
	var me: int = state.current().id
	for region: RegionMap.Region in _map.list:
		if vision != MapVision.LAND and Sight.explored(state, me, WorldPos.at(_world, region.centre)):
			_names.draw_set_transform((Vector2(region.centre) + Vector2(0.5, 0.0)) * MapView.TILE, 0.0, Vector2.ONE / _zoom)
			_draw_mark(MARK_SIZE + 1.5, NAME_SHADE)
			_draw_mark(MARK_SIZE, NAME_COLOR)
		if not Sight.explored(state, me, WorldPos.at(_world, region.middle)):
			continue
		var called: String = Game.content.regions.name_of(region.words)
		var wide: float = _font.get_string_size(called, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_SIZE).x
		if wide > sqrt(region.land) * MapView.TILE * _zoom * 1.1:
			continue
		var at: Vector2 = (Vector2(region.middle) + Vector2(0.5, 0.5)) * MapView.TILE
		_names.draw_set_transform(at, 0.0, Vector2.ONE / _zoom)
		var start: Vector2 = Vector2(-wide * 0.5, NAME_SIZE * 0.35)
		_names.draw_string_outline(_font, start, called, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_SIZE, 5, NAME_SHADE)
		_names.draw_string(_font, start, called, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_SIZE, NAME_COLOR)
	_names.draw_set_transform(Vector2.ZERO)


## A diamond of half size [param size], its lower tip on the top edge of the tile it marks.
func _draw_mark(size: float, color: Color) -> void:
	_names.draw_colored_polygon(PackedVector2Array([Vector2(0, -MARK_SIZE - size), Vector2(size, -MARK_SIZE), Vector2(0, -MARK_SIZE + size),
		Vector2(-size, -MARK_SIZE)]), color)
