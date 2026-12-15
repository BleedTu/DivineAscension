extends SceneTree
## Balance check for whole games: two AI players (one per faction, seats swapped every other seed) play until
## someone wins or the month limit. Reports who won, how and when, and how often rites began and broke. Run:
##   "$GODOT" --headless --path . -s res://tools/match_sim.gd -- --seeds=10 --months=200
##
## Responsible for: numbers for tuning data/ (rituals, Divinity, shrines, units). Changes no files.

func _initialize() -> void:
	var options: Dictionary[String, String] = {}
	for argument: String in OS.get_cmdline_user_args():
		var parts: PackedStringArray = argument.trim_prefix("--").split("=", true, 1)
		options[parts[0]] = parts[1] if parts.size() > 1 else ""
	var seeds: int = (options["seeds"] if options.has("seeds") else "10").to_int()
	var max_months: int = (options["months"] if options.has("months") else "200").to_int()
	var content: ContentDB = ContentDB.load_from_dir()
	var wins: Dictionary[String, int] = {}
	var total_months: int = 0
	var finished: int = 0
	for game_seed: int in range(1, seeds + 1):
		var factions: PackedStringArray = content.faction_order.duplicate()
		if game_seed % 2 == 0:
			factions.reverse()
		var setup: GameSetup = GameSetup.create(game_seed, content.world_order[0])
		for faction_id: String in factions:
			setup.add_seat(faction_id, faction_id, true)
		var core: GameCore = GameCore.new_game(content, setup)
		var counts: Dictionary[String, int] = {}
		while core.state.turn < max_months and not core.state.is_over():
			for event: GameEvent in ConquestBot.run_ai_turns(core):
				counts[event.type] = (counts[event.type] if counts.has(event.type) else 0) + 1
		var line: String = "  seed %2d: " % game_seed
		if core.state.is_over():
			var winner: String = core.state.players[core.state.winner].faction_id
			var key: String = "%s by %s" % [winner, core.state.victory]
			wins[key] = (wins[key] if wins.has(key) else 0) + 1
			finished += 1
			total_months += core.state.turn
			line += "%s wins by %s in month %d" % [winner, core.state.victory, core.state.turn]
		else:
			line += "no winner after %d months" % core.state.turn
		var sites: PackedStringArray = PackedStringArray()
		for player: PlayerState in core.state.players:
			sites.append("%s %d sites/%d armies/%d holy/%d div" % [player.faction_id, core.state.sites_of(player.id).size(),
				core.state.armies_of(player.id).size(), VictoryRules.holy_sites_of(content, core.state, player.id),
				player.resources.get("divinity", 0)])
		line += "  (rituals %d, rites begun %d, broken %d, battles %d; %s)" % [counts.get(GameEvent.RITUAL_CAST, 0),
			counts.get(GameEvent.ASCENSION_BEGUN, 0), counts.get(GameEvent.ASCENSION_BROKEN, 0), counts.get(GameEvent.BATTLE, 0),
			", ".join(sites)]
		print(line)
	print("finished %d of %d, average %.1f months: %s" % [finished, seeds, float(total_months) / maxf(finished, 1), wins])
	quit()
