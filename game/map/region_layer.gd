class_name RegionLayer
extends Node2D
## The regions of the world shown ([RegionMap]) over the land and the sites, under the fog, the paths and the army
## cards: thin borders, their names, and the control view ([method show_control]), which colours each region by who
## controls it: the stronger, the higher the control; striped where two do.
## Draws nothing while regions are off or on a world without them. Unexplored regions have no name; who controls a
## region the player cannot know about ([method RegionControl.known_to]) is not shown.

const SHADER: Shader = preload("res://game/map/region_layer.gdshader")
## How strong the colour is in each band of control, from wild to core.
const STRENGTH: PackedFloat32Array = [0.1, 0.3, 0.46, 0.62]
const NAME_COLOR: Color = Color(1.0, 0.95, 0.82, 0.92)
const NAME_SHADE: Color = Color(0.09, 0.06, 0.03, 0.75)
## The names' size on the screen; close up they fade away, and one wider than its region is left out.
const NAME_SIZE: int = 19
const FADE_FROM: float = 1.1
const FADE_TO: float = 1.8

var control_shown: bool = false
var _map: RegionMap
var _world: int = -1
var _look: ShaderMaterial
var _ground: Node2D
var _names: Node2D
var _font: Font
## The camera's zoom the names were drawn for.
var _zoom: float = 0.0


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
		_ground.queue_redraw()
	_look.set_shader_parameter("colors", _control_picture(state))
	_names.queue_redraw()


## Turns the control view on or off.
func show_control(on: bool) -> void:
	control_shown = on
	_look.set_shader_parameter("show_control", on)


func _process(_delta: float) -> void:
	var camera: Camera2D = get_viewport().get_camera_2d()
	if not visible or camera == null:
		return
	if absf(camera.zoom.x - _zoom) > _zoom * 0.02:
		_zoom = camera.zoom.x
		_names.queue_redraw()
	_names.modulate.a = 1.0 - smoothstep(FADE_FROM, FADE_TO, camera.zoom.x)


## Every tile's region number and whether it is land, a pixel each.
func _region_picture(world: WorldMap) -> ImageTexture:
	var land: PackedByteArray = RegionMaker.land_of(Game.content, world)
	var pixels: PackedByteArray = PackedByteArray()
	pixels.resize(land.size() * 3)
	for tile: int in land.size():
		var region: int = _map.tiles[tile]
		pixels[tile * 3] = region & 255
		pixels[tile * 3 + 1] = region >> 8
		pixels[tile * 3 + 2] = land[tile] * 255
	return ImageTexture.create_from_image(Image.create_from_data(world.width, world.height, false, Image.FORMAT_RGB8, pixels))


## The colours of the two who control each region most (as far as the player knows), a pixel each.
func _control_picture(state: GameState) -> ImageTexture:
	var picture: Image = Image.create_empty(_map.list.size(), 2, false, Image.FORMAT_RGBA8)
	for region: int in _map.list.size():
		var row: int = 0
		for player: int in RegionControl.strongest(Game.content, state, state.current().id, _world, region):
			if row == 2:
				break
			var band: int = Game.content.regions.bands.find(Game.content.regions.band_of(_map.control_of(player, region)))
			# Wild land shows only its strongest: nobody's rule reaches it.
			if band == 0 and row > 0:
				break
			var color: Color = MapView.owner_color(player)
			color.a = STRENGTH[mini(band, STRENGTH.size() - 1)]
			picture.set_pixel(region, row, color)
			row += 1
	return ImageTexture.create_from_image(picture)


func _draw_ground() -> void:
	if _map != null:
		var size: Vector2 = Vector2(Game.core.state.worlds[_world].width, Game.core.state.worlds[_world].height)
		_ground.draw_rect(Rect2(Vector2.ZERO, size * MapView.TILE), Color.WHITE)


func _draw_names() -> void:
	if _map == null or _zoom <= 0.0:
		return
	var state: GameState = Game.core.state
	for region: RegionMap.Region in _map.list:
		if not Sight.explored(state, state.current().id, WorldPos.at(_world, region.middle)):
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
