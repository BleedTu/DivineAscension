extends GutTest
## Every world's map is drawn once and kept ([WorldArt]): switching worlds shows one and hides the others. It is
## made a little at a time, in pieces placed in reading order whatever order they are drawn in.

var view: MapView


func before_each() -> void:
	view = MapView.new()
	add_child_autofree(view)
	Game.start_new_game(Game.default_setup(4242, "", 128))


func test_each_world_has_its_art_kept_when_switching() -> void:
	assert_eq(view._arts.size(), Game.core.state.worlds.size(), "one per world")
	var first: WorldArt = view._arts[0]
	view.show_world(1)
	view.show_world(0)
	assert_same(view._arts[0], first, "the same art again: nothing made anew")


func test_a_world_shown_is_made_around_the_view_at_once() -> void:
	var art: WorldArt = view._arts[0]
	var around: Rect2i = Rect2i(10, 5, 12, 8)
	art.step(Time.get_ticks_usec(), around, 100.0, true)
	assert_true(art.ready_around(around), "the rows waited for and the pieces in view drawn")
	assert_false(art.ready_around(Rect2i(Vector2i.ZERO, Vector2i(art.map.width, art.map.height))), "the rest comes later")


func test_pieces_are_placed_in_reading_order_whatever_order_they_are_drawn_in() -> void:
	var layer: Node2D = Node2D.new()
	add_child_autofree(layer)
	var tiles: Vector2i = Vector2i(MapChunks.SIZE * 3, MapChunks.SIZE * 2)
	var parts: Array[Rect2i] = MapChunks.parts(tiles)
	assert_eq(parts.size(), 6)
	for index: int in [4, 0, 5, 2, 1, 3]:
		MapChunks.start(layer, tiles, parts[index], func(_canvas: CanvasItem, _part: Rect2i) -> void: pass)
	assert_eq(layer.get_child_count(), 6)
	var order: PackedInt32Array = layer.get_meta(MapChunks.ORDER)
	assert_eq(order, PackedInt32Array([0, 1, 2, 3, 4, 5]))
	MapChunks.start(layer, tiles, parts[2], func(_canvas: CanvasItem, _part: Rect2i) -> void: pass)
	assert_eq(layer.get_child_count(), 6, "drawn again, not made again")


func test_pictures_get_fewer_pixels_a_tile_on_big_maps() -> void:
	assert_eq(LightMap.detail_for(40), LightMap.DETAIL)
	assert_eq(LightMap.detail_for(256), 2)
	assert_eq(LightMap.detail_for(512), 1)
	assert_eq(WaterLayer.mask_scale(40), WaterLayer.MASK_SCALE)
	assert_eq(WaterLayer.mask_scale(256), 4)
	assert_eq(WaterLayer.mask_scale(512), 2)


func test_a_terrain_without_art_is_one_picture_made_once() -> void:
	var tile: ImageTexture = PlaceholderTile.of("cavern", Color(0.3, 0.3, 0.3), true)
	assert_same(PlaceholderTile.of("cavern", Color(0.3, 0.3, 0.3), true), tile)
	assert_eq(tile.get_size(), Vector2(PlaceholderArt.MAP_TILE, PlaceholderArt.MAP_TILE))
	var content: ContentDB = TestFixtures.content()
	var ground: GroundMap = GroundMap.of_map(content, TestFixtures.map_from_rows(PackedStringArray(["c#"])), 0)
	assert_not_null(ground.art_at(Vector2i(0, 0)), "drawn from its picture")


func test_trees_are_worked_out_row_by_row_the_same_each_time() -> void:
	var content: ContentDB = TestFixtures.content()
	var map: WorldMap = TestFixtures.map_from_rows(PackedStringArray(["pfffp", "pfffp", "pfffp", "ppppp"]))
	var counts: Array[int] = []
	for _try: int in 2:
		var rows: DecorLayer.Rows = DecorLayer.prepare(content, map, 0)
		while rows.rows_done < map.height:
			DecorLayer.fill_row(rows)
		var items: int = 0
		for piece: Vector2i in rows.pieces:
			items += rows.pieces[piece].size()
		counts.append(items)
		assert_true(DecorLayer._is_dense(rows, 2, 1), "the forest's middle tile is dense")
		assert_false(DecorLayer._is_dense(rows, 1, 1), "its edge is not")
		assert_eq(rows.needed.size(), 1, "one faded piece of the dense forest")
	assert_eq(counts[0], counts[1])
	assert_gt(counts[0], 6)
