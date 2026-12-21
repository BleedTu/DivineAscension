class_name GameState
extends RefCounted
## Everything that changes during a game: the worlds, players, armies, sites, the calendar and the random generator.
##
## Responsible for: holding the game's facts and turning them into a dictionary and back. Saving is
## [method to_dict]; loading is [method from_dict]; [method checksum] tells whether two states are identical.
## Must never: contain rules (those live in core/rules and core/commands) or anything visual.

## Marks a dict as a game state. Changes to the saved layout no longer change it: they are steps in
## [SaveUpgrades], so older saves are brought up to date instead of refused.
const FORMAT: int = 2
## Owner id of independent (neutral) armies.
const NEUTRAL: int = -1
## Owner id of a site nobody holds.
const NOBODY: int = -2

## Months played; 0 is the first month.
var turn: int = 0
## Index into [member players] of the player whose turn it is.
var current_player: int = 0
var players: Array[PlayerState] = []
var worlds: Array[WorldMap] = []
## Armies by id. Iterate [method army_ids_sorted] when order matters, so every run sees the same order.
var armies: Dictionary[int, ArmyState] = {}
## Sites by id. Iterate [method site_ids_sorted] when order matters.
var sites: Dictionary[int, SiteState] = {}
var rng: GameRng = GameRng.new()
## Next free id for armies and units.
var next_id: int = 1
## The player who won, or -1 while the game goes on.
var winner: int = -1
## How they won: "conquest", or the id of the way to win in data/victory.json; "" while the game goes on.
var victory: String = ""
## The Chaos level: how far the world has come apart since the Creator vanished (see [WorldEvents]).
var chaos: int = 0
## Whether random events happen (from [member GameSetup.random_events]).
var random_events: bool = true
## Unique items (data/items.json) already found this game; they never appear again.
var uniques_found: PackedStringArray = PackedStringArray()
## Cheats used from the debug panel ([DebugCommand]); 0 in a fair game.
var cheats: int = 0
## Relations between players ([Relations]): the standing of each pair ("a:b", lower id first), the pairs locked
## as irredeemable, and the month of each pair's last hostile act.
var relations: Dictionary[String, int] = {}
var locked_relations: Dictionary[String, bool] = {}
## The coalitions of subjects ([Coalitions]).
var coalitions: Array[CoalitionState] = []
var relation_acts: Dictionary[String, int] = {}


func is_over() -> bool:
	return winner >= 0


## Players still in the game, in seat order (NPC factions do not play to win and are not counted).
func players_alive() -> Array[PlayerState]:
	var alive: Array[PlayerState] = []
	for player: PlayerState in players:
		if not player.eliminated and not player.npc:
			alive.append(player)
	return alive


## How many seats play to win (every player but NPC factions).
func contestants() -> int:
	var count: int = 0
	for player: PlayerState in players:
		if not player.npc:
			count += 1
	return count


func new_id() -> int:
	next_id += 1
	return next_id - 1


func current() -> PlayerState:
	return players[current_player]


## The index of the world made from [param world_def_id] in this game, or -1 when it is not part of it.
func world_index_of(world_def_id: String) -> int:
	for index: int in worlds.size():
		if worlds[index].def_id == world_def_id:
			return index
	return -1


func get_army(army_id: int) -> ArmyState:
	if not armies.has(army_id):
		return null
	return armies[army_id]


func army_ids_sorted() -> Array[int]:
	var ids: Array[int] = []
	ids.assign(armies.keys())
	ids.sort()
	return ids


func site_ids_sorted() -> Array[int]:
	var ids: Array[int] = []
	ids.assign(sites.keys())
	ids.sort()
	return ids


func get_site(site_id: int) -> SiteState:
	if not sites.has(site_id):
		return null
	return sites[site_id]


## The site on a tile, or null.
func site_at(pos: WorldPos) -> SiteState:
	for site_id: int in site_ids_sorted():
		var site: SiteState = sites[site_id]
		if site.pos.equals(pos):
			return site
	return null


func sites_of(player_id: int) -> Array[SiteState]:
	var found: Array[SiteState] = []
	for site_id: int in site_ids_sorted():
		var site: SiteState = sites[site_id]
		if site.owner == player_id:
			found.append(site)
	return found


func remove_army(army_id: int) -> void:
	armies.erase(army_id)


## Armies on one tile, in id order.
func armies_at(pos: WorldPos) -> Array[ArmyState]:
	var found: Array[ArmyState] = []
	for army_id: int in army_ids_sorted():
		var army: ArmyState = armies[army_id]
		if army.pos.equals(pos):
			found.append(army)
	return found


## [param player_id]'s armies led by a commander, in id order; with [param with_leaderless] also their
## leaderless troops ([method ArmyState.leaderless]), which do not count as armies for anything else.
func armies_of(player_id: int, with_leaderless: bool = false) -> Array[ArmyState]:
	var found: Array[ArmyState] = []
	for army_id: int in army_ids_sorted():
		var army: ArmyState = armies[army_id]
		if army.owner == player_id and (with_leaderless or not army.leaderless()):
			found.append(army)
	return found


func to_dict() -> Dictionary:
	var player_list: Array[Dictionary] = []
	for player: PlayerState in players:
		player_list.append(player.to_dict())
	var world_list: Array[Dictionary] = []
	for world: WorldMap in worlds:
		world_list.append(world.to_dict())
	var army_list: Array[Dictionary] = []
	for army_id: int in army_ids_sorted():
		army_list.append(armies[army_id].to_dict())
	var site_list: Array[Dictionary] = []
	for site_id: int in site_ids_sorted():
		site_list.append(sites[site_id].to_dict())
	return {
		"format": FORMAT,
		"turn": turn,
		"current_player": current_player,
		"next_id": next_id,
		"winner": winner,
		"victory": victory,
		"chaos": chaos,
		"random_events": random_events,
		"uniques_found": Array(uniques_found),
		"cheats": cheats,
		"relations": relations.duplicate(),
		"locked_relations": locked_relations.keys(),
		"coalitions": coalitions.map(func(coalition: CoalitionState) -> Dictionary: return coalition.to_dict()),
		"relation_acts": relation_acts.duplicate(),
		"rng": rng.to_dict(),
		"players": player_list,
		"worlds": world_list,
		"armies": army_list,
		"sites": site_list,
	}


## Rebuilds a state from [method to_dict] output. Returns null when the data is not a usable state.
static func from_dict(data: Dictionary) -> GameState:
	if DictRead.get_int(data, "format") != FORMAT:
		return null
	var state: GameState = GameState.new()
	state.turn = DictRead.get_int(data, "turn")
	state.current_player = DictRead.get_int(data, "current_player")
	state.next_id = DictRead.get_int(data, "next_id", 1)
	state.winner = DictRead.get_int(data, "winner", -1)
	state.victory = DictRead.get_string(data, "victory")
	state.chaos = DictRead.get_int(data, "chaos")
	state.random_events = DictRead.get_bool(data, "random_events", true)
	state.uniques_found = DictRead.get_string_array(data, "uniques_found")
	state.cheats = DictRead.get_int(data, "cheats")
	var standings: Dictionary = DictRead.get_dict(data, "relations")
	for pair: Variant in standings:
		state.relations[str(pair)] = DictRead.get_int(standings, str(pair))
	for pair: String in DictRead.get_string_array(data, "locked_relations"):
		state.locked_relations[pair] = true
	for coalition: Dictionary in DictRead.get_dict_array(data, "coalitions"):
		state.coalitions.append(CoalitionState.from_dict(coalition))
	var acts: Dictionary = DictRead.get_dict(data, "relation_acts")
	for pair: Variant in acts:
		state.relation_acts[str(pair)] = DictRead.get_int(acts, str(pair))
	state.rng = GameRng.from_dict(DictRead.get_dict(data, "rng"))
	for entry: Dictionary in DictRead.get_dict_array(data, "players"):
		state.players.append(PlayerState.from_dict(entry))
	for entry: Dictionary in DictRead.get_dict_array(data, "worlds"):
		var world: WorldMap = WorldMap.from_dict(entry)
		if not world.is_valid():
			return null
		state.worlds.append(world)
	for entry: Dictionary in DictRead.get_dict_array(data, "armies"):
		var army: ArmyState = ArmyState.from_dict(entry)
		state.armies[army.id] = army
	for entry: Dictionary in DictRead.get_dict_array(data, "sites"):
		var site: SiteState = SiteState.from_dict(entry)
		state.sites[site.id] = site
	if state.players.is_empty() or state.worlds.is_empty():
		return null
	if state.current_player < 0 or state.current_player >= state.players.size():
		return null
	return state


## A fingerprint of the whole state. Two states with the same checksum are the same game.
func checksum() -> String:
	return JSON.stringify(to_dict(), "", true).sha256_text()
