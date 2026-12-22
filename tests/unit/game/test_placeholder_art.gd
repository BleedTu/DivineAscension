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


func test_a_placeholder_is_not_art() -> void:
	assert_true(PlaceholderArt.is_placeholder("sites", "village"))
	assert_eq(PlaceholderArt.size_of("sites", "village"), Vector2.ZERO, "the art report still lists it as missing")
	assert_false(PlaceholderArt.is_placeholder("units", "captain"), "final art comes first")
	assert_eq(PlaceholderArt.picture("units", "captain"), PlaceholderArt.texture("units", "captain"))
