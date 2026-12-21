class_name WaterLayer
extends Node2D
## Moving water on the world map: every tile of a terrain with "water" in data/terrain.json is drawn again over
## the ground with water.gdshader, which makes the water drift, swell and glint, mixes shallow and deep water
## along a ragged line, and adds a light, lapping shore near land. It lies under the soft edges of the land
## ([BlendLayer]), so the grass fades out over moving water. The movement runs on the graphics card: the layer
## is drawn again only when the map changes. Without art for both shallow and deep water nothing is drawn (the
## ground's placeholder colours stay).

const SHADER: Shader = preload("res://game/map/water.gdshader")
## Pixels of the shore and depth map per tile: smooth enough for soft shores, small enough to make often.
const MASK_SCALE: int = 8



func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var water: ShaderMaterial = ShaderMaterial.new()
	water.shader = SHADER
	water.set_shader_parameter("noise", BlendLayer.noise_texture())
	material = water


## Whether there is art for moving water (else nothing is drawn: the ground's placeholder colours stay).
static func has_art(content: ContentDB) -> bool:
	return _art(content, "shallow") != null and _art(content, "deep") != null


## Gives the layer its shore and depth map ([method mask]) for a map [param tiles] big.
func set_mask(content: ContentDB, mask_texture: Texture2D, tiles: Vector2i) -> void:
	var water: ShaderMaterial = material
	water.set_shader_parameter("shallow", _art(content, "shallow"))
	water.set_shader_parameter("deep", _art(content, "deep"))
	water.set_shader_parameter("mask", mask_texture)
	water.set_shader_parameter("map_size", Vector2(tiles) * PlaceholderArt.MAP_TILE)


## Draws the water tiles of [param part] of [param ground]'s map onto [param canvas] (one piece of the layer,
## [MapChunks]).
static func draw_part(canvas: CanvasItem, ground: GroundMap, part: Rect2i) -> void:
	for y: int in range(part.position.y, part.end.y):
		for x: int in range(part.position.x, part.end.x):
			if not ground.ground_at(Vector2i(x, y)).water_kind.is_empty():
				canvas.draw_rect(Rect2(Vector2(x, y) * PlaceholderArt.MAP_TILE, Vector2(PlaceholderArt.MAP_TILE, PlaceholderArt.MAP_TILE)), Color.WHITE)


## The kind of water on [param cell] ("shallow" or "deep"), empty for land.
static func water_of(content: ContentDB, map: WorldMap, cell: Vector2i) -> String:
	var terrain: TerrainDef = content.get_terrain(map.terrain_at(cell))
	return terrain.water if terrain != null else ""


## Pixels of the shore and depth map per tile on a map [param width] tiles wide: [constant MASK_SCALE], less on
## wide maps so the picture stays at most 1,024 pixels wide (2 at least: shores stay soft).
static func mask_scale(width: int) -> int:
	return clampi(floori(1024.0 / maxi(width, 1)), 2, MASK_SCALE)


## The shore and depth map of [param map] ([method mask_of]).
static func mask(content: ContentDB, map: WorldMap, detail: int = MASK_SCALE) -> Image:
	return mask_of(map.tiles, map.width, map.height, kinds_of(content, map), detail)


## The water on each of [param map]'s palette entries: 0 land, 1 shallow, 2 deep (for [method mask_of]).
static func kinds_of(content: ContentDB, map: WorldMap) -> PackedByteArray:
	var kinds: PackedByteArray = PackedByteArray()
	for terrain_id: String in map.palette:
		var terrain: TerrainDef = content.get_terrain(terrain_id)
		var kind: String = terrain.water if terrain != null else ""
		kinds.append(0 if kind.is_empty() else (2 if kind == "deep" else 1))
	return kinds


## The shore and depth map of a map of [param tiles] (palette indexes, row by row, [param width] x [param height])
## whose palette entries hold the water in [param kinds]: [param detail] pixels per tile, smoothly scaled. Red is
## land (1) or water (0), so it fades from the shore out to sea; green is deep water (1) or not (0). Touches nothing
## else, so it can be made on another thread.
static func mask_of(tiles: PackedByteArray, width: int, height: int, kinds: PackedByteArray, detail: int) -> Image:
	var image: Image = Image.create_empty(width, height, false, Image.FORMAT_RG8)
	var data: PackedByteArray = PackedByteArray()
	data.resize(width * height * 2)
	for index: int in width * height:
		var kind: int = kinds[tiles[index]]
		data[index * 2] = 255 if kind == 0 else 0
		data[index * 2 + 1] = 255 if kind == 2 else 0
	image.set_data(width, height, false, Image.FORMAT_RG8, data)
	image.resize(width * detail, height * detail, Image.INTERPOLATE_CUBIC)
	return image


## The art of the first terrain with water [param kind].
static func _art(content: ContentDB, kind: String) -> Texture2D:
	for terrain_id: String in content.terrain_order:
		if content.get_terrain(terrain_id).water == kind:
			var art: Texture2D = PlaceholderArt.texture("terrain", terrain_id)
			if art != null:
				return art
	return null
