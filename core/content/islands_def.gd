class_name IslandsDef
extends RefCounted
## The islands in the ocean around a noise world's land (data/worlds.json generator "islands"): how many there are, and the kinds of them,
## each with what stands on it. [IslandMaker] raises them. Only games with regions have islands: without docks nobody could reach one.

## A site on an island.
class Place:
	## One of these, by chance; the same one twice makes it likelier.
	var sites: PackedStringArray = PackedStringArray()
	## How many: least and most.
	var count: Vector2i = Vector2i.ONE
	## It stands at the water, where ships can land.
	var coast: bool = false
	## In how many percent of cases there are any.
	var chance: int = 100

## One kind of island.
class Kind:
	var id: String = ""
	## So many there are at least, as long as there is room, and at most; the rest of the islands are drawn by [member weight].
	var least: int = 0
	var most: int = 99
	var weight: int = 1
	## How many tiles of land, on a map of [member IslandsDef.full] tiles a side.
	var size: Vector2i = Vector2i(20, 60)
	## In the order they are placed, the most important first.
	var places: Array[Place] = []

## How many islands: least and most, on maps at least [member full] tiles a side; fewer on smaller ones, where they are smaller too.
var count: Vector2i = Vector2i.ZERO
var full: int = 256
var kinds: Array[Kind] = []


static func from_dict(data: Dictionary, world_id: String, errors: PackedStringArray) -> IslandsDef:
	var def: IslandsDef = IslandsDef.new()
	def.count = span(data, "count", Vector2i.ZERO)
	def.full = maxi(DictRead.get_int(data, "full", def.full), 1)
	for entry: Dictionary in DictRead.get_dict_array(data, "kinds"):
		var kind: Kind = Kind.new()
		kind.id = DictRead.get_string(entry, "id")
		kind.least = maxi(DictRead.get_int(entry, "least"), 0)
		kind.most = maxi(DictRead.get_int(entry, "most", kind.most), kind.least)
		kind.weight = maxi(DictRead.get_int(entry, "weight", 1), 0)
		kind.size = span(entry, "size", kind.size)
		for spot: Dictionary in DictRead.get_dict_array(entry, "sites"):
			var place: Place = Place.new()
			place.sites = DictRead.get_string_array(spot, "one_of")
			if spot.has("site"):
				place.sites.append(DictRead.get_string(spot, "site"))
			place.count = span(spot, "count", place.count)
			place.coast = DictRead.get_bool(spot, "coast", false)
			place.chance = clampi(DictRead.get_int(spot, "chance", 100), 0, 100)
			if place.sites.is_empty():
				errors.append("world '%s': an entry of island '%s' names no site" % [world_id, kind.id])
			else:
				kind.places.append(place)
		if kind.id.is_empty():
			errors.append("world '%s': an island without an id" % world_id)
		def.kinds.append(kind)
	if def.count.y > 0 and def.kinds.is_empty():
		errors.append("world '%s' has islands, but no kinds of them" % world_id)
	return def


## The kind called [param id]; null when there is none.
func get_kind(id: String) -> Kind:
	for kind: Kind in kinds:
		if kind.id == id:
			return kind
	return null


## Two whole numbers under [param key], the least and the most; [param fallback] when there are none.
static func span(data: Dictionary, key: String, fallback: Vector2i) -> Vector2i:
	var raw: Array = DictRead.get_array(data, key)
	if raw.size() != 2:
		return fallback
	var low: int = maxi(roundi(DictRead.to_float(raw[0])), 0)
	return Vector2i(low, maxi(roundi(DictRead.to_float(raw[1])), low))
