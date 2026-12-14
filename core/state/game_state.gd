class_name GameState
extends RefCounted
## Everything that changes during a game: the worlds, players, armies, the calendar and the random generator.
##
## Responsible for: holding the game's facts and turning them into a dictionary and back. Saving is
## [method to_dict]; loading is [method from_dict]; [method checksum] tells whether two states are identical.
## Must never: contain rules (those live in core/rules and core/commands) or anything visual.

## Bump when the saved layout changes in a way old saves cannot be read.
const FORMAT: int = 1

## Months played; 0 is the first month.
var turn: int = 0
## Index into [member players] of the player whose turn it is.
var current_player: int = 0
var players: Array[PlayerState] = []
var worlds: Array[WorldMap] = []
## Armies by id. Iterate [method army_ids_sorted] when order matters, so every run sees the same order.
var armies: Dictionary[int, ArmyState] = {}
var rng: GameRng = GameRng.new()
## Next free id for armies and units.
var next_id: int = 1


func new_id() -> int:
	next_id += 1
	return next_id - 1


func current() -> PlayerState:
	return players[current_player]


func get_army(army_id: int) -> ArmyState:
	if not armies.has(army_id):
		return null
	return armies[army_id]


func army_ids_sorted() -> Array[int]:
	var ids: Array[int] = []
	ids.assign(armies.keys())
	ids.sort()
	return ids


## Armies on one tile, in id order.
func armies_at(pos: WorldPos) -> Array[ArmyState]:
	var found: Array[ArmyState] = []
	for army_id: int in army_ids_sorted():
		var army: ArmyState = armies[army_id]
		if army.pos.equals(pos):
			found.append(army)
	return found


func armies_of(player_id: int) -> Array[ArmyState]:
	var found: Array[ArmyState] = []
	for army_id: int in army_ids_sorted():
		var army: ArmyState = armies[army_id]
		if army.owner == player_id:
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
	return {
		"format": FORMAT,
		"turn": turn,
		"current_player": current_player,
		"next_id": next_id,
		"rng": rng.to_dict(),
		"players": player_list,
		"worlds": world_list,
		"armies": army_list,
	}


## Rebuilds a state from [method to_dict] output. Returns null when the data is not a usable state.
static func from_dict(data: Dictionary) -> GameState:
	if DictRead.get_int(data, "format") != FORMAT:
		return null
	var state: GameState = GameState.new()
	state.turn = DictRead.get_int(data, "turn")
	state.current_player = DictRead.get_int(data, "current_player")
	state.next_id = DictRead.get_int(data, "next_id", 1)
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
	if state.players.is_empty() or state.worlds.is_empty():
		return null
	if state.current_player < 0 or state.current_player >= state.players.size():
		return null
	return state


## A fingerprint of the whole state. Two states with the same checksum are the same game.
func checksum() -> String:
	return JSON.stringify(to_dict(), "", true).sha256_text()
