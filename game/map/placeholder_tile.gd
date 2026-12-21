class_name PlaceholderTile
extends RefCounted
## A terrain without art, as one small picture: its colour and a little mark so it reads at a glance (a peak for
## mountains, mushrooms for a fungal grove). Made once per terrain and kept, so the map draws placeholder tiles like
## art, in few draw calls, instead of shapes on every tile.

## Mark shapes are given in a 32 x 32 tile around its middle, scaled to the map's tile.
const SCALE: float = PlaceholderArt.MAP_TILE / 32.0
## Samples per pixel along each side, for smooth edges.
const SAMPLES: int = 2

static var _made: Dictionary[String, ImageTexture] = {}


## Forgets the tiles made (art or data read anew).
static func forget() -> void:
	_made.clear()


static func of(terrain_id: String, colour: Color, with_mark: bool) -> ImageTexture:
	var key: String = "%s/%s" % [terrain_id, with_mark]
	if _made.has(key):
		return _made[key]
	var size: int = PlaceholderArt.MAP_TILE
	var image: Image = Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	image.fill(colour)
	var shapes: Array[Array] = _shapes(terrain_id) if with_mark else []
	if not shapes.is_empty():
		for y: int in size:
			for x: int in size:
				var pixel: Color = colour
				for shape: Array in shapes:
					var cover: float = _cover(shape, x, y, size)
					if cover > 0.0:
						var ink: Color = shape[1]
						pixel = pixel.lerp(Color(ink.r, ink.g, ink.b, 1.0), ink.a * cover)
				image.set_pixel(x, y, pixel)
	var texture: ImageTexture = ImageTexture.create_from_image(image)
	_made[key] = texture
	return texture


## How much of pixel ([param x], [param y]) [param shape] covers, 0 to 1.
static func _cover(shape: Array, x: int, y: int, size: int) -> float:
	var inside: int = 0
	for sy: int in SAMPLES:
		for sx: int in SAMPLES:
			var at: Vector2 = (Vector2(x + (sx + 0.5) / SAMPLES, y + (sy + 0.5) / SAMPLES) - Vector2(size, size) * 0.5) / SCALE
			if _hits(shape, at):
				inside += 1
	return float(inside) / (SAMPLES * SAMPLES)


static func _hits(shape: Array, at: Vector2) -> bool:
	var kind: String = shape[0]
	match kind:
		"polygon":
			var outline: PackedVector2Array = shape[2]
			return Geometry2D.is_point_in_polygon(at, outline)
		"line":
			var a: Vector2 = shape[2]
			var b: Vector2 = shape[3]
			var width: float = shape[4]
			return at.distance_to(Geometry2D.get_closest_point_to_segment(at, a, b)) <= width * 0.5
		"arc":
			var centre: Vector2 = shape[2]
			var radius: float = shape[3]
			var width: float = shape[4]
			return at.y <= centre.y and absf(at.distance_to(centre) - radius) <= width * 0.5
		"circle":
			var middle: Vector2 = shape[2]
			var reach: float = shape[3]
			return at.distance_to(middle) <= reach
	return false


## The marks of [param terrain_id]: [kind, colour, ...shape].
static func _shapes(terrain_id: String) -> Array[Array]:
	var shade: Color = Color(0, 0, 0, 0.22)
	var foam: Color = Color(1, 1, 1, 0.15)
	var vein: Color = Color(1, 1, 1, 0.05)
	match terrain_id:
		"forest":
			return [["polygon", shade, PackedVector2Array([Vector2(0, -9), Vector2(7, 6), Vector2(-7, 6)])]]
		"hills":
			return [["arc", shade, Vector2(0, 6), 9.0, 2.0]]
		"mountains":
			return [["polygon", shade, PackedVector2Array([Vector2(0, -11), Vector2(11, 9), Vector2(-11, 9)])]]
		"swamp":
			return [["line", shade, Vector2(-8, 2), Vector2(8, 2), 2.0], ["line", shade, Vector2(-5, 7), Vector2(5, 7), 2.0]]
		"sea":
			return [["arc", foam, Vector2(-4, 0), 4.0, 1.5], ["arc", foam, Vector2(4, 0), 4.0, 1.5]]
		"cavern":
			return [["circle", shade, Vector2(-6, 4), 1.5], ["circle", shade, Vector2(5, -3), 1.5]]
		"fungal_grove":
			return [["line", shade, Vector2(0, 0), Vector2(0, 8), 2.0], ["arc", shade, Vector2(0, 1), 7.0, 3.0]]
		"crags":
			return [["polygon", shade, PackedVector2Array([Vector2(-5, -8), Vector2(2, 8), Vector2(-11, 8)])],
				["polygon", shade, PackedVector2Array([Vector2(6, -4), Vector2(12, 8), Vector2(0, 8)])]]
		"deep_rock":
			return [["line", vein, Vector2(-9, -9), Vector2(9, 9), 1.0], ["line", vein, Vector2(-9, 0), Vector2(0, 9), 1.0]]
	return []
