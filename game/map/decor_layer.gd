class_name DecorLayer
extends Node2D
## The world map's decorations: trees scattered over forest tiles (data/terrain.json "decor", art in
## assets/decor/<terrain id>_<n>.png), swaying in the wind. A layer of its own, redrawn every frame for the
## sway, so the rest of the map is not.
##
## Each tile's trees are always the same (placed by the tile, not the game's dice), drawn back to front, standing
## on their bottom edge at the art's own size. Tiles with a site or an army get none: its card covers the tile.
## Only the tiles on screen are drawn.

## How far a tree leans at most in the wind (a shear of its top over its base), and how fast it sways.
const SWAY: float = 0.06
const SWAY_SPEED: float = 1.7
## Gusts: the sway swells and fades this fast.
const GUST_SPEED: float = 0.31
## How much the wind's phase moves from one tile to the next, so a gust runs across the forest.
const WAVE: float = 0.45
## Trees stand inside the tile this far from its edges (left and right; from the top for their feet).
const MARGIN_X: float = 8.0
const FEET_FROM: float = 18.0

## One tree on a tile.
class Plant:
	## Which of the terrain's pictures.
	var art: int = 0
	## Where its feet stand, from the tile's top-left corner.
	var feet: Vector2 = Vector2.ZERO
	var mirrored: bool = false
	## Its own offset in the wind's sway, so neighbours do not move in step.
	var phase: float = 0.0


var map_view: MapView
var _time: float = 0.0
## Each tile's trees by cell and world (z), back to front.
var _placed: Dictionary[Vector3i, Array] = {}
var _art: Dictionary[String, Array] = {}


func _process(delta: float) -> void:
	_time += delta
	if map_view != null and Game.core != null and _has_any_decor():
		queue_redraw()


func _draw() -> void:
	if map_view == null or Game.core == null:
		return
	var state: GameState = Game.core.state
	var world: int = map_view.world_index
	if world < 0 or world >= state.worlds.size():
		return
	var map: WorldMap = state.worlds[world]
	var covered: Dictionary[Vector2i, bool] = _covered(state, world)
	var tile: float = MapView.TILE
	var shown: Rect2 = get_canvas_transform().affine_inverse() * get_viewport_rect()
	var from: Vector2i = Vector2i(maxi(floori(shown.position.x / tile) - 1, 0), maxi(floori(shown.position.y / tile) - 1, 0))
	var to: Vector2i = Vector2i(mini(ceili(shown.end.x / tile) + 1, map.width), mini(ceili(shown.end.y / tile) + 1, map.height))
	var gust: float = 0.65 + 0.35 * sin(_time * GUST_SPEED * TAU)
	for y: int in range(from.y, to.y):
		for x: int in range(from.x, to.x):
			var cell: Vector2i = Vector2i(x, y)
			if covered.has(cell):
				continue
			var terrain_id: String = map.terrain_at(cell)
			var art: Array = _art_of(terrain_id)
			if art.is_empty():
				continue
			for tree: Plant in _trees(world, cell, terrain_id, art.size()):
				var picture: Texture2D = art[tree.art]
				var feet: Vector2 = Vector2(cell) * tile + tree.feet
				var lean: float = SWAY * gust * sin(_time * SWAY_SPEED + (x + y * 0.5) * WAVE + tree.phase)
				draw_set_transform_matrix(Transform2D(0.0, Vector2(-1.0 if tree.mirrored else 1.0, 1.0), lean, feet))
				draw_texture(picture, Vector2(-picture.get_width() * 0.5, -picture.get_height()))
	draw_set_transform_matrix(Transform2D.IDENTITY)


## The trees of one tile, placed once: a fixed number between the terrain's fewest and most, at fixed spots.
func _trees(world: int, cell: Vector2i, terrain_id: String, kinds: int) -> Array:
	var key: Vector3i = Vector3i(cell.x, cell.y, world)
	if _placed.has(key):
		return _placed[key]
	var terrain: TerrainDef = Game.content.get_terrain(terrain_id)
	var trees: Array = []
	if terrain != null and terrain.decor.y > 0:
		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		rng.seed = hash([world, cell.x, cell.y, "decor"])
		var tile: float = MapView.TILE
		for _i: int in rng.randi_range(terrain.decor.x, terrain.decor.y):
			var tree: Plant = Plant.new()
			tree.art = rng.randi_range(0, kinds - 1)
			tree.feet = Vector2(rng.randf_range(MARGIN_X, tile - MARGIN_X), rng.randf_range(FEET_FROM, tile - 2.0))
			tree.mirrored = rng.randf() < 0.5
			tree.phase = rng.randf_range(0.0, 1.2)
			trees.append(tree)
		trees.sort_custom(func(a: Plant, b: Plant) -> bool: return a.feet.y < b.feet.y)
	_placed[key] = trees
	return trees


func _art_of(terrain_id: String) -> Array:
	if not _art.has(terrain_id):
		_art[terrain_id] = PlaceholderArt.decor(terrain_id)
	return _art[terrain_id]


func _has_any_decor() -> bool:
	for terrain_id: String in Game.content.terrain_order:
		var terrain: TerrainDef = Game.content.get_terrain(terrain_id)
		if terrain != null and terrain.decor.y > 0 and not _art_of(terrain_id).is_empty():
			return true
	return false


## Tiles of [param world] with a site or an army card on them.
static func _covered(state: GameState, world: int) -> Dictionary[Vector2i, bool]:
	var found: Dictionary[Vector2i, bool] = {}
	for site_id: int in state.sites:
		var site: SiteState = state.sites[site_id]
		if site.pos.world == world:
			found[site.pos.cell] = true
	for army_id: int in state.armies:
		var at: WorldPos = MapView.shown_pos(state.armies[army_id])
		if at.world == world:
			found[at.cell] = true
	return found
