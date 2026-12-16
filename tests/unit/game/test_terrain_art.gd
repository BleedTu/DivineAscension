extends GutTest
## Terrain art and map decorations: a 256 x 256 terrain picture is a sheet of 16 variants picked by the tile's
## position, a single tile is drawn whole, forests stand on the plains' grass, and the forest's groves are there.


func test_a_sheet_shows_each_tile_its_piece_and_repeats_every_four_tiles() -> void:
	var sheet: ImageTexture = ImageTexture.create_from_image(Image.create_empty(256, 256, false, Image.FORMAT_RGBA8))
	assert_eq(PlaceholderArt.terrain_tile(sheet), 64.0)
	assert_eq(PlaceholderArt.terrain_region(sheet, Vector2i(0, 0)), Rect2(0, 0, 64, 64))
	assert_eq(PlaceholderArt.terrain_region(sheet, Vector2i(1, 2)), Rect2(64, 128, 64, 64))
	assert_eq(PlaceholderArt.terrain_region(sheet, Vector2i(5, 7)), Rect2(64, 192, 64, 64), "repeats every 4 tiles")


func test_a_single_tile_is_drawn_whole() -> void:
	var tile: ImageTexture = ImageTexture.create_from_image(Image.create_empty(64, 64, false, Image.FORMAT_RGBA8))
	assert_eq(PlaceholderArt.terrain_tile(tile), 64.0)
	assert_eq(PlaceholderArt.terrain_region(tile, Vector2i(3, 9)), Rect2(0, 0, 64, 64))


func test_forests_stand_on_the_plains_grass_and_have_groves() -> void:
	var content: ContentDB = TestFixtures.content()
	assert_eq(content.get_terrain("forest").ground, "plains")
	assert_eq(PlaceholderArt.ground_art(content, "forest"), PlaceholderArt.texture("terrain", "plains"))
	assert_null(PlaceholderArt.ground_art(content, "sea"), "no art, no ground: placeholder colour")
	var groves: Array[Texture2D] = PlaceholderArt.decor("forest")
	assert_eq(groves.size(), 16, "8 groves and their mirror images")
	for grove: Texture2D in groves:
		assert_eq(grove.get_size(), groves[0].get_size(), "every grove has the same margin")
		assert_gt(grove.get_width(), DecorLayer.ART_TILE, "a grove has free space around its tile")
	var dense: Texture2D = PlaceholderArt.texture("decor", "forest" + PlaceholderArt.DENSE)
	assert_not_null(dense)
	assert_eq(dense.get_width(), dense.get_height() * 4, "dense forest is a strip of 4 tiles")
	assert_eq(PlaceholderArt.decor("sea").size(), 0)


func test_hills_stand_still_on_the_grass_and_forests_sway() -> void:
	var content: ContentDB = TestFixtures.content()
	var hills: TerrainDef = content.get_terrain("hills")
	assert_eq(hills.ground, "plains")
	assert_false(hills.wind, "hills stand still")
	assert_true(content.get_terrain("forest").wind, "trees sway")
	assert_gt(hills.decor_scale, content.get_terrain("forest").decor_scale, "hills drawn larger, to merge into ranges")
	assert_eq(PlaceholderArt.decor("hills").size(), 16)
	assert_null(PlaceholderArt.texture("decor", "hills" + PlaceholderArt.DENSE), "no dense hills")


func test_swamp_tiles_are_whole_tile_pictures_picked_by_the_tile() -> void:
	var swamp: Array[CanvasTexture] = PlaceholderArt.terrain_variants("swamp")
	assert_eq(swamp.size(), 5)
	assert_null(PlaceholderArt.texture("terrain", "swamp"), "no sheet: the variants are the art")
	assert_eq(PlaceholderArt.terrain_variants("plains").size(), 0, "the grass is a sheet, not variants")
	# Fixed by the spot, never the same as left or above when there are three or more to choose from.
	assert_eq(PlaceholderArt.pick_variant(5, [0, 3, 4], -1, -1), PlaceholderArt.pick_variant(5, [0, 3, 4], -1, -1))
	for x: int in 40:
		var left: int = x % 5
		var above: int = (x + 2) % 5
		var choice: int = PlaceholderArt.pick_variant(5, [1, x, 7], left, above)
		assert_true(choice != left and choice != above, "spot %d" % x)
	assert_eq(PlaceholderArt.pick_variant(1, [0, 0], 0, 0), 0, "a single picture is always shown")


func test_each_tile_knows_its_ground_and_grass_fades_over_swamp() -> void:
	var content: ContentDB = TestFixtures.content()
	var map: WorldMap = TestFixtures.map_from_rows(PackedStringArray(["pfs", "hm~"]))
	var grounds: Array[TerrainGround] = TerrainGround.of_map(content, map, 0)
	assert_eq(grounds.size(), 6)
	var plains: TerrainGround = grounds[0]
	var forest: TerrainGround = grounds[1]
	var swamp: TerrainGround = grounds[2]
	assert_eq(forest.key, "plains", "forests stand on the grass: no edge between them")
	assert_eq(grounds[3].key, "plains", "so do hills")
	assert_true(plains.sheet, "the grass is a sheet")
	assert_ne(plains.region_at(Vector2i(1, 0)), plains.region_at(Vector2i(0, 0)), "a sheet's piece follows the tile")
	assert_false(swamp.sheet, "swamp tiles are whole pictures")
	assert_eq(swamp.region_at(Vector2i(5, 5)), swamp.region)
	assert_gt(plains.rank, swamp.rank, "grass fades over swamp")
	assert_null(grounds[4].art, "mountains have no art yet: no blending")


func test_a_ground_must_be_another_known_terrain() -> void:
	var content: ContentDB = TestFixtures.content()
	assert_true(content.terrain.has("plains"))
	for terrain_id: String in content.terrain_order:
		var ground: String = content.get_terrain(terrain_id).ground
		assert_true(ground.is_empty() or (content.terrain.has(ground) and ground != terrain_id), terrain_id)
