extends Node
## Autoload "QuickStart", the first of all: makes the game, the tests and the tools start seconds sooner.
##
## Whenever a script uses one of our classes by name, Godot asks its resource loaders what kind of file that class's
## script is, and they look for it on the disk: some 170,000 file requests at every start (4 of 6 seconds on Windows).
## This loader is asked first and knows the answer: a .gd file is a script. It loads nothing itself.
## Uses no other class of the game, or that would be loaded the slow way first.


class ScriptKind:
	extends ResourceFormatLoader

	func _get_recognized_extensions() -> PackedStringArray:
		return PackedStringArray()

	func _recognize_path(_path: String, _type: StringName) -> bool:
		return false

	func _handles_type(_type: StringName) -> bool:
		return false

	func _get_resource_type(path: String) -> String:
		return "GDScript" if path.ends_with(".gd") else ""


var _loader: ScriptKind = ScriptKind.new()


func _init() -> void:
	ResourceLoader.add_resource_format_loader(_loader, true)


func _exit_tree() -> void:
	ResourceLoader.remove_resource_format_loader(_loader)
