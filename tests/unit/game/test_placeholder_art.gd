extends GutTest
## The simple drawings in assets/placeholders stand in until a picture of its own exists: every site, unit, item,
## battlefield object and faction has one or the other.


func test_everything_has_a_picture() -> void:
	var content: ContentDB = TestFixtures.content()
	var ids: Dictionary[String, Array] = {
		"sites": content.sites.keys(), "units": content.units.keys(), "battle": content.battle_objects.keys(),
		"items": Array(content.item_order), "factions": content.factions.keys(),
	}
	for kind: String in ids:
		for id: String in ids[kind]:
			assert_not_null(PlaceholderArt.texture(kind, id), "%s/%s has a picture" % [kind, id])


func test_a_unit_is_at_least_as_big_as_its_picture_asks_for() -> void:
	assert_eq([64, 128, 256].map(func(wide: int) -> int: return PlaceholderArt.squares_for(wide)), [1, 2, 4])
	assert_eq(PlaceholderArt.squares_for(128, true, 5), 3, "no room to lift it off the ground")
	assert_eq(PlaceholderArt.squares_for(128, true, 48), 2, "a low, wide dragon has room")
	assert_eq(PlaceholderArt.squares_for(256, true, 0), 4, "nothing is bigger")
	var content: ContentDB = TestFixtures.content()
	for unit_id: String in content.units:
		var wide: int = roundi(PlaceholderArt.size_of("units", unit_id).x)
		if wide == 0:
			continue
		var flies: bool = content.traits_of(content.units[unit_id].traits).any(func(held: TraitDef) -> bool: return held.rules.has(TraitDef.FLYING))
		var least: int = PlaceholderArt.squares_for(wide, flies, PlaceholderArt.figure_top(PlaceholderArt.smooth_texture("units", unit_id)))
		assert_gte(content.units[unit_id].size, least, "%s: tools/fit_sprite.gd --unit=%s --fix sets its size" % [unit_id, unit_id])


func test_a_placeholder_is_not_art() -> void:
	assert_true(PlaceholderArt.is_placeholder("sites", "village"))
	assert_eq(PlaceholderArt.size_of("sites", "village"), Vector2.ZERO, "the art report still lists it as missing")
	assert_false(PlaceholderArt.is_placeholder("units", "captain"), "final art comes first")
	assert_eq(PlaceholderArt.picture("units", "captain"), PlaceholderArt.texture("units", "captain"))
