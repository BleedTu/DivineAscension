class_name ClimateDef
extends RefCounted
## A noise world's climate (data/worlds.json generator "climate"): how hot it is from north to south, and the
## biomes that grow where the heat suits them.


## One biome: the heat it lives in, how much of the land in that heat it takes, and what each terrain becomes.
class Biome:
	var id: String = ""
	var coldest: float = 0.0
	var hottest: float = 1.0
	var share: float = 1.0
	var turns: Dictionary[String, String] = {}

## How far chance can push the heat up or down at the northern and at the southern edge (small: that edge is
## nearly the same in every world).
var vary_north: float = 0.1
var vary_south: float = 0.3
## How much drier the lowland gets toward the southern edge.
var drying: float = 0.0
## In the order they take their land.
var biomes: Array[Biome] = []


static func from_dict(data: Dictionary, world_id: String, errors: PackedStringArray) -> ClimateDef:
	var climate: ClimateDef = ClimateDef.new()
	climate.vary_north = DictRead.get_float(data, "vary_north", 0.1)
	climate.vary_south = DictRead.get_float(data, "vary_south", 0.3)
	climate.drying = DictRead.get_float(data, "drying")
	for entry: Dictionary in DictRead.get_dict_array(data, "biomes"):
		var biome: Biome = Biome.new()
		biome.id = DictRead.get_string(entry, "id")
		var heat: Array = DictRead.get_array(entry, "heat")
		if heat.size() == 2:
			biome.coldest = DictRead.to_float(heat[0])
			biome.hottest = DictRead.to_float(heat[1])
		else:
			errors.append("world '%s': biome '%s' needs heat [coldest, hottest]" % [world_id, biome.id])
		biome.share = clampf(DictRead.get_float(entry, "share", 1.0), 0.0, 1.0)
		var turns: Dictionary = DictRead.get_dict(entry, "turns")
		for terrain_id: Variant in turns:
			biome.turns[str(terrain_id)] = DictRead.get_string(turns, str(terrain_id))
		climate.biomes.append(biome)
	return climate


## The heat at [param south] (0 the northern edge, 1 the southern) with [param noise] (-1..1) from chance.
func heat_at(south: float, noise: float) -> float:
	return south + noise * lerpf(vary_north, vary_south, south)


## Every terrain the biomes read or make.
func referenced_terrain() -> PackedStringArray:
	var ids: PackedStringArray = PackedStringArray()
	for biome: Biome in biomes:
		ids.append_array(PackedStringArray(biome.turns.keys()))
		ids.append_array(PackedStringArray(biome.turns.values()))
	return ids
