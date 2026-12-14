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


## A tiny hand-made map from rows of letters: p plains, f forest, m mountains, ~ sea.
static func map_from_rows(rows: PackedStringArray) -> WorldMap:
	var letters: Dictionary[String, String] = {"p": "plains", "f": "forest", "m": "mountains", "~": "sea", "h": "hills", "s": "swamp"}
	var map: WorldMap = WorldMap.create("test", rows[0].length(), rows.size(), "plains")
	for y: int in rows.size():
		for x: int in rows[y].length():
			map.set_terrain(Vector2i(x, y), letters[rows[y][x]])
	return map
