extends SceneTree
## Lint: loads every project script outside addons/ with GDScript warnings raised to errors, so any warning
## fails the run. Run it through tools/lint.sh, which supplies those settings in a temporary override.cfg.
##
## Responsible for: the "static typing warnings stay at zero" check, since Godot prints no warnings headless.
## Must never: change project files.

## Folders that are not linted (third-party code, caches, build output).
const SKIP_DIRS: PackedStringArray = ["res://addons", "res://.godot", "res://build"]


func _initialize() -> void:
	var scripts: PackedStringArray = PackedStringArray()
	_collect("res://", scripts)
	# Reloading the running script would break it mid-run; it is checked by loading at all.
	var own_script: Script = get_script()
	var failed: int = 0
	for path: String in scripts:
		if path == own_script.resource_path:
			continue
		if ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) == null:
			failed += 1
			printerr("FAIL %s" % path)
	print("Linted %d scripts: %d failed" % [scripts.size(), failed])
	quit(1 if failed > 0 else 0)


func _collect(dir_path: String, into: PackedStringArray) -> void:
	for skip: String in SKIP_DIRS:
		if dir_path.trim_suffix("/") == skip:
			return
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return
	for file_name: String in dir.get_files():
		if file_name.ends_with(".gd"):
			into.append(dir_path.path_join(file_name))
	for sub_dir: String in dir.get_directories():
		_collect(dir_path.path_join(sub_dir), into)
