class_name DepthsLook
extends RefCounted
## How the water beneath a sea looks on every tile ([member SeaDef.Biome.water]), as five pictures of a pixel a tile that
## underwater.gdshader reads: the biomes' waters flow softly into each other.

## Under land there is only dark rock.
const ROCK_TINT: Color = Color(0.42, 0.55, 0.64, 0.4)
const ROCK_MURK: Color = Color(0.025, 0.07, 0.11, 0.0)
const ROCK_LIFE: Color = Color(0.0, 0.0, 0.15, 0.0)

var tint: ImageTexture
var murk: ImageTexture
var life: ImageTexture
var glimmer: ImageTexture
## Red: how thick dark clouds hang there; they creep about [constant CREEP] tiles beyond their biome.
var miasma: ImageTexture

const CREEP: float = 6.0


## The water of [param map], a world with [param sea] above it.
static func of(sea: SeaDef, map: WorldMap) -> DepthsLook:
	var colours: Array[PackedColorArray] = [PackedColorArray(), PackedColorArray(), PackedColorArray(), PackedColorArray()]
	for terrain_id: String in map.palette:
		var biome: SeaDef.Biome = sea.biome_of(terrain_id)
		var water: SeaDef.Water = biome.water if biome != null else null
		colours[0].append(Color(water.tint, water.haze) if water != null else ROCK_TINT)
		colours[1].append(Color(water.murk, water.ripples) if water != null else ROCK_MURK)
		colours[2].append(Color(water.shafts, water.specks, water.sway, water.pulse) if water != null else ROCK_LIFE)
		colours[3].append(water.glimmer if water != null else Color.BLACK)
	var look: DepthsLook = DepthsLook.new()
	look.tint = _picture(map, colours[0])
	look.murk = _picture(map, colours[1])
	look.life = _picture(map, colours[2])
	look.glimmer = _picture(map, colours[3])
	look.miasma = _clouds(sea, map)
	return look


static func _clouds(sea: SeaDef, map: WorldMap) -> ImageTexture:
	var of_kind: PackedByteArray = PackedByteArray()
	for terrain_id: String in map.palette:
		var biome: SeaDef.Biome = sea.biome_of(terrain_id)
		of_kind.append(roundi(biome.water.miasma * 255.0) if biome != null else 0)
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(map.tiles.size())
	for tile: int in map.tiles.size():
		bytes[tile] = of_kind[map.tiles[tile]]
	var image: Image = Image.create_from_data(map.width, map.height, false, Image.FORMAT_R8, bytes)
	# Much smaller and back: they thin out slowly around their biome.
	image.resize(maxi(roundi(map.width / CREEP), 1), maxi(roundi(map.height / CREEP), 1), Image.INTERPOLATE_TRILINEAR)
	image.resize(map.width, map.height, Image.INTERPOLATE_CUBIC)
	# As thick as ever over the biome itself.
	var thinned: PackedByteArray = image.get_data()
	for tile: int in bytes.size():
		thinned[tile] = maxi(thinned[tile], roundi(bytes[tile] * 0.8))
	image.set_data(map.width, map.height, false, Image.FORMAT_R8, thinned)
	return ImageTexture.create_from_image(image)


static func _picture(map: WorldMap, colours: PackedColorArray) -> ImageTexture:
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(map.tiles.size() * 4)
	var of_kind: PackedInt32Array = PackedInt32Array()
	for colour: Color in colours:
		of_kind.append(colour.to_abgr32())
	for tile: int in map.tiles.size():
		bytes.encode_u32(tile * 4, of_kind[map.tiles[tile]])
	var image: Image = Image.create_from_data(map.width, map.height, false, Image.FORMAT_RGBA8, bytes)
	# Smaller and back: every tile takes on a little of those around it.
	image.resize(maxi(roundi(map.width * 0.5), 1), maxi(roundi(map.height * 0.5), 1), Image.INTERPOLATE_BILINEAR)
	image.resize(map.width, map.height, Image.INTERPOLATE_BILINEAR)
	return ImageTexture.create_from_image(image)
