class_name ModList
extends RefCounted
## The mods found in a mods folder ([constant DIR] by default), in the order they load. A mod is a folder
## with a mod.json ({"name", "version", "description", "order"}) and a data/ folder of content files laid out
## like the game's own data/ (any of them; only what it changes), and optionally an assets/ folder of pictures
## laid out like the game's (assets/units/<id>.png and so on). The game's own content loads first, then the
## mods by their "order" (lowest first; 0 when missing), then by folder name. How a mod's entries change the
## content: see [method ContentDB.load_from_dir].

const DIR: String = "user://mods"

## One mod: its folder name (its id), what its mod.json says, and where it is.
class Mod:
	var id: String = ""
	var name: String = ""
	var version: String = ""
	var description: String = ""
	var order: int = 0
	var path: String = ""

	func to_dict() -> Dictionary:
		return {"id": id, "version": version}


## The mods in [param dir], in load order. A folder without a readable mod.json is not a mod.
static func find(dir: String = DIR) -> Array[Mod]:
	var found: Array[Mod] = []
	var folder: DirAccess = DirAccess.open(dir)
	if folder == null:
		return found
	for child: String in folder.get_directories():
		var path: String = dir.path_join(child)
		var parsed: Variant = DictRead.parse_json(FileAccess.get_file_as_string(path.path_join("mod.json")))
		if not parsed is Dictionary:
			continue
		var info: Dictionary = parsed
		var mod: Mod = Mod.new()
		mod.id = child
		mod.name = DictRead.get_string(info, "name", child)
		mod.version = DictRead.get_string(info, "version", "1")
		mod.description = DictRead.get_string(info, "description")
		mod.order = DictRead.get_int(info, "order")
		mod.path = path
		found.append(mod)
	found.sort_custom(func(a: Mod, b: Mod) -> bool: return a.order < b.order or (a.order == b.order and a.id < b.id))
	return found


## The data folders of [param mods], in load order.
static func data_dirs(mods: Array[Mod]) -> PackedStringArray:
	var dirs: PackedStringArray = PackedStringArray()
	for mod: Mod in mods:
		dirs.append(mod.path.path_join("data"))
	return dirs
