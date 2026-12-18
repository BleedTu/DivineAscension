extends GutTest
## Mods ([ModList], [method ContentDB.load_from_dir]): the test mods in tests/mods/ add, change and remove
## content on top of the game's own, in their load order, and saves remember them.

const MODS: String = "res://tests/mods"


func _modded() -> ContentDB:
	return ContentDB.load_from_dir(ContentDB.DEFAULT_DIR, ModList.find(MODS))


func test_mods_are_found_in_load_order() -> void:
	var found: Array[ModList.Mod] = ModList.find(MODS)
	var ids: Array[String] = []
	for mod: ModList.Mod in found:
		ids.append(mod.id)
	assert_eq(ids, ["a_more_militia", "b_harsh_rules"], "by order, and a folder without mod.json is no mod")
	assert_eq([found[0].name, found[0].version], ["More militia", "1.2"])
	assert_eq(ModList.find("user://no_such_folder").size(), 0)


func test_mods_add_change_and_extend_entries() -> void:
	var db: ContentDB = _modded()
	assert_eq(db.errors, PackedStringArray(), "the modded content is usable")
	assert_not_null(db.get_unit("mod_pikeman"), "a new unit")
	assert_eq(db.get_unit("militia").hp, 11, "the later mod's change counts")
	assert_eq(db.get_unit("militia").weapons.size(), 2, "weapons+ added a weapon to the list")
	assert_eq(db.get_unit("militia").name, ContentDB.load_from_dir().get_unit("militia").name, "fields not given stay")
	assert_true(db.get_faction("dawn_covenant").recruits.has("mod_pikeman"), "recruits+ added a recruit")
	assert_true(db.get_faction("dawn_covenant").recruits.has("dawn_spearman"), "and kept the others")
	assert_eq(db.get_unit("mod_pikeman").hp, 12, "replace: the whole entry")
	assert_eq(db.get_unit("mod_pikeman").recruit_count, 1, "replace drops the fields it does not give")
	assert_eq([db.gate_cost, db.max_rounds], [4, 30], "rules change field by field")
	assert_eq(db.mod_overlaps.size(), 2, "both mods changed militia and the pikeman")
	assert_string_contains(db.mod_overlaps[0], "a_more_militia, then mod b_harsh_rules")


func test_the_game_without_mods_is_unchanged() -> void:
	var db: ContentDB = ContentDB.load_from_dir()
	assert_null(db.get_unit("mod_pikeman"))
	assert_eq(db.mods.size(), 0)
	assert_eq(db.mod_overlaps.size(), 0)


func test_removing_entries() -> void:
	var dir: String = "user://test_mods_remove"
	DirAccess.make_dir_recursive_absolute(dir.path_join("cut/data"))
	_write(dir.path_join("cut/mod.json"), {"name": "Cut"})
	_write(dir.path_join("cut/data/units.json"), {"units": [{"id": "militia", "remove": true}, {"id": "nobody", "remove": true}]})
	var db: ContentDB = ContentDB.load_from_dir(ContentDB.DEFAULT_DIR, ModList.find(dir))
	assert_null(db.get_unit("militia"), "removed")
	var text: String = "\n".join(db.errors)
	assert_string_contains(text, "removes units.json units 'nobody', which does not exist")
	assert_string_contains(text, "militia", "what still uses the removed unit is reported")
	for file: String in ["cut/data/units.json", "cut/mod.json"]:
		DirAccess.remove_absolute(dir.path_join(file))
	for folder: String in ["cut/data", "cut", ""]:
		DirAccess.remove_absolute(dir.path_join(folder))


func test_saves_remember_their_mods() -> void:
	var db: ContentDB = _modded()
	var core: GameCore = GameCore.new_game(db, TestFixtures.two_humans(3))
	var data: Dictionary = DictRead.parse_json(JSON.stringify(core.to_save_dict()))
	assert_eq(GameCore.save_problem(data, db), "", "loads with the same mods")
	assert_not_null(GameCore.from_save_dict(db, data))
	assert_string_contains(GameCore.save_problem(data, TestFixtures.content()), "a_more_militia, b_harsh_rules")
	assert_null(GameCore.from_save_dict(TestFixtures.content(), data), "not without them")
	var plain: Dictionary = TestFixtures.new_core(3).to_save_dict()
	assert_false(plain.has("mods"), "a game without mods saves no mod list")
	assert_eq(GameCore.save_problem(plain, db), "", "and loads with mods installed")


func _write(path: String, data: Dictionary) -> void:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()
