class_name MapChunks
extends RefCounted
## Splits a layer of the world map into square pieces, each a canvas item of its own, so the screen draws only
## the pieces in view: a 256 x 256 map has 65,536 tiles, the screen shows a few thousand at most.

## Tiles along a piece's side.
const SIZE: int = 32
const META: String = "map_chunk"


## Gives [param layer] one child per piece of a map [param tiles] big, in reading order (so lower rows are drawn
## over higher ones), each drawing its rectangle of tiles with [param draw_part] (a Callable taking the piece's
## canvas item and that Rect2i). Old pieces are dropped. The pieces use the layer's material.
static func fill(layer: Node2D, tiles: Vector2i, draw_part: Callable) -> void:
	clear(layer)
	for y: int in range(0, tiles.y, SIZE):
		for x: int in range(0, tiles.x, SIZE):
			var part: Rect2i = Rect2i(x, y, mini(SIZE, tiles.x - x), mini(SIZE, tiles.y - y))
			var chunk: Node2D = Node2D.new()
			chunk.set_meta(META, true)
			chunk.use_parent_material = true
			chunk.draw.connect(func() -> void: draw_part.call(chunk, part))
			layer.add_child(chunk)


## Drops [param layer]'s pieces.
static func clear(layer: Node2D) -> void:
	for child: Node in layer.get_children():
		if child.has_meta(META):
			layer.remove_child(child)
			child.queue_free()


## The rectangle of tiles [param tiles] big that [param part] covers, grown by [param margin] tiles each way and
## kept on the map.
static func around(part: Rect2i, margin: int, tiles: Vector2i) -> Rect2i:
	return part.grow(margin).intersection(Rect2i(Vector2i.ZERO, tiles))
