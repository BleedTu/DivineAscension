extends GutTest
## Terrain art and map decorations: a 256 x 256 terrain picture is a sheet of 16 variants picked by the tile's
## position, a single tile is drawn whole, and the decor numbers in data/terrain.json are read and checked.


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


func test_forests_have_decor_and_wrong_numbers_are_flagged() -> void:
	var forest: TerrainDef = TestFixtures.content().get_terrain("forest")
	assert_eq(forest.decor, Vector2i(3, 5))
	assert_eq(TestFixtures.content().get_terrain("sea").decor, Vector2i.ZERO)
	var errors: PackedStringArray = PackedStringArray()
	TerrainDef.from_dict({"id": "odd", "decor": [5, 2]}, errors)
	TerrainDef.from_dict({"id": "odd2", "decor": [5]}, errors)
	assert_eq(errors.size(), 2, str(errors))
