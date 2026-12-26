class_name SeaDef
extends RefCounted
## How a world beneath another one's sea is made (generator type "sea" in data/worlds.json, [SeaGenerator]) and what its biomes are
## like: how far one sees there and how the water looks. The sea above decides the biome of every tile; under land is rock.

## Where a biome lies: on the shelf (under the shallows and a little beyond them), warm or cold, along the edge where it drops, under the
## deep, or in a few patches.
const WARM: String = "warm"
const COLD: String = "cold"
const EDGE: String = "edge"
const DEEP: String = "deep"
const PATCHES: String = "patches"
const PLACES: PackedStringArray = [WARM, COLD, EDGE, DEEP, PATCHES]


## How the water looks in a biome (drawing only, [WorldLight]).
class Water:
	## What the light there is multiplied with, the colour things fade into and how much (0 to 1).
	var tint: Color = Color.WHITE
	var murk: Color = Color(0.1, 0.3, 0.4)
	var haze: float = 0.2
	## Dancing sunlight on the ground, shafts of light, specks drifting in the water, and how much everything sways (0 to 1).
	var ripples: float = 0.0
	var shafts: float = 0.0
	var specks: float = 0.0
	var sway: float = 0.3
	## Specks and glimmers of this colour; pulse: how much it swells and fades like something breathing (0 to 1).
	var glimmer: Color = Color.WHITE
	var pulse: float = 0.0
	## Dark clouds that hang over the biome and creep a little way beyond it: how thick (0 to 1).
	var miasma: float = 0.0

	static func from_dict(data: Dictionary) -> Water:
		var water: Water = Water.new()
		water.tint = Color.from_string(DictRead.get_string(data, "tint"), water.tint)
		water.murk = Color.from_string(DictRead.get_string(data, "murk"), water.murk)
		water.haze = clampf(DictRead.get_float(data, "haze", water.haze), 0.0, 1.0)
		water.ripples = clampf(DictRead.get_float(data, "ripples", 0.0), 0.0, 1.0)
		water.shafts = clampf(DictRead.get_float(data, "shafts", 0.0), 0.0, 1.0)
		water.specks = clampf(DictRead.get_float(data, "specks", 0.0), 0.0, 1.0)
		water.sway = clampf(DictRead.get_float(data, "sway", water.sway), 0.0, 1.0)
		water.glimmer = Color.from_string(DictRead.get_string(data, "glimmer"), water.glimmer)
		water.pulse = clampf(DictRead.get_float(data, "pulse", 0.0), 0.0, 1.0)
		water.miasma = clampf(DictRead.get_float(data, "miasma", 0.0), 0.0, 1.0)
		return water


## Places in a biome where one of its grounds lies close together, as in a small town, instead of all over it.
class Settlements:
	## The ground that is gathered, and the one laid around it.
	var ground: String = ""
	var around: String = ""
	## One settlement for this many tiles of water on a map of the base size (as [member SeaDef.patch_waters]), and how many tiles of
	## [member ground] each has.
	var waters: int = 330
	var size: Vector2i = Vector2i(5, 9)
	## Tiles of it that lie alone, far from any settlement: this many for every 100 settlements.
	var alone: int = 0


class Biome:
	var id: String = ""
	var name: String = ""
	var place: String = ""
	## Its grounds, and how much of it each covers.
	var ground: PackedStringArray = PackedStringArray()
	var shares: PackedInt32Array = PackedInt32Array()
	## How many tiles armies see there.
	var sight: int = 3
	var water: Water = Water.new()
	var settlements: Settlements = null


## Terrain of the world above that is shallow, and deep, sea; every other is land.
var shallow: PackedStringArray = PackedStringArray()
var deep: PackedStringArray = PackedStringArray()
## Sea that is closed to divers (ice).
var closed: PackedStringArray = PackedStringArray()
## The ground under land. Waters above with fewer tiles than [member smallest] have nothing under them either.
var rock: String = ""
var smallest: int = 60
## The shallows of the northernmost share of the map are cold, whatever their terrain; so is all terrain in [member cold].
var north: float = 0.4
var cold: PackedStringArray = PackedStringArray()
## Farther south the cold biome grows too: groves of it cover this share (percent) of the warm shallows.
var groves: int = 0
## In the north a little of the warm biome grows: this share (percent) of the cold shallows, in spots of so many tiles.
var strays: int = 0
var stray_size: Vector2i = Vector2i(3, 7)
var biomes: Array[Biome] = []
## The patches of the biome that lies in patches: one for this many tiles of water on a map of the base size (on a wider map as many
## more tiles each, so their number grows with its side; always at least one), how many tiles each has, and how many tiles of the deep
## lie around each at least, where there is room.
var patch_waters: int = 520
var patch_size: Vector2i = Vector2i(20, 40)
var patch_rim: int = 0
## The shelf goes on this many tiles beneath the deep sea before the edge drops away, the edge is this many tiles wide, and both wander by up
## to this many tiles.
var shelf: float = 0.0
var slope: float = 1.0
var bend: float = 0.0
## But of what lies beneath the deep sea the shelf and the edge take at most so much (percent), so that narrow seas keep their depths.
var shelf_most: int = 100
var edge_most: int = 100
## The currents: how many on a map of the base size, how many tiles long, how many tiles a month they carry, and how much of their way
## (shares) they are one, two and three tiles broad.
var currents: int = 2
var current_length: Vector2i = Vector2i(14, 30)
var current_speed: int = 3
var current_widths: PackedInt32Array = PackedInt32Array([1, 0, 0])


static func from_dict(data: Dictionary, world_id: String, errors: PackedStringArray) -> SeaDef:
	var def: SeaDef = SeaDef.new()
	def.shallow = DictRead.get_string_array(data, "shallow")
	def.deep = DictRead.get_string_array(data, "deep")
	def.closed = DictRead.get_string_array(data, "closed")
	def.cold = DictRead.get_string_array(data, "cold")
	def.rock = DictRead.get_string(data, "rock")
	def.smallest = maxi(DictRead.get_int(data, "smallest", def.smallest), 1)
	def.north = clampf(DictRead.get_float(data, "north", def.north), 0.0, 1.0)
	def.groves = clampi(DictRead.get_int(data, "groves"), 0, 100)
	var step_down: Dictionary = DictRead.get_dict(data, "shelf")
	def.shelf = clampf(DictRead.get_float(step_down, "reach", def.shelf), 0.0, 40.0)
	def.slope = clampf(DictRead.get_float(step_down, "edge", def.slope), 0.0, 40.0)
	def.bend = clampf(DictRead.get_float(step_down, "bend", def.bend), 0.0, 20.0)
	def.shelf_most = clampi(DictRead.get_int(step_down, "shelf_most", def.shelf_most), 0, 100)
	def.edge_most = clampi(DictRead.get_int(step_down, "edge_most", def.edge_most), 0, 100)
	var spots: Dictionary = DictRead.get_dict(data, "patches")
	def.patch_waters = maxi(DictRead.get_int(spots, "waters", def.patch_waters), 1)
	def.patch_size = _span(spots, "size", def.patch_size)
	def.patch_rim = clampi(DictRead.get_int(spots, "rim"), 0, 30)
	var few: Dictionary = DictRead.get_dict(data, "strays")
	def.strays = clampi(DictRead.get_int(few, "percent"), 0, 100)
	def.stray_size = _span(few, "size", def.stray_size)
	var lanes: Dictionary = DictRead.get_dict(data, "currents")
	def.currents = maxi(DictRead.get_int(lanes, "count", def.currents), 0)
	def.current_length = _span(lanes, "length", def.current_length)
	def.current_speed = clampi(DictRead.get_int(lanes, "speed", def.current_speed), 0, 20)
	if lanes.has("widths"):
		def.current_widths.clear()
		for share: Variant in DictRead.get_array(lanes, "widths"):
			def.current_widths.append(maxi(roundi(DictRead.to_float(share)), 0))
		if def.current_widths.size() != 3 or def.current_widths == PackedInt32Array([0, 0, 0]):
			errors.append("world '%s': currents need three widths, the shares of one, two and three tiles" % world_id)
			def.current_widths = PackedInt32Array([1, 0, 0])
	for entry: Dictionary in DictRead.get_dict_array(data, "biomes"):
		var biome: Biome = Biome.new()
		biome.id = DictRead.get_string(entry, "id")
		biome.name = DictRead.get_string(entry, "name", biome.id)
		biome.place = DictRead.get_string(entry, "place")
		biome.sight = clampi(DictRead.get_int(entry, "sight", biome.sight), 1, 20)
		biome.water = Water.from_dict(DictRead.get_dict(entry, "water"))
		var ground: Dictionary = DictRead.get_dict(entry, "ground")
		for terrain_id: Variant in ground:
			biome.ground.append(str(terrain_id))
			biome.shares.append(maxi(DictRead.get_int(ground, str(terrain_id), 1), 0))
		if entry.has("settlements"):
			var towns: Dictionary = DictRead.get_dict(entry, "settlements")
			biome.settlements = Settlements.new()
			biome.settlements.ground = DictRead.get_string(towns, "ground")
			biome.settlements.around = DictRead.get_string(towns, "around")
			biome.settlements.waters = maxi(DictRead.get_int(towns, "waters", biome.settlements.waters), 1)
			biome.settlements.size = _span(towns, "size", biome.settlements.size)
			biome.settlements.alone = maxi(DictRead.get_int(towns, "alone"), 0)
			if not biome.ground.has(biome.settlements.ground) or not biome.ground.has(biome.settlements.around):
				errors.append("world '%s': the settlements of biome '%s' need a ground and an around that are among its grounds" % [world_id, biome.id])
				biome.settlements = null
		if biome.shares.count(0) == biome.shares.size():
			errors.append("world '%s': the grounds of biome '%s' have no shares" % [world_id, biome.id])
			biome.shares.fill(1)
		if not PLACES.has(biome.place) or biome.ground.is_empty():
			errors.append("world '%s': biome '%s' needs ground and a place (%s)" % [world_id, biome.id, ", ".join(PLACES)])
			continue
		def.biomes.append(biome)
	for place: String in [WARM, COLD, EDGE, DEEP]:
		if def.at_place(place) == null:
			errors.append("world '%s': no biome lies at '%s'" % [world_id, place])
	if def.shallow.is_empty() or def.deep.is_empty() or def.rock.is_empty():
		errors.append("world '%s': the sea generator needs shallow, deep and rock terrain" % world_id)
	return def


## The biome lying at [param place]; null for none.
func at_place(place: String) -> Biome:
	for biome: Biome in biomes:
		if biome.place == place:
			return biome
	return null


## The biome ground [param terrain_id] belongs to; null for none (rock).
func biome_of(terrain_id: String) -> Biome:
	for biome: Biome in biomes:
		if biome.ground.has(terrain_id):
			return biome
	return null


func is_sea(terrain_id: String) -> bool:
	return shallow.has(terrain_id) or deep.has(terrain_id)


## Every terrain id it names, for reference checks.
func referenced_terrain() -> PackedStringArray:
	var ids: PackedStringArray = shallow + deep + closed + cold
	ids.append(rock)
	for biome: Biome in biomes:
		ids.append_array(biome.ground)
	return ids


static func _span(data: Dictionary, key: String, fallback: Vector2i) -> Vector2i:
	var raw: Array = DictRead.get_array(data, key)
	if raw.size() != 2:
		return fallback
	var low: int = maxi(roundi(DictRead.to_float(raw[0])), 1)
	return Vector2i(low, maxi(roundi(DictRead.to_float(raw[1])), low))
