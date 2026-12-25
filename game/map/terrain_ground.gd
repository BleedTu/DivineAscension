class_name TerrainGround
extends RefCounted
## What the tiles of one terrain show as their ground: the terrain's own art (whole-tile pictures picked by the
## tile, or a sheet whose piece follows the tile), its ground terrain's art (forests and hills stand on the plains'
## grass), or a placeholder tile in its colour ([PlaceholderTile]). Worked out once per terrain and kept; a world's
## tiles are looked up in a [GroundMap]. Shared by the map's ground and the blending of terrain edges
## ([BlendLayer]), which must agree on what each tile shows.

## Ground pictures with this many pixels a tile or more are smoothed (a map tile is 64 at normal zoom).
const FINE: float = 128.0

## The terrain whose art is shown (forest tiles show "plains"); two tiles with the same key need no blending.
var key: String = ""
## Whole-tile pictures to pick from by the tile; empty when the art is [member art].
var variants: Array[CanvasTexture] = []
## A sheet or a single picture; null when there are [member variants] or no art at all.
var art: Texture2D
## [member art] is a sheet of pieces picked by the tile's position.
var sheet: bool = false
## Which of two tiles fades over the other's edge: the higher (data/terrain.json "blend", then file order).
var rank: int = 0
## The shown ground is water ([WaterLayer] draws it moving).
var water: bool = false
## The tile's own terrain's water: "shallow", "deep" or "" (land), for the moving water.
var water_kind: String = ""
## Nothing is drawn (open sky over the world below).
var see_through: bool = false
## Placeholder tile when there is no art (null for see-through terrain).
var plain: Texture2D

static var _known: Dictionary[String, TerrainGround] = {}


## Terrain [param terrain_id]'s ground (made once, then kept).
static func of_terrain(content: ContentDB, terrain_id: String) -> TerrainGround:
	if _known.has(terrain_id):
		return _known[terrain_id]
	var ground: TerrainGround = TerrainGround.new()
	var terrain: TerrainDef = content.get_terrain(terrain_id)
	ground.key = terrain_id
	ground.variants = PlaceholderArt.terrain_variants(terrain_id)
	if ground.variants.is_empty():
		ground.art = PlaceholderArt.texture("terrain", terrain_id)
		if ground.art == null and terrain != null and not terrain.ground.is_empty():
			ground.key = terrain.ground
			var under: Array[CanvasTexture] = PlaceholderArt.terrain_variants(terrain.ground)
			ground.art = under[0] if not under.is_empty() else PlaceholderArt.texture("terrain", terrain.ground)
		if ground.art != null:
			ground.sheet = PlaceholderArt.terrain_tile(ground.art) < ground.art.get_width()
			if PlaceholderArt.terrain_tile(ground.art) >= FINE:
				# Finer than the map: smoothed at every size.
				var smooth: CanvasTexture = CanvasTexture.new()
				smooth.diffuse_texture = ground.art
				smooth.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
				ground.art = smooth
	var shown: TerrainDef = content.get_terrain(ground.key)
	ground.water = shown != null and not shown.water.is_empty()
	ground.rank = (shown.blend if shown != null else 0) * 1000 + content.terrain_order.find(ground.key)
	ground.water_kind = terrain.water if terrain != null else ""
	ground.see_through = terrain != null and terrain.see_through
	if not ground.has_art() and not ground.see_through:
		# No mark where trees stand on the tile instead.
		ground.plain = PlaceholderTile.of(terrain_id, terrain.color if terrain != null else Color.MAGENTA,
			PlaceholderArt.decor(terrain_id).is_empty())
	_known[terrain_id] = ground
	return ground


## Forgets every terrain's ground (art read anew).
static func forget() -> void:
	_known.clear()


## Whether the ground has real art (not a placeholder tile): only such tiles blend into each other.
func has_art() -> bool:
	return art != null or not variants.is_empty()


## The part of [member art] to show on [param cell]: a sheet's piece for that tile, else the whole picture.
func region_at(cell: Vector2i) -> Rect2:
	return PlaceholderArt.terrain_region(art, cell) if sheet else Rect2(Vector2.ZERO, art.get_size())
