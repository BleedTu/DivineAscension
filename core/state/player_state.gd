class_name PlayerState
extends RefCounted
## One player (human or AI): their faction, stockpiles, what they have learned and how near they are to winning.

var id: int = 0
var name: String = ""
var faction_id: String = ""
var is_ai: bool = false
## Stockpiled resources by id, e.g. gold and iron.
var resources: Dictionary[String, int] = {}
## Out of the game: no army and no site to recruit one.
var eliminated: bool = false
## Secrets learned (data/secrets.json), in the order learned.
var secrets: PackedStringArray = PackedStringArray()
## Rituals cast that may be cast only once.
var rituals_done: PackedStringArray = PackedStringArray()
## Months in a row each way to win (data/victory.json id) has been met at the month's end; missing = 0.
var goal_months: Dictionary[String, int] = {}
## Mercenary offers (data/mercenaries.json ids) open to them this month.
var offers: PackedStringArray = PackedStringArray()
## An NPC faction's seat ([NpcFactions]): it takes no turns and does not play to win.
var npc: bool = false
## An NPC faction's patrols: army id -> the id of the site it is walking to (-1 for none yet).
var patrols: Dictionary[int, int] = {}


func to_dict() -> Dictionary:
	return {"id": id, "name": name, "faction": faction_id, "ai": is_ai, "resources": resources.duplicate(),
		"eliminated": eliminated, "secrets": secrets.duplicate(), "rituals_done": rituals_done.duplicate(),
		"goal_months": goal_months.duplicate(), "offers": offers.duplicate(), "npc": npc,
		"patrols": _patrol_pairs()}


func _patrol_pairs() -> Array:
	var pairs: Array = []
	var ids: Array[int] = patrols.keys()
	ids.sort()
	for army_id: int in ids:
		pairs.append([army_id, patrols[army_id]])
	return pairs


static func from_dict(data: Dictionary) -> PlayerState:
	var player: PlayerState = PlayerState.new()
	player.id = DictRead.get_int(data, "id")
	player.name = DictRead.get_string(data, "name")
	player.faction_id = DictRead.get_string(data, "faction")
	player.is_ai = DictRead.get_bool(data, "ai", false)
	player.npc = DictRead.get_bool(data, "npc", false)
	for pair: Variant in DictRead.get_array(data, "patrols"):
		if typeof(pair) != TYPE_ARRAY:
			continue
		var both: Array = pair
		if both.size() == 2:
			player.patrols[roundi(DictRead.to_float(both[0]))] = roundi(DictRead.to_float(both[1]))
	player.eliminated = DictRead.get_bool(data, "eliminated", false)
	player.secrets = DictRead.get_string_array(data, "secrets")
	player.rituals_done = DictRead.get_string_array(data, "rituals_done")
	player.offers = DictRead.get_string_array(data, "offers")
	var goals: Dictionary = DictRead.get_dict(data, "goal_months")
	for key: Variant in goals.keys():
		player.goal_months[str(key)] = DictRead.get_int(goals, str(key))
	var stock: Dictionary = DictRead.get_dict(data, "resources")
	for key: Variant in stock.keys():
		var resource_id: String = str(key)
		player.resources[resource_id] = DictRead.get_int(stock, resource_id)
	return player
