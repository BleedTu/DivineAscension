class_name UserSettings
extends RefCounted
## The player's own settings, kept between games in user://settings.cfg (not in saves: they belong to the
## player, not to a game).

const PATH: String = "user://settings.cfg"

## Whether ordering an attack opens its preview (the troop view in Positions mode).
static var preview_attacks: bool = true


static func load_settings() -> void:
	var file: ConfigFile = ConfigFile.new()
	if file.load(PATH) != OK:
		return
	var value: Variant = file.get_value("battle", "preview_attacks", true)
	preview_attacks = value if value is bool else true


static func save_settings() -> void:
	var file: ConfigFile = ConfigFile.new()
	file.load(PATH)
	file.set_value("battle", "preview_attacks", preview_attacks)
	file.save(PATH)
