class_name BandState
extends RefCounted
## What a group of independents that moves over the map is up to ([Bands]). Guards of a site have none: they stay.

## Looks for sites to raid.
const RAID: String = "raid"
## Goes back to its camp.
const HOME: String = "home"
## Walks from one of its kind's camps to another.
const PATROL: String = "patrol"
## Brings a queen to where a new camp will be.
const QUEEN: String = "queen"
## Comes out of its camp to hunt, and goes home full or after some months ([member BandDef.hunts]).
const PROWL: String = "prowl"
## Merchants on their way to where they sell what they carry ([Merchants]).
const TRADE: String = "trade"
## Gatherers of an NPC faction ([Gatherers]): they rest at home, or go to a site and work there.
const REST: String = "rest"
const GATHER: String = "gather"
## Mad ones on their way to the Drowned Ruins ([Madness]).
const LURED: String = "lured"
## Wanders without aim (animals).
const WANDER: String = "wander"

## Which entry of data/bands.json it is.
var def_id: String = ""
## The site id of its camp; -1 for none.
var home: int = -1
var errand: String = RAID
## Where it is going; null when it has not decided.
var goal: WorldPos = null
## The way there, planned once: the tiles from where it set out to its goal, and which of them it stands on.
var route: Array[Vector2i] = []
var at: int = 0
## Months in a row it got no nearer to its goal, or found none.
var idle: int = 0
## Where the [Director] whispered there might be something, while it has no goal of its own; null for nowhere.
var whisper: WorldPos = null
## The site (id) it is after, as the [Director] knows it; the band itself may have heard of it only roughly. -1 for none.
var mark: int = -1
## How many months it has looked around there.
var looked: int = 0
## How many months in a row the way was closed to raiders ([Vengeance]).
var idled: int = 0
## The sites (ids) it remembers as worth a raid, the last one first.
var known: Array[int] = []
## The sites (ids) it found too strong or not worth it any more since it left its camp.
var warned: Array[int] = []
## Which of its camp's raiding parties it is ([member SiteDef.parties]).
var party: int = 0
## Animals that hunt ([member BandDef.hunts]): months since their last meal.
var hunger: int = 0
## What gatherers carry home, by resource ([Gatherers]).
var goods: Dictionary[String, int] = {}
## How many people a band of refugees or settlers is ([Settlers]).
var folk: int = 0
## The people it drags along, by race, and the region where it takes them (-1: none; [Horde]).
var captives: Dictionary[String, int] = {}
var region: int = -1
## The food it carries home ([Broods]).
var food: int = 0
## Where it leaves the world it is on, up out of the sea or down into it, on its way to a goal on the other; null when it needs none.
var door: WorldPos = null
## Where the ships lie that pirates left to go ashore ([Pirates]); null while they are aboard.
var ships: WorldPos = null
## The player who took its camp; -1 for nobody.
var grudge: int = -1


static func create(band_id: String, home_site: int, with_errand: String) -> BandState:
	var band: BandState = BandState.new()
	band.def_id = band_id
	band.home = home_site
	band.errand = with_errand
	return band


## Where it walks to: its goal, else where a whisper sends it; null when it knows of nothing.
func aim() -> WorldPos:
	return goal if goal != null else whisper


## Listens no more to what was whispered.
func forget_whisper() -> void:
	whisper = null
	looked = 0
	mark = -1


## Remembers site [param site_id] as worth a raid, at most [param most] of them.
func remember(site_id: int, most: int) -> void:
	warned.erase(site_id)
	known.erase(site_id)
	known.push_front(site_id)
	known.resize(mini(known.size(), most))


## Site [param site_id] was not worth it after all: it goes there no more, and warns its camp.
func warn(site_id: int) -> void:
	known.erase(site_id)
	if not warned.has(site_id):
		warned.append(site_id)


## Forgets the way it was going.
func lose_way() -> void:
	route.clear()
	door = null
	at = 0


func to_dict() -> Dictionary:
	var data: Dictionary = {"def": def_id, "home": home, "errand": errand, "idle": idle}
	if goal != null:
		data["goal"] = goal.to_dict()
	if whisper != null:
		data["whisper"] = whisper.to_dict()
		data["looked"] = looked
	if looked > 0:
		data["looked"] = looked
	if idled > 0:
		data["idled"] = idled
	if mark >= 0:
		data["mark"] = mark
	if not known.is_empty():
		data["known"] = known.duplicate()
	if not warned.is_empty():
		data["warned"] = warned.duplicate()
	if party > 0:
		data["party"] = party
	if grudge >= 0:
		data["grudge"] = grudge
	if hunger > 0:
		data["hunger"] = hunger
	if not goods.is_empty():
		data["goods"] = goods.duplicate()
	if folk > 0:
		data["folk"] = folk
	if not captives.is_empty():
		data["captives"] = captives.duplicate()
	if region >= 0:
		data["region"] = region
	if food > 0:
		data["food"] = food
	if ships != null:
		data["ships"] = ships.to_dict()
	if door != null:
		data["door"] = door.to_dict()
	if not route.is_empty():
		var cells: Array[int] = []
		for cell: Vector2i in route:
			cells.append(cell.x)
			cells.append(cell.y)
		data["route"] = cells
		data["at"] = at
	return data


static func from_dict(data: Dictionary) -> BandState:
	var band: BandState = BandState.create(DictRead.get_string(data, "def"), DictRead.get_int(data, "home", -1), DictRead.get_string(data, "errand", RAID))
	band.idle = DictRead.get_int(data, "idle")
	if data.has("goal"):
		band.goal = WorldPos.from_dict(DictRead.get_dict(data, "goal"))
	if data.has("whisper"):
		band.whisper = WorldPos.from_dict(DictRead.get_dict(data, "whisper"))
		band.looked = DictRead.get_int(data, "looked")
	band.looked = DictRead.get_int(data, "looked")
	band.idled = DictRead.get_int(data, "idled")
	for site_id: Variant in DictRead.get_array(data, "known"):
		band.known.append(roundi(DictRead.to_float(site_id)))
	for site_id: Variant in DictRead.get_array(data, "warned"):
		band.warned.append(roundi(DictRead.to_float(site_id)))
	band.party = DictRead.get_int(data, "party")
	band.mark = DictRead.get_int(data, "mark", -1)
	band.grudge = DictRead.get_int(data, "grudge", -1)
	band.hunger = DictRead.get_int(data, "hunger")
	var carried: Dictionary = DictRead.get_dict(data, "goods")
	for good: Variant in carried:
		band.goods[str(good)] = DictRead.get_int(carried, str(good))
	band.folk = maxi(DictRead.get_int(data, "folk"), 0)
	band.captives = RegionMap.people_from(DictRead.get_dict(data, "captives"))
	band.region = DictRead.get_int(data, "region", -1)
	band.food = DictRead.get_int(data, "food")
	if data.has("ships"):
		band.ships = WorldPos.from_dict(DictRead.get_dict(data, "ships"))
	if data.has("door"):
		band.door = WorldPos.from_dict(DictRead.get_dict(data, "door"))
	var cells: Array = DictRead.get_array(data, "route")
	for index: int in range(0, cells.size() - 1, 2):
		band.route.append(Vector2i(roundi(DictRead.to_float(cells[index])), roundi(DictRead.to_float(cells[index + 1]))))
	band.at = DictRead.get_int(data, "at")
	return band
