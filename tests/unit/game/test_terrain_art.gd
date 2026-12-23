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
	assert_null(PlaceholderArt.ground_art(content, "cavern"), "no art, no ground: placeholder colour")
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


func test_mountains_are_common_peaks_and_rare_named_landmarks() -> void:
	var content: ContentDB = TestFixtures.content()
	var mountains: TerrainDef = content.get_terrain("mountains")
	assert_eq(mountains.ground, "stone")
	assert_gt(mountains.decor_scale, content.get_terrain("hills").decor_scale, "mountains tower over hills")
	assert_lt(mountains.decor_light, 1.0, "drawn a little darker")
	assert_true(mountains.decor_front, "drawn over the hills they overlap")
	assert_false(content.get_terrain("hills").decor_front)
	assert_eq(content.get_terrain("hills").decor_light, 1.0, "hills as painted")
	assert_eq(PlaceholderArt.decor("mountains").size(), 9, "the ordinary peaks")
	assert_eq(mountains.landmarks.size(), 7)
	for kind: TerrainDef.LandmarkKind in mountains.landmarks:
		assert_not_null(PlaceholderArt.texture("decor", "mountains_" + kind.id), "art for landmark " + kind.id)
	var rows: PackedStringArray = PackedStringArray()
	for _row: int in 20:
		rows.append("m".repeat(30))
	var map: WorldMap = TestFixtures.map_from_rows(rows)
	var landmarks: Dictionary[Vector2i, MapLandmark] = MapLandmark.of_map(content, map, 0)
	assert_between(landmarks.size(), 20, 70, "rare: about a tenth of 600 tiles, fewer as none stand side by side")
	var names: Dictionary[String, bool] = {}
	for cell: Vector2i in landmarks:
		for dy: int in range(-1, 2):
			for dx: int in range(-1, 2):
				if dx != 0 or dy != 0:
					assert_false(landmarks.has(cell + Vector2i(dx, dy)), "no two landmarks side by side at %s" % cell)
		var landmark: MapLandmark = landmarks[cell]
		assert_false(names.has(landmark.name), "no name twice on a map: " + landmark.name)
		names[landmark.name] = true
		assert_eq(landmark.name.split(" ").size() >= 2, true)
	var again: Dictionary[Vector2i, MapLandmark] = MapLandmark.of_map(content, map, 0)
	assert_eq(again.keys(), landmarks.keys(), "picked by the tile: always the same")
	assert_true(MapLandmark.of_map(content, TestFixtures.map_from_rows(PackedStringArray(["ppp"])), 0).is_empty(), "plains have none")


func test_water_desert_and_stone_have_art_and_water_moves() -> void:
	var content: ContentDB = TestFixtures.content()
	for terrain_id: String in ["sea", "deep_sea", "desert", "stone"]:
		assert_not_null(PlaceholderArt.texture("terrain", terrain_id), terrain_id + " has a sheet")
	assert_eq(content.get_terrain("sea").water, "shallow")
	assert_eq(content.get_terrain("deep_sea").water, "deep")
	assert_false(content.get_terrain("deep_sea").passable)
	assert_eq(content.get_terrain("desert").water, "", "land")
	assert_eq(content.get_terrain("mountains").ground, "stone")
	assert_gt(content.get_terrain("plains").blend, content.get_terrain("desert").blend, "grass fades over sand")
	assert_gt(content.get_terrain("sea").blend, content.get_terrain("deep_sea").blend)
	# The shore and depth map: red is land, green deep water, smoothly scaled.
	var map: WorldMap = TestFixtures.map_from_rows(PackedStringArray(["pp~~", "pp~~"]))
	map.set_terrain(Vector2i(3, 0), "deep_sea")
	map.set_terrain(Vector2i(3, 1), "deep_sea")
	var mask: Image = WaterLayer.mask(content, map)
	var scale: int = WaterLayer.MASK_SCALE
	var half: int = 4
	assert_eq(mask.get_size(), Vector2i(4, 2) * scale)
	assert_gt(mask.get_pixel(half, half).r, 0.9, "land")
	assert_lt(mask.get_pixel(scale * 3 + half, half).r, 0.1, "open water")
	assert_gt(mask.get_pixel(scale * 3 + half, half).g, 0.9, "deep")
	assert_lt(mask.get_pixel(scale * 2 + half, half).g, 0.5, "shallow")
	var shore: float = mask.get_pixel(scale * 2 + 1, half).r
	assert_between(shore, 0.1, 0.9, "water next to land: the shore fades out")


func test_soft_edges_are_rectangles_grouped_by_picture() -> void:
	var content: ContentDB = TestFixtures.content()
	var map: WorldMap = TestFixtures.map_from_rows(PackedStringArray(["ps"]))
	var ground: GroundMap = GroundMap.of_map(content, map, 0)
	var grass: Texture2D = ground.art_at(Vector2i(0, 0))
	var region: Rect2 = ground.region_at(Vector2i(1, 0))
	var fades: Dictionary[Texture2D, Array] = {}
	BlendLayer._fade_in(fades, grass, region, Vector2i(1, 0), Vector2i(-1, 0))
	BlendLayer._fade_in(fades, grass, region, Vector2i(1, 0), Vector2i(-1, -1))
	assert_eq(fades.keys(), [grass], "one group per picture: they batch")
	var side: BlendLayer.Fade = fades[grass][0]
	var tile: float = MapView.TILE
	assert_eq(side.rect, Rect2(tile, 0.0, tile * BlendLayer.DEPTH, tile), "the left part of the swamp tile")
	assert_eq(side.side, Color(0.0, 0.5, 1.0), "from the left, not from above or below")
	var corner: BlendLayer.Fade = fades[grass][1]
	assert_eq(corner.rect.size, Vector2(tile, tile) * BlendLayer.DEPTH)
	assert_eq(corner.side, Color(0.0, 0.0, 1.0), "from the upper left")


## How much of each ground (by key) shows at [param local] (0 to 1) in [param cell]: its own, then each fade over it
## as terrain_blend.gdshader draws it, with the noise at [param noise].
func _shown(ground: GroundMap, fades: Dictionary[Texture2D, Array], keys: Dictionary[Texture2D, String], cell: Vector2i, local: Vector2, noise: float) -> Dictionary[String, float]:
	var shown: Dictionary[String, float] = {ground.ground_at(cell).key: 1.0}
	for art: Texture2D in fades:
		for fade: BlendLayer.Fade in fades[art]:
			if Vector2i((fade.rect.get_center() / MapView.TILE).floor()) != cell:
				continue
			var x: float = 1.0 - local.x / BlendLayer.DEPTH if fade.side.r < 0.25 else (1.0 - (1.0 - local.x) / BlendLayer.DEPTH if fade.side.r > 0.75 else 1.0)
			var y: float = 1.0 - local.y / BlendLayer.DEPTH if fade.side.g < 0.25 else (1.0 - (1.0 - local.y) / BlendLayer.DEPTH if fade.side.g > 0.75 else 1.0)
			var strength: float = smoothstep(noise * 0.65, noise * 0.65 + 0.35, clampf(x, 0.0, 1.0) * clampf(y, 0.0, 1.0))
			for key: String in shown:
				shown[key] *= 1.0 - strength
			shown[keys[art]] = (shown[keys[art]] if shown.has(keys[art]) else 0.0) + strength
	return shown


func test_no_ground_is_cut_off_at_a_tiles_border_where_several_meet() -> void:
	var content: ContentDB = TestFixtures.content()
	var kinds: PackedStringArray = ["plains", "swamp", "desert", "stone", "badlands", "ash_flat", "tundra", "glacier", "sea"]
	var map: WorldMap = TestFixtures.map_from_rows(PackedStringArray(["pppppppp", "pppppppp", "pppppppp", "pppppppp", "pppppppp", "pppppppp"]))
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 3
	for y: int in map.height:
		for x: int in map.width:
			map.set_terrain(Vector2i(x, y), kinds[rng.randi_range(0, kinds.size() - 1)])
	var ground: GroundMap = GroundMap.of_map(content, map, 0)
	var fades: Dictionary[Texture2D, Array] = BlendLayer.fades_of(ground, Rect2i(0, 0, map.width, map.height))
	var keys: Dictionary[Texture2D, String] = {}
	for y: int in map.height:
		for x: int in map.width:
			keys[ground.art_at(Vector2i(x, y))] = ground.ground_at(Vector2i(x, y)).key
	var cuts: PackedStringArray = []
	for y: int in map.height - 1:
		for x: int in map.width - 1:
			for across: bool in [true, false]:
				var cell: Vector2i = Vector2i(x, y)
				var next: Vector2i = cell + (Vector2i(1, 0) if across else Vector2i(0, 1))
				for along: float in [0.05, 0.25, 0.5, 0.75, 0.95]:
					var here: Dictionary[String, float] = _shown(ground, fades, keys, cell, Vector2(1.0, along) if across else Vector2(along, 1.0), 0.4)
					var there: Dictionary[String, float] = _shown(ground, fades, keys, next, Vector2(0.0, along) if across else Vector2(along, 0.0), 0.4)
					for key: String in here:
						if absf(here[key] - (there[key] if there.has(key) else 0.0)) > 0.02:
							cuts.append("%s to %s at %.2f: %s" % [cell, next, along, key])
	assert_eq(cuts, PackedStringArray(), "both sides of every border show the same")


func test_decorations_share_one_atlas_per_terrain() -> void:
	var groves: Array = DecorLayer._groves_of("forest")
	assert_eq(groves.size(), 16)
	assert_eq(DecorLayer._grids["forest"], Vector2i(4, 4))
	var first: AtlasTexture = groves[0]
	var last: AtlasTexture = groves[15]
	assert_not_null(first, "a part of the atlas")
	assert_eq(first.atlas, last.atlas, "one texture: they batch")
	assert_eq(first.get_size(), PlaceholderArt.decor("forest")[0].get_size(), "each part as large as its picture")
	var peaks: Vector2i = DecorLayer._grids["mountains"] if DecorLayer._groves_of("mountains").size() > 0 else Vector2i.ZERO
	assert_eq(peaks, Vector2i(4, 3), "nine peaks: 4 x 3")


func test_landmark_names_combine_one_entry_of_each_list() -> void:
	var kind: TerrainDef.LandmarkKind = TerrainDef.LandmarkKind.new()
	kind.names = [PackedStringArray(["The Ashen", "The Black"]), PackedStringArray(["Maw"])]
	var used: Dictionary[String, bool] = {}
	var first: String = MapLandmark._free_name(kind, 0, used)
	used[first] = true
	var second: String = MapLandmark._free_name(kind, 0, used)
	assert_eq([first, second], ["The Ashen Maw", "The Black Maw"], "the next free name when one is taken")
	used[second] = true
	assert_eq(MapLandmark._free_name(kind, 0, used), "The Ashen Maw", "all taken: the picked one again")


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
	var ground: GroundMap = GroundMap.of_map(content, map, 0)
	var plains: TerrainGround = ground.ground_at(Vector2i(0, 0))
	var forest: TerrainGround = ground.ground_at(Vector2i(1, 0))
	var swamp: TerrainGround = ground.ground_at(Vector2i(2, 0))
	assert_eq(forest.key, "plains", "forests stand on the grass: no edge between them")
	assert_eq(ground.ground_at(Vector2i(0, 1)).key, "plains", "so do hills")
	assert_true(plains.sheet, "the grass is a sheet")
	assert_ne(plains.region_at(Vector2i(1, 0)), plains.region_at(Vector2i(0, 0)), "a sheet's piece follows the tile")
	assert_false(swamp.variants.is_empty(), "swamp tiles are whole pictures")
	assert_eq(ground.region_at(Vector2i(2, 0)), Rect2(Vector2.ZERO, ground.art_at(Vector2i(2, 0)).get_size()))
	assert_gt(plains.rank, swamp.rank, "grass fades over swamp")
	assert_eq(ground.ground_at(Vector2i(1, 1)).key, "stone", "mountains stand on stony ground")
	assert_true(ground.ground_at(Vector2i(2, 1)).water, "the sea is water")
	assert_false(plains.water)
	assert_eq(TerrainGround.of_terrain(content, "plains"), plains, "worked out once per terrain")


func test_a_ground_must_be_another_known_terrain() -> void:
	var content: ContentDB = TestFixtures.content()
	assert_true(content.terrain.has("plains"))
	for terrain_id: String in content.terrain_order:
		var ground: String = content.get_terrain(terrain_id).ground
		assert_true(ground.is_empty() or (content.terrain.has(ground) and ground != terrain_id), terrain_id)
