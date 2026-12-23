extends SceneTree
## How long a month takes in a crowded game: many AI players, extra armies for each, and many neutral groups on
## every world, played by the AI for some months. Times the AI's turns and the end of the month (battles, income,
## events ...) apart, with each month-end step, against a budget, so a later change that makes months slow shows
## up here before players feel it. Run:
##   "$G" --headless --path . -s res://tools/month_benchmark.gd -- --players=8 --months=6
##   --armies=6     extra armies per player      --troops=30   troops in each
##   --groups=40    neutral groups per world     --seed=1      --budget=100   (ms for a month's end)
##   --map-size=256 the map's size (default: the worlds' base sizes)     --regions   with regions and control
##   --roaming   with independents that move over the map
##
## Responsible for: timing the month only. Changes no files; the numbers depend on the machine.

func _initialize() -> void:
	var options: Dictionary[String, String] = {}
	for argument: String in OS.get_cmdline_user_args():
		var pair: PackedStringArray = argument.trim_prefix("--").split("=", true, 1)
		options[pair[0]] = pair[1] if pair.size() > 1 else ""
	var players: int = maxi(_option(options, "players", 8), 1)
	var months: int = maxi(_option(options, "months", 6), 1)
	var game_seed: int = _option(options, "seed", 1)
	var budget_ms: float = float(_option(options, "budget", 100))
	var content: ContentDB = ContentDB.load_from_dir()
	if not content.errors.is_empty():
		print("Content errors:\n  " + "\n  ".join(content.errors))
		quit(1)
		return
	var setup: GameSetup = GameSetup.create(game_seed, content.world_order[0])
	setup.map_size = _option(options, "map-size", 0)
	setup.regions = options.has("regions")
	setup.roaming = options.has("roaming")
	for seat: int in players:
		var faction_id: String = content.faction_order[seat % content.faction_order.size()]
		setup.add_seat("AI %d" % (seat + 1), faction_id, true)
	var core: GameCore = GameCore.new_game(content, setup)
	var rng: GameRng = GameRng.from_seed(game_seed + 7919)
	_crowd(core, rng, _option(options, "armies", 6), _option(options, "troops", 30), _option(options, "groups", 40))
	print("Month benchmark: %d players, %d worlds, %d armies, %d units (seed %d)" % [players, core.state.worlds.size(),
		core.state.armies.size(), _unit_count(core.state), game_seed])
	var ai_times: Array[float] = []
	var end_times: Array[float] = []
	var step_totals: Dictionary[String, int] = {}
	for month: int in months:
		if core.state.is_over():
			break
		var turn: int = core.state.turn
		var ai_usec: int = 0
		var end_usec: int = 0
		var battles: int = 0
		while core.state.turn == turn and not core.state.is_over():
			var start: int = Time.get_ticks_usec()
			var events: Array[GameEvent] = ConquestBot.play_turn(core, core.state.current().id, true)
			var spent: int = Time.get_ticks_usec() - start
			if core.state.turn != turn:
				var resolving: int = 0
				for step: String in TurnResolver.step_usec:
					resolving += TurnResolver.step_usec[step]
					step_totals[step] = (step_totals[step] if step_totals.has(step) else 0) + TurnResolver.step_usec[step]
				end_usec += resolving
				spent -= resolving
			ai_usec += spent
			for event: GameEvent in events:
				if event.type == GameEvent.BATTLE:
					battles += 1
		ai_times.append(ai_usec / 1000.0)
		end_times.append(end_usec / 1000.0)
		print("  month %d: AI turns %.0f ms, month end %.1f ms, %d battles, %d armies" % [month + 1, ai_usec / 1000.0,
			end_usec / 1000.0, battles, core.state.armies.size()])
	if end_times.is_empty():
		print("The game ended before a month could be measured.")
		quit(1)
		return
	print("")
	print("AI turns:  average %.0f ms, slowest %.0f ms" % [_average(ai_times), ai_times.max()])
	print("Month end: average %.1f ms, slowest %.1f ms" % [_average(end_times), end_times.max()])
	var parts: PackedStringArray = PackedStringArray()
	for step: String in step_totals:
		parts.append("%s %.1f" % [step, step_totals[step] / 1000.0 / end_times.size()])
	print("  each step, average ms: " + ", ".join(parts))
	var slowest: float = end_times.max()
	if slowest <= budget_ms:
		print("OK: the slowest month end (%.1f ms) is within the budget of %.0f ms." % [slowest, budget_ms])
		quit(0)
	else:
		print("OVER BUDGET: the slowest month end took %.1f ms (budget %.0f ms)." % [slowest, budget_ms])
		quit(1)


## Extra armies for every player near its first army, and neutral groups on open ground on every world.
func _crowd(core: GameCore, rng: GameRng, armies: int, troops: int, groups: int) -> void:
	var content: ContentDB = core.content
	var state: GameState = core.state
	for player: PlayerState in state.players:
		var faction: FactionDef = content.get_faction(player.faction_id)
		var own: Array[ArmyState] = state.armies_of(player.id)
		if own.is_empty() or faction == null:
			continue
		var home: WorldPos = own[0].pos
		var leader_id: String = "captain" if content.get_unit("captain") != null else faction.commander
		var soldiers: PackedStringArray = PackedStringArray()
		for unit_id: String in faction.recruits:
			var def: UnitDef = content.get_unit(unit_id)
			if def != null and not def.commander:
				soldiers.append(unit_id)
		for _army: int in armies:
			var cell: Vector2i = _open_cell(content, state, rng, home.world, home.cell, 8)
			if cell.x < 0:
				continue
			var army: ArmyState = ArmyState.new()
			army.id = state.new_id()
			army.owner = player.id
			army.pos = WorldPos.at(home.world, cell)
			var leader: UnitState = UnitState.create(state.new_id(), content.get_unit(leader_id))
			army.units.append(leader)
			army.leader_id = leader.id
			for _troop: int in troops:
				if soldiers.is_empty():
					break
				army.units.append(UnitState.create(state.new_id(), content.get_unit(soldiers[rng.range_int(0, soldiers.size() - 1)])))
			army.rest(content)
			state.armies[army.id] = army
	var group_ids: PackedStringArray = PackedStringArray(content.groups.keys())
	if group_ids.is_empty():
		return
	for world: int in state.worlds.size():
		var map: WorldMap = state.worlds[world]
		for _group: int in groups:
			var cell: Vector2i = _open_cell(content, state, rng, world, Vector2i(map.width >> 1, map.height >> 1), maxi(map.width, map.height))
			if cell.x >= 0:
				Independents.spawn_group(content, state, group_ids[rng.range_int(0, group_ids.size() - 1)], WorldPos.at(world, cell))


## A passable tile without a site or an army within [param radius] of [param around]; (-1, -1) if none is found.
func _open_cell(content: ContentDB, state: GameState, rng: GameRng, world: int, around: Vector2i, radius: int) -> Vector2i:
	var map: WorldMap = state.worlds[world]
	for _try: int in 60:
		var cell: Vector2i = around + Vector2i(rng.range_int(-radius, radius), rng.range_int(-radius, radius))
		if not map.in_bounds(cell):
			continue
		var terrain: TerrainDef = content.get_terrain(map.terrain_at(cell))
		var pos: WorldPos = WorldPos.at(world, cell)
		if terrain != null and terrain.passable and state.site_at(pos) == null and state.armies_at(pos).is_empty():
			return cell
	return Vector2i(-1, -1)


func _unit_count(state: GameState) -> int:
	var total: int = 0
	for army: ArmyState in state.armies.values():
		total += army.units.size()
	return total


func _average(values: Array[float]) -> float:
	var total: float = 0.0
	for value: float in values:
		total += value
	return total / maxf(values.size(), 1)


func _option(options: Dictionary[String, String], key: String, fallback: int) -> int:
	return options[key].to_int() if options.has(key) else fallback
