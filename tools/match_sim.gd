extends SceneTree
## Balance runs: AI against AI until someone wins or the month limit. Every pair of factions meets on every
## seed, both ways round (each faction gets the first seat once). Reports each game, then each faction's win
## rate and how games were won, so changes to data/ can be checked against numbers. Run:
##   "$GODOT" --headless --path . -s res://tools/match_sim.gd -- --seeds=10 --months=200
##   --factions=a,b    only these factions      --quiet    only the summary
##   --world-type=ID   on this kind of world (data/world_types.json); --map-size=64 on such a map (default: the worlds' base sizes)
##   --first=1         first seed (seeds first to first + seeds - 1); tools/ai_games.sh runs one seed a process
##
## Responsible for: numbers for tuning data/ (factions, units, rituals, items, events, Chaos). Changes no files.

var _world_type: String = ""
var _map_size: int = 0


func _initialize() -> void:
	var options: Dictionary[String, String] = {}
	for argument: String in OS.get_cmdline_user_args():
		var parts: PackedStringArray = argument.trim_prefix("--").split("=", true, 1)
		options[parts[0]] = parts[1] if parts.size() > 1 else ""
	var seeds: int = (options["seeds"] if options.has("seeds") else "10").to_int()
	var max_months: int = (options["months"] if options.has("months") else "200").to_int()
	var first_seed: int = (options["first"] if options.has("first") else "1").to_int()
	var quiet: bool = options.has("quiet")
	_world_type = options["world-type"] if options.has("world-type") else ""
	_map_size = options["map-size"].to_int() if options.has("map-size") else 0
	var content: ContentDB = ContentDB.load_from_dir()
	if not content.errors.is_empty():
		print("Content errors:\n  " + "\n  ".join(content.errors))
		quit(1)
		return
	var factions: PackedStringArray = options["factions"].split(",") if options.has("factions") else content.faction_order
	var played: Dictionary[String, int] = {}
	var won: Dictionary[String, int] = {}
	var kinds: Dictionary[String, int] = {}
	var totals: Dictionary[String, int] = {"games": 0, "finished": 0, "months": 0, "events": 0, "items": 0, "chaos": 0,
		"secrets": 0, "rifts": 0, "goal_months": 0}
	for first: int in factions.size():
		for second: int in range(first + 1, factions.size()):
			for game_seed: int in range(first_seed, first_seed + seeds):
				var seats: PackedStringArray = [factions[first], factions[second]]
				if game_seed % 2 == 0:
					seats.reverse()
				var line: String = _play(content, game_seed, seats, max_months, played, won, kinds, totals)
				if not quiet:
					print(line)
	print("")
	print("%d games, %d finished, average %.1f months; %.1f events and %.1f items found a game, Chaos at the end %.0f" % [
		totals["games"], totals["finished"], float(totals["months"]) / maxf(totals["finished"], 1),
		float(totals["events"]) / maxf(totals["games"], 1), float(totals["items"]) / maxf(totals["games"], 1),
		float(totals["chaos"]) / maxf(totals["games"], 1)])
	print("secrets learned %d, rifts opened %d, months counted toward a win %d (all games)" % [
		totals["secrets"], totals["rifts"], totals["goal_months"]])
	for faction_id: String in factions:
		var games: int = played[faction_id] if played.has(faction_id) else 0
		var wins: int = won[faction_id] if won.has(faction_id) else 0
		print("  %-20s won %3d of %3d  (%3.0f%%)" % [faction_id, wins, games, 100.0 * wins / maxf(games, 1)])
	print("  victories: %s" % kinds)
	quit()


func _play(content: ContentDB, game_seed: int, seats: PackedStringArray, max_months: int, played: Dictionary[String, int],
		won: Dictionary[String, int], kinds: Dictionary[String, int], totals: Dictionary[String, int]) -> String:
	var setup: GameSetup = GameSetup.create(game_seed, content.world_order[0])
	setup.world_type = _world_type
	setup.map_size = _map_size
	for faction_id: String in seats:
		setup.add_seat(faction_id, faction_id, true)
		played[faction_id] = (played[faction_id] if played.has(faction_id) else 0) + 1
	var core: GameCore = GameCore.new_game(content, setup)
	var counts: Dictionary[String, int] = {}
	while core.state.turn < max_months and not core.state.is_over():
		for event: GameEvent in ConquestBot.run_ai_turns(core):
			counts[event.type] = (counts[event.type] if counts.has(event.type) else 0) + 1
	totals["games"] += 1
	totals["events"] += counts.get(GameEvent.WORLD_EVENT, 0)
	totals["items"] += counts.get(GameEvent.ITEM_FOUND, 0)
	totals["chaos"] += core.state.chaos
	var line: String = "  %s vs %s, seed %2d: " % [seats[0], seats[1], game_seed]
	if core.state.is_over():
		var winner: String = core.state.players[core.state.winner].faction_id
		won[winner] = (won[winner] if won.has(winner) else 0) + 1
		kinds[core.state.victory] = (kinds[core.state.victory] if kinds.has(core.state.victory) else 0) + 1
		totals["finished"] += 1
		totals["months"] += core.state.turn
		line += "%s by %s in month %d" % [winner, core.state.victory, core.state.turn]
	else:
		line += "no winner after %d months" % core.state.turn
	totals["secrets"] += counts.get(GameEvent.SECRET_LEARNED, 0)
	totals["rifts"] += counts.get(GameEvent.WAY_OPENED, 0)
	totals["goal_months"] += counts.get(GameEvent.GOAL_PROGRESS, 0)
	return line + "  (battles %d, rituals %d, secrets %d, rifts %d, goal months %d/%d broken, events %d, items %d, chaos %d)" % [
		counts.get(GameEvent.BATTLE, 0), counts.get(GameEvent.RITUAL_CAST, 0), counts.get(GameEvent.SECRET_LEARNED, 0),
		counts.get(GameEvent.WAY_OPENED, 0), counts.get(GameEvent.GOAL_PROGRESS, 0), counts.get(GameEvent.GOAL_BROKEN, 0),
		counts.get(GameEvent.WORLD_EVENT, 0), counts.get(GameEvent.ITEM_FOUND, 0), core.state.chaos]
