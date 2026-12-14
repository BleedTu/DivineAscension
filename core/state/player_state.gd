class_name PlayerState
extends RefCounted
## One player (human or AI): their faction and stockpiles.

var id: int = 0
var name: String = ""
var faction_id: String = ""
var is_ai: bool = false
## Stockpiled resources by id, e.g. gold and iron.
var resources: Dictionary[String, int] = {}


func to_dict() -> Dictionary:
	return {"id": id, "name": name, "faction": faction_id, "ai": is_ai, "resources": resources.duplicate()}


static func from_dict(data: Dictionary) -> PlayerState:
	var player: PlayerState = PlayerState.new()
	player.id = DictRead.get_int(data, "id")
	player.name = DictRead.get_string(data, "name")
	player.faction_id = DictRead.get_string(data, "faction")
	player.is_ai = DictRead.get_bool(data, "ai", false)
	var stock: Dictionary = DictRead.get_dict(data, "resources")
	for key: Variant in stock.keys():
		var resource_id: String = str(key)
		player.resources[resource_id] = DictRead.get_int(stock, resource_id)
	return player
