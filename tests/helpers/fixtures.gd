class_name TestFixtures
extends RefCounted
## Shared setup for tests: the real content, standard setups and a scripted "random player".

static var _content: ContentDB
## An arena's starting state by game seed, without its maps: making a new game generates every world, which
## is most of a test's setup time, and an arena throws the worlds away anyway.
static var _arena_states: Dictionary[int, Dictionary] = {}


## The game's real content from res://data (loaded once).
static func content() -> ContentDB:
	if _content == null:
		_content = ContentDB.load_from_dir()
	return _content


## Whether every building makes 100% whatever the ground around it ([Yields]): for tests of other rules on small maps. Turn it off
## again afterwards.
static func even_ground(even: bool) -> void:
	content().ground_least = 100 if even else 60
	content().ground_each = 0 if even else 10


## Two human seats on the first world, so tests control every turn.
static func two_humans(game_seed: int) -> GameSetup:
	var db: ContentDB = content()
	return GameSetup.create(game_seed, db.world_order[0]) \
		.add_seat("A", db.faction_order[0], false) \
		.add_seat("B", db.faction_order[1 % db.faction_order.size()], false)


static func new_core(game_seed: int) -> GameCore:
	return GameCore.new_game(content(), two_humans(game_seed))


## Plays [param months] full months: each player moves each army to a random reachable tile, then ends the
## turn. Choices come from [param chooser], not the game's own generator, so they are repeatable too.
static func play_random_months(core: GameCore, months: int, chooser: GameRng) -> void:
	for _month: int in months:
		for _seat: int in core.state.contestants():
			var player_id: int = core.state.current().id
			for army: ArmyState in core.state.armies_of(player_id):
				var reach: Pathfinder.Reach = core.reach_of(army.id)
				var options: Array[Vector3i] = []
				for place: Vector3i in reach.costs:
					if reach.can_reach(place):
						options.append(place)
				options.sort()
				if not options.is_empty():
					var place: Vector3i = options[chooser.range_int(0, options.size() - 1)]
					core.submit(MoveCommand.create(player_id, army.id, Pathfinder.pos_of(place)))
			core.submit(EndTurnCommand.create(player_id))


## Moves [param army] to [param pos] as its owner, then fights the month's battles at once, as the end of the
## month would (without the month's income, healing and growth). The result holds the events of both.
static func move_and_fight(core: GameCore, army: ArmyState, pos: WorldPos) -> CommandResult:
	var result: CommandResult = core.submit(MoveCommand.create(army.owner, army.id, pos))
	if result.ok:
		var fought: Array[GameEvent] = ConquestRules.resolve_attacks(core.content, core.state)
		fought.append_array(VictoryRules.check(core.content, core.state, fought))
		result.events.append_array(fought)
	return result


## A game on a hand-made map with no armies or sites, for setting up exact situations with
## [method add_army] and [method add_site]. Player 0 plays the first faction, player 1 the second; NPC
## factions (the Empire) are left out. Random events are off, so months only do what the test sets up.
static func arena(rows: PackedStringArray, game_seed: int = 1) -> GameCore:
	return arena_worlds([rows], game_seed)


## Like [method arena] with one hand-made map per world (world 0 first). Join them with [method add_gate].
static func arena_worlds(rows_by_world: Array[PackedStringArray], game_seed: int = 1) -> GameCore:
	var core: GameCore
	if _arena_states.has(game_seed):
		# The same state a new game would give (random numbers and ids where world generation left them).
		core = GameCore.new()
		core.content = content()
		core.setup = two_humans(game_seed)
		core.state = GameState.from_dict(_arena_states[game_seed])
	else:
		core = new_core(game_seed)
		core.state.armies.clear()
		core.state.sites.clear()
		core.state.random_events = false
		while not core.state.players.is_empty() and core.state.players.back().npc:
			core.state.players.pop_back()
		core.state.coalitions.clear()
		# A saved state needs a world: keep a one-square stand-in, replaced below.
		core.state.worlds.clear()
		core.state.worlds.append(map_from_rows(PackedStringArray(["p"])))
		_arena_states[game_seed] = core.state.to_dict()
	core.state.worlds.clear()
	for rows: PackedStringArray in rows_by_world:
		core.state.worlds.append(map_from_rows(rows))
	return core


## A pair of gates joining [param a] and [param b] (which may be on different worlds).
static func add_gate(core: GameCore, a: WorldPos, b: WorldPos) -> Array[SiteState]:
	var ends: Array[SiteState] = []
	for at: WorldPos in [a, b]:
		var site: SiteState = SiteState.create(core.state.new_id(), core.content.get_site("gate"), at.duplicate_pos())
		core.state.sites[site.id] = site
		ends.append(site)
	ends[0].link = b.duplicate_pos()
	ends[1].link = a.duplicate_pos()
	return ends


## Adds an army at [param cell] on [param world] with [param units] (unit id -> count). For a player army the
## first commander among the units leads it. Action points start full.
static func add_army(core: GameCore, owner_id: int, cell: Vector2i, units: Dictionary[String, int], world: int = 0) -> ArmyState:
	var army: ArmyState = ArmyState.new()
	army.id = core.state.new_id()
	army.owner = owner_id
	army.pos = WorldPos.at(world, cell)
	for unit_id: String in units:
		var def: UnitDef = core.content.get_unit(unit_id)
		for _i: int in units[unit_id]:
			var unit: UnitState = UnitState.create(core.state.new_id(), def)
			army.units.append(unit)
			if def.commander and army.leader_id == 0 and owner_id >= 0:
				army.leader_id = unit.id
	army.rest(core.content)
	core.state.armies[army.id] = army
	return army


static func add_site(core: GameCore, def_id: String, cell: Vector2i, owner_id: int = GameState.NOBODY, world: int = 0) -> SiteState:
	var site: SiteState = SiteState.create(core.state.new_id(), core.content.get_site(def_id), WorldPos.at(world, cell))
	site.owner = owner_id
	core.state.sites[site.id] = site
	return site


## A tiny hand-made map from rows of letters: p plains, f forest, m mountains, ~ sea, l lava.
static func map_from_rows(rows: PackedStringArray) -> WorldMap:
	var letters: Dictionary[String, String] = {"p": "plains", "f": "forest", "m": "mountains", "~": "sea", "h": "hills",
		"s": "swamp", "c": "cavern", "g": "fungal_grove", "#": "deep_rock", "l": "lava"}
	var map: WorldMap = WorldMap.create("test", rows[0].length(), rows.size(), "plains")
	for y: int in rows.size():
		for x: int in rows[y].length():
			map.set_terrain(Vector2i(x, y), letters[rows[y][x]])
	return map
