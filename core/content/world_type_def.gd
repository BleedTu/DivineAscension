class_name WorldTypeDef
extends RefCounted
## One kind of world a new game can be played on, from data/world_types.json: how the starting world's land and sea lie ([LandShape]
## makes it). Climate, sites, regions and the world beneath the sea follow from the land. The first in the file is the default.

var id: String = ""
var name: String = ""
## A line or two for the player who chooses.
var description: String = ""
## The heights at which each terrain begins, instead of the world's own ([member WorldDef.elevation_bands]); empty: its own.
var elevation_bands: Array[WorldDef.Band] = []
## How much land there is, as a share of what the world would have: less leaves a broader ocean around it.
var land: float = 1.0
## A sea in the middle of the land: half its breadth, as a share of the map's side (least and most; 0: none), how many channels join it
## to the ocean and how many tiles broad they are. Armies wade through all channels but the first at a ford, so the land stays joined;
## [member ford] is the terrain there.
var inland_sea: Vector2 = Vector2.ZERO
var channels: int = 1
var channel: Vector2i = Vector2i(2, 3)
var ford: String = ""
## Arms of the sea that wind into the land from all around: how many (0: none), how far they reach from the map's border toward its middle
## (a share of the way, least and most), and how many tiles broad they are at their inner end and at their mouth.
var inlets: int = 0
var inlet_reach: Vector2 = Vector2(0.4, 0.7)
var inlet_width: Vector2 = Vector2(2, 8)
## A strait from north to south that parts the land in two: its breadth as a share of the map's side (least and most; 0: none), and how
## many tiles broad the one bridge of land across it is.
var strait: Vector2 = Vector2.ZERO
var bridge: int = 6
## How many islands there are, least and most, instead of the usual number ([IslandsDef]); (0, 0): that.
var islands: Vector2i = Vector2i.ZERO


static func from_dict(data: Dictionary, errors: PackedStringArray) -> WorldTypeDef:
	var def: WorldTypeDef = WorldTypeDef.new()
	def.id = DictRead.get_string(data, "id")
	def.name = DictRead.get_string(data, "name", def.id)
	def.description = DictRead.get_string(data, "description")
	def.elevation_bands = WorldDef.read_bands(data, "elevation_bands")
	def.land = clampf(DictRead.get_float(data, "land", 1.0), 0.3, 1.0)
	var middle: Dictionary = DictRead.get_dict(data, "inland_sea")
	def.channels = clampi(DictRead.get_int(middle, "channels", 1), 0, 8)
	def.ford = DictRead.get_string(middle, "ford")
	def.inland_sea = _span(middle, "size", 0.4)
	var broad: Vector2 = _span(middle, "channel", 20.0)
	if broad != Vector2.ZERO:
		def.channel = Vector2i(maxi(roundi(broad.x), 1), maxi(roundi(broad.y), 1))
	var arms: Dictionary = DictRead.get_dict(data, "inlets")
	def.inlets = clampi(DictRead.get_int(arms, "count"), 0, 60)
	if arms.has("reach"):
		def.inlet_reach = _span(arms, "reach", 0.95)
	if arms.has("width"):
		def.inlet_width = _span(arms, "width", 30.0)
	var parting: Dictionary = DictRead.get_dict(data, "strait")
	def.strait = _span(parting, "size", 0.5)
	def.bridge = clampi(DictRead.get_int(parting, "bridge", def.bridge), 1, 40)
	def.islands = IslandsDef.span(data, "islands", def.islands)
	if def.id.is_empty():
		errors.append("world type without an id")
	if def.channels > 1 and def.ford.is_empty():
		errors.append("world type '%s': more than one channel needs a ford, or the land falls apart" % def.id)
	if def.description.is_empty():
		errors.append("world type '%s' needs a description: players choose by it" % def.id)
	return def


## Whether it bends the land at all.
func bends() -> bool:
	return land < 1.0 or inland_sea.y > 0.0 or inlets > 0 or strait.y > 0.0


## Two numbers from 0 to [param most]; (0, 0) when there are none.
static func _span(data: Dictionary, key: String, most: float) -> Vector2:
	var raw: Array = DictRead.get_array(data, key)
	if raw.size() != 2:
		return Vector2.ZERO
	var low: float = clampf(DictRead.to_float(raw[0]), 0.0, most)
	return Vector2(low, clampf(DictRead.to_float(raw[1]), low, most))
