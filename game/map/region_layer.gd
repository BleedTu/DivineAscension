class_name RegionLayer
extends Node2D
## The regions of the world shown ([RegionMap]): each outlined in the colour of whom its people obey, grey when that is nobody (independent) or unknown, their names, and the map view chosen ([MapVision],
## [method show_vision]), whose picture is made on another thread. In a map view every tile has its number (not from far
## away), every region's name its control, its main tile a frame with a diamond, and the tile under the mouse a frame.
## In three layers the map view puts in their places: this node over the land, under the sites; [member over] (numbers,
## frames, names) over the sites, under the fog; [member badges] over the army cards, for the numbers of tiles with a
## site or an army on them, in their top right corner.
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
const MARK_SIZE: float = 6.0
## A map view's numbers: their size on the map, and the zoom from which they show (smaller, nobody could read them).
const NUMBER_SIZE: int = 22
const BADGE_SIZE: int = 16
const PLATE_COLOR: Color = Color(0.07, 0.06, 0.06, 0.82)
const NUMBERS_FROM: float = 0.42
## Tiles past the edge of the screen whose numbers are drawn too, so moving the map rarely draws them again.
const NUMBER_MARGIN: int = 6
const HOVER_COLOR: Color = Color(1.0, 1.0, 1.0, 0.95)

## The map view chosen, one of [method MapVision.ids].
var vision: String = MapVision.LAND
var over: Node2D = Node2D.new()
var badges: Node2D = Node2D.new()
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
var _made: Array[MapVision.Picture] = []
var _again: bool = false
## The map view's numbers, a layer of their own drawn for the tiles near the screen ([member _numbered]).
var _numbers: Node2D
var _picture: MapVision.Picture
## The tiles whose numbers are badges: those with a site or an army the player knows of.
var _occupied: Dictionary[Vector2i, bool] = {}
var _numbered: Rect2i = Rect2i()
## The frame around the tile under the mouse.
var _frame: Node2D
var _hover: Vector2i = Vector2i(-1, -1)


func _ready() -> void:
	_look = ShaderMaterial.new()
	_look.shader = SHADER
	_look.set_shader_parameter("tile", float(MapView.TILE))
	_ground = Node2D.new()
	_ground.material = _look
	_ground.draw.connect(_draw_ground)
	add_child(_ground)
	over.show_behind_parent = true
	badges.draw.connect(_draw_badges)
	_numbers = Node2D.new()
	_numbers.draw.connect(_draw_numbers)
	over.add_child(_numbers)
	_frame = Node2D.new()
	_frame.draw.connect(_draw_frame)
	over.add_child(_frame)
	_names = Node2D.new()
	_names.draw.connect(_draw_names)
	over.add_child(_names)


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
	over.visible = visible
	badges.visible = visible
	if map == null:
		_map = null
		return
	if map != _map or world != _world:
		_map = map
		_world = world
		_look.set_shader_parameter("regions", _region_picture(state.worlds[world]))
		# The old world's picture does not fit; the new one's comes in a moment.
		_drop_picture()
		_ground.queue_redraw()
	_look.set_shader_parameter("outlines", _outline_picture(state))
	_names.queue_redraw()
	_paint()


## Shows map view [param id].
func show_vision(id: String) -> void:
	vision = id
	_drop_picture()
	_names.queue_redraw()
	_frame.queue_redraw()
	_paint()


## The mouse is on tile [param cell] now.
func hover(cell: Vector2i) -> void:
	_hover = cell
	if vision != MapVision.LAND:
		_frame.queue_redraw()


func _drop_picture() -> void:
	_picture = null
	_look.set_shader_parameter("picture_shown", 0.0)
	_numbers.queue_redraw()
	badges.queue_redraw()


## Starts making the map view's picture; one still being made is finished first.
func _paint() -> void:
	if _task >= 0:
		_again = true
		return
	var job: Callable = MapVision.picture_job(vision, _world) if _map != null else Callable()
	if not job.is_valid():
		return
	_made = [null]
	var into: Array[MapVision.Picture] = _made
	_task = WorkerThreadPool.add_task(func() -> void: into[0] = job.call(), false, "map view")


func _process(_delta: float) -> void:
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		if _again:
			_again = false
			_paint()
		else:
			_picture = _made[0]
			_look.set_shader_parameter("picture", ImageTexture.create_from_image(_picture.colors))
			_look.set_shader_parameter("picture_shown", 1.0)
			_find_occupied()
			_numbers.queue_redraw()
			badges.queue_redraw()
	var camera: Camera2D = get_viewport().get_camera_2d()
	if not visible or camera == null:
		return
	if absf(camera.zoom.x - _zoom) > _zoom * 0.02:
		_zoom = camera.zoom.x
		_names.queue_redraw()
		_frame.queue_redraw()
	_numbers.visible = _picture != null and camera.zoom.x >= NUMBERS_FROM
	badges.visible = _numbers.visible
	if _numbers.visible and not _numbered.encloses(_on_screen(camera)):
		_numbers.queue_redraw()
	_names.modulate.a = 1.0 - smoothstep(FADE_FROM, FADE_TO, camera.zoom.x)


## The tiles of the map on the screen.
func _on_screen(camera: Camera2D) -> Rect2i:
	var half: Vector2 = get_viewport_rect().size * 0.5 / camera.zoom
	var from: Vector2i = Vector2i(((camera.global_position - half) / MapView.TILE).floor())
	var to: Vector2i = Vector2i(((camera.global_position + half) / MapView.TILE).ceil())
	var map: WorldMap = Game.core.state.worlds[_world]
	return Rect2i(from, to - from).intersection(Rect2i(0, 0, map.width, map.height))


## Which tiles have a site or an army the player knows of.
func _find_occupied() -> void:
	var state: GameState = Game.core.state
	var me: int = state.current().id
	_occupied.clear()
	for site: SiteState in state.sites_on(_world):
		if Sight.known_owner(Game.content, state, me, site) != Sight.UNKNOWN:
			_occupied[site.pos.cell] = true
	for army: ArmyState in state.armies_on(_world):
		if not Stealth.hidden_from(Game.content, state, me, army):
			_occupied[MapView.shown_pos(army).cell] = true


## The numbers of tiles with a site or an army on them.
func _draw_badges() -> void:
	if _picture == null or _map == null:
		return
	var font: Font = ThemeDB.fallback_font
	for cell: Vector2i in _occupied:
		if not Game.core.state.worlds[_world].in_bounds(cell) or _picture.numbers[cell.y * _map.width + cell.x] <= 0:
			continue
		var told: String = str(_picture.numbers[cell.y * _map.width + cell.x])
		var wide: float = font.get_string_size(told, HORIZONTAL_ALIGNMENT_LEFT, -1, BADGE_SIZE).x + 8.0
		var plate: Rect2 = Rect2(Vector2(cell + Vector2i(1, 0)) * MapView.TILE - Vector2(wide + 2.0, -2.0), Vector2(wide, BADGE_SIZE + 4.0))
		badges.draw_rect(plate, PLATE_COLOR)
		badges.draw_string(font, plate.position + Vector2(4.0, BADGE_SIZE), told, HORIZONTAL_ALIGNMENT_LEFT, -1, BADGE_SIZE, NAME_COLOR)


## The number of every other tile near the screen, dark on light colours and light on dark ones.
func _draw_numbers() -> void:
	var camera: Camera2D = get_viewport().get_camera_2d()
	if _picture == null or _map == null or camera == null:
		_numbered = Rect2i()
		return
	var map: WorldMap = Game.core.state.worlds[_world]
	_numbered = _on_screen(camera).grow(NUMBER_MARGIN).intersection(Rect2i(0, 0, map.width, map.height))
	var font: Font = ThemeDB.fallback_font
	var down: float = (MapView.TILE + NUMBER_SIZE * 0.72) * 0.5
	for y: int in range(_numbered.position.y, _numbered.end.y):
		for x: int in range(_numbered.position.x, _numbered.end.x):
			var number: int = _picture.numbers[y * map.width + x]
			if number <= 0 or _occupied.has(Vector2i(x, y)):
				continue
			var under: Color = _picture.colors.get_pixel(x, y)
			var light: bool = under.get_luminance() * under.a > 0.33
			_numbers.draw_string(font, Vector2(x * MapView.TILE, y * MapView.TILE + down), str(number), HORIZONTAL_ALIGNMENT_CENTER,
				MapView.TILE, NUMBER_SIZE, Color(0.05, 0.04, 0.03, 0.9) if light else Color(1.0, 1.0, 1.0, 0.92))


func _draw_frame() -> void:
	if vision == MapVision.LAND or _map == null or _zoom <= 0.0 or not Game.core.state.worlds[_world].in_bounds(_hover):
		return
	_draw_box(_frame, _hover, HOVER_COLOR)


## A frame around tile [param cell], as wide on the screen at any zoom.
func _draw_box(on: Node2D, cell: Vector2i, color: Color) -> void:
	var box: Rect2 = Rect2(Vector2(cell) * MapView.TILE, Vector2.ONE * MapView.TILE)
	on.draw_rect(box, Color(0.05, 0.04, 0.03, 0.9), false, 5.0 / _zoom)
	on.draw_rect(box, color, false, 2.5 / _zoom)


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
		if _map.is_open_ocean(region) or region == _map.rock or not RegionControl.known_to(Game.content, state, state.current().id, _world, region):
			continue
		var commander: int = Population.commander_of(Game.content, state, _world, region)
		if commander >= 0:
			picture.set_pixel(region, 0, Color(MapView.owner_color(commander), 1.0))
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
	for index: int in _map.list.size():
		var region: RegionMap.Region = _map.list[index]
		if index == _map.rock:
			continue
		if vision != MapVision.LAND and not _map.is_open_ocean(index) and Sight.explored(state, me, WorldPos.at(_world, region.centre)):
			_names.draw_set_transform(Vector2.ZERO)
			_draw_box(_names, region.centre, NAME_COLOR)
			_names.draw_set_transform((Vector2(region.centre) + Vector2(0.5, 0.0)) * MapView.TILE, 0.0, Vector2.ONE / _zoom)
			_draw_mark(MARK_SIZE + 1.5, NAME_SHADE)
			_draw_mark(MARK_SIZE, NAME_COLOR)
		if not Sight.explored(state, me, WorldPos.at(_world, region.middle)):
			continue
		var called: String = Game.content.regions.name_of(region.words)
		var level: int = _shown_control(state, index)
		if level > 0:
			called += "  %d" % level
		var wide: float = _font.get_string_size(called, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_SIZE).x
		if wide > sqrt(region.land) * MapView.TILE * _zoom * 1.1:
			continue
		var at: Vector2 = (Vector2(region.middle) + Vector2(0.5, 0.5)) * MapView.TILE
		_names.draw_set_transform(at, 0.0, Vector2.ONE / _zoom)
		var start: Vector2 = Vector2(-wide * 0.5, NAME_SIZE * 0.35)
		if vision != MapVision.LAND:
			_names.draw_rect(Rect2(start.x - 7.0, -NAME_SIZE * 0.72, wide + 14.0, NAME_SIZE * 1.44), PLATE_COLOR)
		_names.draw_string_outline(_font, start, called, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_SIZE, 5, NAME_SHADE)
		_names.draw_string(_font, start, called, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_SIZE, NAME_COLOR)
	_names.draw_set_transform(Vector2.ZERO)


## The control written by the name of region [param index]: in a map view, the player's own or the strongest's (as far
## as the player knows); 0 for none.
func _shown_control(state: GameState, index: int) -> int:
	if vision == MapVision.MINE:
		return RegionControl.control_of(Game.content, state, state.current().id, _world, index)
	if vision == MapVision.CONTROL:
		var strongest: Array[int] = RegionControl.strongest(Game.content, state, state.current().id, _world, index)
		return RegionControl.control_of(Game.content, state, strongest[0], _world, index) if not strongest.is_empty() else 0
	return 0


## A diamond of half size [param size], its lower tip on the top edge of the tile it marks.
func _draw_mark(size: float, color: Color) -> void:
	_names.draw_colored_polygon(PackedVector2Array([Vector2(0, -MARK_SIZE - size), Vector2(size, -MARK_SIZE), Vector2(0, -MARK_SIZE + size),
		Vector2(-size, -MARK_SIZE)]), color)
