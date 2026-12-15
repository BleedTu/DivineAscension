class_name PlayerState
extends RefCounted
## One player (human or AI): their faction and stockpiles.

var id: int = 0
var name: String = ""
var faction_id: String = ""
var is_ai: bool = false
## Stockpiled resources by id, e.g. gold and iron.
var resources: Dictionary[String, int] = {}
## Out of the game: no army and no site to recruit one.
var eliminated: bool = false
## Months left of a running Rite of Ascension; 0 when none is running.
var ascension_left: int = 0
## Holy sites the running rite needs held every month.
var ascension_shrines: int = 0


func to_dict() -> Dictionary:
	return {"id": id, "name": name, "faction": faction_id, "ai": is_ai, "resources": resources.duplicate(),
		"eliminated": eliminated, "ascension_left": ascension_left, "ascension_shrines": ascension_shrines}


static func from_dict(data: Dictionary) -> PlayerState:
	var player: PlayerState = PlayerState.new()
	player.id = DictRead.get_int(data, "id")
	player.name = DictRead.get_string(data, "name")
	player.faction_id = DictRead.get_string(data, "faction")
	player.is_ai = DictRead.get_bool(data, "ai", false)
	player.eliminated = DictRead.get_bool(data, "eliminated", false)
	player.ascension_left = DictRead.get_int(data, "ascension_left")
	player.ascension_shrines = DictRead.get_int(data, "ascension_shrines")
	var stock: Dictionary = DictRead.get_dict(data, "resources")
	for key: Variant in stock.keys():
		var resource_id: String = str(key)
		player.resources[resource_id] = DictRead.get_int(stock, resource_id)
	return player
