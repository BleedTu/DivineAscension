extends SceneTree
## Balance check: the conquest bot plays alone on several maps and reports how long it takes to tame every
## world it can reach without a ritual (clear every neutral guard and lair, gate guards included), and when
## each world was tamed. Run headless:
##   "$GODOT" --headless --path . -s res://tools/tame_sim.gd -- --seeds=10 --months=120 --faction=dawn_covenant
##   --events             with random events on (off by default: they keep bringing the wild back)
##
## Responsible for: numbers for tuning data/ (unit stats, guards, lairs, income, world rules). Changes no files.

func _initialize() -> void:
	var options: Dictionary[String, String] = {}
	for argument: String in OS.get_cmdline_user_args():
		var parts: PackedStringArray = argument.trim_prefix("--").split("=", true, 1)
		options[parts[0]] = parts[1] if parts.size() > 1 else ""
	var seeds: int = (options["seeds"] if options.has("seeds") else "10").to_int()
	var max_months: int = (options["months"] if options.has("months") else "120").to_int()
	var content: ContentDB = ContentDB.load_from_dir()
	var factions: PackedStringArray = PackedStringArray([options["faction"]]) if options.has("faction") else content.faction_order
	for faction_id: String in factions:
		var tamed: int = 0
		var total_months: int = 0
		var lines: PackedStringArray = PackedStringArray()
		for game_seed: int in range(1, seeds + 1):
			var setup: GameSetup = GameSetup.create(game_seed, content.world_order[0]).add_seat("Bot", faction_id, true)
			setup.random_events = options.has("events")
			var core: GameCore = GameCore.new_game(content, setup)
			var worlds: Array[int] = []
			for world_id: String in content.worlds_linked_from(setup.world_id, false):
				worlds.append(core.state.world_index_of(world_id))
			var start_wild: int = _wild(content, core, worlds)
			var tamed_at: PackedStringArray = PackedStringArray()
			var crossings: int = 0
			while core.state.turn < max_months and not core.state.is_over() and _wild(content, core, worlds) > 0:
				for event: GameEvent in ConquestBot.play_turn(core, 0):
					if event.type == GameEvent.WORLD_TAMED:
						tamed_at.append("world %d at %d" % [DictRead.get_int(event.data, "world") + 1, core.state.turn])
					elif event.type == GameEvent.GATE_CROSSED:
						crossings += 1
			var left: int = _wild(content, core, worlds)
			if left == 0:
				tamed += 1
				total_months += core.state.turn
			var per_world: PackedStringArray = PackedStringArray()
			for world: int in worlds:
				per_world.append(str(ConquestRules.wild_left(content, core.state, world)))
			lines.append("  seed %2d: %s  (wild %d -> %s, %s, %d gate crossings, armies %d, gold %d)" % [game_seed,
				"tamed in %d months" % core.state.turn if left == 0 else "NOT tamed", start_wild, "/".join(per_world),
				", ".join(tamed_at), crossings, core.state.armies_of(0).size(), core.state.players[0].resources.get("gold", 0)])
			if options.has("verbose") and left > 0:
				for army: ArmyState in core.state.armies_of(0):
					lines.append("      own army %d at %s: %d units, power %.0f, ap %d" % [army.id, army.pos, army.units.size(), ConquestBot.army_power(content, army), army.ap])
				for army_id: int in core.state.army_ids_sorted():
					var wild: ArmyState = core.state.armies[army_id]
					if wild.owner == GameState.NEUTRAL:
						var site: SiteState = core.state.site_at(wild.pos)
						lines.append("      wild at %s (%s): %d units, power %.0f" % [wild.pos, site.def_id if site != null else "-", wild.units.size(), ConquestBot.army_power(content, wild)])
		print("%s: tamed every world on %d of %d maps, average %.1f months" % [faction_id, tamed, seeds, float(total_months) / maxf(tamed, 1)])
		print("\n".join(lines))
	quit()


func _wild(content: ContentDB, core: GameCore, worlds: Array[int]) -> int:
	var total: int = 0
	for world: int in worlds:
		total += ConquestRules.wild_left(content, core.state, world)
	return total
