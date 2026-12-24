extends GutTest
## Every town has a name of its own ([TownNames]): from the pool, never twice, the same in the same game, and kept in saves.


func _names(core: GameCore) -> Dictionary[int, String]:
	var found: Dictionary[int, String] = {}
	for id: int in core.state.site_ids_sorted():
		if core.state.sites[id].def_id == "town":
			found[id] = core.state.sites[id].name
	return found


func test_towns_of_a_new_game_have_names_and_other_places_do_not() -> void:
	var core: GameCore = TestFixtures.new_core(77)
	var names: Dictionary[int, String] = _names(core)
	assert_gt(names.size(), 1, "there are towns")
	var once: Dictionary[String, bool] = {}
	for id: int in names:
		assert_true(core.content.site_names["town"].has(names[id]), names[id])
		once[names[id]] = true
		assert_eq(TownNames.with_kind(core.content, core.state.sites[id]), "%s (Town)" % names[id])
	assert_eq(once.size(), names.size(), "none twice")
	assert_eq(_names(TestFixtures.new_core(77)), names, "the same game, the same names")
	assert_ne(_names(TestFixtures.new_core(78)).values(), names.values(), "another game, others")
	var home: SiteState = core.state.get_site(core.state.players[0].home_site)
	assert_eq([home.name, TownNames.of(core.content, home)], ["", "Citadel"])


func test_names_are_saved_and_older_saves_get_them() -> void:
	var core: GameCore = TestFixtures.new_core(77)
	var names: Dictionary[int, String] = _names(core)
	var save: Dictionary = core.to_save_dict()
	assert_eq(_names(GameCore.from_save_dict(core.content, save)), names)
	for site: SiteState in core.state.sites.values():
		site.name = ""
	assert_eq(_names(GameCore.from_save_dict(core.content, core.to_save_dict())), names, "from before there were names")


func test_a_village_that_becomes_a_town_gets_a_name_nobody_has() -> void:
	var core: GameCore = TestFixtures.arena(PackedStringArray(["pppppp"]))
	var first: SiteState = TestFixtures.add_site(core, "town", Vector2i(0, 0), 0)
	var village: SiteState = TestFixtures.add_site(core, "village", Vector2i(2, 0), 0)
	TownNames.fill(core.content, core.state)
	var kept: String = first.name
	assert_ne(kept, "")
	assert_eq(village.name, "")
	village.def_id = "town"
	TurnResolver.resolve_month(core.content, core.state)
	assert_ne(village.name, "")
	assert_ne(village.name, kept)
	assert_eq(first.name, kept, "the other one keeps its own")


func test_more_towns_than_names() -> void:
	var core: GameCore = TestFixtures.arena(PackedStringArray(["pppppp"]))
	# The tests share one content: the pool goes back in afterwards.
	var pool: PackedStringArray = core.content.site_names["town"]
	core.content.site_names["town"] = PackedStringArray(["Aldermoot", "Ashcombe"])
	var names: PackedStringArray = PackedStringArray()
	for x: int in 5:
		var town: SiteState = TestFixtures.add_site(core, "town", Vector2i(x, 0), 0)
		TownNames.fill(core.content, core.state)
		names.append(town.name)
	core.content.site_names["town"] = pool
	names.sort()
	assert_true(names.has("Aldermoot") and names.has("Ashcombe") and names.has("Aldermoot II") and names.has("Ashcombe II"), str(names))
	assert_true(names.has("Aldermoot III") or names.has("Ashcombe III"))
	assert_eq(TownNames._roman(14), "XIV")


func test_no_town_is_called_like_a_region() -> void:
	var content: ContentDB = TestFixtures.new_core(77).content
	var pool: PackedStringArray = content.site_names["town"]
	assert_gt(pool.size(), 100)
	for list: RegionsDef.Names in content.regions.names:
		for first: String in list.first:
			for last: String in list.last:
				assert_false(pool.has(first + last), first + last)
