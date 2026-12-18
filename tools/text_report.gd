extends SceneTree
## Lists every text the player can see, for translating ([Lang]): the texts in code (Lang.t / Lang.n with
## written-out text), the names, descriptions and texts in data/, and words the code builds from ids (resources,
## damage types, ranks, item slots). Run:
##   "$GODOT" --headless --path . -s res://tools/text_report.gd
##   --lang=de             also say which texts lang/de.json still lacks
##   --write=lang/de.json  write a file with every text: its translation where it has one, "" where not
##                         (an existing file keeps its translations; texts no longer used are dropped)

const CODE_DIRS: PackedStringArray = ["res://core", "res://game"]


func _initialize() -> void:
	var options: Dictionary[String, String] = {}
	for argument: String in OS.get_cmdline_user_args():
		var parts: PackedStringArray = argument.trim_prefix("--").split("=", true, 1)
		options[parts[0]] = parts[1] if parts.size() > 1 else ""
	var texts: Dictionary[String, bool] = {}
	var plurals: Dictionary[String, String] = {}
	var in_code: int = _from_code(texts, plurals)
	var in_content: int = _from_content(texts)
	print("Texts: %d (%d in code, %d from data and ids), %d with counts." % [texts.size(), in_code, in_content, plurals.size()])
	var locale: String = options["lang"] if options.has("lang") else ""
	var write_to: String = options["write"] if options.has("write") else ""
	if locale.is_empty() and not write_to.is_empty():
		locale = write_to.get_file().get_basename()
	if locale.is_empty():
		quit()
		return
	var path: String = write_to if not write_to.is_empty() else Lang.DIR.path_join("%s.json" % locale)
	var old: Dictionary = {}
	if FileAccess.file_exists(path):
		var parsed: Variant = DictRead.parse_json(FileAccess.get_file_as_string(path))
		old = parsed if parsed is Dictionary else {}
	var old_texts: Dictionary = DictRead.get_dict(old, "texts")
	var old_plurals: Dictionary = DictRead.get_dict(old, "plurals")
	var missing: PackedStringArray = PackedStringArray()
	var new_texts: Dictionary = {}
	var keys: Array[String] = texts.keys()
	keys.sort()
	for text: String in keys:
		var done: String = str(old_texts[text]) if old_texts.has(text) else ""
		new_texts[text] = done
		if done.is_empty():
			missing.append(text)
	var new_plurals: Dictionary = {}
	for one: String in plurals:
		var forms: Variant = old_plurals[one] if old_plurals.has(one) else ["", ""]
		new_plurals[one] = forms
		var list: Array = forms if forms is Array else []
		if "".join(PackedStringArray(list)).is_empty():
			missing.append(one)
	print("%s: %d of %d texts still to translate." % [locale, missing.size(), texts.size() + plurals.size()])
	for text: String in missing.slice(0, 15):
		print("  " + text.c_escape())
	if missing.size() > 15:
		print("  ... and %d more" % (missing.size() - 15))
	if not write_to.is_empty():
		var language: String = DictRead.get_string(old, "language", locale)
		var file: FileAccess = FileAccess.open(write_to, FileAccess.WRITE)
		file.store_string(JSON.stringify({"language": language, "texts": new_texts, "plurals": new_plurals}, "\t", false))
		file.close()
		print("Wrote %s." % write_to)
	quit()


## Adds the written-out texts of Lang.t and Lang.n calls in the code; returns how many there are.
func _from_code(texts: Dictionary[String, bool], plurals: Dictionary[String, String]) -> int:
	var literal: String = "\"((?:[^\"\\\\]|\\\\.)*)\""
	var single: RegEx = RegEx.create_from_string("Lang\\.t\\(" + literal + "\\)")
	var counted: RegEx = RegEx.create_from_string("Lang\\.n\\(" + literal + ",\\s*" + literal)
	var before: int = texts.size()
	for file: String in _scripts():
		var source: String = FileAccess.get_file_as_string(file)
		for found: RegExMatch in single.search_all(source):
			texts[_unescape(found.get_string(1))] = true
		for found: RegExMatch in counted.search_all(source):
			plurals[_unescape(found.get_string(1))] = _unescape(found.get_string(2))
	return texts.size() - before


## Adds the content's names, descriptions and texts and the words built from ids; returns how many are new.
func _from_content(texts: Dictionary[String, bool]) -> int:
	var before: int = texts.size()
	var content: ContentDB = ContentDB.load_from_dir()
	var defs: Array[Object] = []
	for collection: Dictionary in [content.terrain, content.worlds, content.units, content.weapons, content.spells,
			content.factions, content.sites, content.groups, content.battle_objects, content.rituals, content.items,
			content.events, content.secrets, content.traits]:
		for def: Object in collection.values():
			defs.append(def)
	for victory: VictoryDef in content.victories:
		defs.append(victory)
	for unit: UnitDef in content.units.values():
		for weapon: WeaponDef in unit.weapons:
			defs.append(weapon)
	for month: ContentDB.Month in content.calendar:
		defs.append(month)
	for def: Object in defs:
		for field: String in ["name", "description", "text"]:
			var value: Variant = def.get(field)
			if value is String and not str(value).is_empty():
				texts[str(value)] = true
	var resources: Array[Dictionary] = []
	for unit: UnitDef in content.units.values():
		resources.append(unit.cost)
	for site: SiteDef in content.sites.values():
		resources.append_array([site.income, site.bounty])
	for ritual: RitualDef in content.rituals.values():
		resources.append_array([ritual.cost, ritual.gain])
	for offer: MercenaryDef in content.mercenaries.values():
		resources.append(offer.cost)
	for amounts: Dictionary in resources:
		for resource_id: Variant in amounts:
			texts[Economy.resource_name(str(resource_id))] = true
	for type_id: String in DamageTypes.ALL:
		texts[DamageTypes.name_of(type_id)] = true
	for word: String in Array(UnitDef.RANKS) + Array(ItemDef.SLOTS):
		texts[word] = true
	return texts.size() - before


func _scripts() -> PackedStringArray:
	var found: PackedStringArray = PackedStringArray()
	var folders: PackedStringArray = CODE_DIRS.duplicate()
	while not folders.is_empty():
		var folder: String = folders[folders.size() - 1]
		folders.remove_at(folders.size() - 1)
		for child: String in DirAccess.get_directories_at(folder):
			folders.append(folder.path_join(child))
		for file: String in DirAccess.get_files_at(folder):
			if file.ends_with(".gd"):
				found.append(folder.path_join(file))
	return found


static func _unescape(written: String) -> String:
	var parsed: Variant = JSON.parse_string("\"%s\"" % written)
	return str(parsed) if parsed is String else written.c_unescape()
