class_name RegionMap
extends RefCounted
## The regions of one world, each player's strength on its tiles and the people living there ([member
## WorldMap.regions]): made once by [RegionMaker], never changed but for the strength ([RegionControl]) and the people
## ([Population]).

class Region:
	## Which words name it ([method RegionsDef.name_of]).
	var words: Vector3i = Vector3i.ZERO
	## Where it grew from: a seat, a town, a village or an empty spot.
	var centre: Vector2i = Vector2i.ZERO
	## The land tile nearest its middle with no site close by, where its name is written.
	var middle: Vector2i = Vector2i.ZERO
	## Its most common land terrain, and how many land tiles it has (a region of the ocean: its water, all its tiles).
	var terrain: String = ""
	var land: int = 0
	## A region of the open ocean: no land belongs to it but the smallest isles, and nobody controls it.
	var ocean: bool = false
	## The people who are free, by race (the others work in its sites, [member SiteState.workers]), hundredths of a
	## person born so far, and how many lived there when the game started, workers too: so many the land feeds.
	var free: Dictionary[String, int] = {}
	var grown: Dictionary[String, int] = {}
	var start: int = 0
	## How well fed the others are, in percent ([Provision]).
	var fed: int = 100
	## How many months in a row they had next to nothing to eat ([method Classes.starve]).
	var hungry: int = 0
	## The specialists among the people, by race: they live here beside the free ones and the workers ([Classes]).
	var elites: Dictionary[String, int] = {}
	## The races whose people live here as slaves, whatever they are elsewhere ([Governance]).
	var bound: PackedStringArray = PackedStringArray()
	## How commoners and elites feel, by class ([Classes]).
	var moods: Dictionary[String, ClassMood] = {}
	## How far each cult has corrupted it in secret, by player, in tenths of a percent ([Infiltration]).
	var corruption: Dictionary[int, int] = {}
	## Those who are changing, by player whose cult they belong to ([Changing]): how many tenths of a percent the ruler discovered, whether they come to
	## the cult (1), and the month in which they last wrecked something.
	var known: Dictionary[int, int] = {}
	var comes: Dictionary[int, int] = {}
	var struck: Dictionary[int, int] = {}
	## Those whose control of it nobody else can put a name to, by player: whether its ruler felt it (1) ([Veil]).
	var masked: Dictionary[int, int] = {}
	## Points of happiness its people hold against each player whose Deep Ones ate of them; they fade ([Hunger]).
	var eaten_by: Dictionary[int, int] = {}
	## The last player the people obeyed (or nobody), [constant UNKNOWN_MASTER] when never looked at.
	var obeys: int = UNKNOWN_MASTER
	## Who else they obeyed before; and how many more people came than left last month ([Migration]).
	var ruled: PackedInt32Array = PackedInt32Array()
	var moved: int = 0
	## How many people lived there at the start of each of the last months ([constant HISTORY]), this month's last.
	var history: PackedInt32Array = PackedInt32Array()

	func free_people() -> int:
		var count: int = 0
		for race: String in free:
			count += free[race]
		return count

	## Whether people of [param race] are slaves here.
	func enslaves(race: String) -> bool:
		return race == Classes.SLAVE or bound.has(race)

	## How many of [param home] (race -> how many) are slaves here.
	func slaves_among(home: Dictionary[String, int]) -> int:
		var count: int = 0
		for race: String in home:
			count += home[race] if enslaves(race) else 0
		return count

	func elite_people() -> int:
		var count: int = 0
		for race: String in elites:
			count += elites[race]
		return count

	## Everyone who lives here but the workers.
	func residents() -> int:
		return free_people() + elite_people()

	## Remembers that [param people] live there as the month starts.
	func remember(people: int) -> void:
		history.append(people)
		if history.size() > HISTORY:
			history = history.slice(history.size() - HISTORY)

## How many months of [member Region.history] are kept: ten years.
const HISTORY: int = 120

var width: int = 0
## The region of every tile, row by row.
var tiles: PackedInt32Array = PackedInt32Array()
var list: Array[Region] = []
## Regions beneath the sea ([SeabedRegions]): nobody lives there, but unlike the open ocean they are controlled like land. The solid rock
## under the land is one of them, number [member rock] (-1: none).
var seabed: bool = false
var rock: int = -1
## Whether people live there: [method Population.start] has settled them.
var peopled: bool = false
## Each player's strength (0 to 100) on every tile, by player id, then tile. Set it with [method set_strength].
var strength: Array[PackedByteArray] = []

# Worked out from the tiles, sites and strengths when first asked for ([RegionControl]); not saved.
## The tiles of each region.
var cells: Array[PackedInt32Array] = []
## In which regions each player has any strength, by player id, then region (0 or 1).
var present: Array[PackedByteArray] = []
## The land regions beside each region.
var beside: Array[PackedInt32Array] = []
## The tiles of [method closed_tiles].
var closed: PackedByteArray = PackedByteArray()
## Counts the changes of [member strength].
var version: int = 0
var index_key: Vector2i = Vector2i(-1, -1)
## The sites of each region; of them those that pay something, and what each is worth.
var sites: Array[Array] = []
var paying: Array[Array] = []
var worth: Array[PackedFloat32Array] = []
## Tiles with water above and beneath them, through which strength carries ([method RegionControl.wet_tiles]).
var wet: PackedInt32Array = PackedInt32Array()
## A world lies beneath its sea: the open ocean can be controlled, from below.
var has_depths: bool = false
## Who holds the site on each region's main tile ([constant NO_CENTRE] when none stands there).
var centre_owner: PackedInt32Array = PackedInt32Array()
## The forts and the sites each player holds.
var forts: Dictionary[int, Array] = {}
var held: Dictionary[int, Array] = {}
## Each player's control of each region, by player id, then region.
var control: Array[PackedInt32Array] = []
var control_key: Vector3i = Vector3i(-1, -1, -1)
## Whom the people of each region obey ([method Population.commander_of]), worked out when first asked for; [constant NO_CENTRE]: not yet.
var commanders: PackedInt32Array = PackedInt32Array()

const NO_CENTRE: int = -99
const UNKNOWN_MASTER: int = -99


## Whether [param region] is open ocean, on the surface.
func is_open_ocean(region: int) -> bool:
	return list[region].ocean and not seabed


func region_at(cell: Vector2i) -> int:
	return tiles[cell.y * width + cell.x]


func tile_of(cell: Vector2i) -> int:
	return cell.y * width + cell.x


func strength_at(player: int, tile: int) -> int:
	return strength[player][tile] if player >= 0 and player < strength.size() else 0


## [param player]'s control of [param tile] in percent: their strength out of 100, or out of everyone's together when
## that is more. All players' together are never more than 100.
func share_at(player: int, tile: int) -> int:
	var mine: int = strength_at(player, tile)
	if mine == 0:
		return 0
	return floori(mine * 100.0 / maxi(total_at(tile), 100))


## Everyone's strength on [param tile] together.
func total_at(tile: int) -> int:
	var total: int = 0
	for of_player: PackedByteArray in strength:
		total += of_player[tile]
	return total


func set_strength(player: int, levels: PackedByteArray) -> void:
	strength[player] = levels
	version += 1
	var here: PackedByteArray = PackedByteArray()
	here.resize(list.size())
	# Row by row: most players are nowhere on most of them.
	for row: int in range(0, levels.size(), width):
		if levels.slice(row, row + width).count(0) == width:
			continue
		for tile: int in range(row, row + width):
			if levels[tile] > 0:
				here[tiles[tile]] = 1
	present[player] = here


func is_present(player: int, region: int) -> bool:
	return player >= 0 and player < present.size() and present[player][region] == 1


func tiles_of(region: int) -> PackedInt32Array:
	if cells.is_empty():
		for _region: int in list.size():
			cells.append(PackedInt32Array())
		for tile: int in tiles.size():
			cells[tiles[tile]].append(tile)
	return cells[region]


## The land regions that share a border with [param region].
func neighbours_of(region: int) -> PackedInt32Array:
	if beside.is_empty():
		for _region: int in list.size():
			beside.append(PackedInt32Array())
		for tile: int in tiles.size():
			for other: int in [tile + 1 if (tile + 1) % width != 0 else tile, tile + width if tile + width < tiles.size() else tile]:
				var a: int = tiles[tile]
				var b: int = tiles[other]
				if a != b and not list[a].ocean and not list[b].ocean and not beside[a].has(b):
					beside[a].append(b)
					beside[b].append(a)
		for near: PackedInt32Array in beside:
			near.sort()
	return beside[region]


## Which tiles nobody can have strength on (1): the open ocean when nothing lies beneath it, and solid rock.
func closed_tiles() -> PackedByteArray:
	if closed.is_empty():
		closed.resize(tiles.size())
		var shut: PackedByteArray = PackedByteArray()
		for region: int in list.size():
			shut.append(1 if region == rock or (is_open_ocean(region) and not has_depths) else 0)
		for tile: int in tiles.size():
			if shut[tiles[tile]] == 1:
				closed[tile] = 1
	return closed


## Makes room for the strength of [param players] players.
func fit(players: int) -> void:
	while strength.size() < players:
		var none: PackedByteArray = PackedByteArray()
		none.resize(tiles.size())
		strength.append(none)
		present.append(PackedByteArray())
		set_strength(strength.size() - 1, none)


func to_dict() -> Dictionary:
	var regions: Array[Array] = []
	for region: Region in list:
		regions.append([region.words.x, region.words.y, region.words.z, region.centre.x, region.centre.y,
			region.middle.x, region.middle.y, region.terrain, region.land, 1 if region.ocean else 0])
	# Runs of tiles of the same region: how many, which.
	var runs: PackedInt32Array = PackedInt32Array()
	for tile: int in tiles:
		if runs.is_empty() or runs[-1] != tile:
			runs.append_array([0, tile])
		runs[-2] += 1
	# By player, for each region they have any strength in: its number, then its tiles' strengths as text.
	var levels: Array[Dictionary] = []
	for player: int in strength.size():
		var told: Dictionary[String, String] = {}
		for region: int in list.size():
			if not is_present(player, region):
				continue
			var here: PackedByteArray = PackedByteArray()
			for tile: int in tiles_of(region):
				here.append(strength[player][tile])
			told[str(region)] = Marshalls.raw_to_base64(here)
		levels.append(told)
	var data: Dictionary = {"width": width, "regions": regions, "runs": Array(runs), "strength": levels}
	if seabed:
		data["rock"] = rock
	if peopled:
		var people: Array[Array] = []
		for region: Region in list:
			people.append([region.free.duplicate(), region.grown.duplicate(), 0, Array(region.history), region.start, region.fed,
				region.hungry, region.elites.duplicate(), ClassMood.told(region.moods), region.obeys, Array(region.ruled), region.moved, Array(region.bound), _pairs(region.corruption),
				_pairs(region.eaten_by), [] if region.known.is_empty() and region.comes.is_empty() and region.struck.is_empty() and region.masked.is_empty() else [_pairs(region.known), _pairs(region.comes), _pairs(region.struck), _pairs(region.masked)]])
		data["people"] = people
	return data


static func _pairs(numbers: Dictionary[int, int]) -> Array:
	var told: Array = []
	for key: int in numbers:
		told.append_array([key, numbers[key]])
	return told


## Reads what [method _pairs] wrote.
static func _read_pairs(told: Variant, into: Dictionary[int, int]) -> void:
	var numbers: Array = told if told is Array else []
	for at: int in range(0, numbers.size() - 1, 2):
		into[roundi(DictRead.to_float(numbers[at]))] = roundi(DictRead.to_float(numbers[at + 1]))


## People by race as saved.
static func people_from(data: Dictionary) -> Dictionary[String, int]:
	var people: Dictionary[String, int] = {}
	for race: Variant in data:
		people[str(race)] = maxi(DictRead.get_int(data, str(race)), 0)
	return people


## Rebuilds the regions of a map of [param tile_count] tiles; null when the data does not fit it.
static func from_dict(data: Dictionary, tile_count: int) -> RegionMap:
	var made: RegionMap = RegionMap.new()
	made.width = DictRead.get_int(data, "width")
	made.seabed = data.has("rock")
	made.rock = DictRead.get_int(data, "rock", -1)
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
		# Saves from before the ocean had regions say nothing.
		region.ocean = numbers.size() > 9 and numbers[9] == 1
		made.list.append(region)
	var runs: PackedInt32Array = _numbers(DictRead.get_array(data, "runs"))
	for at: int in range(0, runs.size() - 1, 2):
		if runs[at + 1] < 0 or runs[at + 1] >= made.list.size() or made.tiles.size() + runs[at] > tile_count:
			return null
		var run: PackedInt32Array = PackedInt32Array()
		run.resize(runs[at])
		run.fill(runs[at + 1])
		made.tiles.append_array(run)
	if made.tiles.size() != tile_count or made.width <= 0:
		return null
	for told: Dictionary in DictRead.get_dict_array(data, "strength"):
		var levels: PackedByteArray = PackedByteArray()
		levels.resize(tile_count)
		for key: Variant in told:
			var region: int = str(key).to_int()
			if region < 0 or region >= made.list.size():
				return null
			var here: PackedByteArray = Marshalls.base64_to_raw(DictRead.get_string(told, str(key)))
			var of_region: PackedInt32Array = made.tiles_of(region)
			if here.size() != of_region.size():
				return null
			for index: int in here.size():
				levels[of_region[index]] = mini(here[index], 100)
		made.fit(made.strength.size() + 1)
		made.set_strength(made.strength.size() - 1, levels)
	# Saves from before regions had people say nothing.
	var people: Array = DictRead.get_array(data, "people")
	if people.size() == made.list.size():
		made.peopled = true
		for index: int in people.size():
			var told: Array = people[index] if people[index] is Array else []
			if told.size() < 3:
				return null
			var free: Dictionary = told[0] if told[0] is Dictionary else {}
			var grown: Dictionary = told[1] if told[1] is Dictionary else {}
			made.list[index].free = people_from(free)
			made.list[index].grown = people_from(grown)
			# Saves from before food have twice the number at the start: the most a region could hold.
			made.list[index].start = floori(DictRead.to_float(told[2]) / 2.0)
			if told.size() > 5:
				made.list[index].start = roundi(DictRead.to_float(told[4]))
				made.list[index].fed = roundi(DictRead.to_float(told[5], 100.0))
			# Saves from before the classes have neither moods nor elites.
			if told.size() > 9:
				var elites: Dictionary = told[7] if told[7] is Dictionary else {}
				var moods: Dictionary = told[8] if told[8] is Dictionary else {}
				made.list[index].hungry = roundi(DictRead.to_float(told[6]))
				made.list[index].elites = people_from(elites)
				made.list[index].moods = ClassMood.read(moods)
				made.list[index].obeys = roundi(DictRead.to_float(told[9]))
			if told.size() > 11 and told[10] is Array:
				var rulers: Array = told[10]
				made.list[index].ruled = _numbers(rulers)
				made.list[index].moved = roundi(DictRead.to_float(told[11]))
			if told.size() > 12 and told[12] is Array:
				var races: Array = told[12]
				for race: Variant in races:
					made.list[index].bound.append(str(race))
			if told.size() > 13:
				_read_pairs(told[13], made.list[index].corruption)
			if told.size() > 14:
				_read_pairs(told[14], made.list[index].eaten_by)
			if told.size() > 15 and told[15] is Array:
				var orders: Array = told[15]
				if orders.size() >= 3:
					_read_pairs(orders[0], made.list[index].known)
					_read_pairs(orders[1], made.list[index].comes)
					_read_pairs(orders[2], made.list[index].struck)
				if orders.size() > 3:
					_read_pairs(orders[3], made.list[index].masked)
			# Saves from before the numbers were remembered have none.
			if told.size() > 3 and told[3] is Array:
				var before: Array = told[3]
				made.list[index].history = _numbers(before)
	return made


static func _numbers(raw: Array) -> PackedInt32Array:
	var numbers: PackedInt32Array = PackedInt32Array()
	numbers.resize(raw.size())
	for index: int in raw.size():
		numbers[index] = roundi(DictRead.to_float(raw[index]))
	return numbers
