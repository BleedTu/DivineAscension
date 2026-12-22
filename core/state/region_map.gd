class_name RegionMap
extends RefCounted
## The regions of one world and each player's control of them ([member WorldMap.regions]): made once by
## [RegionMaker], never changed but for the control ([RegionControl]).

class Region:
	## Which words name it ([method RegionsDef.name_of]).
	var words: Vector3i = Vector3i.ZERO
	## Where it grew from: a seat, a town, a village or an empty spot.
	var centre: Vector2i = Vector2i.ZERO
	## The land tile nearest its middle with no site close by, where its name is written.
	var middle: Vector2i = Vector2i.ZERO
	## Its most common land terrain, and how many land tiles it has.
	var terrain: String = ""
	var land: int = 0

var width: int = 0
## The region of every tile, row by row.
var tiles: PackedInt32Array = PackedInt32Array()
var list: Array[Region] = []
## Each player's control (0 to 100) of each region, by player id, then region.
var control: Array[PackedInt32Array] = []

# Worked out from the tiles, sites and players when first asked for ([RegionControl]); not saved.
## The regions next to each region.
var neighbours: Array[PackedInt32Array] = []
var index_key: Vector2i = Vector2i(-1, -1)
## The sites of each region, and how much they weigh together.
var sites_in: Array[Array] = []
var weight: PackedInt32Array = PackedInt32Array()
## By owner: what they hold of that weight, how many forts they have, and how many regions away their nearest
## seat or fort is (-1: none), by region.
var held: Dictionary[int, PackedInt32Array] = {}
var forts: Dictionary[int, PackedInt32Array] = {}
var steps: Dictionary[int, PackedInt32Array] = {}
## Who holds the site at the centre of each region ([constant NO_CENTRE] when none stands there).
var centre_owner: PackedInt32Array = PackedInt32Array()

const NO_CENTRE: int = -99


func region_at(cell: Vector2i) -> int:
	return tiles[cell.y * width + cell.x]


func control_of(player: int, region: int) -> int:
	return control[player][region] if player >= 0 and player < control.size() else 0


## Makes room for the control of [param players] players.
func fit(players: int) -> void:
	while control.size() < players:
		var none: PackedInt32Array = PackedInt32Array()
		none.resize(list.size())
		control.append(none)


func to_dict() -> Dictionary:
	var regions: Array[Array] = []
	for region: Region in list:
		regions.append([region.words.x, region.words.y, region.words.z, region.centre.x, region.centre.y,
			region.middle.x, region.middle.y, region.terrain, region.land])
	# Runs of tiles of the same region: how many, which.
	var runs: PackedInt32Array = PackedInt32Array()
	for tile: int in tiles:
		if runs.is_empty() or runs[-1] != tile:
			runs.append_array([0, tile])
		runs[-2] += 1
	var levels: Array[Array] = []
	for of_player: PackedInt32Array in control:
		levels.append(Array(of_player))
	return {"width": width, "regions": regions, "runs": Array(runs), "control": levels}


## Rebuilds the regions of a map of [param tile_count] tiles; null when the data does not fit it.
static func from_dict(data: Dictionary, tile_count: int) -> RegionMap:
	var made: RegionMap = RegionMap.new()
	made.width = DictRead.get_int(data, "width")
	for entry: Variant in DictRead.get_array(data, "regions"):
		var raw: Array = entry if entry is Array else []
		if raw.size() < 9:
			return null
		var numbers: PackedInt32Array = _numbers(raw)
		var region: Region = Region.new()
		region.words = Vector3i(numbers[0], numbers[1], numbers[2])
		region.centre = Vector2i(numbers[3], numbers[4])
		region.middle = Vector2i(numbers[5], numbers[6])
		region.terrain = str(raw[7])
		region.land = numbers[8]
		made.list.append(region)
	var runs: PackedInt32Array = _numbers(DictRead.get_array(data, "runs"))
	for at: int in range(0, runs.size() - 1, 2):
		if runs[at + 1] < 0 or runs[at + 1] >= made.list.size() or made.tiles.size() + runs[at] > tile_count:
			return null
		var run: PackedInt32Array = PackedInt32Array()
		run.resize(runs[at])
		run.fill(runs[at + 1])
		made.tiles.append_array(run)
	for levels: Variant in DictRead.get_array(data, "control"):
		var raw: Array = levels if levels is Array else []
		if raw.size() != made.list.size():
			return null
		made.control.append(_numbers(raw))
	return made if made.tiles.size() == tile_count and made.width > 0 else null


static func _numbers(raw: Array) -> PackedInt32Array:
	var numbers: PackedInt32Array = PackedInt32Array()
	numbers.resize(raw.size())
	for index: int in raw.size():
		numbers[index] = roundi(DictRead.to_float(raw[index]))
	return numbers
