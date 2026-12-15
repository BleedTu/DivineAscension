extends GutTest
## The unit art in assets/units: every file belongs to a unit, has an allowed size, and an attack pose
## matches its standing sprite.


func _unit_files() -> PackedStringArray:
	var files: PackedStringArray = PackedStringArray()
	var dir: DirAccess = DirAccess.open("res://assets/units")
	if dir == null:
		return files
	for file_name: String in dir.get_files():
		if file_name.get_extension() == "png":
			files.append(file_name.get_basename())
	return files


func test_every_unit_sprite_belongs_to_a_unit_and_has_an_allowed_size() -> void:
	var db: ContentDB = TestFixtures.content()
	for file_name: String in _unit_files():
		var unit_id: String = file_name.trim_suffix(PlaceholderArt.ATTACK_POSE)
		assert_not_null(db.get_unit(unit_id), "%s.png names no unit" % file_name)
		var art_size: Vector2 = PlaceholderArt.size_of("units", file_name)
		assert_eq(art_size.x, art_size.y, "%s.png is square" % file_name)
		assert_has(PlaceholderArt.SIZES["units"], int(art_size.x), "%s.png size" % file_name)


func test_an_attack_pose_matches_its_standing_sprite() -> void:
	for file_name: String in _unit_files():
		if not file_name.ends_with(PlaceholderArt.ATTACK_POSE):
			continue
		var unit_id: String = file_name.trim_suffix(PlaceholderArt.ATTACK_POSE)
		assert_eq(PlaceholderArt.size_of("units", file_name), PlaceholderArt.size_of("units", unit_id), file_name)
		assert_not_null(PlaceholderArt.attack_texture(unit_id), file_name)


func test_a_unit_without_an_attack_pose_has_none() -> void:
	assert_null(PlaceholderArt.attack_texture("no_such_unit"))
