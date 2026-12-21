extends GutTest
## Resources (data/resources.json): who has which, in which order, and that content naming an unknown one is caught.


func test_every_player_starts_with_the_shared_resources() -> void:
	var core: GameCore = TestFixtures.new_core(3)
	for player: PlayerState in core.state.players:
		for resource_id: String in core.content.resource_order:
			if core.content.resources[resource_id].shared:
				assert_true(player.resources.has(resource_id), "%s has %s" % [player.name, resource_id])
	assert_eq(core.state.players[0].resources["gold"], core.content.get_faction("dawn_covenant").start_resources["gold"])


func test_a_faction_resource_shows_only_to_its_faction() -> void:
	var core: GameCore = TestFixtures.new_core(3)
	assert_false(Economy.shown_to(core.content, core.state.players[0]).has("umbra"), "Dawn")
	var dusk: PackedStringArray = Economy.shown_to(core.content, core.state.players[1])
	assert_true(dusk.has("umbra"), "Dusk")
	assert_eq(dusk[0], "gold", "in the file's order")


func test_radiance_and_divinity_are_gone() -> void:
	var content: ContentDB = TestFixtures.content()
	for resource_id: String in ["radiance", "divinity"]:
		assert_false(content.resources.has(resource_id))


func test_every_shared_resource_can_be_earned_in_the_mortal_realm_or_beside_it() -> void:
	var content: ContentDB = TestFixtures.content()
	var earned: Dictionary[String, bool] = {}
	for world_id: String in ["mortal_realm", "cloud_realm", "underworld"]:
		for site_id: String in content.get_world(world_id).referenced_sites():
			for resource_id: String in content.get_site(site_id).income:
				earned[resource_id] = true
	for resource_id: String in content.resource_order:
		if content.resources[resource_id].shared:
			assert_true(earned.has(resource_id), resource_id)


func test_an_unknown_resource_is_reported() -> void:
	var content: ContentDB = ContentDB.load_from_dir()
	content._check_resources({"gold": 1, "moonlight": 2} as Dictionary[String, int], "site 'test'")
	assert_eq(content.errors.size(), 1)
	assert_string_contains(content.errors[0], "moonlight")
