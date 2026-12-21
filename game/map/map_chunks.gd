class_name MapChunks
extends RefCounted
## Splits a layer of the world map into square pieces, each a canvas item of its own, so the screen draws only
## the pieces in view: a 256 x 256 map has 65,536 tiles, the screen shows a few thousand at most. A piece is made
## when it is first drawn ([method start]: [WorldArt] starts a few a frame) and placed among the layer's pieces in
## reading order, so lower rows are drawn over higher ones whatever order they are made in (trees reach up over
## the row behind). The time their drawing took is counted ([method take_spent]), so the next frame starts fewer
## when they were costly.

## Tiles along a piece's side.
const SIZE: int = 16
## The layer's pieces made so far: reading-order number -> piece, and the numbers in order.
const MADE: String = "map_chunks"
const ORDER: String = "map_chunks_order"

## Microseconds spent drawing pieces since [method take_spent] was last asked.
static var _spent: int = 0


## Draws the piece of [param layer] (a map [param tiles] big) whose tiles are [param part], with [param draw_part]
## (a Callable taking the piece's canvas item and [param part]): made now if it was not, else drawn again. Pieces
## use the layer's material.
static func start(layer: Node2D, tiles: Vector2i, part: Rect2i, draw_part: Callable) -> void:
	if not layer.has_meta(MADE):
		layer.set_meta(MADE, {})
		layer.set_meta(ORDER, PackedInt32Array())
	var made: Dictionary = layer.get_meta(MADE)
	var number: int = floori(part.position.y / float(SIZE)) * ceili(float(tiles.x) / SIZE) + floori(part.position.x / float(SIZE))
	if made.has(number):
		var known: CanvasItem = made[number]
		known.queue_redraw()
		return
	var chunk: Node2D = Node2D.new()
	chunk.use_parent_material = true
	chunk.draw.connect(func() -> void:
		var began: int = Time.get_ticks_usec()
		draw_part.call(chunk, part)
		_spent += Time.get_ticks_usec() - began)
	var order: PackedInt32Array = layer.get_meta(ORDER)
	var place: int = order.bsearch(number)
	order.insert(place, number)
	layer.set_meta(ORDER, order)
	made[number] = chunk
	layer.add_child(chunk)
	# The layer holds only its pieces: the place among them is the place among its children.
	layer.move_child(chunk, place)


## The pieces of a map [param tiles] big, in reading order.
static func parts(tiles: Vector2i) -> Array[Rect2i]:
	var found: Array[Rect2i] = []
	for y: int in range(0, tiles.y, SIZE):
		for x: int in range(0, tiles.x, SIZE):
			found.append(Rect2i(x, y, mini(SIZE, tiles.x - x), mini(SIZE, tiles.y - y)))
	return found


## Microseconds spent drawing pieces since this was last asked.
static func take_spent() -> int:
	var spent: int = _spent
	_spent = 0
	return spent
