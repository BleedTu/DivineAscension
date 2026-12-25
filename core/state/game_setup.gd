class_name GameSetup
extends RefCounted
## The choices a new game starts from: seed, starting world and players. Setup plus the command log is enough
## to rebuild any game exactly. The game is also played on every world gates join to the starting world.

## One seat at the table.
class Seat:
	var name: String = ""
	var faction_id: String = ""
	var is_ai: bool = false

var game_seed: int = 0
## World the players start on. Worlds joined to it by gates are made too.
var world_id: String = ""
var seats: Array[Seat] = []
## Whether random events (data/events.json) happen. Chaos rises either way.
var random_events: bool = true
## Whether the fog of war is on ([Sight]). The game turns it on; tests, tools and saves from before it have none.
var fog: bool = false
## Whether the land is divided into regions players control ([RegionControl]), a trial. The game turns it on; tests,
## tools and saves from before it have none.
var regions: bool = false
## Whether independents move over the map: bands from their camps, ants, wild animals ([Bands]). The game turns it on;
## tests, tools and saves from before it have none.
var roaming: bool = false
## The map's size: the starting world's width and height in tiles, one of [member ContentDB.map_sizes]; 0 for the
## worlds' base sizes (tests and tools). See [method ContentDB.world_size].
var map_size: int = 0
## The kind of world: how the land and sea of the starting world lie ([WorldTypeDef]); "" for the default.
var world_type: String = ""


static func create(seed_value: int, world_def_id: String) -> GameSetup:
	var setup: GameSetup = GameSetup.new()
	setup.game_seed = seed_value
	setup.world_id = world_def_id
	return setup


func add_seat(seat_name: String, faction: String, ai: bool) -> GameSetup:
	var seat: Seat = Seat.new()
	seat.name = seat_name
	seat.faction_id = faction
	seat.is_ai = ai
	seats.append(seat)
	return self


## Problems that stop a game from starting with [param content]; empty when the setup is usable.
func validate(content: ContentDB) -> PackedStringArray:
	var problems: PackedStringArray = PackedStringArray()
	if content.get_world(world_id) == null:
		problems.append("unknown world '%s'" % world_id)
	if map_size != 0 and not content.map_sizes.has(map_size):
		problems.append("map size %d is not one of %s" % [map_size, content.map_sizes])
	if not world_type.is_empty() and content.get_world_type(world_type) == null:
		problems.append("unknown world type '%s'" % world_type)
	if seats.size() < 1:
		problems.append("no players")
	for seat: Seat in seats:
		var faction: FactionDef = content.get_faction(seat.faction_id)
		if faction == null:
			problems.append("unknown faction '%s'" % seat.faction_id)
		elif faction.npc:
			problems.append("faction '%s' is an NPC faction and cannot be played" % seat.faction_id)
	return problems


func to_dict() -> Dictionary:
	var seat_list: Array[Dictionary] = []
	for seat: Seat in seats:
		seat_list.append({"name": seat.name, "faction": seat.faction_id, "ai": seat.is_ai})
	# The seed is text: JSON numbers would lose 64-bit precision.
	return {"seed": str(game_seed), "world": world_id, "seats": seat_list, "random_events": random_events, "fog": fog, "regions": regions, "roaming": roaming, "map_size": map_size, "world_type": world_type}


static func from_dict(data: Dictionary) -> GameSetup:
	var setup: GameSetup = GameSetup.create(DictRead.get_string(data, "seed", "0").to_int(), DictRead.get_string(data, "world"))
	for entry: Dictionary in DictRead.get_dict_array(data, "seats"):
		setup.add_seat(DictRead.get_string(entry, "name"), DictRead.get_string(entry, "faction"), DictRead.get_bool(entry, "ai", false))
	setup.random_events = DictRead.get_bool(data, "random_events", true)
	setup.fog = DictRead.get_bool(data, "fog", false)
	setup.regions = DictRead.get_bool(data, "regions", false)
	setup.roaming = DictRead.get_bool(data, "roaming", false)
	setup.map_size = DictRead.get_int(data, "map_size")
	setup.world_type = DictRead.get_string(data, "world_type")
	return setup
