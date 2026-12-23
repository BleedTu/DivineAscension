class_name UserSettings
extends RefCounted
## The player's own settings, kept between games in user://settings.cfg (not in saves: they belong to the
## player, not to a game).

const PATH: String = "user://settings.cfg"

## Whether ordering an attack opens its preview (the troop view in Positions mode).
static var preview_attacks: bool = true
## Whether the key help shows along the bottom of the map (F1).
static var show_controls: bool = false
## Where things stand on the map screen ([HudLayout]).
static var hud_layout: String = HudLayout.CENTRE
## The language text is shown in ([Lang]): "en", or a locale with a lang/<locale>.json file.
static var language: String = Lang.ENGLISH


static func load_settings() -> void:
	var file: ConfigFile = ConfigFile.new()
	if file.load(PATH) != OK:
		return
	var value: Variant = file.get_value("battle", "preview_attacks", true)
	preview_attacks = value if value is bool else true
	var locale: Variant = file.get_value("interface", "language", Lang.ENGLISH)
	language = locale if locale is String else Lang.ENGLISH
	var controls: Variant = file.get_value("interface", "show_controls", false)
	show_controls = controls if controls is bool else false
	var arranged: String = str(file.get_value("interface", "hud_layout", HudLayout.CENTRE))
	hud_layout = arranged if HudLayout.IDS.has(arranged) else HudLayout.CENTRE


static func save_settings() -> void:
	var file: ConfigFile = ConfigFile.new()
	file.load(PATH)
	file.set_value("battle", "preview_attacks", preview_attacks)
	file.set_value("interface", "language", language)
	file.set_value("interface", "show_controls", show_controls)
	file.set_value("interface", "hud_layout", hud_layout)
	file.save(PATH)
