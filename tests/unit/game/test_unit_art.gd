extends GutTest
## The unit art in assets/units: every file belongs to a unit, has an allowed size, and an attack pose
## matches its standing sprite. An attack animation lands its release frame when the hit shows.


func _unit_files() -> PackedStringArray:
	var files: PackedStringArray = PackedStringArray()
	var dir: DirAccess = DirAccess.open("res://assets/units")
	if dir == null:
		return files
	for file_name: String in dir.get_files():
		if file_name.get_extension() == "png" and not file_name.get_basename().ends_with(AttackAnimation.SUFFIX) \
				and not file_name.get_basename().ends_with(AttackAnimation.CAST_SUFFIX):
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


func test_every_attack_animation_belongs_to_a_unit_and_matches_its_sprite() -> void:
	var db: ContentDB = TestFixtures.content()
	var found: int = 0
	for unit_id: String in db.units:
		var animation: AttackAnimation = AttackAnimation.of(unit_id)
		if animation == null:
			continue
		found += 1
		var own: Vector2 = animation.canvas.size if animation.canvas.has_area() else animation.frame_size
		assert_eq(own, PlaceholderArt.size_of("units", unit_id), "%s: frames as large as the sprite, or with its canvas in them" % unit_id)
		assert_true(not animation.canvas.has_area() or Rect2(Vector2.ZERO, animation.frame_size).encloses(animation.canvas), unit_id)
		assert_eq(animation.texture.get_width(), roundi(animation.frame_size.x) * animation.delays.size(), unit_id)
		assert_not_null(PlaceholderArt.attack_texture(unit_id), "%s: the release frame is its still attack pose" % unit_id)
		var cast: AttackAnimation = AttackAnimation.of(unit_id, true)
		assert_eq(cast.frame_size, animation.frame_size, "%s: casts in the same size" % unit_id)
	assert_gt(found, 0, "the Legionarius and the Chronomancer are animated")


func test_a_unit_that_only_moves_to_cast_stands_still_in_melee() -> void:
	assert_null(AttackAnimation.of("carapace_broodmother"), "no attack animation of its own")
	var cast: AttackAnimation = AttackAnimation.of("carapace_broodmother", true)
	assert_not_null(cast, "her eggs fall when she hatches young")
	assert_eq(cast.frame_size, PlaceholderArt.size_of("units", "carapace_broodmother"))


func test_every_shot_and_splash_of_the_data_has_its_picture() -> void:
	var db: ContentDB = TestFixtures.content()
	var strikes: Array[WeaponDef] = []
	strikes.append_array(db.weapons.values())
	for spell: SpellDef in db.spells.values():
		strikes.append(spell.strike)
	var found: int = 0
	for weapon: WeaponDef in strikes:
		for effect_id: String in [weapon.shot, weapon.splash]:
			if not effect_id.is_empty():
				found += 1
				assert_not_null(EffectArt.of(effect_id), "%s: %s" % [weapon.name, effect_id])
	assert_gt(found, 0, "the Legion's harpoons and acid can be seen")


func test_an_animation_lands_its_release_frame_when_the_hit_shows() -> void:
	# A long standing hold, a wind-up of 6 x 0.1 s (too long: it plays 2.4 times faster), the release, two more.
	var timing: String = JSON.stringify({"delays": [0.4, 0.1, 0.1, 0.1, 0.1, 0.1, 0.1, 0.1, 0.1, 0.1], "release": 7})
	var animation: AttackAnimation = AttackAnimation.from_timing(timing, Vector2(640, 64))
	assert_not_null(animation)
	assert_eq(animation.frame_at(0.0), 1, "the standing hold is skipped")
	assert_eq(animation.frame_at(AttackAnimation.RELEASE_AT + 0.001), 7, "the release lands with the hit")
	assert_eq(animation.frame_at(AttackAnimation.RELEASE_AT - 0.01), 6)
	assert_eq(animation.frame_at(animation.length() + 0.01), -1, "then it ends")
	assert_almost_eq(animation.length(), AttackAnimation.RELEASE_AT + 0.3 / 2.4, 0.001)
	assert_eq(animation.region(2), Rect2(128, 0, 64, 64))


func test_a_long_cast_given_time_plays_twice_as_fast_as_drawn() -> void:
	var timing: String = JSON.stringify({"delays": [0.5, 1.0, 1.0, 1.0, 0.5], "release": 3})
	var cast: AttackAnimation = AttackAnimation.from_timing(timing, Vector2(320, 64))
	assert_true(cast.is_long())
	assert_eq([cast.lands_after(), cast.lands_after(true)], [AttackAnimation.RELEASE_AT, 1.0])
	assert_eq([cast.frame_at(0.45, true), cast.frame_at(0.55, true), cast.frame_at(1.01, true)], [1, 2, 3])
	assert_almost_eq(cast.length(true), 1.75, 0.001)
	var quick: AttackAnimation = AttackAnimation.from_timing(JSON.stringify({"delays": [0.3, 0.6, 0.2], "release": 2}), Vector2(192, 64))
	assert_false(quick.is_long())
	assert_eq(quick.length(true), quick.length(), "an ordinary attack stays as it is")


func test_a_short_windup_waits_so_its_release_still_lands_with_the_hit() -> void:
	var timing: String = JSON.stringify({"delays": [0.3, 0.05, 0.05, 0.2], "release": 2})
	var animation: AttackAnimation = AttackAnimation.from_timing(timing, Vector2(256, 64))
	assert_eq(animation.frame_at(0.0), 0, "standing until it starts")
	assert_eq(animation.frame_at(AttackAnimation.RELEASE_AT - 0.03), 1)
	assert_eq(animation.frame_at(AttackAnimation.RELEASE_AT + 0.001), 2)
	assert_null(AttackAnimation.from_timing(timing, Vector2(200, 64)), "the strip must hold one frame per delay")
	assert_null(AttackAnimation.from_timing("not json", Vector2(256, 64)))
