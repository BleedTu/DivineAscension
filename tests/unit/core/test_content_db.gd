extends GutTest
## The content in data/ loads cleanly, and broken content is reported instead of crashing.

const BROKEN_DIR: String = "user://test_content_broken"


func test_real_content_loads_without_errors() -> void:
	var db: ContentDB = ContentDB.load_from_dir()
	assert_eq(db.errors, PackedStringArray(), "content errors")
	assert_true(db.terrain.has("plains"))
	assert_gt(db.factions.size(), 1, "need two factions for a two-player game")
	assert_eq(db.calendar.size(), 12)


func test_every_faction_commander_is_a_commander() -> void:
	var db: ContentDB = TestFixtures.content()
	for faction_id: String in db.faction_order:
		assert_true(db.get_unit(db.get_faction(faction_id).commander).commander, faction_id)


func test_missing_folder_is_reported() -> void:
	var db: ContentDB = ContentDB.load_from_dir("user://does_not_exist")
	assert_gt(db.errors.size(), 0)


func test_broken_references_are_reported() -> void:
	DirAccess.make_dir_recursive_absolute(BROKEN_DIR)
	for file_name: String in ["terrain.json", "worlds.json", "rules.json"]:
		_write(file_name, FileAccess.get_file_as_string("res://data".path_join(file_name)))
	_write("units.json", '{"units": [{"id": "grunt", "hp": 5, "move": 2}]}')
	_write("factions.json", '{"factions": [{"id": "f1", "commander": "grunt", "start_units": [{"unit": "ghost", "count": 1}]}, {"id": "f1", "commander": "nobody"}]}')
	var db: ContentDB = ContentDB.load_from_dir(BROKEN_DIR)
	var text: String = "\n".join(db.errors)
	assert_string_contains(text, "is not a commander")
	assert_string_contains(text, "unknown unit 'ghost'")
	assert_string_contains(text, "duplicate faction id 'f1'")


func test_calendar_wraps_into_years() -> void:
	var db: ContentDB = TestFixtures.content()
	assert_eq(db.month_for_turn(0).name, db.calendar[0].name)
	assert_eq(db.month_for_turn(12).name, db.calendar[0].name)
	assert_eq(db.year_for_turn(11), 1)
	assert_eq(db.year_for_turn(12), 2)


func _write(file_name: String, text: String) -> void:
	var file: FileAccess = FileAccess.open(BROKEN_DIR.path_join(file_name), FileAccess.WRITE)
	file.store_string(text)
	file.close()


func test_unit_size_must_be_one_two_or_three() -> void:
	var errors: PackedStringArray = PackedStringArray()
	var giant: UnitDef = UnitDef.from_dict({"id": "giant", "name": "Giant", "size": 5, "hp": 10,
		"weapons": [{"name": "Fist", "damage": [1, 2]}]}, errors)
	assert_eq(giant.size, UnitDef.MAX_SIZE)
	assert_true(" ".join(errors).contains("size must be"), "an oversized unit is reported")
	assert_eq(TestFixtures.content().get_unit("red_dragon").size, 3)
	assert_eq(TestFixtures.content().get_unit("militia").size, 1, "units are one square unless they say otherwise")
