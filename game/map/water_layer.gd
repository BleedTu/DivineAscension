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

var map_view: MapView


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var water: ShaderMaterial = ShaderMaterial.new()
	water.shader = SHADER
	water.set_shader_parameter("noise", BlendLayer.noise_texture())
	material = water


## Draws the layer again for the world shown, in pieces ([MapChunks]).
func refresh() -> void:
	MapChunks.clear(self)
	if map_view == null or Game.core == null:
		return
	var world: int = map_view.world_index
	if world < 0 or world >= Game.core.state.worlds.size():
		return
	var map: WorldMap = Game.core.state.worlds[world]
	var shallow: Texture2D = _art(Game.content, "shallow")
	var deep: Texture2D = _art(Game.content, "deep")
	if shallow == null or deep == null:
		return
	var water: ShaderMaterial = material
	water.set_shader_parameter("shallow", shallow)
	water.set_shader_parameter("deep", deep)
	water.set_shader_parameter("mask", ImageTexture.create_from_image(mask(Game.content, map)))
	water.set_shader_parameter("map_size", Vector2(map.width, map.height) * MapView.TILE)
	MapChunks.fill(self, Vector2i(map.width, map.height), func(canvas: CanvasItem, part: Rect2i) -> void:
		for y: int in range(part.position.y, part.end.y):
			for x: int in range(part.position.x, part.end.x):
				if not water_of(Game.content, map, Vector2i(x, y)).is_empty():
					canvas.draw_rect(Rect2(Vector2(x, y) * MapView.TILE, Vector2(MapView.TILE, MapView.TILE)), Color.WHITE))


## The kind of water on [param cell] ("shallow" or "deep"), empty for land.
static func water_of(content: ContentDB, map: WorldMap, cell: Vector2i) -> String:
	var terrain: TerrainDef = content.get_terrain(map.terrain_at(cell))
	return terrain.water if terrain != null else ""


## The shore and depth map of [param map], [constant MASK_SCALE] pixels per tile, smoothly scaled: red is land
## (1) or water (0), so it fades from the shore out to sea; green is deep water (1) or not (0).
static func mask(content: ContentDB, map: WorldMap) -> Image:
	var image: Image = Image.create_empty(map.width, map.height, false, Image.FORMAT_RGB8)
	for y: int in map.height:
		for x: int in map.width:
			var water: String = water_of(content, map, Vector2i(x, y))
			image.set_pixel(x, y, Color(1.0 if water.is_empty() else 0.0, 1.0 if water == "deep" else 0.0, 0.0))
	image.resize(map.width * MASK_SCALE, map.height * MASK_SCALE, Image.INTERPOLATE_CUBIC)
	return image


## The art of the first terrain with water [param kind].
static func _art(content: ContentDB, kind: String) -> Texture2D:
	for terrain_id: String in content.terrain_order:
		if content.get_terrain(terrain_id).water == kind:
			var art: Texture2D = PlaceholderArt.texture("terrain", terrain_id)
			if art != null:
				return art
	return null
