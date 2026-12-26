extends SceneTree
## A test world far fuller than any game of today: a map of 256 x 256, six factions, every guard ten times as strong and every roaming band three
## times there. Measures making it, months, the AI's turns, saving, loading and memory, and compares them with the last time
## ([constant BASELINE]), so that new content that makes the game slow shows at once. Run:
##   "$G" --headless --path . -s res://tools/crowded_world.gd             compares
##   "$G" --headless --path . -s res://tools/crowded_world.gd -- --save   the numbers of now become those to compare with
##
## Times are told in milliseconds, but compared in units of a small sum worked out in between ([method _yardstick]): so a busy computer does not
## look like a slow game. Exits with 1 when something is more than [constant WORSE] percent worse.

const BASELINE: String = "res://tools/crowded_baseline.json"
const SEED: int = 7
const FACTIONS: int = 6
const GUARDS: int = 10
const BANDS: int = 3
const MONTHS: int = 6
## Times differ by about 6 percent from run to run without any reason.
const WORSE: float = 15.0

var _yards: Array[float] = []


func _initialize() -> void:
	var content: ContentDB = ContentDB.load_from_dir()
	var before: int = OS.get_static_memory_usage()
	var now: Dictionary[String, float] = {}
	var units: Dictionary[String, String] = {"new game": "ms", "month's end": "ms", "AI turns": "ms", "save": "ms", "load": "ms", "memory": "MB", "save file": "MB"}
	var setup: GameSetup = GameSetup.create(SEED, content.world_order[0])
	setup.map_size = 256
	setup.regions = true
	setup.roaming = true
	for seat: int in FACTIONS:
		setup.add_seat("AI %d" % (seat + 1), content.faction_order[seat % content.faction_order.size()], true)
	_yardstick()
	var began: int = Time.get_ticks_usec()
	var core: GameCore = GameCore.new_game(content, setup)
	now["new game"] = _since(began)
	_yardstick()
	_crowd(content, core.state)
	var soldiers: int = 0
	for army: ArmyState in core.state.all_armies():
		soldiers += army.size()
	print("Crowded world: %d factions, %d armies, %d soldiers, %d sites" % [FACTIONS, core.state.armies.size(), soldiers, core.state.sites.size()])
	now["memory"] = (OS.get_static_memory_usage() - before) / 1048576.0
	var ends: Array[float] = []
	var turns: Array[float] = []
	while core.state.turn < MONTHS and not core.state.is_over():
		var turn: int = core.state.turn
		TurnResolver.step_usec.clear()
		began = Time.get_ticks_usec()
		while core.state.turn == turn and not core.state.is_over():
			ConquestBot.play_turn(core, core.state.current().id, true)
		var spent: float = _since(began)
		var end: float = 0.0
		for step: String in TurnResolver.step_usec:
			end += TurnResolver.step_usec[step] / 1000.0
		ends.append(end)
		turns.append(spent - end)
		_yardstick()
	now["month's end"] = _middle(ends)
	now["AI turns"] = _middle(turns)
	began = Time.get_ticks_usec()
	var text: String = JSON.stringify(core.to_save_dict())
	now["save"] = _since(began)
	now["save file"] = text.length() / 1048576.0
	began = Time.get_ticks_usec()
	var parsed: Dictionary = DictRead.parse_json(text)
	var again: GameCore = GameCore.from_save_dict(content, parsed)
	now["load"] = _since(began)
	_yardstick()
	if again == null or again.state.checksum() != core.state.checksum():
		print("THE SAVE DOES NOT GIVE THE SAME GAME BACK")
		quit(1)
		return
	quit(_compare(now, units))


## Ten times the guards, three times the bands.
func _crowd(content: ContentDB, state: GameState) -> void:
	for army: ArmyState in state.armies_of(GameState.NEUTRAL, true):
		var kinds: Array[ArmyState.Squad] = []
		for squad: ArmyState.Squad in army.squads():
			kinds.append(ArmyState.Squad.of(squad.def_id, 0, squad.count, 1))
		if army.band == null:
			for kind: ArmyState.Squad in kinds:
				var more: int = kind.count * (GUARDS - 1)
				army.join(content.get_unit(kind.def_id), state.new_ids(more), more)
			continue
		for _copy: int in BANDS - 1:
			var band: ArmyState = ArmyState.new()
			band.id = state.new_id()
			band.owner = GameState.NEUTRAL
			band.pos = army.pos.duplicate_pos()
			band.band = BandState.from_dict(army.band.to_dict())
			for kind: ArmyState.Squad in kinds:
				band.join(content.get_unit(kind.def_id), state.new_ids(kind.count), kind.count)
			band.rest(content)
			state.armies[band.id] = band


## Prints [param now] beside the last time; 1 when something got worse, else 0.
func _compare(now: Dictionary[String, float], units: Dictionary[String, String]) -> int:
	var yard: float = _middle(_yards)
	var in_yards: Dictionary = {}
	for what: String in now:
		in_yards[what] = snappedf(now[what] / (yard if units[what] == "ms" else 1.0), 0.01)
	if OS.get_cmdline_user_args().has("--save"):
		var file: FileAccess = FileAccess.open(BASELINE, FileAccess.WRITE)
		file.store_string(JSON.stringify(in_yards, "\t") + "\n")
		file.close()
	var last: Dictionary = DictRead.parse_json(FileAccess.get_file_as_string(BASELINE)) if FileAccess.file_exists(BASELINE) else {}
	var worse: PackedStringArray = PackedStringArray()
	for what: String in now:
		var told: String = "  %-12s %7.1f %s" % [what, now[what], units[what]]
		var was: float = DictRead.get_float(last, what)
		if was > 0.0:
			var more: float = (DictRead.get_float(in_yards, what) / was - 1.0) * 100.0
			told += "   %+4.0f %%" % more
			if more > WORSE:
				worse.append("%s (%+.0f %%)" % [what, more])
		print(told)
	print("OK: nothing is much slower or bigger than last time." if worse.is_empty() else "WORSE than last time: %s" % ", ".join(worse))
	return 0 if worse.is_empty() else 1


## Works out always the same: numbers, texts, lists and objects, as the rules do. How long it takes tells how fast the computer is just now.
func _yardstick() -> void:
	var began: int = Time.get_ticks_usec()
	var known: Dictionary[String, int] = {}
	var list: Array[Vector2i] = []
	for index: int in 60000:
		var key: String = "k%d" % (index % 500)
		known[key] = (known[key] if known.has(key) else 0) + index
		if index % 4 == 0:
			list.append(Vector2i(index % 251, index % 13))
	list.sort()
	_yards.append(_since(began))


static func _since(began: int) -> float:
	return (Time.get_ticks_usec() - began) / 1000.0


## The middle one of [param values]: a single slow one does not count.
static func _middle(values: Array[float]) -> float:
	var sorted: Array[float] = values.duplicate()
	sorted.sort()
	return sorted[sorted.size() >> 1] if not sorted.is_empty() else 0.0
