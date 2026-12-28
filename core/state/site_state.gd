class_name SiteState
extends RefCounted
## One site on the map (citadel, village, lair...) and who holds it.

## Counts every change of any site's kind, tile or owner, so [GameState]'s indexes know to rebuild.
static var changes: int = 0
## Some site was hidden since the program started: only then are they looked for.
static var any_hidden: bool = false
## The same for docks a ritual hides ([member cloaked]).
static var any_cloaked: bool = false
## The sites of the last changes, one entry a change, so those indexes can file these anew instead of all (as [ArmyState] does). The first entry is
## change number [member _logged_from] + 1. Whoever raises [member changes] by hand is not in it: then the indexes are made whole.
static var _log: Array[SiteState] = []
static var _logged_from: int = 0
## So many changes are remembered at most.
const LOG_MOST: int = 1024

var id: int = 0
## Which entry of data/sites.json this site is.
var def_id: String = "":
	set(value):
		def_id = value
		_changed()
## Set it whole (never change its parts): setting it keeps [GameState]'s tile index right.
var pos: WorldPos = WorldPos.new():
	set(value):
		pos = value
		_changed()
## Player id of the owner, or [constant GameState.NOBODY].
var owner: int = GameState.NOBODY:
	set(value):
		owner = value
		_changed()
## Its own name ([TownNames]); "" for one called by its kind.
var name: String = ""
## Turn this site last recruited on, or a pool of a cult got its offering ([Cult]); -1 for never.
var recruited_turn: int = -1
## Groups recruited here on [member recruited_turn].
var recruited_count: int = 0
## Turn a ship was last built here ([BuildShipCommand]); -1 for never.
var ship_turn: int = -1
## Months since a lair last grew.
var lair_age: int = 0
## Its loot (data/sites.json "loot") has been rolled; it is only rolled once.
var looted: bool = false
## An item hidden here that whoever takes the place finds ([Relics]); "" for none.
var treasure: String = ""
## The sites (ids) those of a camp remember as worth a raid, the last one first ([Bands]).
var remembers: Array[int] = []
## A camp that grows by what its raiders bring home ([Broods]): the food it has, all it ever ate, and what it saves for ("" for nothing yet).
var store: int = 0
var eaten: int = 0
var raising: String = ""
## A nest of a swarm ([Hive]): its eggs, and for how many months a royal egg has been fed.
var eggs: int = 0
var royal: int = 0
## How many months the food of a place that lives on caravans lasts ([Caravans]); from 0 down how long it has had none, [constant NO_LARDER] for all others.
var larder: int = NO_LARDER
## The month by which its caravan should be back ([Caravans]); 0: none is out.
var due: int = 0
## Its people fled when it was taken: nobody replaces its guards until settlers come ([Settlers]).
var emptied: bool = false
## A camp that has been cleared once: its bounty is paid only the first time ([ConquestRules]).
var cleared: bool = false
## Whoever offered their service here ([member SiteTraitDef.offer]) was hired.
var offer_taken: bool = false
## Months it has been held, for sites that run dry ([member SiteDef.dry_every]).
var worked: int = 0
## It rumbles: it erupts when this month ends ([Perils]).
var rumbling: bool = false
## Months until it is built; 0 when it stands ([BuildCommand]).
var building: int = 0
## Months until it has grown into the next larger settlement; 0 when it does not grow ([GrowCommand]).
var growing: int = 0
## The people working there, by race ([Population]).
var workers: Dictionary[String, int] = {}
## The captives there, by race, who slowly become what those who hold them are ([Horde]).
var captives: Dictionary[String, int] = {}
## For how many months more the captives there drink changed water ([Cult]).
var water: int = 0
## Nobody but its holder knows of it ([Infiltration]).
var hidden: bool = false:
	set(value):
		hidden = value
		any_hidden = any_hidden or value
		_changed()
## A ritual hides this dock from everybody else until somebody comes near ([Veil]). Unlike a [member hidden] site it is ruled like any other.
var cloaked: bool = false:
	set(value):
		cloaked = value
		any_cloaked = any_cloaked or value
		_changed()
## Cultists of others who hide in this town ([Infiltration]).
var agents: Array[AgentState] = []
## A false light ([Cult]): the fleets (army id) that follow it, and for how many months; -1: it woke, and does not look again while it is near.
var lured: Dictionary[int, int] = {}
## What a building of a cult does with its captives ([CultOrderCommand]); "": what it was built for.
var order: String = ""
## Its holder closed it: it takes no workers by itself ([Migration]).
var shut: bool = false
## How many percent of its last upkeep was paid ([Provision]).
var kept: int = 100
## Months until it is gone, for what does not last ([Abyss]); 0 for every other site.
var lasts: int = 0
## For a gate: the tile at its other end, on another world. Null for every other site.
var link: WorldPos = null


const NO_LARDER: int = -100


## Whether player [param viewer] knows nothing of it although it may be in their sight.
func unseen_by(viewer: int) -> bool:
	return owner != viewer and (hidden or cloaked)


## It left the game ([method GameState.remove_site]).
func gone() -> void:
	_changed()


func _changed() -> void:
	if _logged_from + _log.size() != changes or _log.size() >= LOG_MOST:
		_log.clear()
		_logged_from = changes
	changes += 1
	_log.append(self)


## The sites changed since change number [param since], some maybe more than once; null when that is not known any more.
static func changed_since(since: int) -> Variant:
	if since < _logged_from or _logged_from + _log.size() != changes:
		return null
	return _log.slice(since - _logged_from)


static func create(site_id: int, def: SiteDef, at: WorldPos) -> SiteState:
	var site: SiteState = SiteState.new()
	site.id = site_id
	site.def_id = def.id
	site.pos = at
	return site


## Recruitment slots left this month at a site with [param slots] per month.
func slots_left(slots: int, turn: int) -> int:
	return slots - (recruited_count if recruited_turn == turn else 0)


func worker_count() -> int:
	var count: int = 0
	for race: String in workers:
		count += workers[race]
	return count


func to_dict() -> Dictionary:
	var data: Dictionary = {"id": id, "def": def_id, "pos": pos.to_dict(), "owner": owner, "recruited": recruited_turn, "recruited_count": recruited_count, "lair_age": lair_age}
	if not name.is_empty():
		data["name"] = name
	if looted:
		data["looted"] = true
	if ship_turn >= 0:
		data["ship"] = ship_turn
	if not treasure.is_empty():
		data["treasure"] = treasure
	if not remembers.is_empty():
		data["remembers"] = remembers.duplicate()
	if eaten > 0:
		data["store"] = store
		data["eaten"] = eaten
		data["raising"] = raising
	if cleared:
		data["cleared"] = true
	if eggs > 0:
		data["eggs"] = eggs
	if royal > 0:
		data["royal"] = royal
	if due > 0:
		data["due"] = due
	if larder != NO_LARDER:
		data["larder"] = larder
	if emptied:
		data["emptied"] = true
	if offer_taken:
		data["offer_taken"] = true
	if worked > 0:
		data["worked"] = worked
	if rumbling:
		data["rumbling"] = true
	if building > 0:
		data["building"] = building
	if growing > 0:
		data["growing"] = growing
	if not workers.is_empty():
		data["workers"] = workers.duplicate()
	if not captives.is_empty():
		data["captives"] = captives.duplicate()
	if water > 0:
		data["water"] = water
	if hidden:
		data["hidden"] = true
	if cloaked:
		data["cloaked"] = true
	if not agents.is_empty():
		data["agents"] = agents.map(func(agent: AgentState) -> Dictionary: return agent.to_dict())
	if not lured.is_empty():
		var fleets: Array = []
		for fleet: int in lured:
			fleets.append([fleet, lured[fleet]])
		data["lured"] = fleets
	if not order.is_empty():
		data["order"] = order
	if shut:
		data["shut"] = true
	if lasts > 0:
		data["lasts"] = lasts
	if kept != 100:
		data["kept"] = kept
	if link != null:
		data["link"] = link.to_dict()
	return data


## What is always written of a site; most in a new game have nothing else to tell.
const ALWAYS: Array = ["id", "def", "pos", "owner", "recruited", "recruited_count", "lair_age"]


static func from_dict(data: Dictionary) -> SiteState:
	var site: SiteState = SiteState.new()
	site.id = DictRead.get_int(data, "id")
	site.def_id = DictRead.get_string(data, "def")
	site.pos = WorldPos.from_dict(DictRead.get_dict(data, "pos"))
	site.owner = DictRead.get_int(data, "owner", GameState.NOBODY)
	site.name = DictRead.get_string(data, "name")
	site.recruited_turn = DictRead.get_int(data, "recruited", -1)
	site.recruited_count = DictRead.get_int(data, "recruited_count")
	site.lair_age = DictRead.get_int(data, "lair_age")
	if data.size() == ALWAYS.size() and data.has_all(ALWAYS):
		return site
	site.looted = DictRead.get_bool(data, "looted", false)
	site.ship_turn = DictRead.get_int(data, "ship", -1)
	site.treasure = DictRead.get_string(data, "treasure")
	site.offer_taken = DictRead.get_bool(data, "offer_taken", false)
	site.store = maxi(DictRead.get_int(data, "store"), 0)
	site.eaten = maxi(DictRead.get_int(data, "eaten"), 0)
	site.raising = DictRead.get_string(data, "raising")
	site.eggs = maxi(DictRead.get_int(data, "eggs"), 0)
	site.royal = maxi(DictRead.get_int(data, "royal"), 0)
	site.due = maxi(DictRead.get_int(data, "due"), 0)
	site.larder = DictRead.get_int(data, "larder", NO_LARDER)
	site.emptied = DictRead.get_bool(data, "emptied", false)
	site.cleared = DictRead.get_bool(data, "cleared", false)
	site.worked = maxi(DictRead.get_int(data, "worked"), 0)
	site.rumbling = DictRead.get_bool(data, "rumbling", false)
	for site_id: Variant in DictRead.get_array(data, "remembers"):
		site.remembers.append(roundi(DictRead.to_float(site_id)))
	site.building = maxi(DictRead.get_int(data, "building"), 0)
	site.growing = maxi(DictRead.get_int(data, "growing"), 0)
	site.workers = RegionMap.people_from(DictRead.get_dict(data, "workers"))
	site.water = maxi(DictRead.get_int(data, "water"), 0)
	if data.has("hidden"):
		site.hidden = true
	if data.has("cloaked"):
		site.cloaked = true
	for agent: Dictionary in DictRead.get_dict_array(data, "agents"):
		site.agents.append(AgentState.from_dict(agent))
	for entry: Variant in DictRead.get_array(data, "lured"):
		var pair: Array = entry if entry is Array else []
		if pair.size() == 2:
			site.lured[roundi(DictRead.to_float(pair[0]))] = roundi(DictRead.to_float(pair[1]))
	site.order = DictRead.get_string(data, "order")
	site.captives = RegionMap.people_from(DictRead.get_dict(data, "captives"))
	site.shut = DictRead.get_bool(data, "shut", false)
	site.kept = clampi(DictRead.get_int(data, "kept", 100), 0, 100)
	site.lasts = maxi(DictRead.get_int(data, "lasts"), 0)
	if data.has("link"):
		site.link = WorldPos.from_dict(DictRead.get_dict(data, "link"))
	return site
