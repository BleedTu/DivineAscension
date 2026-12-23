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


static var _noise: ImageTexture


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var blend: ShaderMaterial = ShaderMaterial.new()
	blend.shader = SHADER
	blend.set_shader_parameter("noise", noise_texture())
	blend.set_shader_parameter("tile", float(PlaceholderArt.MAP_TILE))
	blend.set_shader_parameter("depth", DEPTH)
	material = blend


## Draws the soft edges on the tiles of [param part] of [param ground]'s map onto [param canvas] (one piece of
## the layer, [MapChunks]).
static func draw_part(canvas: CanvasItem, ground: GroundMap, part: Rect2i) -> void:
	var fades: Dictionary[Texture2D, Array] = fades_of(ground, part)
	for art: Texture2D in fades:
		for fade: Fade in fades[art]:
			canvas.draw_texture_rect_region(art, fade.rect, fade.region, fade.side)


## The soft edges on the tiles of [param part], by picture, in the order to draw them: the lower blend rank first.
## Where three or more grounds meet, the higher one must cover the others, as it does on the tiles beside; in any
## other order they are cut off in a straight line at the tile's border.
static func fades_of(ground: GroundMap, part: Rect2i) -> Dictionary[Texture2D, Array]:
	var map: WorldMap = ground.map
	var fades: Dictionary[Texture2D, Array] = {}
	var ranks: Dictionary[Texture2D, int] = {}
	for y: int in range(part.position.y, part.end.y):
		for x: int in range(part.position.x, part.end.x):
			var here: TerrainGround = ground.ground_at(Vector2i(x, y))
			if not here.has_art():
				continue
			for step: Vector2i in NEIGHBOURS:
				var at: Vector2i = Vector2i(x, y) + step
				if at.x < 0 or at.y < 0 or at.x >= map.width or at.y >= map.height:
					continue
				var next: TerrainGround = ground.ground_at(at)
				# Water meets water in the water's own layer, moving ([WaterLayer]).
				if not next.has_art() or next.key == here.key or next.rank <= here.rank or (next.water and here.water):
					continue
				# A corner only where neither tile beside it already brings that ground.
				if step.x != 0 and step.y != 0 and (ground.ground_at(Vector2i(at.x, y)).key == next.key
						or ground.ground_at(Vector2i(x, at.y)).key == next.key):
					continue
				var art: Texture2D = ground.art_at(at)
				var region: Rect2 = Rect2(Vector2.ZERO, art.get_size()) if next.art == null else next.region_at(Vector2i(x, y))
				_fade_in(fades, art, region, Vector2i(x, y), step)
				ranks[art] = next.rank
	var arts: Array[Texture2D] = fades.keys()
	arts.sort_custom(func(a: Texture2D, b: Texture2D) -> bool: return ranks[a] < ranks[b])
	var ordered: Dictionary[Texture2D, Array] = {}
	for art: Texture2D in arts:
		ordered[art] = fades[art]
	return ordered


## [param art]'s part [param region] (the neighbour's ground) over tile [param cell], fading out away from its
## side (or corner) [param step]: added to [param fades] by texture, so each texture's fades are drawn together
## (they batch into few draw calls). The shader works out the fade from where each pixel lies in its tile and the
## side, given as the draw colour's red and green (0, 0.5, 1 for a step of -1, 0, 1).
static func _fade_in(fades: Dictionary[Texture2D, Array], art: Texture2D, region: Rect2, cell: Vector2i, step: Vector2i) -> void:
	var tile: float = PlaceholderArt.MAP_TILE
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
	var fade: Fade = Fade.new()
	fade.rect = Rect2(Vector2(cell) * tile + area.position, area.size)
	fade.region = Rect2(region.position + area.position / tile * region.size, area.size / tile * region.size)
	fade.side = Color((step.x + 1) * 0.5, (step.y + 1) * 0.5, 1.0)
	if not fades.has(art):
		fades[art] = []
	fades[art].append(fade)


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
