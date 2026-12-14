class_name TestFixtures
extends RefCounted
## Shared setup for tests: the real content, standard setups and a scripted "random player".

static var _content: ContentDB


## The game's real content from res://data (loaded once).
static func content() -> ContentDB:
	if _content == null:
		_content = ContentDB.load_from_dir()
	return _content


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
		for _seat: int in core.state.players.size():
			var player_id: int = core.state.current().id
			for army: ArmyState in core.state.armies_of(player_id):
				var reach: Pathfinder.Reach = core.reach_of(army.id)
				var options: Array[Vector2i] = []
				for cell: Vector2i in reach.costs:
					if reach.can_reach(cell):
						options.append(cell)
				options.sort()
				if not options.is_empty():
					var cell: Vector2i = options[chooser.range_int(0, options.size() - 1)]
					core.submit(MoveCommand.create(player_id, army.id, WorldPos.at(army.pos.world, cell)))
			core.submit(EndTurnCommand.create(player_id))


## A game on a hand-made map with no armies or sites, for setting up exact situations with
## [method add_army] and [method add_site]. Player 0 plays the first faction, player 1 the second.
static func arena(rows: PackedStringArray, game_seed: int = 1) -> GameCore:
	var core: GameCore = new_core(game_seed)
	core.state.worlds[0] = map_from_rows(rows)
	core.state.armies.clear()
	core.state.sites.clear()
	return core


## Adds an army at [param cell] on world 0 with [param units] (unit id -> count). For a player army the
## first commander among the units leads it. Action points start full.
static func add_army(core: GameCore, owner_id: int, cell: Vector2i, units: Dictionary[String, int]) -> ArmyState:
	var army: ArmyState = ArmyState.new()
	army.id = core.state.new_id()
	army.owner = owner_id
	army.pos = WorldPos.at(0, cell)
	for unit_id: String in units:
		var def: UnitDef = core.content.get_unit(unit_id)
		for _i: int in units[unit_id]:
			var unit: UnitState = UnitState.create(core.state.new_id(), def)
			army.units.append(unit)
			if def.commander and army.leader_id == 0 and owner_id >= 0:
				army.leader_id = unit.id
	army.ap = army.max_ap(core.content)
	core.state.armies[army.id] = army
	return army


static func add_site(core: GameCore, def_id: String, cell: Vector2i, owner_id: int = GameState.NOBODY) -> SiteState:
	var site: SiteState = SiteState.create(core.state.new_id(), core.content.get_site(def_id), WorldPos.at(0, cell))
	site.owner = owner_id
	core.state.sites[site.id] = site
	return site


## A tiny hand-made map from rows of letters: p plains, f forest, m mountains, ~ sea.
static func map_from_rows(rows: PackedStringArray) -> WorldMap:
	var letters: Dictionary[String, String] = {"p": "plains", "f": "forest", "m": "mountains", "~": "sea", "h": "hills", "s": "swamp"}
	var map: WorldMap = WorldMap.create("test", rows[0].length(), rows.size(), "plains")
	for y: int in rows.size():
		for x: int in rows[y].length():
			map.set_terrain(Vector2i(x, y), letters[rows[y][x]])
	return map
