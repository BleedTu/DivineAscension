class_name DecorLayer
extends Node2D
## The world map's decorations, drawn over the ground and under sites and army cards: a grove on every forest
## tile (assets/decor/<terrain id>_1.png, _2.png, ...: one tile's grove with free space around it and its
## shadow, cut by tools/cut_decor.gd), and dense forest (<terrain id>_dense.png, a strip of tiles) on tiles
## with the same terrain on all four sides. The wind sways them all (decor_wind.gdshader).
##
## Groves are drawn a little larger than their tile (the terrain's decor_scale), standing in its lower part, so their crowns reach over the
## tile behind; everything is drawn back to front by where it stands, so nearer trees cover farther ones. Where
## dense forest meets a tile that is not dense, its strip fades out and a grove stands across that edge, so a
## forest ends in whole trees, never a straight cut.
##
## What stands where is picked by the tile, not the game's dice: a forest always looks the same, and no tile
## shows the same grove as the tile to its left or above it. The sway runs on the graphics card: the layer is
## drawn again only when the map changes.

const WIND: Shader = preload("res://game/map/decor_wind.gdshader")
const STILL: Shader = preload("res://game/map/decor_still.gdshader")
## How a picture moves (the red of the colour it is drawn with): not at all, in the wind with the warm light on it, swung by the water,
## or standing still with steam rising from it.
const STILL_ART: float = 0.0
const IN_WIND: float = 1.0
const IN_SURGE: float = 0.5
const WITH_STEAM: float = 0.25
## Steam rises a little differently from every picture: the red of its colour lies up to so many of these steps to either side of [constant
## WITH_STEAM]. (The shader cannot tell pictures apart otherwise: what it works out at their corners differs between their two triangles.)
const STEAMS: int = 10
const STEAM_STEP: float = 0.004
## Most mouths one picture's steam may rise from.
const MOUTHS: int = 5
## How far a picture at the side of a world beneath the sea may reach over its edge, as a share of the picture (its free margin).
const OVER_EDGE: float = 0.05
## How far a picture that stands loose in its tile may be off its place, as shares of the tile.
const LOOSE: Vector2 = Vector2(0.09, 0.08)
## Pixels of decoration art per map tile: a grove's cell and the dense strip's height.
const ART_TILE: int = 256
## Pictures across a terrain's decoration atlas.
const ATLAS_COLUMNS: int = 4
## Where a grove along a dense edge stands, in tiles from the dense tile's top-left corner (its cell's bottom
## middle), and how far it may be moved along the edge.
const EDGE_TOP: Vector2 = Vector2(0.5, 0.55)
const EDGE_BOTTOM: Vector2 = Vector2(0.5, 1.4)
const EDGE_LEFT: Vector2 = Vector2(0.0, 1.0)
const EDGE_RIGHT: Vector2 = Vector2(1.0, 1.0)
const EDGE_JITTER: float = 0.12
## How far the dense strip fades out at an edge, in art pixels (it varies along the edge).
const FADE: float = 52.0
## The edges of a dense tile that border a tile which is not dense.
enum Edge { TOP = 1, RIGHT = 2, BOTTOM = 4, LEFT = 8 }


## One picture to draw: where it stands (to sort by), the art and which part of it, and where on the map.
class Item:
	var stands: Vector2 = Vector2.ZERO
	## How it moves: [constant STILL_ART], [constant IN_WIND], [constant IN_SURGE] or [constant WITH_STEAM].
	var moves: float = STILL_ART
	## How bright it is drawn (the terrain's decor_light).
	var light: float = 1.0
	## Drawn as if it stood this much nearer (in map pixels): the terrain's decor_front.
	var ahead: float = 0.0
	## The atlas its art lies in, in pictures across and down (1 x 1: a picture of its own).
	var grid: Vector2i = Vector2i.ONE
	var art: Texture2D
	## A dense piece: the key of its faded art, made on another thread ([method faded_ready]); empty otherwise.
	var faded: String = ""
	var region: Rect2 = Rect2()
	var rect: Rect2 = Rect2()


## Where the row-by-row work ([method fill_row]) stands for one world. It may run on another thread: everything it
## reads is gathered first on the main thread ([method prepare]), and the faded pieces it needs are made after
## ([method make_faded]).
class Rows:
	var world: int = 0
	var map: WorldMap
	var content: ContentDB
	var landmarks: Dictionary[Vector2i, MapLandmark] = {}
	var rows_done: int = 0
	var above: Dictionary[int, int] = {}
	## The items by the piece of the map ([MapChunks]) they stand in.
	var pieces: Dictionary[Vector2i, Array] = {}
	## What each palette entry of the map stands for here ([method prepare]).
	var kinds: Array[Kind] = []
	## Faded dense pieces the items need: key -> [terrain id, piece, edges].
	var needed: Dictionary[String, Array] = {}


## What [method fill_row] needs to know of one terrain, looked up once per map.
class Kind:
	var terrain_id: String = ""
	var groves: Array = []
	var grid: Vector2i = Vector2i.ONE
	## The dense strip; null for none.
	var dense: Texture2D
	## Pieces in the dense strip.
	var dense_pieces: int = 1
	## Whether a landmark can stand on it (one of its kinds has art).
	var landmarks: bool = false
	var moves: float = STILL_ART
	var grown: float = 1.3
	var light: float = 1.0
	var ahead: float = 0.0
	## Its pictures stand clear of their tile's lower edge (the terrain's decor_lift): each a little off the middle.
	var loose: bool = false
	## Each grove's place around the spot it stands on, and its whole picture ([method _grove]).
	var shapes: Array[Rect2] = []
	var regions: Array[Rect2] = []


## Faded pieces made together on another thread: all those of one set of edges, which fade alike.
class Batch:
	var task: int = -1
	var edges: int = 0
	var keys: PackedStringArray = PackedStringArray()
	## For each key, the unpacked strip and which piece of it; then the pictures made.
	var strips: Array[Image] = []
	var pieces: PackedInt32Array = PackedInt32Array()
	var made: Array[Image] = []


# Made once and shared by every world's layer.
static var _groves: Dictionary[String, Array] = {}
static var _grids: Dictionary[String, Vector2i] = {}
static var _dense: Dictionary[String, Texture2D] = {}
## Dense pieces with faded edges, by terrain, piece and edges.
static var _faded: Dictionary[String, Texture2D] = {}
## The dense strips, unpacked for making faded pieces, by terrain.
static var _strips: Dictionary[String, Image] = {}
## Faded pieces being made on other threads, and the keys of all of them.
static var _batches: Array[Batch] = []
static var _making: Dictionary[String, bool] = {}

## The part of the map decorations are drawn on (left, top, right, bottom, in map pixels), and the mouths steam rises from.
const EVERYWHERE: Vector4 = Vector4(-1e6, -1e6, 1e6, 1e6)
var _shown: Vector4 = EVERYWHERE
var _mouths: PackedVector4Array = PackedVector4Array()


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	set_wind(true)


## Turns the wind on or off (off: the trees stand still, drawn by a simpler shader).
func set_wind(on: bool) -> void:
	var look: ShaderMaterial = ShaderMaterial.new()
	look.shader = WIND if on else STILL
	look.set_shader_parameter("shown", _shown)
	if on:
		look.set_shader_parameter("noise", BlendLayer.noise_texture())
		look.set_shader_parameter("mouths", _mouths)
	material = look


## Tells the layer about [param map]: a world beneath the sea ends in a straight edge, its water does not reach what stands over it; and
## where the steam rises from its pictures.
func set_map(content: ContentDB, map: WorldMap) -> void:
	_shown = Vector4(0.0, 0.0, map.width, map.height) * PlaceholderArt.MAP_TILE if map.above >= 0 else EVERYWHERE
	_mouths = PackedVector4Array()
	for terrain_id: String in map.palette:
		var terrain: TerrainDef = content.get_terrain(terrain_id)
		if terrain != null and terrain.motion == TerrainDef.STEAM and _mouths.is_empty():
			_mouths = mouths_of(terrain_id)
	var look: ShaderMaterial = material
	look.set_shader_parameter("shown", _shown)
	look.set_shader_parameter("mouths", _mouths)


## Where steam rises from the pictures of [param terrain_id] (assets/decor/<id>_steam.json, "mouths": for each picture up to [constant
## MOUTHS] of them, each x and y in the picture and its breadth, as shares of the picture): [constant MOUTHS] for every picture, those it
## does not have with a breadth of 0.
static func mouths_of(terrain_id: String) -> PackedVector4Array:
	var found: PackedVector4Array = PackedVector4Array()
	var path: String = "res://assets/decor/%s_steam.json" % terrain_id
	var parsed: Variant = DictRead.parse_json(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	if not parsed is Dictionary:
		return found
	var data: Dictionary = parsed
	for entry: Variant in DictRead.get_array(data, "mouths"):
		var picture: Array = entry if entry is Array else []
		for index: int in MOUTHS:
			var mouth: Array = picture[index] if index < picture.size() and picture[index] is Array else []
			found.append(Vector4(DictRead.to_float(mouth[0]), DictRead.to_float(mouth[1]), DictRead.to_float(mouth[2]), 0.0) if mouth.size() == 3
				else Vector4.ZERO)
	return found


static func _moves_of(terrain: TerrainDef) -> float:
	if terrain == null:
		return STILL_ART
	match terrain.motion:
		TerrainDef.SURGE:
			return IN_SURGE
		TerrainDef.STEAM:
			return WITH_STEAM
	return IN_WIND if terrain.wind else STILL_ART


## Draws the items of [param rows] standing on the piece [param part] onto [param canvas], back rows first.
static func draw_part(canvas: CanvasItem, rows: Rows, part: Rect2i) -> void:
	var piece: Vector2i = piece_of(part.position)
	if not rows.pieces.has(piece):
		return
	var items: Array = rows.pieces[piece]
	items.sort_custom(func(a: Item, b: Item) -> bool:
		var a_y: float = a.stands.y + a.ahead
		var b_y: float = b.stands.y + b.ahead
		return a_y < b_y or (a_y == b_y and a.stands.x < b.stands.x))
	for item: Item in items:
		if not item.faded.is_empty():
			if not _faded.has(item.faded):
				continue
			item.art = _faded[item.faded]
			item.region = Rect2(Vector2.ZERO, item.art.get_size())
		# The shader reads the colour's red as how the picture moves, its green as brightness and its blue and
		# alpha as the atlas grid: the colour does not tint the picture.
		canvas.draw_texture_rect_region(item.art, item.rect, item.region,
			Color(item.moves, item.light, item.grid.x / 8.0, item.grid.y / 8.0))


## The piece of the map ([MapChunks]) holding tile [param cell].
static func piece_of(cell: Vector2i) -> Vector2i:
	return Vector2i(floori(cell.x / float(MapChunks.SIZE)), floori(cell.y / float(MapChunks.SIZE)))


## Whether every faded piece the items on [param piece] need is made (see [method poll]).
static func faded_ready(rows: Rows, piece: Vector2i) -> bool:
	if not rows.pieces.has(piece):
		return true
	for item: Item in rows.pieces[piece]:
		if not item.faded.is_empty() and not _faded.has(item.faded):
			return false
	return true


## Takes in the faded pieces other threads have finished.
static func poll() -> void:
	for batch: Batch in _batches.duplicate():
		if not WorkerThreadPool.is_task_completed(batch.task):
			continue
		WorkerThreadPool.wait_for_task_completion(batch.task)
		_batches.erase(batch)
		for index: int in batch.keys.size():
			_faded[batch.keys[index]] = ImageTexture.create_from_image(batch.made[index])
			_making.erase(batch.keys[index])


## Waits for the faded pieces still being made (before the game closes) and forgets every picture made (art
## read anew).
static func forget() -> void:
	for batch: Batch in _batches:
		WorkerThreadPool.wait_for_task_completion(batch.task)
	_batches.clear()
	_making.clear()
	_strips.clear()
	_faded.clear()
	_groves.clear()
	_grids.clear()
	_dense.clear()


## Works out the decorations of the next row of [param rows]'s map. The landmarks of that row must be known.
## Rows for world [param world] ([param map]): gathers on this thread what [method fill_row] reads.
static func prepare(content: ContentDB, map: WorldMap, world: int) -> Rows:
	var rows: Rows = Rows.new()
	rows.world = world
	rows.map = map
	rows.content = content
	for terrain_id: String in map.palette:
		var kind: Kind = Kind.new()
		var terrain: TerrainDef = content.get_terrain(terrain_id)
		kind.terrain_id = terrain_id
		kind.groves = _groves_of(terrain_id)
		kind.grid = _grids[terrain_id]
		kind.dense = _dense_of(terrain_id)
		if kind.dense != null:
			kind.dense_pieces = maxi(roundi(float(kind.dense.get_width()) / kind.dense.get_height()), 1)
		kind.landmarks = terrain != null and terrain.landmark_percent > 0 and not terrain.landmarks.is_empty()
		kind.moves = _moves_of(terrain)
		kind.loose = terrain != null and terrain.decor_lift > 0.0
		kind.grown = terrain.decor_scale if terrain != null else 1.3
		kind.light = terrain.decor_light if terrain != null else 1.0
		# A row and a little more: over the decorations of the row in front, not of its own terrain's.
		kind.ahead = PlaceholderArt.MAP_TILE + 0.5 if terrain != null and terrain.decor_front else 0.0
		for art: Texture2D in kind.groves:
			var shape: Item = _grove(art, Vector2.ZERO, kind.grown)
			if terrain != null:
				shape.rect.position.y -= terrain.decor_lift * PlaceholderArt.MAP_TILE
			kind.shapes.append(shape.rect)
			kind.regions.append(shape.region)
		rows.kinds.append(kind)
	return rows


## Loads the pictures of [param terrain_id] that are not loaded yet.
static func load_pictures(terrain_id: String) -> void:
	_groves_of(terrain_id)
	_dense_of(terrain_id)


## Starts making the faded pieces [param rows] needs that are not made yet (on other threads: [method poll]).
static func make_faded(rows: Rows) -> void:
	var by_edges: Dictionary[int, Batch] = {}
	for key: String in rows.needed:
		if _faded.has(key) or _making.has(key):
			continue
		var need: Array = rows.needed[key]
		var terrain_id: String = need[0]
		var piece: int = need[1]
		var edges: int = need[2]
		if not by_edges.has(edges):
			by_edges[edges] = Batch.new()
			by_edges[edges].edges = edges
		var batch: Batch = by_edges[edges]
		batch.keys.append(key)
		batch.strips.append(_strip_of(terrain_id))
		batch.pieces.append(piece)
		_making[key] = true
	for batch: Batch in by_edges.values():
		_batches.append(batch)
		# Before other work on other threads: trees in view may be waiting for it.
		batch.task = WorkerThreadPool.add_task(_fade_batch.bind(batch), true)


static func fill_row(rows: Rows) -> void:
	var map: WorldMap = rows.map
	var world: int = rows.world
	var y: int = rows.rows_done
	var tile: float = PlaceholderArt.MAP_TILE
	var left: int = -1
	var row: Dictionary[int, int] = {}
	var first: int = y * map.width
	for x: int in map.width:
		var kind: Kind = rows.kinds[map.tiles[first + x]]
		var cell: Vector2i = Vector2i(x, y)
		var landmark: MapLandmark = rows.landmarks[cell] if kind.landmarks and rows.landmarks.has(cell) else null
		var dense: bool = kind.dense != null and _is_dense(rows, x, y)
		if kind.groves.is_empty() and landmark == null and not dense:
			left = -1
			continue
		var corner: Vector2 = Vector2(cell) * tile
		if landmark != null:
			_add(rows, _item(_grove(landmark.art, corner + Vector2(0.5, 1.0) * tile, kind.grown), kind, Vector2i.ONE))
			left = -1
			continue
		if dense:
			var edges: int = 0
			if not _is_dense(rows, x, y - 1):
				edges |= Edge.TOP
			if not _is_dense(rows, x + 1, y):
				edges |= Edge.RIGHT
			if not _is_dense(rows, x, y + 1):
				edges |= Edge.BOTTOM
			if not _is_dense(rows, x - 1, y):
				edges |= Edge.LEFT
			var piece: Item = Item.new()
			piece.stands = corner + Vector2(0.0, 0.01)
			piece.faded = "%s/%d/%d" % [kind.terrain_id, posmod(x, kind.dense_pieces), edges]
			if not rows.needed.has(piece.faded):
				rows.needed[piece.faded] = [kind.terrain_id, posmod(x, kind.dense_pieces), edges]
			piece.rect = Rect2(corner, Vector2(tile, tile))
			_add(rows, _item(piece, kind, Vector2i.ONE))
			if edges != 0 and not kind.groves.is_empty():
				for edge: int in [Edge.TOP, Edge.RIGHT, Edge.BOTTOM, Edge.LEFT]:
					if edges & edge:
						var roll: int = hash([world, x, y, edge]) & 0x7fffffff
						var along: float = (float(roll % 1000) / 999.0 * 2.0 - 1.0) * EDGE_JITTER
						var spot: Vector2 = _edge_spot(edge) + (Vector2(along, 0.0) if edge == Edge.TOP or edge == Edge.BOTTOM else Vector2(0.0, along))
						_add(rows, _grove_of_kind(kind, roll % kind.groves.size(), corner + spot * tile))
			left = -1
			continue
		# A grove by the tile; never the same as the tile to the left or above.
		var choice: int = (hash([world, x, y, "grove"]) & 0x7fffffff) % kind.groves.size()
		for _try: int in 3:
			if choice != left and choice != (rows.above[x] if rows.above.has(x) else -1):
				break
			choice = (choice + 3) % kind.groves.size()
		left = choice
		row[x] = choice
		var stands: Vector2 = Vector2(0.5, 1.0)
		if kind.loose:
			var off: int = hash([world, x, y, "off"]) & 0x7fffffff
			stands += Vector2(off % 101 - 50, floori(off / 101.0) % 101 - 50) / 50.0 * LOOSE
		var grove: Item = _grove_of_kind(kind, choice, corner + stands * tile)
		if kind.moves == WITH_STEAM:
			grove.moves += ((hash([world, x, y, "steam"]) & 0x7fffffff) % (STEAMS * 2 + 1) - STEAMS) * STEAM_STEP
		if map.above >= 0:
			# Beneath the sea it stays inside the map's sides: the water ends there.
			var over: float = grove.rect.size.x * OVER_EDGE
			grove.rect.position.x = clampf(grove.rect.position.x, -over, map.width * tile - grove.rect.size.x + over)
		_add(rows, grove)
	rows.above = row
	rows.rows_done += 1


## Grove [param index] of [param kind] standing at [param stands].
static func _grove_of_kind(kind: Kind, index: int, stands: Vector2) -> Item:
	var item: Item = Item.new()
	item.stands = stands
	item.art = kind.groves[index]
	item.region = kind.regions[index]
	item.rect = Rect2(stands + kind.shapes[index].position, kind.shapes[index].size)
	return _item(item, kind, kind.grid)


## [param item] with [param kind]'s look: still or swaying, its light, how far ahead it is drawn, and its atlas
## [param grid].
static func _item(item: Item, kind: Kind, grid: Vector2i) -> Item:
	item.moves = kind.moves
	item.light = kind.light
	item.ahead = kind.ahead
	item.grid = grid
	return item


## Files [param item] under the piece of the map it stands in.
static func _add(rows: Rows, item: Item) -> void:
	var cell: Vector2i = Vector2i((item.stands / PlaceholderArt.MAP_TILE).floor()).clamp(Vector2i.ZERO,
		Vector2i(rows.map.width - 1, rows.map.height - 1))
	var piece: Vector2i = piece_of(cell)
	if not rows.pieces.has(piece):
		rows.pieces[piece] = []
	rows.pieces[piece].append(item)


## Where [param art] is drawn when it stands at [param stands], [param grown] times its tile like a grove.
static func rect_of(art: Texture2D, stands: Vector2, grown: float) -> Rect2:
	return _grove(art, stands, grown).rect


## Where the top of [param art] is on the map when it stands at [param stands], drawn [param grown] times its
## tile like a grove (for a landmark's name above it).
static func top_of(art: Texture2D, stands: Vector2, grown: float) -> Vector2:
	var item: Item = _grove(art, stands, grown)
	return Vector2(stands.x, item.rect.position.y + item.rect.size.y * MapLandmark.top_share(art))


## A grove whose cell's bottom middle stands at [param stands]: drawn [param grown] times its tile,
## with its free margin around it.
static func _grove(art: Texture2D, stands: Vector2, grown: float) -> Item:
	var item: Item = Item.new()
	var scale_to_map: float = PlaceholderArt.MAP_TILE * grown / ART_TILE
	var margin: float = (art.get_width() - ART_TILE) * 0.5
	item.stands = stands
	item.art = art
	item.region = Rect2(Vector2.ZERO, art.get_size())
	item.rect = Rect2(stands - Vector2(art.get_width() * 0.5, margin + ART_TILE) * scale_to_map, art.get_size() * scale_to_map)
	return item


## Whether tile ([param x], [param y]) is dense: a terrain with a dense strip with the same terrain left, right,
## above and below it (the map's edge counts as open ground).
static func _is_dense(rows: Rows, x: int, y: int) -> bool:
	var map: WorldMap = rows.map
	if x < 0 or y < 0 or x >= map.width or y >= map.height:
		return false
	var at: int = y * map.width + x
	var here: int = map.tiles[at]
	if rows.kinds[here].dense == null:
		return false
	return x > 0 and x < map.width - 1 and y > 0 and y < map.height - 1 and map.tiles[at - 1] == here \
		and map.tiles[at + 1] == here and map.tiles[at - map.width] == here and map.tiles[at + map.width] == here


## The ordinary decorations of terrain [param terrain_id] (groves, hills, peaks), packed into one atlas when
## they are all one size, each a part of it, so the layer draws them in few draw calls ([member _grids]: the
## atlas's pictures across and down).
static func _groves_of(terrain_id: String) -> Array:
	if _groves.has(terrain_id):
		return _groves[terrain_id]
	var pictures: Array[Texture2D] = PlaceholderArt.decor(terrain_id)
	_groves[terrain_id] = pictures
	_grids[terrain_id] = Vector2i.ONE
	if pictures.size() < 2:
		return pictures
	var size: Vector2i = Vector2i(pictures[0].get_size())
	for picture: Texture2D in pictures:
		if Vector2i(picture.get_size()) != size:
			return pictures
	var columns: int = mini(pictures.size(), ATLAS_COLUMNS)
	var rows: int = ceili(float(pictures.size()) / columns)
	var sheet: Image = Image.create_empty(size.x * columns, size.y * rows, false, Image.FORMAT_RGBA8)
	for index: int in pictures.size():
		var image: Image = pictures[index].get_image()
		if image.is_compressed():
			image.decompress()
		image.clear_mipmaps()
		image.convert(Image.FORMAT_RGBA8)
		sheet.blit_rect(image, Rect2i(Vector2i.ZERO, size), Vector2i(index % columns, floori(float(index) / columns)) * size)
	sheet.generate_mipmaps()
	var atlas: ImageTexture = ImageTexture.create_from_image(sheet)
	var parts: Array[Texture2D] = []
	for index: int in pictures.size():
		var part: AtlasTexture = AtlasTexture.new()
		part.atlas = atlas
		part.region = Rect2(Vector2(Vector2i(index % columns, floori(float(index) / columns)) * size), Vector2(size))
		parts.append(part)
	_groves[terrain_id] = parts
	_grids[terrain_id] = Vector2i(columns, rows)
	return parts


static func _dense_of(terrain_id: String) -> Texture2D:
	if not _dense.has(terrain_id):
		_dense[terrain_id] = PlaceholderArt.texture("decor", terrain_id + PlaceholderArt.DENSE)
	return _dense[terrain_id]


## Terrain [param terrain_id]'s dense strip, unpacked once for all its faded pieces.
static func _strip_of(terrain_id: String) -> Image:
	if not _strips.has(terrain_id):
		var strip: Image = _dense_of(terrain_id).get_image()
		if strip.is_compressed():
			strip.decompress()
		strip.clear_mipmaps()
		strip.convert(Image.FORMAT_RGBA8)
		_strips[terrain_id] = strip
	return _strips[terrain_id]


## Makes the pictures of [param batch]: each piece of a strip, fading out towards the batch's edges. How much of a
## pixel is kept is the same for all of them, so it is worked out once, and only the pixels that fade are touched.
## Changes nothing but the batch, so it runs on another thread.
static func _fade_batch(batch: Batch) -> void:
	var side: int = batch.strips[0].get_height()
	var keep: PackedFloat32Array = _keep_of(side, batch.edges)
	# The alpha bytes to change, and what to keep of them.
	var places: PackedInt32Array = PackedInt32Array()
	var shares: PackedFloat32Array = PackedFloat32Array()
	for index: int in side * side:
		if keep[index] < 1.0:
			places.append(index * 4 + 3)
			shares.append(keep[index])
	for number: int in batch.keys.size():
		if batch.strips[number].get_height() != side:
			# Art of another size (a mod's): its own pattern.
			var other: Batch = Batch.new()
			other.edges = batch.edges
			other.keys = PackedStringArray([batch.keys[number]])
			other.strips = [batch.strips[number]]
			other.pieces = PackedInt32Array([batch.pieces[number]])
			_fade_batch(other)
			batch.made.append(other.made[0])
			continue
		var image: Image = batch.strips[number].get_region(Rect2i(batch.pieces[number] * side, 0, side, side))
		var data: PackedByteArray = image.get_data()
		for index: int in places.size():
			var place: int = places[index]
			var alpha: int = data[place]
			if alpha > 0:
				data[place] = roundi(alpha * shares[index])
		image.set_data(side, side, false, Image.FORMAT_RGBA8, data)
		image.generate_mipmaps()
		batch.made.append(image)


## How much of each pixel of a piece [param side] pixels wide is kept when it fades out towards [param edges]: only the
## bands along those edges are worked out.
static func _keep_of(side: int, edges: int) -> PackedFloat32Array:
	var keep: PackedFloat32Array = PackedFloat32Array()
	keep.resize(side * side)
	keep.fill(1.0)
	var band: int = mini(ceili(FADE), side)
	for inside: int in band:
		for along: int in side:
			if edges & Edge.TOP:
				_keep_less(keep, inside * side + along, _fade(inside, along))
			if edges & Edge.BOTTOM:
				_keep_less(keep, (side - 1 - inside) * side + along, _fade(inside, along + 97))
			if edges & Edge.LEFT:
				_keep_less(keep, along * side + inside, _fade(inside, along + 31))
			if edges & Edge.RIGHT:
				_keep_less(keep, along * side + side - 1 - inside, _fade(inside, along + 211))
	return keep


static func _keep_less(keep: PackedFloat32Array, index: int, share: float) -> void:
	if share < keep[index]:
		keep[index] = share


## How much of the dense strip shows [param inside] pixels from a fading edge, at [param along] pixels along
## it: nothing at the edge, all of it past a depth that wanders along the edge.
static func _fade(inside: int, along: int) -> float:
	var depth: float = FADE * (0.75 + 0.25 * sin(along * 0.083) * cos(along * 0.031))
	return smoothstep(0.0, depth, float(inside))


static func _edge_spot(edge: int) -> Vector2:
	match edge:
		Edge.TOP:
			return EDGE_TOP
		Edge.BOTTOM:
			return EDGE_BOTTOM
		Edge.LEFT:
			return EDGE_LEFT
	return EDGE_RIGHT
