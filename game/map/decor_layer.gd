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
	## Drawn as it is, without wind or warm light (the terrain's "wind" is off).
	var still: bool = false
	## How bright it is drawn (the terrain's decor_light).
	var light: float = 1.0
	## Drawn as if it stood this much nearer (in map pixels): the terrain's decor_front.
	var ahead: float = 0.0
	## The atlas its art lies in, in pictures across and down (1 x 1: a picture of its own).
	var grid: Vector2i = Vector2i.ONE
	var art: Texture2D
	var region: Rect2 = Rect2()
	var rect: Rect2 = Rect2()


var map_view: MapView
var _groves: Dictionary[String, Array] = {}
var _grids: Dictionary[String, Vector2i] = {}
var _dense: Dictionary[String, Texture2D] = {}
## Dense pieces with faded edges, by terrain, piece and edges.
var _faded: Dictionary[String, Texture2D] = {}


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	set_wind(true)


## Turns the wind on or off (off: the trees stand still, drawn by a simpler shader).
func set_wind(on: bool) -> void:
	var look: ShaderMaterial = ShaderMaterial.new()
	look.shader = WIND if on else STILL
	material = look


## Draws the layer again for the world shown (the map shown changed), in pieces ([MapChunks]): each piece draws
## the trees standing on its tiles, back rows first.
func redraw() -> void:
	MapChunks.clear(self)
	if map_view == null or Game.core == null:
		return
	var state: GameState = Game.core.state
	var world: int = map_view.world_index
	if world < 0 or world >= state.worlds.size():
		return
	var map: WorldMap = state.worlds[world]
	var items: Array[Item] = _items(world, map)
	items.sort_custom(func(a: Item, b: Item) -> bool:
		var a_y: float = a.stands.y + a.ahead
		var b_y: float = b.stands.y + b.ahead
		return a_y < b_y or (a_y == b_y and a.stands.x < b.stands.x))
	var tiles: Vector2i = Vector2i(map.width, map.height)
	var pieces: Dictionary[Vector2i, Array] = {}
	for item: Item in items:
		var cell: Vector2i = Vector2i((item.stands / MapView.TILE).floor()).clamp(Vector2i.ZERO, tiles - Vector2i.ONE)
		var piece: Vector2i = Vector2i(floori(cell.x / float(MapChunks.SIZE)), floori(cell.y / float(MapChunks.SIZE)))
		if not pieces.has(piece):
			pieces[piece] = []
		pieces[piece].append(item)
	MapChunks.fill(self, tiles, func(canvas: CanvasItem, part: Rect2i) -> void:
		var piece: Vector2i = Vector2i(floori(part.position.x / float(MapChunks.SIZE)), floori(part.position.y / float(MapChunks.SIZE)))
		if not pieces.has(piece):
			return
		for item: Item in pieces[piece]:
			# The shader reads the colour's red as "sway and warm light", its green as brightness and its blue and
			# alpha as the atlas grid: the colour does not tint the picture.
			canvas.draw_texture_rect_region(item.art, item.rect, item.region,
				Color(0.0 if item.still else 1.0, item.light, item.grid.x / 8.0, item.grid.y / 8.0)))


func _items(world: int, map: WorldMap) -> Array[Item]:
	var items: Array[Item] = []
	var tile: float = MapView.TILE
	var above: Dictionary[int, int] = {}
	var landmarks: Dictionary[Vector2i, MapLandmark] = MapLandmark.of_map(Game.content, map, world,
		MapLandmark.site_cells(Game.content, Game.core.state, world))
	for y: int in map.height:
		var left: int = -1
		var row: Dictionary[int, int] = {}
		for x: int in map.width:
			var cell: Vector2i = Vector2i(x, y)
			var terrain_id: String = map.terrain_at(cell)
			var groves: Array = _groves_of(terrain_id)
			var still: bool = not _windy(terrain_id)
			var terrain: TerrainDef = Game.content.get_terrain(terrain_id)
			var grown: float = terrain.decor_scale if terrain != null else 1.3
			var light: float = terrain.decor_light if terrain != null else 1.0
			# A row and a little more: over the decorations of the row in front, not of its own terrain's.
			var ahead: float = tile + 0.5 if terrain != null and terrain.decor_front else 0.0
			var corner: Vector2 = Vector2(cell) * tile
			if landmarks.has(cell):
				var landmark: Item = _grove(landmarks[cell].art, corner + Vector2(0.5, 1.0) * tile, grown)
				landmark.still = still
				landmark.light = light
				landmark.ahead = ahead
				items.append(landmark)
				left = -1
				continue
			if _is_dense(map, cell):
				var edges: int = 0
				for edge: int in [Edge.TOP, Edge.RIGHT, Edge.BOTTOM, Edge.LEFT]:
					if not _is_dense(map, cell + _step(edge)):
						edges |= edge
				var dense: Texture2D = _dense_of(terrain_id)
				var pieces: int = maxi(roundi(float(dense.get_width()) / dense.get_height()), 1)
				var piece: Item = Item.new()
				piece.stands = corner + Vector2(0.0, 0.01)
				piece.art = _faded_piece(terrain_id, posmod(x, pieces), edges)
				piece.region = Rect2(Vector2.ZERO, piece.art.get_size())
				piece.rect = Rect2(corner, Vector2(tile, tile))
				piece.still = still
				piece.light = light
				piece.ahead = ahead
				items.append(piece)
				for edge: int in [Edge.TOP, Edge.RIGHT, Edge.BOTTOM, Edge.LEFT]:
					if edges & edge and not groves.is_empty():
						var roll: int = hash([world, x, y, edge]) & 0x7fffffff
						var along: float = (float(roll % 1000) / 999.0 * 2.0 - 1.0) * EDGE_JITTER
						var spot: Vector2 = _edge_spot(edge) + (Vector2(along, 0.0) if edge == Edge.TOP or edge == Edge.BOTTOM else Vector2(0.0, along))
						var edge_art: Texture2D = groves[roll % groves.size()]
						var edge_grove: Item = _grove(edge_art, corner + spot * tile, grown)
						edge_grove.still = still
						edge_grove.grid = _grids[terrain_id]
						edge_grove.light = light
						edge_grove.ahead = ahead
						items.append(edge_grove)
				left = -1
				continue
			if groves.is_empty():
				left = -1
				continue
			# A grove by the tile; never the same as the tile to the left or above.
			var choice: int = (hash([world, x, y, "grove"]) & 0x7fffffff) % groves.size()
			for _try: int in 3:
				if choice != left and choice != (above[x] if above.has(x) else -1):
					break
				choice = (choice + 3) % groves.size()
			left = choice
			row[x] = choice
			var art: Texture2D = groves[choice]
			var grove: Item = _grove(art, corner + Vector2(0.5, 1.0) * tile, grown)
			grove.still = still
			grove.grid = _grids[terrain_id]
			grove.light = light
			grove.ahead = ahead
			items.append(grove)
		above = row
	return items


## Whether terrain [param terrain_id]'s decorations sway (data/terrain.json "wind").
func _windy(terrain_id: String) -> bool:
	var terrain: TerrainDef = Game.content.get_terrain(terrain_id)
	return terrain != null and terrain.wind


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
	var scale_to_map: float = MapView.TILE * grown / ART_TILE
	var margin: float = (art.get_width() - ART_TILE) * 0.5
	item.stands = stands
	item.art = art
	item.region = Rect2(Vector2.ZERO, art.get_size())
	item.rect = Rect2(stands - Vector2(art.get_width() * 0.5, margin + ART_TILE) * scale_to_map, art.get_size() * scale_to_map)
	return item


func _is_dense(map: WorldMap, cell: Vector2i) -> bool:
	if cell.x < 0 or cell.y < 0 or cell.x >= map.width or cell.y >= map.height:
		return false
	var terrain_id: String = map.terrain_at(cell)
	return _dense_of(terrain_id) != null and _surrounded(map, cell, terrain_id)


## The ordinary decorations of terrain [param terrain_id] (groves, hills, peaks), packed into one atlas when
## they are all one size, each a part of it, so the layer draws them in few draw calls ([member _grids]: the
## atlas's pictures across and down).
func _groves_of(terrain_id: String) -> Array:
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


func _dense_of(terrain_id: String) -> Texture2D:
	if not _dense.has(terrain_id):
		_dense[terrain_id] = PlaceholderArt.texture("decor", terrain_id + PlaceholderArt.DENSE)
	return _dense[terrain_id]


## Piece [param piece] of the terrain's dense strip, fading out towards [param edges] (made once, then kept).
func _faded_piece(terrain_id: String, piece: int, edges: int) -> Texture2D:
	var key: String = "%s/%d/%d" % [terrain_id, piece, edges]
	if _faded.has(key):
		return _faded[key]
	var strip: Image = _dense_of(terrain_id).get_image()
	if strip.is_compressed():
		strip.decompress()
	strip.clear_mipmaps()
	strip.convert(Image.FORMAT_RGBA8)
	var side: int = strip.get_height()
	var image: Image = strip.get_region(Rect2i(piece * side, 0, side, side))
	for y: int in side:
		for x: int in side:
			var keep: float = 1.0
			if edges & Edge.TOP:
				keep = minf(keep, _fade(y, x))
			if edges & Edge.BOTTOM:
				keep = minf(keep, _fade(side - 1 - y, x + 97))
			if edges & Edge.LEFT:
				keep = minf(keep, _fade(x, y + 31))
			if edges & Edge.RIGHT:
				keep = minf(keep, _fade(side - 1 - x, y + 211))
			if keep < 1.0:
				var colour: Color = image.get_pixel(x, y)
				image.set_pixel(x, y, Color(colour.r, colour.g, colour.b, colour.a * keep))
	image.generate_mipmaps()
	var texture: ImageTexture = ImageTexture.create_from_image(image)
	_faded[key] = texture
	return texture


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


static func _step(edge: int) -> Vector2i:
	match edge:
		Edge.TOP:
			return Vector2i.UP
		Edge.BOTTOM:
			return Vector2i.DOWN
		Edge.LEFT:
			return Vector2i.LEFT
	return Vector2i.RIGHT


## Whether the tiles left, right, above and below [param cell] are all [param terrain_id] (the map's edge
## counts as open ground).
static func _surrounded(map: WorldMap, cell: Vector2i, terrain_id: String) -> bool:
	for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		var next: Vector2i = cell + step
		if next.x < 0 or next.y < 0 or next.x >= map.width or next.y >= map.height or map.terrain_at(next) != terrain_id:
			return false
	return true
