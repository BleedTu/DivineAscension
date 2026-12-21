class_name BlendLayer
extends Node2D
## Soft edges between terrains on the world map, over the ground and under the grid and trees. Where two
## neighbouring tiles show different art, the one with the higher blend rank ([TerrainGround]) continues into
## the other tile and fades out with a ragged edge (terrain_blend.gdshader): grass creeps into the swamp's edge
## instead of meeting it in a straight line. Corners are blended where only the diagonal neighbour differs.
## Tiles without art (placeholder colours) are left as they are. No new art is needed.

const SHADER: Shader = preload("res://game/map/terrain_blend.gdshader")
## How far a neighbour fades into a tile, in tiles.
const DEPTH: float = 0.5
const NEIGHBOURS: Array[Vector2i] = [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1),
	Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(1, 1)]

## One neighbour's ground faded into a tile: where on the map, which part of its art, and which side it comes
## from (as a colour, read by the shader).
class Fade:
	var rect: Rect2 = Rect2()
	var region: Rect2 = Rect2()
	var side: Color = Color.WHITE


var map_view: MapView
static var _noise: ImageTexture


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var blend: ShaderMaterial = ShaderMaterial.new()
	blend.shader = SHADER
	blend.set_shader_parameter("noise", noise_texture())
	blend.set_shader_parameter("tile", float(MapView.TILE))
	blend.set_shader_parameter("depth", DEPTH)
	material = blend


## Draws the layer again for the world shown, in pieces ([MapChunks]).
func refresh() -> void:
	MapChunks.clear(self)
	if map_view == null or Game.core == null:
		return
	var world: int = map_view.world_index
	if world < 0 or world >= Game.core.state.worlds.size():
		return
	var map: WorldMap = Game.core.state.worlds[world]
	var grounds: Array[TerrainGround] = TerrainGround.of_map(Game.content, map, world)
	MapChunks.fill(self, Vector2i(map.width, map.height), func(canvas: CanvasItem, part: Rect2i) -> void:
		_draw_part(canvas, map, grounds, part))


func _draw_part(canvas: CanvasItem, map: WorldMap, grounds: Array[TerrainGround], part: Rect2i) -> void:
	var fades: Dictionary[Texture2D, Array] = {}
	for y: int in range(part.position.y, part.end.y):
		for x: int in range(part.position.x, part.end.x):
			var here: TerrainGround = grounds[y * map.width + x]
			if here.art == null:
				continue
			for step: Vector2i in NEIGHBOURS:
				var at: Vector2i = Vector2i(x, y) + step
				if at.x < 0 or at.y < 0 or at.x >= map.width or at.y >= map.height:
					continue
				var next: TerrainGround = grounds[at.y * map.width + at.x]
				# Water meets water in the water's own layer, moving ([WaterLayer]).
				if next.art == null or next.key == here.key or next.rank <= here.rank or (next.water and here.water):
					continue
				# A corner only where neither tile beside it already brings that ground.
				if step.x != 0 and step.y != 0 and (grounds[y * map.width + at.x].key == next.key or grounds[at.y * map.width + x].key == next.key):
					continue
				_fade_in(fades, next, Vector2i(x, y), step)
	for art: Texture2D in fades:
		for fade: Fade in fades[art]:
			canvas.draw_texture_rect_region(art, fade.rect, fade.region, fade.side)


## [param from]'s ground over tile [param cell], fading out away from its side (or corner) [param step]: added
## to [param fades] by texture, so the layer draws each texture's fades together (they batch into few draw calls).
## The shader works out the fade from where each pixel lies in its tile and the side, given as the draw colour's
## red and green (0, 0.5, 1 for a step of -1, 0, 1).
static func _fade_in(fades: Dictionary[Texture2D, Array], from: TerrainGround, cell: Vector2i, step: Vector2i) -> void:
	var tile: float = MapView.TILE
	var depth: float = DEPTH * tile
	var area: Rect2 = Rect2(0.0, 0.0, tile, tile)
	if step.x < 0:
		area = Rect2(0.0, area.position.y, depth, area.size.y)
	elif step.x > 0:
		area = Rect2(tile - depth, area.position.y, depth, area.size.y)
	if step.y < 0:
		area = Rect2(area.position.x, 0.0, area.size.x, depth)
	elif step.y > 0:
		area = Rect2(area.position.x, tile - depth, area.size.x, depth)
	var region: Rect2 = from.region_at(cell)
	var fade: Fade = Fade.new()
	fade.rect = Rect2(Vector2(cell) * tile + area.position, area.size)
	fade.region = Rect2(region.position + area.position / tile * region.size, area.size / tile * region.size)
	fade.side = Color((step.x + 1) * 0.5, (step.y + 1) * 0.5, 1.0)
	if not fades.has(from.art):
		fades[from.art] = []
	fades[from.art].append(fade)


## A small seamless noise picture for ragged edges (here and in the water), made once.
static func noise_texture() -> ImageTexture:
	if _noise != null:
		return _noise
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.seed = 7
	noise.frequency = 0.035
	noise.fractal_octaves = 3
	var image: Image = noise.get_seamless_image(128, 128)
	image.generate_mipmaps()
	_noise = ImageTexture.create_from_image(image)
	return _noise
