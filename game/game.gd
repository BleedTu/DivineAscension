extends Node
## Autoload "Game": the bridge between Godot and the rules engine ([GameCore]).
##
## Responsible for: loading content once, starting/saving/loading games, passing player commands to the core,
## running AI turns, and telling the scenes what happened through signals.
## Must never: contain game rules. Rules live in core/; this node only forwards and reports.

## A new or loaded game is ready; scenes should redraw everything.
signal game_started
## Commands were accepted; [param events] says what happened, for animations and messages.
signal events_happened(events: Array[GameEvent])
## A command was refused; [param reason] is shown to the player.
signal command_refused(reason: String)

const SAVE_DIR: String = "user://saves"
const QUICK_SLOT: String = "quicksave"

var content: ContentDB
## The running game; null before the first game starts.
var core: GameCore


func _ready() -> void:
	UserSettings.load_settings()
	# Text is translated where it is made (Lang.t), never again by the nodes that show it.
	get_tree().root.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	content = _load_content()
	for problem: String in content.errors:
		push_error("Content: %s" % problem)
	for mod: ModList.Mod in content.mods:
		print("Mod loaded: %s %s (%s)" % [mod.name, mod.version, mod.id])
	for overlap: String in content.mod_overlaps:
		push_warning("Mods change the same entry: %s" % overlap)


## Reads data/*.json again (the debug panel) and hands it to the running game. Returns the problems found;
## on problems the old content stays.
func reload_content() -> PackedStringArray:
	var fresh: ContentDB = _load_content()
	if not fresh.errors.is_empty():
		return fresh.errors
	content = fresh
	if core != null:
		core.content = fresh
	return PackedStringArray()


## A two-player setup: you against the AI, starting on the first world in data/worlds.json, on a map of
## [param map_size] (-1: the default size, data/rules.json map). You play [param faction_id] (the first faction
## when "") and the rival plays the next one.
func default_setup(game_seed: int, faction_id: String = "", map_size: int = -1) -> GameSetup:
	var mine: int = maxi(content.faction_order.find(faction_id), 0)
	var setup: GameSetup = GameSetup.create(game_seed, content.world_order[0])
	setup.fog = true
	setup.regions = true
	setup.roaming = true
	setup.map_size = content.default_map_size if map_size < 0 else map_size
	setup.add_seat(Lang.t("You"), content.faction_order[mine], false)
	setup.add_seat(Lang.t("Rival"), content.faction_order[(mine + 1) % content.faction_order.size()], true)
	return setup


func start_new_game(setup: GameSetup) -> bool:
	var started: GameCore = GameCore.new_game(content, setup)
	if started == null:
		push_error("Could not start a game: %s" % ", ".join(setup.validate(content) + content.errors))
		return false
	core = started
	ConquestBot.run_ai_turns(core)
	game_started.emit()
	return true


## Submits a command from the local player; returns whether it was accepted. AI turns that follow run at once.
func submit(command: Command) -> bool:
	var result: CommandResult = core.submit(command)
	if not result.ok:
		command_refused.emit(result.reason)
		return false
	var events: Array[GameEvent] = result.events
	events.append_array(ConquestBot.run_ai_turns(core))
	events_happened.emit(events)
	return true


func end_turn() -> bool:
	return submit(EndTurnCommand.create(core.state.current().id))


## Writes the game to a save slot. Returns an error message, or "" on success.
func save_game(slot: String = QUICK_SLOT) -> String:
	if core == null:
		return Lang.t("No game to save.")
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	var file: FileAccess = FileAccess.open(_slot_path(slot), FileAccess.WRITE)
	if file == null:
		return Lang.t("Could not write the save (%s).") % error_string(FileAccess.get_open_error())
	file.store_string(JSON.stringify(core.to_save_dict(), "\t"))
	file.close()
	return ""


## Loads a save slot and makes it the running game. Returns an error message, or "" on success.
func load_game(slot: String = QUICK_SLOT) -> String:
	var path: String = _slot_path(slot)
	if not FileAccess.file_exists(path):
		return Lang.t("No save in slot '%s'.") % slot
	var parsed: Variant = DictRead.parse_json(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary:
		return Lang.t("The save is damaged.")
	var data: Dictionary = parsed
	var problem: String = GameCore.save_problem(data, content)
	if not problem.is_empty():
		return problem
	var loaded: GameCore = GameCore.from_save_dict(content, data)
	if loaded == null:
		return Lang.t("The save is damaged.")
	core = loaded
	game_started.emit()
	return ""


## The game's content with the installed mods ([ModList]), in the player's language (the setting, or
## --lang=<locale> on the command line; "pseudo" marks all translated text). Mods' pictures are found by
## [PlaceholderArt].
func _load_content() -> ContentDB:
	var installed: Array[ModList.Mod] = ModList.find()
	var locale: String = UserSettings.language
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--lang="):
			locale = argument.trim_prefix("--lang=")
	for problem: String in Lang.use(locale, installed):
		push_warning("Language: %s" % problem)
	PlaceholderArt.use_mods(installed)
	return ContentDB.load_from_dir(ContentDB.DEFAULT_DIR, installed)


func _slot_path(slot: String) -> String:
	return SAVE_DIR.path_join("%s.json" % slot)
