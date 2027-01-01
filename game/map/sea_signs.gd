class_name SeaSigns
extends Node2D
## What shows on the sea of the world shown of all that lies beneath it ([Fishing]): birds, a glimmer, bubbles, a green glow, and small
## boats on the grounds that are fished. Every sign is a square that a shader paints and moves (sea_signs.gdshader), so they cost one
## drawing. Lies beneath the fog of war, which hides those on unexplored sea.

const SHADER: Shader = preload("res://game/map/sea_signs.gdshader")
## The numbers the shader knows the signs by; [constant BOATS] are boats.
const KINDS: Dictionary[String, int] = {"bubbles": 1, "glimmer": 2, "birds": 3, "glow": 4}
const BOATS: int = 5
## How many tiles broad each sign is.
const SIZES: Dictionary[int, float] = {1: 1.0, 2: 1.9, 3: 1.9, 4: 5.0, 5: 1.9}

var _shown: Dictionary[Vector2i, int] = {}
var _fished: Array[Vector2i] = []
var _square: ImageTexture
## The world's map: nothing is drawn beyond it.
var _map: Rect2 = Rect2()


func _ready() -> void:
	var look: ShaderMaterial = ShaderMaterial.new()
	look.shader = SHADER
	material = look
	var white: Image = Image.create_empty(2, 2, false, Image.FORMAT_RGBA8)
	white.fill(Color.WHITE)
	_square = ImageTexture.create_from_image(white)


## Shows the signs of world [param world] as the current player of [param state] sees them.
func show_world(content: ContentDB, state: GameState, world: int) -> void:
	var me: int = state.current().id
	var signs: Dictionary[Vector2i, String] = Fishing.signs_on(content, state, me, world)
	_map = Rect2(Vector2.ZERO, Vector2(state.worlds[world].width, state.worlds[world].height) * PlaceholderArt.MAP_TILE)
	var shown: Dictionary[Vector2i, int] = {}
	for cell: Vector2i in signs:
		shown[cell] = KINDS[signs[cell]]
	var fished: Array[Vector2i] = []
	for ground: Fishing.Ground in Fishing.grounds_on(content, state, world, me):
		if not Fishing.fished_by(content, state, ground, me).is_empty():
			fished.append(ground.pos.cell)
	if shown != _shown or fished != _fished:
		_shown = shown
		_fished = fished
		queue_redraw()


func _draw() -> void:
	# The broad glows lie under all else, the boats under the birds.
	for kind: int in [4, 1, 2]:
		_draw_all(kind)
	for cell: Vector2i in _fished:
		_draw_sign(cell, BOATS)
	_draw_all(3)


func _draw_all(kind: int) -> void:
	for cell: Vector2i in _shown:
		if _shown[cell] == kind:
			_draw_sign(cell, kind)


## The colour tells the shader which sign it is and gives each a number of its own, so that they do not move alike.
func _draw_sign(cell: Vector2i, kind: int) -> void:
	var side: float = PlaceholderArt.MAP_TILE * SIZES[kind]
	var own: float = posmod(cell.x * 73 + cell.y * 151, 251) / 250.0
	var whole: Rect2 = Rect2((Vector2(cell) + Vector2(0.5, 0.5)) * PlaceholderArt.MAP_TILE - Vector2.ONE * side * 0.5, Vector2.ONE * side)
	var inside: Rect2 = whole.intersection(_map)
	var pixels: Vector2 = _square.get_size() / side
	draw_texture_rect_region(_square, inside, Rect2((inside.position - whole.position) * pixels, inside.size * pixels), Color(kind / 8.0, own, 0.0), false, false)
