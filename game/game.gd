extends Node
## Autoload "Game": the bridge between Godot and the rules engine ([GameCore]).
##
## Responsible for: loading content once, starting/saving/loading games, passing player commands to the core,
## running AI turns, and telling the scenes what happened through signals.
## Must never: contain game rules. Rules live in core/; this node only forwards and reports.

## A new or loaded game is ready; scenes should redraw everything.
signal game_started
## A game is being made or read on another thread; [param progress] says how far it is. Until [signal loading_ended] the running game stands still.
signal loading_started(progress: Progress)
## It is there (after [signal game_started]), or could not be made.
signal loading_ended
## The month is being worked out on another thread. Until [signal month_worked_out] every scene but those that never look at the game stands still.
signal month_began
signal month_worked_out
## Commands were accepted; [param events] says what happened, for animations and messages.
signal events_happened(events: Array[GameEvent])
## A command was refused; [param reason] is shown to the player.
signal command_refused(reason: String)

const SAVE_DIR: String = "user://saves"
const QUICK_SLOT: String = "quicksave"

var content: ContentDB
## The running game; null before the first game starts.
var core: GameCore
## A game is being made or read on another thread.
var loading: bool = false
## Another thread is at work on a game (one being made or read, or a month being worked out): nobody may look at it or change it meanwhile.
var busy: bool = false
## [signal events_happened] is on its way: who hears it brings everything up to date once, at the end of it.
var telling: bool = false
## The thread at work; null for none.
var _maker: Thread = null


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
	var other: int = (mine + 1) % content.faction_order.size()
	while not content.get_faction(content.faction_order[other]).rival and other != mine:
		other = (other + 1) % content.faction_order.size()
	setup.add_seat(Lang.t("Rival"), content.faction_order[other], true)
	return setup


func start_new_game(setup: GameSetup) -> bool:
	return begin(_make_game(setup, Progress.new()))


## [method start_new_game] on another thread, while a screen shows how far it is ([signal loading_started]): to be awaited.
func begin_new_game(setup: GameSetup) -> bool:
	if busy:
		return false
	return begin(await prepare_new_game(setup))


## Makes a game on another thread (to be awaited) but does not start it yet ([method begin]); null when it cannot be made.
func prepare_new_game(setup: GameSetup) -> GameCore:
	var progress: Progress = Progress.new()
	progress.worlds = content.worlds_linked_from(setup.world_id)
	var made: Array[GameCore] = [null]
	loading = true
	loading_started.emit(progress)
	await _in_background(func() -> void: made[0] = _make_game(setup, progress))
	return made[0]


## Makes [param made] the running game; false when it is null.
func begin(made: GameCore) -> bool:
	if made != null:
		core = made
		game_started.emit()
	loading = false
	loading_ended.emit()
	return made != null


## A new game up to the first turn of a person; null when it cannot be made.
func _make_game(setup: GameSetup, progress: Progress) -> GameCore:
	var made: GameCore = GameCore.new_game(content, setup, progress)
	if made == null:
		push_error("Could not start a game: %s" % ", ".join(setup.validate(content) + content.errors))
		return null
	ConquestBot.run_ai_turns(made)
	return made


## Does [param work] on another thread, to be awaited. The scenes stand still meanwhile: nothing reads what the rules remember while they are at work.
func _in_background(work: Callable) -> void:
	var tree: SceneTree = get_tree()
	busy = true
	var was_paused: bool = tree.paused
	tree.paused = true
	# What the scenes still have to draw they draw before.
	await tree.process_frame
	await tree.process_frame
	_maker = Thread.new()
	_maker.start(work)
	while _maker.is_alive():
		await tree.process_frame
	_maker.wait_to_finish()
	_maker = null
	tree.paused = was_paused
	busy = false


## The program ends while a thread is at work.
func _exit_tree() -> void:
	if _maker != null and _maker.is_started():
		_maker.wait_to_finish()


## Submits a command from the local player; returns whether it was accepted. AI turns that follow run at once.
func submit(command: Command) -> bool:
	return not busy and _tell(_carry_out(command))


## Carries out [param command] and the AI turns that follow; the result tells what happened in all of them.
func _carry_out(command: Command) -> CommandResult:
	var result: CommandResult = core.submit(command)
	if result.ok:
		result.events.append_array(ConquestBot.run_ai_turns(core))
	return result


## What the scenes ask for first when a month is over, and the rules remember once they were asked: what the player sees, and who controls what.
func _work_ahead() -> void:
	var state: GameState = core.state
	for world: int in state.worlds.size():
		Sight.seen_mask(content, state, state.current().id, world)
		if RegionControl.on(state, world) != null:
			Population.commander_of(content, state, world, 0)


## Tells the scenes what came of a command; whether it was accepted.
func _tell(result: CommandResult) -> bool:
	if not result.ok:
		command_refused.emit(result.reason)
		return false
	telling = true
	events_happened.emit(result.events)
	telling = false
	return true


func end_turn() -> bool:
	return submit(EndTurnCommand.create(core.state.current().id))


## [method end_turn] on another thread, to be awaited: the picture goes on while the month is worked out ([signal month_began]). What comes of it is the same.
func begin_end_turn() -> bool:
	if busy:
		return false
	month_began.emit()
	var command: EndTurnCommand = EndTurnCommand.create(core.state.current().id)
	var done: Array[CommandResult] = [null]
	await _in_background(func() -> void:
		done[0] = _carry_out(command)
		_work_ahead())
	month_worked_out.emit()
	return _tell(done[0])


## Writes the game to a save slot. Returns an error message, or "" on success.
func save_game(slot: String = QUICK_SLOT) -> String:
	if core == null:
		return Lang.t("No game to save.")
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	var file: FileAccess = FileAccess.open(_slot_path(slot), FileAccess.WRITE)
	if file == null:
		return Lang.t("Could not write the save (%s).") % error_string(FileAccess.get_open_error())
	file.store_string(JSON.stringify(core.to_save_dict()))
	file.close()
	return ""


## Loads a save slot and makes it the running game. Returns an error message, or "" on success.
func load_game(slot: String = QUICK_SLOT) -> String:
	var found: Found = _read_save(slot, Progress.of_reading())
	begin(found.core)
	return found.problem


## [method load_game] on another thread, while a screen shows it: to be awaited.
func begin_loading(slot: String = QUICK_SLOT) -> String:
	if busy:
		return ""
	if not FileAccess.file_exists(_slot_path(slot)):
		return load_game(slot)
	var progress: Progress = Progress.of_reading()
	var found: Array[Found] = [Found.new()]
	loading = true
	loading_started.emit(progress)
	await _in_background(func() -> void: found[0] = _read_save(slot, progress))
	begin(found[0].core)
	return found[0].problem


## What reading a save gave: a game, or what is wrong.
class Found:
	var core: GameCore = null
	var problem: String = ""

	static func nothing(why: String) -> Found:
		var found: Found = Found.new()
		found.problem = why
		return found


func _read_save(slot: String, progress: Progress) -> Found:
	var path: String = _slot_path(slot)
	if not FileAccess.file_exists(path):
		return Found.nothing(Lang.t("No save in slot '%s'.") % slot)
	var parsed: Variant = DictRead.parse_json(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary:
		return Found.nothing(Lang.t("The save is damaged."))
	var data: Dictionary = parsed
	var problem: String = GameCore.save_problem(data, content)
	if not problem.is_empty():
		return Found.nothing(problem)
	progress.reach(Progress.BUILDING)
	var found: Found = Found.new()
	found.core = GameCore.from_save_dict(content, data)
	if found.core == null:
		found.problem = Lang.t("The save is damaged.")
	return found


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
