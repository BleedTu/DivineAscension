class_name Lang
extends RefCounted
## Every word the player sees goes through [method t] (or [method n] for counts): the English text is the key,
## and a translation is a file lang/<locale>.json beside the game's data, or in a mod's lang/ folder:
## [codeblock]
## {"language": "Deutsch", "texts": {"End turn": "Zug beenden", "%d gold": "%d Gold"},
##  "plurals": {"%d unit": ["%d Einheit", "%d Einheiten"]}}
## [/codeblock]
## Text not in the file stays English. Content (names and descriptions in data/*.json) is translated the same
## way, by its English text. [code]tools/text_report.gd[/code] lists every text there is and what a translation
## still lacks. The language "pseudo" marks every translated text on screen ([Ŵôŕđš] like this), to find text
## that does not go through here yet.
##
## Text from the creative lead's data and from code is English; only players' choice of language changes what
## is shown, never the rules.

const DIR: String = "res://lang"
const ENGLISH: String = "en"
## Shows every translated text marked, to find text that is not translated.
const PSEUDO: String = "pseudo"

static var _loaded: Translation = null


## [param text] in the player's language.
static func t(text: String) -> String:
	return String(TranslationServer.translate(text))


## [param one] or [param many] in the player's language, whichever fits [param count] (some languages have more
## forms). Format the count in yourself: [code]Lang.n("%d unit", "%d units", count) % count[/code].
static func n(one: String, many: String, count: int) -> String:
	var text: String = String(TranslationServer.translate_plural(one, many, count))
	return String(TranslationServer.pseudolocalize(text)) if TranslationServer.pseudolocalization_enabled else text


## Shows text in [param locale]: from lang/<locale>.json in [param dir], with the lang/ files of [param mods]
## after it (a mod's text replaces the game's). Returns the problems found; English needs no file.
static func use(locale: String, mods: Array[ModList.Mod] = [], dir: String = DIR) -> PackedStringArray:
	var problems: PackedStringArray = PackedStringArray()
	if _loaded != null:
		TranslationServer.remove_translation(_loaded)
		_loaded = null
	TranslationServer.pseudolocalization_enabled = locale == PSEUDO
	if locale == ENGLISH or locale == PSEUDO:
		TranslationServer.set_locale(ENGLISH)
		return problems
	var translation: Translation = Translation.new()
	translation.locale = locale
	var found: bool = false
	var files: PackedStringArray = PackedStringArray([dir.path_join("%s.json" % locale)])
	for mod: ModList.Mod in mods:
		files.append(mod.path.path_join("lang").path_join("%s.json" % locale))
	for path: String in files:
		if not FileAccess.file_exists(path):
			continue
		var parsed: Variant = DictRead.parse_json(FileAccess.get_file_as_string(path))
		if not parsed is Dictionary:
			problems.append("%s is not a JSON object" % path)
			continue
		found = true
		var data: Dictionary = parsed
		_add_file(translation, data, path, problems)
	if not found:
		problems.append("no text for the language '%s'" % locale)
		TranslationServer.set_locale(ENGLISH)
		return problems
	_loaded = translation
	TranslationServer.add_translation(translation)
	TranslationServer.set_locale(locale)
	return problems


## The languages there is text for: English, then those in [param dir] and the lang/ folders of [param mods],
## as locale and name ("de": "Deutsch").
static func languages(mods: Array[ModList.Mod] = [], dir: String = DIR) -> Dictionary[String, String]:
	var found: Dictionary[String, String] = {ENGLISH: "English"}
	var folders: PackedStringArray = PackedStringArray([dir])
	for mod: ModList.Mod in mods:
		folders.append(mod.path.path_join("lang"))
	for folder: String in folders:
		if not DirAccess.dir_exists_absolute(folder):
			continue
		for file: String in DirAccess.get_files_at(folder):
			if not file.ends_with(".json"):
				continue
			var parsed: Variant = DictRead.parse_json(FileAccess.get_file_as_string(folder.path_join(file)))
			var data: Dictionary = parsed if parsed is Dictionary else {}
			var locale: String = file.get_basename()
			if not found.has(locale):
				found[locale] = DictRead.get_string(data, "language", locale)
	return found


static func _add_file(translation: Translation, data: Dictionary, path: String, problems: PackedStringArray) -> void:
	var texts: Dictionary = DictRead.get_dict(data, "texts")
	for key: Variant in texts:
		var value: Variant = texts[key]
		if value is String and not str(value).is_empty():
			translation.add_message(str(key), str(value))
		elif not value is String:
			problems.append("%s: the text for \"%s\" is not text" % [path, key])
	var plurals: Dictionary = DictRead.get_dict(data, "plurals")
	for key: Variant in plurals:
		var forms: PackedStringArray = PackedStringArray()
		var value: Variant = plurals[key]
		if value is Array:
			var list: Array = value
			for form: Variant in list:
				forms.append(str(form))
		if forms.is_empty():
			problems.append("%s: the forms for \"%s\" are not a list of texts" % [path, key])
		else:
			translation.add_plural_message(str(key), forms)
