extends GutTest
## Keeps the layers apart: the rules engine (core/) and the AI (ai/) never depend on Godot's scene side, and
## core/ never uses Godot's global random generator (it would break saves and replays).

const RULE_DIRS: PackedStringArray = ["res://core", "res://ai"]
## Patterns that would tie rules code to the presentation layer (the Game autoload, nodes, input, scenes).
const FORBIDDEN: PackedStringArray = [
	"res://game/", "(?<![A-Za-z_])Game\\.", "extends Node", "get_tree\\(", "(?<![A-Za-z_])Input\\.", "MapView", "(?<![A-Za-z_])Hud(?![A-Za-z_])",
]
const GLOBAL_RANDOM: PackedStringArray = ["randi(", "randf(", "randi_range(", "randf_range(", "randomize("]


func test_rules_code_does_not_reach_into_the_presentation() -> void:
	for path: String in _scripts():
		var source: String = FileAccess.get_file_as_string(path)
		for pattern: String in FORBIDDEN:
			var regex: RegEx = RegEx.create_from_string(pattern)
			assert_null(regex.search(source), "%s matches '%s'" % [path, pattern])


func test_core_uses_only_the_seeded_generator() -> void:
	for path: String in _scripts():
		if path.ends_with("game_rng.gd"):
			continue
		var source: String = FileAccess.get_file_as_string(path)
		for pattern: String in GLOBAL_RANDOM:
			var at: int = source.find(pattern)
			# "rng.randi(" style calls on a generator object are fine; bare global calls are not.
			while at != -1:
				var before: String = source.substr(maxi(at - 1, 0), 1)
				assert_true(before == "." or before == "_", "%s calls global %s" % [path, pattern])
				at = source.find(pattern, at + 1)


func _scripts() -> PackedStringArray:
	var found: PackedStringArray = PackedStringArray()
	for dir: String in RULE_DIRS:
		_collect(dir, found)
	assert_gt(found.size(), 10, "scripts were found")
	return found


func _collect(dir_path: String, into: PackedStringArray) -> void:
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return
	for file_name: String in dir.get_files():
		if file_name.ends_with(".gd"):
			into.append(dir_path.path_join(file_name))
	for sub_dir: String in dir.get_directories():
		_collect(dir_path.path_join(sub_dir), into)
