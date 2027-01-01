class_name GameCore
extends RefCounted
## The rules engine of one game: its content, state, setup and the log of every accepted command.
##
## Responsible for: starting games, accepting or refusing commands, and saving, loading and replaying games.
## The presentation (game/) and the AI (ai/) talk to the game only through this class.
## Must never: draw, play sounds, read input or touch the scene tree. Nothing in core/ may refer to game/.

var content: ContentDB
var setup: GameSetup
var state: GameState
## Every accepted command in order. Setup + log rebuild the game exactly (see [method replay]).
var command_log: Array[Command] = []


## Starts a new game. Returns null when the setup does not fit the content (see [method GameSetup.validate]).
## Tells [param progress] how far it is.
static func new_game(game_content: ContentDB, game_setup: GameSetup, progress: Progress = Progress.new()) -> GameCore:
	if not game_content.errors.is_empty() or not game_setup.validate(game_content).is_empty():
		return null
	var core: GameCore = GameCore.new()
	core.content = game_content
	core.setup = game_setup
	core.state = _initial_state(game_content, game_setup, progress)
	return core


## Makes the starting world and every world joined to it by gates (see [method ContentDB.worlds_linked_from]),
## the gates between them, the players on the starting world, and every world's sites with their guards.
static func _initial_state(game_content: ContentDB, game_setup: GameSetup, progress: Progress) -> GameState:
	var initial: GameState = GameState.new()
	initial.rng = GameRng.from_seed(game_setup.game_seed)
	initial.chaos = game_content.chaos_start
	initial.random_events = game_setup.random_events
	initial.fog = game_setup.fog
	initial.regions = game_setup.regions
	initial.roaming = game_setup.roaming
	var world_ids: PackedStringArray = game_content.worlds_linked_from(game_setup.world_id)
	var results: Array[WorldGenerator.Result] = _make_worlds(game_content, game_setup, initial, world_ids, progress)
	progress.reach(Progress.GATES)
	var world_def: WorldDef = game_content.get_world(game_setup.world_id)
	var generated: WorldGenerator.Result = results[0]
	for seat_index: int in game_setup.seats.size():
		var seat: GameSetup.Seat = game_setup.seats[seat_index]
		var faction: FactionDef = game_content.get_faction(seat.faction_id)
		var player: PlayerState = PlayerState.new()
		player.id = seat_index
		player.name = seat.name
		player.faction_id = faction.id
		player.is_ai = seat.is_ai
		player.resources = Economy.starting_stock(game_content, faction)
		initial.players.append(player)
		var start: WorldPos = WorldPos.at(0, generated.starts[mini(seat_index, generated.starts.size() - 1)])
		var start_site: String = faction.start_site if not faction.start_site.is_empty() else world_def.start_site
		if not start_site.is_empty() and game_content.get_site(start_site).coast:
			start = _at_the_coast(game_content, initial, start, generated)
		if not start_site.is_empty():
			var citadel: SiteState = SiteState.create(initial.new_id(), game_content.get_site(start_site), start)
			citadel.owner = player.id
			initial.sites[citadel.id] = citadel
			player.home_site = citadel.id
		var army: ArmyState = ArmyState.new()
		army.id = initial.new_id()
		army.owner = player.id
		army.pos = start
		var leader: UnitState = UnitState.create(initial.new_id(), game_content.get_unit(faction.commander))
		army.units.append(leader)
		army.leader_id = leader.id
		for unit_id: String in faction.start_units:
			for _i: int in faction.start_units[unit_id]:
				army.units.append(UnitState.create(initial.new_id(), game_content.get_unit(unit_id)))
		army.rest(game_content)
		initial.armies[army.id] = army
		if not faction.start_guard.is_empty():
			NpcFactions.raise(game_content, initial, player.id, start, faction.start_guard)
	for world_index: int in results.size():
		if initial.worlds[world_index].above >= 0:
			continue
		for placement: WorldGenerator.Placement in results[world_index].placements:
			var def: SiteDef = game_content.get_site(placement.site)
			if def.buried:
				initial.buried[Vector3i(placement.cell.x, placement.cell.y, world_index)] = placement.site
				continue
			var site: SiteState = SiteState.create(initial.new_id(), def, WorldPos.at(world_index, placement.cell))
			initial.sites[site.id] = site
			if not def.guard.is_empty() and (def.guard_chance >= 100 or initial.rng.range_int(1, 100) <= def.guard_chance):
				Independents.spawn_group(game_content, initial, def.guard, site.pos)
	_make_gates(game_content, initial, world_ids, results)
	NpcFactions.add_seats(game_content, initial, world_ids)
	NpcFactions.take_posts(game_content, initial)
	TownNames.fill(game_content, initial)
	Mercenaries.roll_offers(game_content, initial)
	Relations.start(game_content, initial)
	Coalitions.start(game_content, initial)
	progress.reach(Progress.REGIONS)
	if initial.regions:
		RegionControl.start(game_content, initial, false)
		Population.start(game_content, initial)
		Classes.start(game_content, initial)
		Builders.start(game_content, initial)
	Cult.start(game_content, initial)
	progress.reach(Progress.SEABED)
	# Sites beneath the sea come last, so the ids of all others are the same with them as without.
	for world_index: int in results.size():
		if initial.worlds[world_index].above >= 0:
			for placement: WorldGenerator.Placement in results[world_index].placements:
				if game_content.get_site(placement.site).buried:
					initial.buried[Vector3i(placement.cell.x, placement.cell.y, world_index)] = placement.site
					continue
				var sunken: SiteState = SiteState.create(initial.new_id(), game_content.get_site(placement.site), WorldPos.at(world_index, placement.cell))
				initial.sites[sunken.id] = sunken
				var kind: SiteDef = game_content.get_site(placement.site)
				if not kind.guard.is_empty() and (kind.guard_chance >= 100 or initial.rng.range_int(1, 100) <= kind.guard_chance):
					Independents.spawn_group(game_content, initial, kind.guard, sunken.pos)
			NpcFactions.take_posts(game_content, initial)
			if initial.regions:
				RegionControl.start(game_content, initial)
				# Now that something lies beneath the ocean, strength reaches out over it and through the water.
				for player: PlayerState in initial.players:
					RegionControl.settle(game_content, initial, player.id)
				Population.start(game_content, initial)
				Classes.start(game_content, initial)
			Relics.hide(game_content, initial)
			Swarm.start(game_content, initial, world_index)
			Hive.start(game_content, initial, world_index)
			Horde.start(game_content, initial, world_index)
	Cult.start_below(game_content, initial)
	if initial.roaming:
		for world_index: int in initial.worlds.size():
			if initial.worlds[world_index].above >= 0:
				SeaLife.populate(game_content, initial, world_index)
				Abyss.start(game_content, initial, world_index)
		for world_index: int in initial.worlds.size():
			if initial.worlds[world_index].above >= 0:
				Leviathan.start(game_content, initial, world_index)
	Merchants.start(game_content, initial)
	Pirates.start(game_content, initial)
	Sight.explore_all(game_content, initial)
	return initial


## The place nearest to [param start] on its land, beside the open sea, with nothing on it: where those begin whose home is a dock. A lake will do only
## where that land has no such coast. [param start] itself when there is no water at all.
static func _at_the_coast(game_content: ContentDB, initial: GameState, start: WorldPos, generated: WorldGenerator.Result) -> WorldPos:
	var map: WorldMap = initial.worlds[start.world]
	var taken: Dictionary[Vector2i, bool] = {}
	for placement: WorldGenerator.Placement in generated.placements:
		taken[placement.cell] = true
	for other: Vector2i in generated.starts:
		taken[other] = other != start.cell
	var walks: Dictionary[String, int] = {}
	for terrain_id: String in game_content.terrain_order:
		walks[terrain_id] = 1 if game_content.get_terrain(terrain_id).passable else -1
	# The open sea is the water at the border of the map ([Landmass] numbers each water by itself).
	var waters: PackedInt32Array = Landmass.of(game_content, map, Merchants._open(game_content, true))
	var ocean: int = waters[0]
	# How much sea there must be around, and whether it must be the open one.
	for wanted: Vector2i in [Vector2i(30, 1), Vector2i(8, 1), Vector2i(30, 0), Vector2i(8, 0)] as Array[Vector2i]:
		if wanted.y == 1 and ocean == 0:
			continue
		var least: int = wanted.x
		for ring: int in maxi(map.width, map.height):
			for dy: int in range(-ring, ring + 1):
				for dx: int in range(-ring, ring + 1) if absi(dy) == ring else [-ring, ring]:
					var at: WorldPos = WorldPos.at(start.world, start.cell + Vector2i(dx, dy))
					if not map.in_bounds(at.cell) or (taken.has(at.cell) and taken[at.cell]) or Ships.wet_sides(game_content, initial, at) == 0 \
							or not Landmass.joined(game_content, map, walks, start.cell, at.cell):
						continue
					if wanted.y == 1 and not Pathfinder.STRAIGHT.any(func(step: Vector2i) -> bool:
							var beside: Vector2i = at.cell + step
							return map.in_bounds(beside) and waters[beside.y * map.width + beside.x] == ocean):
						continue
					# No pond: so many of the tiles around are sea.
					var sea: int = 0
					for y: int in range(-4, 5):
						for x: int in range(-4, 5):
							sea += 1 if Ships.on_water(game_content, initial, WorldPos.at(at.world, at.cell + Vector2i(x, y))) else 0
					if sea >= least:
						return at
	return start


## The lands of all worlds [param world_ids], in their order.
static func _make_worlds(game_content: ContentDB, game_setup: GameSetup, initial: GameState, world_ids: PackedStringArray,
		progress: Progress) -> Array[WorldGenerator.Result]:
	var results: Array[WorldGenerator.Result] = []
	results.resize(world_ids.size())
	var above: PackedInt32Array = PackedInt32Array()
	for world_id: String in world_ids:
		var def: WorldDef = game_content.get_world(world_id)
		above.append(world_ids.find(def.subworld_of) if def.sea != null else -1)
	# A world beneath the sea has random numbers of its own, so the others are the same with it as without: and so it can be made on another core
	# while they are, as soon as the world above it is there.
	var tasks: PackedInt64Array = PackedInt64Array()
	for world_index: int in world_ids.size():
		if above[world_index] >= 0:
			continue
		progress.reach(Progress.WORLD, world_index)
		results[world_index] = WorldGenerator.generate(game_content, game_content.get_world(world_ids[world_index]), initial.rng,
			game_setup.seats.size() if world_index == 0 else 0, game_setup.map_size, game_setup.regions, null,
			game_content.get_world_type(game_setup.world_type) if world_index == 0 else null)
		for beneath: int in world_ids.size():
			if above[beneath] == world_index:
				var dice: GameRng = initial.rng.derived(["sea", world_ids[beneath]])
				tasks.append(WorkerThreadPool.add_task(func() -> void:
					results[beneath] = WorldGenerator.generate(game_content, game_content.get_world(world_ids[beneath]), dice, 0, game_setup.map_size,
						game_setup.regions, results[world_index].map), true, "sea"))
	for task: int in tasks:
		WorkerThreadPool.wait_for_task_completion(task)
	for world_index: int in world_ids.size():
		results[world_index].map.above = above[world_index]
		initial.worlds.append(results[world_index].map)
	return results


## Places each gate link's pairs between the worlds of this game, each end guarded as its link says.
static func _make_gates(game_content: ContentDB, initial: GameState, world_ids: PackedStringArray,
		results: Array[WorldGenerator.Result]) -> void:
	for link: GateLinkDef in game_content.gate_links:
		var ends: Array[int] = [world_ids.find(link.worlds[0]), world_ids.find(link.worlds[1])]
		if ends.has(-1):
			continue
		var site_def: SiteDef = game_content.get_site(link.site)
		var lower_def: WorldDef = game_content.get_world(world_ids[ends[0]])
		var upper_def: WorldDef = game_content.get_world(world_ids[ends[1]])
		var pools: Dictionary[PackedStringArray, Array] = {}
		for _pair: int in WorldDef.scaled(link.count, link.scale, results[ends[0]].ratio):
			var cells: Array[Vector2i] = []
			if link.stacked:
				var cell: Vector2i = WorldGenerator.place_stacked_gate(results[ends[0]], lower_def, results[ends[1]], upper_def,
					link, initial.rng, pools)
				if cell != WorldGenerator.NONE:
					WorldGenerator.raise_ground(results[ends[1]], upper_def, cell, initial.rng)
				cells = [cell, cell]
			else:
				for world_index: int in ends:
					cells.append(WorldGenerator.place_gate(results[world_index], game_content.get_world(world_ids[world_index]),
						link.spacing, link.min_start_distance, initial.rng))
			if cells.has(WorldGenerator.NONE):
				break
			var a: SiteState = SiteState.create(initial.new_id(), site_def, WorldPos.at(ends[0], cells[0]))
			var b: SiteState = SiteState.create(initial.new_id(), site_def, WorldPos.at(ends[1], cells[1]))
			a.link = b.pos.duplicate_pos()
			b.link = a.pos.duplicate_pos()
			for site: SiteState in [a, b]:
				initial.sites[site.id] = site
				var guard: String = link.guard_on(world_ids[site.pos.world])
				if not guard.is_empty():
					Independents.spawn_group(game_content, initial, guard, site.pos)


## Checks [param command] against the rules and, when allowed, applies it and logs it.
func submit(command: Command) -> CommandResult:
	if command == null:
		return CommandResult.refused(Lang.t("No command."))
	if state.is_over():
		return CommandResult.refused(Lang.t("The game is over."))
	if command.player != state.current().id:
		return CommandResult.refused(Lang.t("It is not your turn."))
	var check: CommandResult = command.validate(content, state)
	if not check.ok:
		return check
	var events: Array[GameEvent] = command.apply(content, state)
	events.append_array(Leviathan.noticed(state))
	events.append_array(VictoryRules.check(content, state, events))
	# Only the month's end changes what the others see for the better.
	if command is EndTurnCommand:
		Sight.explore_all(content, state, events)
	else:
		Sight.explore(content, state, command.player, events)
	command_log.append(command)
	return CommandResult.accepted(events)


## Where [param army_id] can move this month; null when there is no such army. For the UI and the AI.
func reach_of(army_id: int) -> Pathfinder.Reach:
	var army: ArmyState = state.get_army(army_id)
	if army == null:
		return null
	return MovementRules.reach_of(content, state, army)


## Everything needed to continue this game later, as JSON-ready data.
func to_save_dict() -> Dictionary:
	var log_list: Array[Dictionary] = []
	for command: Command in command_log:
		log_list.append(command.to_dict())
	var save: Dictionary = {"version": SaveUpgrades.CURRENT, "setup": setup.to_dict(), "state": state.to_dict(), "commands": log_list}
	if not content.mods.is_empty():
		var mod_list: Array[Dictionary] = []
		for mod: ModList.Mod in content.mods:
			mod_list.append(mod.to_dict())
		save["mods"] = mod_list
	return save


## Why [param data] cannot be continued before even reading it ("" when it may be): a save from a newer version
## of the game, no save at all, or one made with a mod [param game_content] was not loaded with.
static func save_problem(data: Dictionary, game_content: ContentDB = null) -> String:
	if SaveUpgrades.version_of(data) > SaveUpgrades.CURRENT:
		return Lang.t("This save was made by a newer version of the game.")
	if not SaveUpgrades.can_upgrade(data):
		return Lang.t("This is not a save of this game.")
	var missing: PackedStringArray = missing_mods(data, game_content)
	if not missing.is_empty():
		return Lang.t("This save needs mods that are not installed: %s.") % ", ".join(missing)
	return ""


## The mods [param data] (a save) was made with that [param game_content] was not loaded with.
static func missing_mods(data: Dictionary, game_content: ContentDB) -> PackedStringArray:
	var missing: PackedStringArray = PackedStringArray()
	if game_content == null:
		return missing
	for entry: Dictionary in DictRead.get_dict_array(data, "mods"):
		var id: String = DictRead.get_string(entry, "id")
		var found: bool = false
		for mod: ModList.Mod in game_content.mods:
			found = found or mod.id == id
		if not found:
			missing.append(id)
	return missing


## Continues a saved game, bringing a save from an older version up to date first ([SaveUpgrades]). Returns
## null when the save is damaged, from a newer version ([method save_problem]) or no save at all.
static func from_save_dict(game_content: ContentDB, saved: Dictionary) -> GameCore:
	if not save_problem(saved, game_content).is_empty():
		return null
	var data: Dictionary = SaveUpgrades.upgrade(saved)
	var game_state: GameState = GameState.from_dict(DictRead.get_dict(data, "state"))
	if game_state == null:
		return null
	var core: GameCore = GameCore.new()
	core.content = game_content
	core.setup = GameSetup.from_dict(DictRead.get_dict(data, "setup"))
	core.state = game_state
	for entry: Dictionary in DictRead.get_dict_array(data, "commands"):
		var command: Command = CommandCodec.from_dict(entry)
		if command == null:
			return null
		core.command_log.append(command)
	# A save from before commanders could leave an army again may have some stuck among leaderless troops.
	for army: ArmyState in core.state.owned_armies():
		Leadership.take_lead(game_content, army)
	TownNames.fill(game_content, core.state)
	if core.state.regions:
		# A save from before control was by tile, or before regions had people, has none yet.
		RegionControl.start(game_content, core.state)
		Population.start(game_content, core.state)
		Classes.start(game_content, core.state)
	return core


## Rebuilds a game from its setup by submitting [param commands] in order. Returns null when any command is
## refused, which means the commands do not belong to this setup (or the rules changed since they were made).
static func replay(game_content: ContentDB, game_setup: GameSetup, commands: Array[Command]) -> GameCore:
	var core: GameCore = new_game(game_content, game_setup)
	if core == null:
		return null
	for command: Command in commands:
		if not core.submit(command).ok:
			return null
	return core
