extends SceneTree
## Makes new games of every type of world and most map sizes and prints a checksum and the time of each: run it before and after a change to world
## creation. A speed-up must leave every checksum as it was.
##
##   godot --headless --path . -s res://tools/world_benchmark.gd [-- <size>:<seed>[:<type>[:plain]] ...]
##
## [code]plain[/code]: without regions. Size 0 is the smallest map there is.

const WORLDS: PackedStringArray = ["64:1", "64:2:great_ocean", "64:3:inland_sea", "64:4:broken_coast", "64:5:two_lands", "64:6:highlands", "64:7::plain",
	"0:8", "0:9::plain", "128:1", "128:2:great_ocean", "128:3:highlands", "128:4:broken_coast", "128:5:two_lands", "128:6:inland_sea", "128:11",
	"128:12", "256:7", "256:3:great_ocean"]


func _initialize() -> void:
	var content: ContentDB = ContentDB.load_from_dir()
	var asked: PackedStringArray = OS.get_cmdline_user_args()
	for text: String in asked if not asked.is_empty() else WORLDS:
		var parts: PackedStringArray = text.split(":")
		var game_seed: int = parts[1].to_int() if parts.size() > 1 else 1
		var setup: GameSetup = GameSetup.create(game_seed, content.world_order[0])
		setup.map_size = parts[0].to_int()
		setup.world_type = parts[2] if parts.size() > 2 else ""
		setup.regions = parts.size() < 4 or parts[3] != "plain"
		setup.roaming = true
		setup.fog = true
		for seat: int in 2 + game_seed % 3:
			setup.add_seat("P%d" % seat, content.faction_order[seat % content.faction_order.size()], seat > 0)
		var began: int = Time.get_ticks_usec()
		var core: GameCore = GameCore.new_game(content, setup)
		var took: int = roundi((Time.get_ticks_usec() - began) / 1000.0)
		print("%-22s %s %5d ms" % [text, core.state.checksum() if core != null else "cannot be made: %s" % ", ".join(setup.validate(content)), took])
	quit()
