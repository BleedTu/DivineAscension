class_name PlaceholderArt
extends RefCounted
## Finds the art for a piece of content by its id, so final art can be dropped in without code changes.
##
## Looks for res://assets/<kind>/<id>.png (kinds: terrain, sites, units, battle, items, ui, factions). When there
## is no file yet, it takes the simple drawing in res://assets/placeholders/<kind>/<id>.svg; without that either it
## returns null and the caller draws a coloured tile or a lettered token.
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
## Units on the map and the battlefield are drawn in cards: a unit's canvas is drawn this many times the
## card's width, feet on the card's bottom, so a human figure fills most of the card. Whatever reaches past
## the card (a raised spear) is cut at its edge; a figure that would be cut at the top, or whose standing pose
## would be cut at the sides (a dragon), is drawn just small enough to fit ([method figure_top],
## [method figure_reach]).
const CARD_FILL: float = 1.4
## Room kept above a figure's head in its card, in screen pixels.
const HEAD_ROOM: float = 2.0
## Room kept beside a figure too wide for its card (a dragon), in screen pixels.
const SIDE_ROOM: float = 1.0
## In battle an attack pose (a sword swing, a spell leaving the hand) may reach this many card widths past each
## side of its card, into the next squares, instead of being cut at the card's edge.
const ATTACK_SPILL: float = 1.0

## In battle a flying unit is lifted off its card's bottom by this share of the card's height, over its shadow.
const HOVER: float = 0.12

## The cards units are drawn in, kept here so tools/fit_sprite.gd checks art against the sizes the game uses.
## A world map tile, and the room between it and an army's card.
const MAP_TILE: int = 64
const MAP_INSET: float = 4.0
## A commander's portrait in the army list.
const PORTRAIT_CARD: float = 42.0


## Side of a battle card for a unit covering [param squares] squares a side at [param cell] px a square (one
## pixel in from its block).
static func battle_card(cell: float, squares: int = 1) -> float:
	return cell * squares - 2.0


## How many battlefield squares a side a unit with a picture [param width] px wide covers at least: a square is 64 px of art, so 128 px
## make 2 x 2 and 256 px 4 x 4. One more for a flying one ([param flies]) that fills its picture, its highest drawn row [param top] so near
## the edge that there is no room to lift it ([constant HOVER]): a 128 px angel covers 3 x 3. tools/fit_sprite.gd --fix sets [member
## UnitDef.size] by it.
static func squares_for(width: int, flies: bool = false, top: int = 0) -> int:
	var more: int = 1 if flies and top < width * HOVER else 0
	return clampi(ceili(width / UNIT_CANVAS) + more, 1, UnitDef.MAX_SIZE)


## Width of the health bar on the left of a battle card [param card_width] wide; the sprite stands right of it.
static func hp_bar_width(card_width: float) -> float:
	return maxf(3.0, card_width * 0.08)

## The sizes (width = height, in pixels) art of each kind may have. Terrain, sites and battlefield objects
## may also be drawn at 2x or 3x for sharper zooming; a 128 px unit is a large being (size 2, or 3 when its entry says so), a 256 px
## one an enormous being (size 4; [method squares_for]). Every unit sprite is fitted to its card, whatever its size.
const SIZES: Dictionary[String, Array] = {
	"terrain": [32, 64, 96, 128],
	"sites": [28, 56, 84],
	"units": [64, 128, 256],
	"battle": [24, 48, 72],
	"items": [32, 64],
}

## A terrain picture this many tiles wide and high (256 x 256 for 64 px tiles) is a sheet of variants: map tile
## (x, y) shows piece (x mod 4, y mod 4), so neighbouring tiles show neighbouring parts of the picture and a
## seamless picture covers the map without seams, repeating only every 4 tiles ([method terrain_region]).
const TERRAIN_SHEET: int = 4
## Most whole-tile pictures one terrain may have (assets/terrain/<terrain id>_1.png to _16.png).
const MAX_VARIANTS: int = 16

## Most decoration pictures one terrain may have (assets/decor/<terrain id>_1.png to _16.png).
const MAX_DECOR: int = 16
## The suffix of the decoration drawn on tiles with the same terrain on all four sides: <terrain id>_dense.png,
## a strip of tiles (as wide as it is high times the number of tiles), tile (x, y) showing piece x mod count.
const DENSE: String = "_dense"

## Simple drawings shown until a picture of its own exists: by kind and id.
const PLACEHOLDERS: String = "res://assets/placeholders/%s/%s.svg"

static var _cache: Dictionary[String, Texture2D] = {}
## Whole-tile terrain pictures by terrain id ([method terrain_variants]).
static var _variants: Dictionary[String, Array] = {}
static var _missing: Dictionary[String, bool] = {}
static var _smooth: Dictionary[String, CanvasTexture] = {}
## Whether a picture is only a placeholder, by the path its own art would have ([method is_placeholder]).
static var _unfinished: Dictionary[String, bool] = {}
## Highest drawn row of each unit's art by path (standing and attack poses together).
static var _tops: Dictionary[String, int] = {}
## How far each unit's standing figure reaches from the middle of its canvas, by path.
static var _reaches: Dictionary[String, float] = {}


## The assets folders of the loaded mods, last loaded first: a mod's picture replaces the game's own.
static var _mod_assets: PackedStringArray = PackedStringArray()


## Looks for pictures in the assets/ folders of [param mods] (in load order) before the game's own. Clears
## every picture found so far.
static func use_mods(mods: Array[ModList.Mod]) -> void:
	_mod_assets.clear()
	for mod: ModList.Mod in mods:
		_mod_assets.insert(0, mod.path.path_join("assets"))
	_cache.clear()
	_missing.clear()
	_smooth.clear()
	_unfinished.clear()
	AttackAnimation.clear_cache()
	EffectArt.clear_cache()


## The texture for [param id] of [param kind], or null when no art exists yet.
static func texture(kind: String, id: String) -> Texture2D:
	var path: String = path_of(kind, id)
	if _cache.has(path):
		return _cache[path]
	if _missing.has(path):
		return null
	var loaded: Texture2D = _load_art(path)
	if loaded == null:
		loaded = _load_art(PLACEHOLDERS % [kind, id])
	if loaded != null:
		_cache[path] = loaded
		return loaded
	_missing[path] = true
	return null


## Whether [param id] of [param kind] has no art of its own yet, only a placeholder drawing or nothing.
static func is_placeholder(kind: String, id: String) -> bool:
	var path: String = path_of(kind, id)
	if not _unfinished.has(path):
		_unfinished[path] = not _art_exists(path)
	return _unfinished[path]


## [param id]'s picture for drawing at any size: final art as it is (pixel-sharp), a placeholder drawing smoothly
## scaled; null when there is neither.
static func picture(kind: String, id: String) -> Texture2D:
	return smooth_texture(kind, id) if is_placeholder(kind, id) else texture(kind, id)


## The picture at [param path]: for a path under res://assets/, the last loaded mod's picture there when one
## has it, else the game's. A mod's picture keeps its own path, so its attack pose is looked for beside it.
static func _load_art(path: String) -> Texture2D:
	var found: String = _art_path(path)
	if found.begins_with("res://"):
		return load(found) as Texture2D if ResourceLoader.exists(found) else null
	var image: Image = Image.load_from_file(found) if FileAccess.file_exists(found) else null
	if image == null or image.is_empty():
		return null
	var loaded: ImageTexture = ImageTexture.create_from_image(image)
	loaded.resource_path = found
	return loaded


## Whether a picture exists at [param path] (see [method _load_art]).
static func _art_exists(path: String) -> bool:
	var found: String = _art_path(path)
	return ResourceLoader.exists(found) if found.begins_with("res://") else FileAccess.file_exists(found)


## Where the picture for [param path] (under res://assets/) is read from: a mod's file, or [param path].
static func art_file(path: String) -> String:
	return _art_path(path)


static func _art_path(path: String) -> String:
	if not path.begins_with("res://assets/"):
		return path
	for dir: String in _mod_assets:
		var mod_path: String = dir.path_join(path.trim_prefix("res://assets/"))
		if FileAccess.file_exists(mod_path):
			return mod_path
	return path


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
	# Placeholder drawings are imported with mipmaps: they are larger than they are shown.
	wrapped.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS if is_placeholder(kind, id) else CanvasItem.TEXTURE_FILTER_LINEAR
	_smooth[path] = wrapped
	return wrapped


## The attack pose of unit [param unit_id], smoothly scaled, or null when it has none.
static func attack_texture(unit_id: String) -> CanvasTexture:
	return smooth_texture("units", unit_id + ATTACK_POSE)


## Draws [param art] (or its part [param frame], when given) into [param dest] on [param item], keeping only the
## part inside [param clip].
static func draw_clipped(item: CanvasItem, art: Texture2D, dest: Rect2, clip: Rect2, modulate: Color = Color.WHITE,
		frame: Rect2 = Rect2()) -> void:
	var shown: Rect2 = dest.abs().intersection(clip.abs())
	if shown.size.x <= 0.0 or shown.size.y <= 0.0:
		return
	var source: Rect2 = frame if frame.has_area() else Rect2(Vector2.ZERO, art.get_size())
	var pixels: Vector2 = source.size / dest.size
	item.draw_texture_rect_region(art, shown, Rect2(source.position + (shown.position - dest.position) * pixels,
		shown.size * pixels), modulate)


## Draws a unit's sprite in [param card] on [param item]: card-sized whatever the sprite's size, feet on the
## card's bottom, cut at the card's edges, mirrored when [param face] is -1. [param fill] scales it.
## [param spill]: card widths it may reach past each side ([constant ATTACK_SPILL] for an attack pose).
## [param frame]: the part of [param art] to draw, for one frame of an animation strip ([AttackAnimation]); [param canvas]: where in it the
## sprite's own canvas lies when the frame is larger: then it is drawn beyond the card on every side.
static func draw_in_card(item: CanvasItem, art: Texture2D, card: Rect2, face: int = 1, fill: float = 1.0,
		modulate: Color = Color.WHITE, spill: float = 0.0, frame: Rect2 = Rect2(), canvas: Rect2 = Rect2()) -> void:
	var feet: Vector2 = Vector2(card.get_center().x, card.end.y - FOOT_SPACE)
	item.draw_set_transform(feet, 0.0, Vector2(face, 1.0))
	var art_size: Vector2 = canvas.size if canvas.has_area() else (frame.size if frame.has_area() else art.get_size())
	var width: float = card_scale(art_size, figure_top(art), figure_reach(art), card.size, fill) * art_size.x
	var dest: Rect2 = token_rect(art_size, Vector2.ZERO, width)
	var side: float = card.size.x * spill
	if canvas.has_area():
		var scale: float = dest.size.x / canvas.size.x
		item.draw_texture_rect_region(art, Rect2(dest.position - canvas.position * scale, frame.size * scale), frame, modulate)
		item.draw_set_transform(Vector2.ZERO)
		return
	draw_clipped(item, art, dest, Rect2(card.position - feet - Vector2(side, 0.0), card.size + Vector2(side * 2.0, 0.0)), modulate,
		frame)
	item.draw_set_transform(Vector2.ZERO)


## Screen pixels per art pixel when [method draw_in_card] draws art of [param art_size] whose highest drawn row
## is [param top] and whose standing figure reaches [param reach] art pixels from the canvas's middle (0 =
## unknown) in a card of [param card_size]. A tall figure (a raised sword, a crest) is drawn smaller so its top
## stays inside the card, and a wide one (a dragon) so its standing figure does (an attack pose may still
## reach past the card's sides).
static func card_scale(art_size: Vector2, top: int, reach: float, card_size: Vector2, fill: float = 1.0) -> float:
	var width: float = card_size.x * CARD_FILL * fill
	var tall: float = art_size.y - FOOT_SPACE - top
	if tall > 0.0:
		width = minf(width, (card_size.y - FOOT_SPACE - HEAD_ROOM) / tall * maxf(art_size.x, 1.0))
	if reach > 0.0:
		width = minf(width, (card_size.x * 0.5 - SIDE_ROOM) / reach * maxf(art_size.x, 1.0))
	return width / maxf(art_size.x, 1.0)


## The part of the art, in art pixels, that [method draw_in_card] shows in a card of [param card_size] (facing
## right; mirror it for a unit facing left). Anything drawn outside it is cut off. Used by tools/fit_sprite.gd.
static func shown_in_card(art_size: Vector2, top: int, reach: float, card_size: Vector2, fill: float = 1.0,
		spill: float = 0.0) -> Rect2:
	var scale: float = card_scale(art_size, top, reach, card_size, fill)
	var shown_width: float = card_size.x * (1.0 + spill * 2.0)
	var left: float = art_size.x * 0.5 - shown_width * 0.5 / scale
	var up: float = art_size.y - FOOT_SPACE - (card_size.y - FOOT_SPACE) / scale
	var down: float = art_size.y - FOOT_SPACE + FOOT_SPACE / scale
	return Rect2(left, up, shown_width / scale, down - up)


## The highest row with any visible pixel in a unit's art, counting its standing and attack poses and its attack
## animation together so all are drawn the same size; 0 when it cannot be read.
static func figure_top(art: Texture2D) -> int:
	var source: Texture2D = art
	var wrapped: CanvasTexture = art as CanvasTexture
	if wrapped != null:
		source = wrapped.diffuse_texture
	if source == null:
		return 0
	var path: String = standing_path(source.resource_path)
	if _tops.has(path):
		return _tops[path]
	var top: int = _top_row(source)
	for pose: String in [path.replace(".png", ATTACK_POSE + ".png"), path.replace(".png", AttackAnimation.SUFFIX + ".png"),
			path.replace(".png", AttackAnimation.CAST_SUFFIX + ".png")]:
		if pose != path and pose != source.resource_path and _art_exists(pose):
			var other: Texture2D = _load_art(pose)
			# Larger frames reach beyond the card anyway.
			if other != null and other.get_height() == source.get_height():
				top = mini(top, _top_row(other))
	if not path.is_empty():
		_tops[path] = top
	return top


## How far the standing figure of a unit's art reaches left or right from the middle of its canvas, in art
## pixels (the attack pose does not count); 0 when it cannot be read.
static func figure_reach(art: Texture2D) -> float:
	var source: Texture2D = art
	var wrapped: CanvasTexture = art as CanvasTexture
	if wrapped != null:
		source = wrapped.diffuse_texture
	if source == null:
		return 0.0
	var path: String = standing_path(source.resource_path)
	if _reaches.has(path):
		return _reaches[path]
	var standing: Texture2D = source
	if path != source.resource_path and _art_exists(path):
		standing = _load_art(path)
	var reach: float = 0.0
	var image: Image = standing.get_image() if standing != null else null
	if image != null and not image.is_empty():
		if image.is_compressed():
			image.decompress()
		reach = reach_of(image.get_used_rect(), image.get_width())
	if not path.is_empty():
		_reaches[path] = reach
	return reach


## The standing sprite's path for the path of any of a unit's pictures (its attack pose or animation strip).
static func standing_path(path: String) -> String:
	return path.replace(AttackAnimation.SUFFIX + ".png", ".png").replace(AttackAnimation.CAST_SUFFIX + ".png", ".png").replace(ATTACK_POSE + ".png", ".png")


## How far [param used] (the drawn part of a canvas [param width] wide) reaches from the canvas's middle.
static func reach_of(used: Rect2i, width: int) -> float:
	if used.size.x <= 0:
		return 0.0
	return maxf(width * 0.5 - used.position.x, used.end.x - width * 0.5)


static func _top_row(source: Texture2D) -> int:
	var image: Image = source.get_image()
	if image == null or image.is_empty():
		return 0
	if image.is_compressed():
		image.decompress()
	var used: Rect2i = image.get_used_rect()
	return used.position.y if used.size.y > 0 else 0


## The side of one tile in terrain art [param art], in its pixels: a quarter of a sheet's width
## ([constant TERRAIN_SHEET]), otherwise the whole picture.
static func terrain_tile(art: Texture2D) -> float:
	var width: int = art.get_width()
	if width % TERRAIN_SHEET == 0 and SIZES["terrain"].has(floori(float(width) / TERRAIN_SHEET)):
		return float(width) / TERRAIN_SHEET
	return float(width)


## The part of terrain art [param art] to draw on map tile [param cell]: the whole picture, or its piece of a
## sheet of variants.
static func terrain_region(art: Texture2D, cell: Vector2i) -> Rect2:
	var tile: float = terrain_tile(art)
	var per_side: int = maxi(roundi(art.get_width() / tile), 1)
	return Rect2(Vector2(posmod(cell.x, per_side), posmod(cell.y, per_side)) * tile, Vector2(tile, tile))


## The decorations (groves of trees) of terrain [param terrain_id], each drawn over a whole tile:
## assets/decor/<id>_1.png, <id>_2.png, ... in order, up to the first missing number; empty when there are none.
static func decor(terrain_id: String) -> Array[Texture2D]:
	var found: Array[Texture2D] = []
	for number: int in range(1, MAX_DECOR + 1):
		var art: Texture2D = texture("decor", "%s_%d" % [terrain_id, number])
		if art == null:
			break
		found.append(art)
	return found


## The art a tile of terrain [param terrain_id] shows as its ground: its own, else its ground terrain's
## (data/terrain.json "ground"); null for neither.
## The whole-tile pictures of terrain [param terrain_id]: assets/terrain/<id>_1.png, <id>_2.png, ... (up to the
## first missing number), each one tile drawn at any size (256 x 256 for a 64 px tile), smoothly scaled; a tile
## shows one of them ([method pick_variant]). They must all join seamlessly with each other. Empty for none:
## then the tile shows <id>.png, its ground's art, or its colour.
static func terrain_variants(terrain_id: String) -> Array[CanvasTexture]:
	if _variants.has(terrain_id):
		return _variants[terrain_id]
	var found: Array[CanvasTexture] = []
	for number: int in range(1, MAX_VARIANTS + 1):
		var source: Texture2D = texture("terrain", "%s_%d" % [terrain_id, number])
		if source == null:
			break
		var smooth: CanvasTexture = CanvasTexture.new()
		smooth.diffuse_texture = source
		smooth.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		found.append(smooth)
	_variants[terrain_id] = found
	return found


## Which of [param count] pictures a spot shows: fixed by [param key] (the spot), and never [param left] or
## [param above] (the pictures of the spots to its left and above it) when there are enough to choose from.
static func pick_variant(count: int, key: Array, left: int, above: int) -> int:
	var choice: int = (hash(key) & 0x7fffffff) % maxi(count, 1)
	for _try: int in 3:
		if count < 3 or (choice != left and choice != above):
			break
		choice = (choice + 1) % count
	return choice


static func ground_art(content: ContentDB, terrain_id: String) -> Texture2D:
	var art: Texture2D = texture("terrain", terrain_id)
	var terrain: TerrainDef = content.get_terrain(terrain_id) if content != null else null
	if art == null and terrain != null and not terrain.ground.is_empty():
		art = texture("terrain", terrain.ground)
	return art


static func path_of(kind: String, id: String) -> String:
	# Who became a commander looks as before.
	return "res://assets/%s/%s.png" % [kind, id.replace(UnitDef.RISEN, "")]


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


## The size in pixels of [param kind]/[param id]'s art, or zero when there is none (a placeholder does not count).
static func size_of(kind: String, id: String) -> Vector2:
	var source: Texture2D = texture(kind, id) if not is_placeholder(kind, id) else null
	return source.get_size() if source != null else Vector2.ZERO


## Forgets loaded art, so files added while the game runs are found.
static func clear_cache() -> void:
	_cache.clear()
	_missing.clear()
	_smooth.clear()
	_unfinished.clear()
	_tops.clear()
	AttackAnimation.clear_cache()
	EffectArt.clear_cache()
	_reaches.clear()
	_variants.clear()
