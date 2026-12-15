class_name PlaceholderArt
extends RefCounted
## Finds the art for a piece of content by its id, so final art can be dropped in without code changes.
##
## Looks for res://assets/<kind>/<id>.png (kinds: terrain, sites, units, battle, items). When there is no
## file yet, returns null and the caller draws a placeholder (a coloured tile, a lettered token).
##
## Sizes follow Conquest of Elysium 5's sprite rules (see assets/README.md): units are 64x64 (128x128 for huge
## beings) with a human about 34 px tall and 2 px of free space under the feet; items are 32x32 or 64x64.
## Unit sprites stand on their square, feet at its bottom, and may reach above it. They are drawn smoothly
## scaled; terrain, sites and battlefield objects stay pixel-sharp.
##
## A unit may also have an attack pose, res://assets/units/<id>_attack.png, the same size as its standing
## sprite. The battle replay shows it while the unit strikes, as in CoE5.
##
## Large beings, as in CoE5: on the battlefield every sprite keeps its true size ([method unit_rect]), so a
## 128 px dragon is drawn twice as big as a 64 px soldier and stands over its 2x2 or 3x3 squares. On the world
## map every sprite is shrunk or grown to the same size in its army card ([method token_rect]).

## The canvas size of a normal unit sprite; a sprite twice this size is a huge being and is drawn twice as big.
const UNIT_CANVAS: float = 64.0
## Free space under the feet in a unit sprite, in art pixels.
const FOOT_SPACE: float = 2.0
## Added to a unit id for its attack pose: units/<id>_attack.png.
const ATTACK_POSE: String = "_attack"

## The sizes (width = height, in pixels) art of each kind may have. Terrain, sites and battlefield objects
## may also be drawn at 2x or 3x for sharper zooming; a 128 px unit is a huge being.
const SIZES: Dictionary[String, Array] = {
	"terrain": [32, 64, 96],
	"sites": [28, 56, 84],
	"units": [64, 128],
	"battle": [24, 48, 72],
	"items": [32, 64],
}

static var _cache: Dictionary[String, Texture2D] = {}
static var _missing: Dictionary[String, bool] = {}
static var _smooth: Dictionary[String, CanvasTexture] = {}


## The texture for [param id] of [param kind], or null when no art exists yet.
static func texture(kind: String, id: String) -> Texture2D:
	var path: String = path_of(kind, id)
	if _cache.has(path):
		return _cache[path]
	if _missing.has(path):
		return null
	if ResourceLoader.exists(path):
		var loaded: Texture2D = load(path) as Texture2D
		if loaded != null:
			_cache[path] = loaded
			return loaded
	_missing[path] = true
	return null


## Like [method texture], but drawn with smooth (linear) scaling whatever the project's default filter, for
## sprites drawn smaller or larger than their pixels (units, items).
static func smooth_texture(kind: String, id: String) -> CanvasTexture:
	var path: String = path_of(kind, id)
	if _smooth.has(path):
		return _smooth[path]
	var source: Texture2D = texture(kind, id)
	if source == null:
		return null
	var wrapped: CanvasTexture = CanvasTexture.new()
	wrapped.diffuse_texture = source
	wrapped.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_smooth[path] = wrapped
	return wrapped


## The attack pose of unit [param unit_id], smoothly scaled, or null when it has none.
static func attack_texture(unit_id: String) -> CanvasTexture:
	return smooth_texture("units", unit_id + ATTACK_POSE)


static func path_of(kind: String, id: String) -> String:
	return "res://assets/%s/%s.png" % [kind, id]


## Where to draw a unit sprite of [param art_size] pixels so its feet stand on [param feet] (a point on the
## bottom edge of its square), with a normal 64 px canvas drawn [param canvas_size] wide. Huge sprites grow
## from the same feet.
static func unit_rect(art_size: Vector2, feet: Vector2, canvas_size: float) -> Rect2:
	var scale: float = canvas_size / UNIT_CANVAS
	var drawn: Vector2 = art_size * scale
	return Rect2(feet - Vector2(drawn.x * 0.5, drawn.y - FOOT_SPACE * scale), drawn)


## Where to draw a unit sprite as a world map token: scaled so the whole canvas is [param width] wide,
## whatever its size, so huge beings look as big as anyone else on the map.
static func token_rect(art_size: Vector2, feet: Vector2, width: float) -> Rect2:
	return unit_rect(art_size, feet, width * UNIT_CANVAS / maxf(art_size.x, 1.0))


## The size in pixels of [param kind]/[param id]'s art, or zero when there is none.
static func size_of(kind: String, id: String) -> Vector2:
	var source: Texture2D = texture(kind, id)
	return source.get_size() if source != null else Vector2.ZERO


## Forgets loaded art, so files added while the game runs are found.
static func clear_cache() -> void:
	_cache.clear()
	_missing.clear()
	_smooth.clear()
