class_name DecorLayer
extends Node2D
## The world map's decorations: a grove over every forest tile (assets/decor/<terrain id>_1.png, _2.png, ...,
## each a picture of one whole tile), and dense forest (<terrain id>_dense.png) on tiles with the same terrain
## on all four sides. Each has a soft shadow below it, and the wind sways them (decor_wind.gdshader).
##
## The groves are picked by the tile, not the game's dice, so a forest always looks the same; neighbouring tiles
## never show the same grove the same way round. Sites and army cards are drawn over the trees. The sway runs on
## the graphics card: the layer is drawn again only when the map changes.

const WIND: Shader = preload("res://game/map/decor_wind.gdshader")
## Where the shadows fall, in map pixels from the trees.
const SHADOW_OFFSET: Vector2 = Vector2(3.0, 2.5)

var map_view: MapView
var _shadows: Node2D
var _groves: Dictionary[String, Array] = {}
var _dense: Dictionary[String, Texture2D] = {}


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	material = _wind(false)
	_shadows = Node2D.new()
	_shadows.show_behind_parent = true
	_shadows.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_shadows.material = _wind(true)
	add_child(_shadows)
	_shadows.draw.connect(_draw_on.bind(_shadows, SHADOW_OFFSET))


## Draws the layer and its shadows again (the map shown changed).
func redraw() -> void:
	queue_redraw()
	if _shadows != null:
		_shadows.queue_redraw()


func _draw() -> void:
	_draw_on(self, Vector2.ZERO)


func _draw_on(canvas: CanvasItem, offset: Vector2) -> void:
	if map_view == null or Game.core == null:
		return
	var state: GameState = Game.core.state
	var world: int = map_view.world_index
	if world < 0 or world >= state.worlds.size():
		return
	var map: WorldMap = state.worlds[world]
	var tile: float = MapView.TILE
	var above: Dictionary[int, int] = {}
	for y: int in map.height:
		var left: int = -1
		var row: Dictionary[int, int] = {}
		for x: int in map.width:
			var cell: Vector2i = Vector2i(x, y)
			var terrain_id: String = map.terrain_at(cell)
			var groves: Array = _groves_of(terrain_id)
			var dense: Texture2D = _dense_of(terrain_id)
			var rect: Rect2 = Rect2(Vector2(cell) * tile + offset, Vector2(tile, tile))
			if dense != null and _surrounded(map, cell, terrain_id):
				# Dense forest fills its tile: no shadow, which would fall as a straight-edged band on the next tile.
				if canvas == self:
					var pieces: int = maxi(roundi(float(dense.get_width()) / dense.get_height()), 1)
					var side: float = dense.get_height()
					canvas.draw_texture_rect_region(dense, rect, Rect2(posmod(x, pieces) * side, 0.0, side, side))
				left = -1
				continue
			if groves.is_empty():
				left = -1
				continue
			# A grove and which way round, by the tile; never the same as the tile to the left or above.
			var choices: int = groves.size() * 2
			var choice: int = (hash([world, x, y, "grove"]) & 0x7fffffff) % choices
			for _try: int in 3:
				if choice != left and choice != (above[x] if above.has(x) else -1):
					break
				choice = (choice + 3) % choices
			left = choice
			row[x] = choice
			var picture: Texture2D = groves[choice % groves.size()]
			if choice >= groves.size():
				# Mirrored: drawn from the tile's right edge leftwards.
				canvas.draw_set_transform(rect.position + Vector2(tile, 0.0), 0.0, Vector2(-1.0, 1.0))
				canvas.draw_texture_rect(picture, Rect2(Vector2.ZERO, rect.size), false)
				canvas.draw_set_transform(Vector2.ZERO)
			else:
				canvas.draw_texture_rect(picture, rect, false)
		above = row


func _groves_of(terrain_id: String) -> Array:
	if not _groves.has(terrain_id):
		_groves[terrain_id] = PlaceholderArt.decor(terrain_id)
	return _groves[terrain_id]


func _dense_of(terrain_id: String) -> Texture2D:
	if not _dense.has(terrain_id):
		_dense[terrain_id] = PlaceholderArt.texture("decor", terrain_id + PlaceholderArt.DENSE)
	return _dense[terrain_id]


## Whether the tiles left, right, above and below [param cell] are all [param terrain_id] (the map's edge
## counts as open ground).
static func _surrounded(map: WorldMap, cell: Vector2i, terrain_id: String) -> bool:
	for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		var next: Vector2i = cell + step
		if next.x < 0 or next.y < 0 or next.x >= map.width or next.y >= map.height or map.terrain_at(next) != terrain_id:
			return false
	return true


static func _wind(shadow: bool) -> ShaderMaterial:
	var wind: ShaderMaterial = ShaderMaterial.new()
	wind.shader = WIND
	wind.set_shader_parameter("shadow", shadow)
	return wind
