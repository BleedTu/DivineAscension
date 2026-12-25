extends GutTest
## A game's map size: the Mortal Realm is that big, its subworlds are as big and joined to it tile over tile,
## other worlds take their share, counts grow with the map, and the size is saved.


func _game(map_size: int, game_seed: int = 3) -> GameCore:
	var content: ContentDB = TestFixtures.content()
	var setup: GameSetup = GameSetup.create(game_seed, content.world_order[0])
	setup.map_size = map_size
	setup.add_seat("A", "dawn_covenant", true)
	setup.add_seat("B", "dusk_conclave", true)
	return GameCore.new_game(content, setup)


func _size_of(core: GameCore, world_id: String) -> Vector2i:
	var map: WorldMap = core.state.worlds[core.state.world_index_of(world_id)]
	return Vector2i(map.width, map.height)


func test_the_sizes_on_offer() -> void:
	var content: ContentDB = TestFixtures.content()
	assert_eq(content.map_sizes, [64, 128, 256, 512] as Array[int])
	assert_eq(content.default_map_size, 128)


func test_the_mortal_realm_and_its_subworlds_have_the_map_size() -> void:
	var core: GameCore = _game(64)
	assert_not_null(core)
	assert_eq(_size_of(core, "mortal_realm"), Vector2i(64, 64))
	assert_eq(_size_of(core, "cloud_realm"), Vector2i(64, 64), "a subworld is its parent's size")
	assert_eq(_size_of(core, "underworld"), Vector2i(64, 64))
	assert_eq(_size_of(core, "underwater"), Vector2i(64, 64))
	assert_eq(_size_of(core, "heavenly_origin"), Vector2i(32, 32), "a world of its own takes its share")


func test_subworlds_are_marked_as_such() -> void:
	var content: ContentDB = TestFixtures.content()
	assert_eq(content.subworlds_of("mortal_realm"), PackedStringArray(["cloud_realm", "underworld", "underwater"]))
	assert_eq(content.get_world("cloud_realm").layer, WorldDef.ABOVE)
	assert_eq(content.get_world("underworld").layer, WorldDef.BENEATH)
	assert_eq(content.get_world("cloud_realm").below, "mortal_realm", "the sky shows its parent below")
	assert_eq(content.get_world("underworld").below, "")
	assert_eq(content.parent_of("underworld"), "mortal_realm")
	assert_eq(content.parent_of("hell"), "hell")


func test_gates_to_the_underworld_lead_straight_down() -> void:
	var core: GameCore = _game(64)
	var below: int = core.state.world_index_of("underworld")
	var found: int = 0
	for site: SiteState in core.state.sites.values():
		if site.link != null and site.pos.world == 0 and site.link.world == below:
			found += 1
			assert_eq(site.link.cell, site.pos.cell, "tile over tile")
			var terrain: TerrainDef = core.content.get_terrain(core.state.worlds[below].terrain_at(site.link.cell))
			assert_true(terrain.passable, "the lower end stands on open ground")
	assert_gt(found, 3, "more gates than the base map's 3 on a bigger map")


func test_bigger_maps_have_more_sites_but_one_capitolum() -> void:
	var small: GameCore = _game(0)
	var big: GameCore = _game(64)
	assert_gt(_count(big, "village"), _count(small, "village") * 2, "villages grow with the area")
	assert_eq(_count(big, "capitolum_palace"), 1, "fixed: one Capitolum")
	assert_eq(_count(big, "senator_villa"), _count(small, "senator_villa"), "fixed: as many villas")


func _count(core: GameCore, site_id: String) -> int:
	var found: int = 0
	for site: SiteState in core.state.sites.values():
		found += 1 if site.pos.world == 0 and site.def_id == site_id else 0
	return found


func test_counts_grow_by_area_side_or_not_at_all() -> void:
	assert_eq(WorldDef.scaled(3, WorldDef.AREA, 4.0), 12)
	assert_eq(WorldDef.scaled(3, WorldDef.SIDE, 4.0), 6)
	assert_eq(WorldDef.scaled(3, WorldDef.FIXED, 4.0), 3)
	assert_eq(WorldDef.scaled(1, WorldDef.AREA, 0.1), 1, "at least one")


func test_a_world_can_have_more_sites_on_bigger_maps() -> void:
	var world: WorldDef = WorldDef.new()
	world.site_percent = 150
	var rule: WorldDef.SiteRule = WorldDef.SiteRule.new()
	rule.count = 2
	assert_eq(world.site_count(rule, 1.0, true), 2, "not at its base size, which is full")
	assert_eq(world.site_count(rule, 4.0, true), 12)
	assert_eq(world.site_count(rule, 4.0, false), 8, "nor without regions, where four times the farms stand")
	rule.scale = WorldDef.FIXED
	assert_eq(world.site_count(rule, 4.0, true), 2, "fixed stays fixed")


func test_the_size_is_saved_and_checked() -> void:
	var core: GameCore = _game(64)
	var setup: GameSetup = GameSetup.from_dict(core.setup.to_dict())
	assert_eq(setup.map_size, 64)
	setup.map_size = 100
	assert_false(setup.validate(core.content).is_empty(), "not a size on offer")


func test_big_maps_are_repeatable() -> void:
	assert_eq(_game(64, 5).state.checksum(), _game(64, 5).state.checksum())
