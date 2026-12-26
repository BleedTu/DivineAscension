class_name WorldArt
extends Node2D
## One world's map as drawn: ground, moving water, soft edges, grid, trees and the landmarks' names. Made once
## per world and kept: switching worlds only shows one and hides the other ([method set_shown]), which costs
## nothing, since a hidden world is hidden on the graphics card and never drawn again.
##
## It is made a little at a time ([method step]), so neither switching worlds nor starting a game stalls:
## 1. When made, other threads start on its pictures: the shore and depth map of the water, the light map and the
##    clouds (plain data in, a picture out).
## 2. Row by row, what each tile shows: its ground ([GroundMap]), its landmarks and trees ([DecorLayer]).
## 3. Piece by piece ([MapChunks]), nearest the view first, the drawing itself.
## The map view ([MapView]) gives each step a time to stop by: the world shown gets much, the others a little each
## frame, until all are made. When its terrain changes (clouds drift), it is worked out again and only the pieces
## that changed are drawn again.

## Emitted when a picture made on another thread arrives: [param kind] "light" (the light map) or "clouds".
signal pictures_changed(kind: String)

const NAME_SIZE: int = 15
const NAME_OUTLINE: int = 4
const NAME_GAP: float = 4.0
const NAME_WIDTH: float = 240.0
const NAME_COLOR: Color = Color(1.0, 0.94, 0.78, 0.78)
const NAME_SHADE: Color = Color(0.1, 0.07, 0.04, 0.45)
const GRID_COLOR: Color = Color(0, 0, 0, 0.14)

var world: int = 0
var map: WorldMap
var content: ContentDB
## What every tile shows, worked out row by row; null until started.
var ground: GroundMap
var trees: DecorLayer.Rows
## The light falling on the map ([LightMap]); null until made.
var light_map: Texture2D
## The clouds ([CloudLayer]); null for none or until made ([member clouds_known]).
var cloud_mask: Texture2D
var clouds_known: bool = false
var name_font: Font

var _ground_layer: Node2D
var _water: WaterLayer
var _blend: BlendLayer
var _grid: Node2D
var _decor: DecorLayer
var _names: Node2D
## What every tile shows, being worked out on another thread ([method _start_rows]); -1: none.
var _rows_task: int = -1
var _rows_ground: GroundMap
var _rows_trees: DecorLayer.Rows
## Pieces not yet drawn, and pieces whose trees wait for faded art.
var _pending: Array[Rect2i] = []
var _trees_later: Array[Rect2i] = []
## Pieces to draw again (the terrain changed).
var _again: Array[Rect2i] = []
var _built: bool = false
## Pictures being made on other threads: [task id, kind, [picture]].
var _tasks: Array[Array] = []
var _tiles_drawn: PackedByteArray = PackedByteArray()
var _shown: bool = false
var _below: bool = false
var _grid_on: bool = true
var _water_on: bool = true
var _water_ready: bool = false
## What the light map was made from ([method refresh_light]).
var _lit: Array[Array] = []
var _glows: PackedColorArray = PackedColorArray()
var _lit_tiles: PackedByteArray = PackedByteArray()


## Starts making world [param world_index]'s art: its pictures on other threads at once, the rest in [method step].
## [param first]: the world shown first, whose work goes before the others' on other threads.
func start(game_content: ContentDB, state: GameState, world_index: int, font: Font, first: bool = false) -> void:
	content = game_content
	world = world_index
	map = state.worlds[world_index]
	name_font = font
	_ground_layer = _layer(Node2D.new())
	if WaterLayer.has_art(content) and WaterLayer.kinds_of(content, map).count(0) < map.palette.size():
		_water = _layer(WaterLayer.new())
		_visible(_water, false)
	_blend = _layer(BlendLayer.new())
	_grid = _layer(Node2D.new())
	_decor = _layer(DecorLayer.new())
	_decor.set_map(content, map)
	_names = _layer(Node2D.new())
	_names.draw.connect(_draw_names)
	_make_pictures(state, false)
	_start_rows(state, first)
	set_shown(false)


## Whether everything is made (nothing left to work out or draw, no picture still being made).
func is_done() -> bool:
	return _built and _pending.is_empty() and _trees_later.is_empty() and _again.is_empty() and _tasks.is_empty() \
		and _rows_task < 0


## Whether what every tile shows is worked out (nothing has to be waited for).
func is_worked_out() -> bool:
	return _built or _rows_task < 0 or WorkerThreadPool.is_task_completed(_rows_task)


## Loads the pictures of [param terrain_id] that are not loaded yet, for a moment when nobody waits ([LoadingScreen]).
static func load_pictures(game_content: ContentDB, terrain_id: String) -> void:
	TerrainGround.of_terrain(game_content, terrain_id)
	DecorLayer.load_pictures(terrain_id)
	MapLandmark.load_pictures(game_content, terrain_id)


## Whether the world is worked out and drawn on every tile of [param view].
func ready_around(view: Rect2i) -> bool:
	if not _built:
		return false
	for part: Rect2i in _pending:
		if part.intersects(view):
			return false
	return true


## Works on the art until [param deadline] (in [method Time.get_ticks_usec]): takes in the pictures and rows other
## threads finished, then draws pieces nearest [param view] (tiles; empty: any order), each counted as
## [param piece_cost] microseconds of drawing (done when the frame is drawn). [param urgent]: the rows are waited
## for and the pieces in [param view] drawn whatever the time. Returns how many pieces were started.
func step(deadline: int, view: Rect2i, piece_cost: float, urgent: bool = false) -> int:
	_take_pictures()
	if _rows_task >= 0 and (WorkerThreadPool.is_task_completed(_rows_task) or (urgent and not _built)):
		_take_rows()
	if not _built:
		return 0
	if not view.has_area():
		view = Rect2i(Vector2i(floori(map.width * 0.5), floori(map.height * 0.5)), Vector2i.ONE)
	var middle: Vector2 = Vector2(view.get_center())
	_pending.sort_custom(func(a: Rect2i, b: Rect2i) -> bool:
		return Vector2(a.get_center()).distance_squared_to(middle) < Vector2(b.get_center()).distance_squared_to(middle))
	var started: int = 0
	var cost: int = maxi(roundi(piece_cost), 50)
	# Trees whose faded forest edges arrived: they belong to pieces already drawn (those in view at once).
	for part: Rect2i in _trees_later.duplicate():
		if not urgent and not part.intersects(view) and Time.get_ticks_usec() + cost > deadline:
			continue
		if DecorLayer.faded_ready(trees, DecorLayer.piece_of(part.position)):
			_trees_later.erase(part)
			_start_trees(part)
			deadline -= cost
			started += 1
	while not _again.is_empty() and Time.get_ticks_usec() + cost <= deadline:
		var redo: Rect2i = _again.pop_back()
		_start(redo, true)
		deadline -= cost
		started += 1
	while not _pending.is_empty() and ((urgent and _pending[0].intersects(view)) or Time.get_ticks_usec() + cost <= deadline):
		var next: Rect2i = _pending.pop_front()
		_start(next, false)
		deadline -= cost
		started += 1
	return started


## Shows or hides the world on the graphics card only: its pieces keep what they drew, so showing it again
## draws nothing anew (hiding a node the usual way would make every piece draw itself again when shown).
func set_shown(on: bool) -> void:
	_shown = on
	_visible(self, on)


## Shows the world as the one far below another (the Mortal Realm under the Cloud Realm): no grid, no names.
func set_below(on: bool) -> void:
	_below = on
	_visible(_grid, _grid_on and not on)
	_visible(_names, not on)


func show_grid(on: bool) -> void:
	_grid_on = on
	_visible(_grid, on and not _below)


## Turns the moving water on or off ([FrameBenchmark]); off, the ground's still water shows.
func show_water(on: bool) -> void:
	_water_on = on
	if _water != null:
		_visible(_water, on and _water_ready)


func set_wind(on: bool) -> void:
	_decor.set_wind(on)


## The world's terrain changed (clouds drifted): works it out again a little at a time, then draws again only the
## pieces that changed, and makes its pictures again.
func terrain_changed(state: GameState) -> void:
	_start_rows(state)
	_make_pictures(state, true)


## Makes the light map again on another thread when the lit sites or the glowing terrain changed since it was made;
## the old one shows meanwhile. [param lit]: the lit sites of this world ([method LightMap.glows_by_world]).
func refresh_light(lit: Array[Array]) -> void:
	var glows: PackedColorArray = LightMap.glows_of(content, map)
	if lit == _lit and glows == _glows and map.tiles == _lit_tiles:
		return
	_lit = lit
	_glows = glows
	_lit_tiles = map.tiles.duplicate()
	var tiles: PackedByteArray = _lit_tiles
	var width: int = map.width
	var height: int = map.height
	_start_task("light", func() -> Image: return LightMap.build(tiles, width, height, glows, lit))


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for task: Array in _tasks:
			var id: int = task[0]
			WorkerThreadPool.wait_for_task_completion(id)
		if _rows_task >= 0:
			WorkerThreadPool.wait_for_task_completion(_rows_task)


## Starts working out what every tile shows (ground, landmarks, trees) on another thread, from a copy of the map
## as it is now; a copy still being worked on is waited for first.
func _start_rows(state: GameState, first: bool = true) -> void:
	if _rows_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_rows_task)
		_rows_task = -1
	var copy: WorldMap = WorldMap.new()
	copy.def_id = map.def_id
	copy.width = map.width
	copy.height = map.height
	copy.palette = map.palette.duplicate()
	copy.above = map.above
	copy.tiles = map.tiles.duplicate()
	var next_ground: GroundMap = GroundMap.of(content, copy, world)
	var next_trees: DecorLayer.Rows = DecorLayer.prepare(content, copy, world)
	var arts: Dictionary[String, Texture2D] = MapLandmark.arts_of(content, copy)
	var taken: Dictionary[Vector2i, bool] = MapLandmark.site_cells(content, state, world)
	var the_content: ContentDB = content
	var index: int = world
	_rows_ground = next_ground
	_rows_trees = next_trees
	_rows_task = WorkerThreadPool.add_task(func() -> void:
		var used: Dictionary[String, bool] = {}
		for y: int in copy.height:
			next_ground.fill_row()
			MapLandmark.fill_row(the_content, copy, index, y, taken, next_trees.landmarks, used, arts)
			DecorLayer.fill_row(next_trees), first)


## Takes in the rows worked out on another thread. When the world was drawn before (its terrain changed), what
## changed is drawn again (a tile or two further each way: soft edges and trees reach over).
func _take_rows() -> void:
	WorkerThreadPool.wait_for_task_completion(_rows_task)
	_rows_task = -1
	DecorLayer.make_faded(_rows_trees)
	if _built:
		_mark_changed(_rows_ground.map.tiles)
	ground = _rows_ground
	trees = _rows_trees
	_rows_ground = null
	_rows_trees = null
	_tiles_drawn = ground.map.tiles
	_names.queue_redraw()
	if not _built:
		_build()


## Marks the pieces whose tiles in [param tiles] differ from those drawn, or lie next to such tiles.
func _mark_changed(tiles: PackedByteArray) -> void:
	# Rows compared whole first: a drift changes a few rows of a big map.
	var marked: Dictionary[Vector2i, bool] = {}
	var last_x: int = floori((map.width - 1) / float(MapChunks.SIZE))
	var last_y: int = floori((map.height - 1) / float(MapChunks.SIZE))
	for y: int in map.height:
		var first: int = y * map.width
		if tiles.slice(first, first + map.width) == _tiles_drawn.slice(first, first + map.width):
			continue
		var above: int = maxi(floori((y - 2) / float(MapChunks.SIZE)), 0)
		var below: int = mini(floori((y + 2) / float(MapChunks.SIZE)), last_y)
		for x: int in map.width:
			if tiles[first + x] == _tiles_drawn[first + x]:
				continue
			for py: int in range(above, below + 1):
				for px: int in range(maxi(floori((x - 2) / float(MapChunks.SIZE)), 0), mini(floori((x + 2) / float(MapChunks.SIZE)), last_x) + 1):
					marked[Vector2i(px, py)] = true
	for piece: Vector2i in marked:
		var corner: Vector2i = piece * MapChunks.SIZE
		var part: Rect2i = Rect2i(corner, Vector2i(mini(MapChunks.SIZE, map.width - corner.x), mini(MapChunks.SIZE, map.height - corner.y)))
		if not _pending.has(part) and not _again.has(part):
			_again.append(part)


## The rows are done: every piece waits to be drawn.
func _build() -> void:
	_built = true
	_pending = MapChunks.parts(_tiles())
	_names.queue_redraw()


## Draws piece [param part] of every layer ([param again]: it was drawn before; the terrain changed).
func _start(part: Rect2i, again: bool) -> void:
	var tiles: Vector2i = _tiles()
	MapChunks.start(_ground_layer, tiles, part, _draw_ground)
	if _water != null:
		MapChunks.start(_water, tiles, part, func(canvas: CanvasItem, piece: Rect2i) -> void: WaterLayer.draw_part(canvas, ground, piece))
	MapChunks.start(_blend, tiles, part, func(canvas: CanvasItem, piece: Rect2i) -> void: BlendLayer.draw_part(canvas, ground, piece))
	MapChunks.start(_grid, tiles, part, _draw_grid)
	if DecorLayer.faded_ready(trees, DecorLayer.piece_of(part.position)):
		_start_trees(part)
	elif not _trees_later.has(part):
		_trees_later.append(part)
	if again:
		_names.queue_redraw()


func _start_trees(part: Rect2i) -> void:
	MapChunks.start(_decor, _tiles(), part, func(canvas: CanvasItem, piece: Rect2i) -> void: DecorLayer.draw_part(canvas, trees, piece))


func _tiles() -> Vector2i:
	return Vector2i(map.width, map.height)


## Starts making the world's pictures on other threads, from plain data taken now.
func _make_pictures(state: GameState, again: bool) -> void:
	var tiles: PackedByteArray = map.tiles.duplicate()
	var width: int = map.width
	var height: int = map.height
	if _water != null:
		var kinds: PackedByteArray = WaterLayer.kinds_of(content, map)
		var detail: int = WaterLayer.mask_scale(width)
		_start_task("water", func() -> Image: return WaterLayer.mask_of(tiles, width, height, kinds, detail))
	refresh_light(LightMap.glows_by_world(content, state)[world])
	var def: WorldDef = content.get_world(map.def_id)
	if def != null and def.clouds != null or again:
		var clouds: PackedFloat32Array = PackedFloat32Array()
		var lasting: PackedByteArray = PackedByteArray()
		for terrain_id: String in map.palette:
			var terrain: TerrainDef = content.get_terrain(terrain_id)
			clouds.append(terrain.cloud if terrain != null else 0.0)
			lasting.append(1 if def != null and def.clouds != null and terrain_id == def.clouds.solid else 0)
		var drifting: Array[Vector2i] = []
		for cloud: WorldMap.Drift in map.drifts:
			drifting.append_array(cloud.cells)
		_start_task("clouds", func() -> Image: return CloudLayer.mask_of(tiles, width, height, clouds, lasting, drifting))
	else:
		clouds_known = true


func _start_task(kind: String, make: Callable) -> void:
	var made: Array[Image] = [null]
	var task: int = WorkerThreadPool.add_task(func() -> void: made[0] = make.call())
	_tasks.append([task, kind, made])


## Takes in the pictures other threads have finished.
func _take_pictures() -> void:
	for task: Array in _tasks.duplicate():
		var id: int = task[0]
		if not WorkerThreadPool.is_task_completed(id):
			continue
		WorkerThreadPool.wait_for_task_completion(id)
		_tasks.erase(task)
		var holder: Array = task[2]
		var image: Image = holder[0]
		var picture: ImageTexture = ImageTexture.create_from_image(image) if image != null else null
		var kind: String = task[1]
		match kind:
			"water":
				_water.set_mask(content, picture, Vector2i(map.width, map.height))
				_water_ready = true
				_visible(_water, _water_on)
			"light":
				light_map = picture
				pictures_changed.emit(kind)
			"clouds":
				cloud_mask = picture
				clouds_known = true
				pictures_changed.emit(kind)


func _draw_ground(canvas: CanvasItem, part: Rect2i) -> void:
	# Tiles never overlap: each picture's tiles are drawn together, so they batch into few draw calls.
	var by_art: Dictionary[Texture2D, Array] = {}
	for y: int in range(part.position.y, part.end.y):
		for x: int in range(part.position.x, part.end.x):
			var cell: Vector2i = Vector2i(x, y)
			var art: Texture2D = ground.art_at(cell)
			if art == null:
				continue
			if not by_art.has(art):
				by_art[art] = []
			by_art[art].append([Rect2(Vector2(cell * MapView.TILE), Vector2(MapView.TILE, MapView.TILE)), ground.region_at(cell)])
	for art: Texture2D in by_art:
		for tile: Array in by_art[art]:
			var rect: Rect2 = tile[0]
			var region: Rect2 = tile[1]
			canvas.draw_texture_rect_region(art, rect, region)


## The tile grid of [param part]: over open sky (a world above another) only the edges of tiles one can stand on.
func _draw_grid(canvas: CanvasItem, part: Rect2i) -> void:
	var def: WorldDef = content.get_world(map.def_id)
	if def != null and not def.below.is_empty():
		for y: int in range(part.position.y, part.end.y):
			for x: int in range(part.position.x, part.end.x):
				if _open_sky(Vector2i(x, y)):
					continue
				var corner: Vector2 = Vector2(x, y) * MapView.TILE
				var tile: float = MapView.TILE
				canvas.draw_line(corner, corner + Vector2(tile, 0), GRID_COLOR, 1.0)
				canvas.draw_line(corner, corner + Vector2(0, tile), GRID_COLOR, 1.0)
				if x == map.width - 1 or _open_sky(Vector2i(x + 1, y)):
					canvas.draw_line(corner + Vector2(tile, 0), corner + Vector2(tile, tile), GRID_COLOR, 1.0)
				if y == map.height - 1 or _open_sky(Vector2i(x, y + 1)):
					canvas.draw_line(corner + Vector2(0, tile), corner + Vector2(tile, tile), GRID_COLOR, 1.0)
		return
	var top: float = part.position.y * MapView.TILE
	var bottom: float = part.end.y * MapView.TILE
	var left: float = part.position.x * MapView.TILE
	var right: float = part.end.x * MapView.TILE
	for x: int in range(part.position.x, part.end.x + 1):
		canvas.draw_line(Vector2(x * MapView.TILE, top), Vector2(x * MapView.TILE, bottom), GRID_COLOR, 1.0)
	for y: int in range(part.position.y, part.end.y + 1):
		canvas.draw_line(Vector2(left, y * MapView.TILE), Vector2(right, y * MapView.TILE), GRID_COLOR, 1.0)


## Whether [param cell] is open sky: see-through and not walkable (the world below shows there).
func _open_sky(cell: Vector2i) -> bool:
	var terrain: TerrainDef = content.get_terrain(map.terrain_at(cell))
	return terrain != null and terrain.see_through and not terrain.passable


## The names of the landmarks ([MapLandmark]), floating faintly just above each, free to reach over the tiles and
## decorations around it.
func _draw_names() -> void:
	if trees == null or name_font == null:
		return
	for landmark: MapLandmark in trees.landmarks.values():
		var terrain: TerrainDef = content.get_terrain(trees.map.terrain_at(landmark.cell))
		var grown: float = terrain.decor_scale if terrain != null else 1.3
		var stands: Vector2 = (Vector2(landmark.cell) + Vector2(0.5, 1.0)) * MapView.TILE
		var top: Vector2 = DecorLayer.top_of(landmark.art, stands, grown)
		var spot: Vector2 = Vector2(top.x - NAME_WIDTH * 0.5, top.y - NAME_GAP)
		_names.draw_string_outline(name_font, spot, landmark.name, HORIZONTAL_ALIGNMENT_CENTER, NAME_WIDTH, NAME_SIZE,
			NAME_OUTLINE, NAME_SHADE)
		_names.draw_string(name_font, spot, landmark.name, HORIZONTAL_ALIGNMENT_CENTER, NAME_WIDTH, NAME_SIZE, NAME_COLOR)


func _layer(node: Node2D) -> Node2D:
	add_child(node)
	return node


## Shows or hides [param item] on the graphics card only (see [method set_shown]).
static func _visible(item: CanvasItem, on: bool) -> void:
	RenderingServer.canvas_item_set_visible(item.get_canvas_item(), on)
