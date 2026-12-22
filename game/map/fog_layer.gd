class_name FogLayer
extends Node2D
## The fog of war drawn over a world's map ([Sight]): stars and drifting nebulae ([code]universe.gdshaderinc[/code],
## the same as behind the windows) where the player has never been, a shadow over explored land out of sight. It lies
## over the land, the sites and the landmarks' names, under the reach, paths and army cards. When more is seen, the old
## fog fades into the new.

## The fog changed, or went off or on ([method explored_texture]).
signal changed

const SHADER: Shader = preload("res://game/map/fog_layer.gdshader")
const CHANGE_SECONDS: float = 0.5
## Tiles covered past the map's edges: more than any screen shows there.
const MARGIN: int = 220
## How much the nebulae follow the map as the view moves.
const PARALLAX: float = 0.12

var _size: Vector2 = Vector2.ZERO
var _explored_mask: PackedByteArray = PackedByteArray()
var _seen_mask: PackedByteArray = PackedByteArray()
var _explored: ImageTexture
var _seen: ImageTexture
var _change: float = 1.0
var _look: ShaderMaterial


func _ready() -> void:
	_look = ShaderMaterial.new()
	_look.shader = SHADER
	_look.set_shader_parameter("noise", BlendLayer.noise_texture())
	_look.set_shader_parameter("tile", float(MapView.TILE))
	material = _look
	visible = false


## Shows the fog of player [param viewer] over world [param world] (none when the fog is off), at once or
## ([param fade]) fading from what was shown.
func show_fog(content: ContentDB, state: GameState, viewer: int, world: int, fade: bool) -> void:
	var was_on: bool = visible
	visible = Sight.fogged(state, viewer)
	if not visible:
		_explored = null
		_explored_mask = PackedByteArray()
		if was_on:
			changed.emit()
		return
	var explored: PackedByteArray = Sight.explored_mask(state, viewer, world)
	var seen: PackedByteArray = Sight.seen_mask(content, state, viewer, world)
	if fade and explored == _explored_mask and seen == _seen_mask:
		return
	var map: WorldMap = state.worlds[world]
	var fading: bool = fade and _explored != null
	var explored_now: ImageTexture = _picture(explored, map)
	var seen_now: ImageTexture = _picture(seen, map)
	_look.set_shader_parameter("explored_before", _explored if fading else explored_now)
	_look.set_shader_parameter("seen_before", _seen if fading else seen_now)
	_look.set_shader_parameter("explored", explored_now)
	_look.set_shader_parameter("seen", seen_now)
	_explored = explored_now
	_seen = seen_now
	_explored_mask = explored
	_seen_mask = seen
	_change = 0.0 if fading else 1.0
	_look.set_shader_parameter("change", _change)
	var size: Vector2 = Vector2(map.width, map.height) * MapView.TILE
	if size != _size:
		_size = size
		_look.set_shader_parameter("map_size", _size)
		queue_redraw()
	changed.emit()


## The explored tiles of the world shown, a pixel each; null while there is no fog.
func explored_texture() -> Texture2D:
	return _explored


static func _picture(mask: PackedByteArray, map: WorldMap) -> ImageTexture:
	return ImageTexture.create_from_image(Image.create_from_data(map.width, map.height, false, Image.FORMAT_L8, mask))


func _process(delta: float) -> void:
	if not visible:
		return
	_look.set_shader_parameter("moved", -get_viewport().get_canvas_transform().origin * PARALLAX)
	if _change < 1.0:
		_change = minf(_change + delta / CHANGE_SECONDS, 1.0)
		_look.set_shader_parameter("change", _change)


func _draw() -> void:
	if _size != Vector2.ZERO:
		draw_rect(Rect2(Vector2.ZERO, _size).grow(MARGIN * MapView.TILE), Color.WHITE)
