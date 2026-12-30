class_name PlayerState
extends RefCounted
## One player (human or AI): their faction, stockpiles, what they have learned and how near they are to winning.

var id: int = 0
var name: String = ""
var faction_id: String = ""
var is_ai: bool = false
## Stockpiled resources by id, e.g. gold and iron.
var resources: Dictionary[String, int] = {}
## Out of the game: no army and no site to recruit one.
var eliminated: bool = false
## Secrets learned (data/secrets.json), in the order learned.
var secrets: PackedStringArray = PackedStringArray()
## Rituals cast that may be cast only once.
var rituals_done: PackedStringArray = PackedStringArray()
## Months in a row each way to win (data/victory.json id) has been met at the month's end; missing = 0.
var goal_months: Dictionary[String, int] = {}
## Mercenary offers (data/mercenaries.json ids) open to them this month.
var offers: PackedStringArray = PackedStringArray()
## An NPC faction's seat ([NpcFactions]): it takes no turns and does not play to win.
var npc: bool = false
## An NPC faction's patrols: army id -> the id of the site it is walking to (-1 for none yet).
var patrols: Dictionary[int, int] = {}
## A subject of an NPC faction ([Imperium]): its favor, whether it lost its title (a noble), the month each
## service may next be asked (service -> month), the overlord's armies serving it (army id -> the month they go
## back), and the gold it paid in taxes last month.
var favor: int = 0
var noble: bool = false
var ready_at: Dictionary[String, int] = {}
var loans: Dictionary[int, int] = {}
var taxed: int = 0
## Its damage ledger: month -> value of what it took from its overlord or fellow subjects that month.
var damage: Dictionary[int, int] = {}
## Compensation its overlord demands, in gold (0: none), and the month by which it must be paid.
var owed: int = 0
var owed_by: int = 0
## Declared a rebel for good: it serves nobody now, and its overlord hunts it.
var rebel: bool = false
## An NPC overlord's open decrees ([Decrees]) and the month its ruler issues the next.
var decrees: Array[DecreeState] = []
var next_decree: int = 0
## What the Game Director remembers of them ([Director]; human players only).
var director: DirectorState = null
## An NPC faction with a dynasty ([Dynasty]): the month its next queen is crowned while the throne is empty (0: it is not), and whether nobody is
## left to rule. And the places where it looked for its lost treasure already ([Relics]; site ids).
var crowned_at: int = 0
var fallen: bool = false
var searched: Array[int] = []
## An NPC faction that guards its land: the armies it told to leave, and how near to its heart they were then ([Heartland]); the armies it raised the alarm
## for, and since which month ([Alarm]). And those of its own that are called this month, worked out anew each month and not saved.
var warned: Dictionary[int, int] = {}
var alarms: Dictionary[int, int] = {}
var called: Dictionary[int, bool] = {}
## The site it started on or was given (a senator's villa); -1 for none.
var home_site: int = -1
## A subject's Senate record ([Senate]): meetings missed in a row, and its vote on the coming proposal ("for",
## "against", or "" for none yet).
var missed_senate: int = 0
var vote: String = ""
## An NPC overlord's Senate: the month it meets next and the proposal it will vote on; tax relief in force
## ([member relief] points off every subject's tax until month [member relief_until]).
var senate_at: int = 0
var proposal: String = ""
var relief: int = 0
var relief_until: int = 0
## An NPC subject's feud ([NpcSenators]): the site its patrol marches on (-1 for none), and the month it gives up.
var feud: int = -1
var feud_until: int = 0
## The player its last feud was against (-1 for none) and the month it began: striking back at it is not damage
## in that player's ledger for a ledger's length.
var feud_against: int = -1
var feud_began: int = 0
## The fog of war ([Sight]; human players only): the tiles explored, one mask per world, and the sites known: site id
## -> the owner it had when last seen.
var explored: Array[PackedByteArray] = []
var known_sites: Dictionary[int, int] = {}
## Tiles (x, y, world) with a cross on this player's map: something is buried there ([Treasures]).
var marks: Array[Vector3i] = []
## How much of the stores armies, regions and buildings get each month and who comes first: (percent, rank) by key
## ([method Provision.setting]).
var shares: Dictionary[String, Vector2i] = {}
## The classes of their people ([Classes]): the unit id of the ruler (0: dead, [constant UNKNOWN_RULER]: never looked at),
## the taxes set by class, how leaders, soldiers and slaves feel, and the wages of last month: percent of what was owed,
## and hundredths of gold.
var ruler: int = UNKNOWN_RULER
var taxes: Dictionary[String, int] = {}
## How people of other races live under it (race -> standing, [Governance]), and the month each was last set.
var standings: Dictionary[String, String] = {}
var standings_set: Dictionary[String, int] = {}
## The races that are kin through a marriage ([Marriage]), and the faction (id) whose queen it was.
var kin: Dictionary[String, String] = {}
## How often its caravans were lost lately, so how big the next ones are, and the month of the last loss ([Caravans]).
var caravan_step: int = 0
var caravan_lost: int = 0
## An NPC faction's memory of who harassed it: player -> how much, when and where last ([Vengeance]).
var wrongs: Dictionary[int, int] = {}
var wronged_when: Dictionary[int, int] = {}
var wronged_at: Dictionary[int, WorldPos] = {}
## The guild of merchants: the players it never trades with again ([method Merchants.banned]).
var barred: Array[int] = []
## The pirates ([Pirates]): who paid to be left alone -> until which month; who has hired them against whom, and until which month (-1: nobody).
var tributes: Dictionary[int, int] = {}
var hired_by: int = -1
var hired_against: int = -1
var hired_until: int = 0
## The month in which they have a new cove, when they have lost all of them (0: they have some).
var cove_at: int = 0
## And whom they raided -> the last time.
var raided: Dictionary[int, int] = {}
## The towns of other races it rules send no caravans ([Caravans]).
var no_caravans: bool = false
var moods: Dictionary[String, ClassMood] = {}
var paid: int = 100
var wages: int = 0
## The rebellion this seat of rebels fights ([Rebellions]); null for everyone else.
var rebellion: RebellionState = null
## No rebellion breaks out against it before month [member calm_until]; its people rebel [member bold] percent faster until
## month [member bold_until], since it gave in to rebels.
var calm_until: int = 0
var bold: int = 0
var bold_until: int = 0
## Leaders who rebelled and gave up, until the player decides about them ([JudgeCommand]); how many of their leaders are traitors; and the
## month a usurper took their throne (0: never) ([Usurpers]).
var prisoners: Array[UnitState] = []
var traitors: int = 0
var usurped: int = 0
## The tiles in sight, worked out by [Sight] and not saved, and what they were worked out for.
var in_sight: Array[PackedByteArray] = []
var sight_key: Vector4i = Vector4i(-1, -1, -1, -1)

## A cult ([Cult]): the month from which on its Cube can come back (0: its hero carries it), and the experience the hero had last.
var cube_back: int = 0
var herald_xp: int = 0
## The last month of which this player has read how the stars stand ([Stars]); -1 for never.
var stars_until: int = -1
## Regions this player sees through the dreams of the people there (world, region, the last month; [method Sight.dream_of]).
var dreams: Array[Vector3i] = []

const UNKNOWN_RULER: int = -1


func to_dict() -> Dictionary:
	var data: Dictionary = {"id": id, "name": name, "faction": faction_id, "ai": is_ai, "resources": resources.duplicate(),
		"eliminated": eliminated, "secrets": secrets.duplicate(), "rituals_done": rituals_done.duplicate(),
		"goal_months": goal_months.duplicate(), "offers": offers.duplicate(), "npc": npc,
		"patrols": _pairs(patrols), "favor": favor, "noble": noble, "ready_at": ready_at.duplicate(), "loans": _pairs(loans),
		"taxed": taxed, "damage": _pairs(damage), "owed": owed, "owed_by": owed_by, "rebel": rebel,
		"decrees": decrees.map(func(decree: DecreeState) -> Dictionary: return decree.to_dict()), "next_decree": next_decree,
		"home_site": home_site, "missed_senate": missed_senate, "vote": vote, "senate_at": senate_at, "proposal": proposal,
		"relief": relief, "relief_until": relief_until, "feud": feud, "feud_until": feud_until,
		"feud_against": feud_against, "feud_began": feud_began,
		"explored": explored.map(_packed_mask), "known_sites": _pairs(known_sites), "shares": _shares_told(),
		"ruler": ruler, "taxes": taxes.duplicate(), "moods": ClassMood.told(moods), "paid": paid, "wages": wages}
	if not marks.is_empty():
		data["marks"] = marks.map(func(at: Vector3i) -> Array: return [at.x, at.y, at.z])
	if caravan_step > 0 or caravan_lost > 0:
		data["caravan_step"] = caravan_step
		data["caravan_lost"] = caravan_lost
	if not wrongs.is_empty():
		data["wrongs"] = _pairs(wrongs)
		data["wronged_when"] = _pairs(wronged_when)
	if not wronged_at.is_empty():
		var places: Array[Array] = []
		for by: int in wronged_at:
			places.append([by, wronged_at[by].cell.x, wronged_at[by].cell.y, wronged_at[by].world])
		data["wronged_at"] = places
	if not dreams.is_empty():
		data["dreams"] = dreams.map(func(dream: Vector3i) -> Array: return [dream.x, dream.y, dream.z])
	if stars_until >= 0:
		data["stars_until"] = stars_until
	if cube_back > 0 or herald_xp > 0:
		data["cube_back"] = cube_back
		data["herald_xp"] = herald_xp
	if not barred.is_empty():
		data["barred"] = barred.duplicate()
	if not tributes.is_empty():
		data["tributes"] = _pairs(tributes)
	if cove_at > 0:
		data["cove_at"] = cove_at
	if not raided.is_empty():
		data["raided"] = _pairs(raided)
	if hired_by >= 0:
		data["hired"] = [hired_by, hired_against, hired_until]
	if no_caravans:
		data["no_caravans"] = true
	if not kin.is_empty():
		data["kin"] = kin.duplicate()
	if not standings.is_empty():
		data["standings"] = standings.duplicate()
		data["standings_set"] = standings_set.duplicate()
	if director != null:
		data["director"] = director.to_dict()
	if rebellion != null:
		data["rebellion"] = rebellion.to_dict()
	if calm_until > 0:
		data["calm_until"] = calm_until
	if bold > 0:
		data["bold"] = bold
		data["bold_until"] = bold_until
	if not prisoners.is_empty():
		data["prisoners"] = prisoners.map(func(unit: UnitState) -> Dictionary: return unit.to_dict())
	if traitors > 0:
		data["traitors"] = traitors
	if usurped > 0:
		data["usurped"] = usurped
	if crowned_at > 0:
		data["crowned_at"] = crowned_at
	if fallen:
		data["fallen"] = true
	if not searched.is_empty():
		data["searched"] = searched.duplicate()
	if not warned.is_empty():
		data["warned"] = _pairs(warned)
	if not alarms.is_empty():
		data["alarms"] = _pairs(alarms)
	return data


## A mask of tiles as short text for saves, and back (empty when damaged).
static func _packed_mask(mask: PackedByteArray) -> String:
	return Marshalls.raw_to_base64(mask.compress(FileAccess.COMPRESSION_GZIP)) if not mask.is_empty() else ""


static func _unpacked_mask(text: String) -> PackedByteArray:
	return Marshalls.base64_to_raw(text).decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP) if not text.is_empty() else PackedByteArray()


func _shares_told() -> Dictionary:
	var told: Dictionary = {}
	for key: String in shares:
		told[key] = [shares[key].x, shares[key].y]
	return told


static func _pairs(source: Dictionary[int, int]) -> Array:
	var pairs: Array = []
	var ids: Array[int] = source.keys()
	ids.sort()
	for army_id: int in ids:
		pairs.append([army_id, source[army_id]])
	return pairs


static func _read_pairs(data: Dictionary, key: String) -> Dictionary[int, int]:
	var found: Dictionary[int, int] = {}
	for pair: Variant in DictRead.get_array(data, key):
		if typeof(pair) != TYPE_ARRAY:
			continue
		var both: Array = pair
		if both.size() == 2:
			found[roundi(DictRead.to_float(both[0]))] = roundi(DictRead.to_float(both[1]))
	return found


static func from_dict(data: Dictionary) -> PlayerState:
	var player: PlayerState = PlayerState.new()
	player.id = DictRead.get_int(data, "id")
	player.name = DictRead.get_string(data, "name")
	player.faction_id = DictRead.get_string(data, "faction")
	player.is_ai = DictRead.get_bool(data, "ai", false)
	player.npc = DictRead.get_bool(data, "npc", false)
	player.patrols = _read_pairs(data, "patrols")
	player.loans = _read_pairs(data, "loans")
	player.favor = DictRead.get_int(data, "favor")
	if data.has("director"):
		player.director = DirectorState.from_dict(DictRead.get_dict(data, "director"))
	player.noble = DictRead.get_bool(data, "noble", false)
	player.taxed = DictRead.get_int(data, "taxed")
	player.damage = _read_pairs(data, "damage")
	player.owed = DictRead.get_int(data, "owed")
	player.owed_by = DictRead.get_int(data, "owed_by")
	player.rebel = DictRead.get_bool(data, "rebel", false)
	for decree: Dictionary in DictRead.get_dict_array(data, "decrees"):
		player.decrees.append(DecreeState.from_dict(decree))
	player.next_decree = DictRead.get_int(data, "next_decree")
	player.home_site = DictRead.get_int(data, "home_site", -1)
	player.missed_senate = DictRead.get_int(data, "missed_senate")
	player.vote = DictRead.get_string(data, "vote")
	player.senate_at = DictRead.get_int(data, "senate_at")
	player.proposal = DictRead.get_string(data, "proposal")
	player.relief = DictRead.get_int(data, "relief")
	player.relief_until = DictRead.get_int(data, "relief_until")
	player.feud = DictRead.get_int(data, "feud", -1)
	player.feud_until = DictRead.get_int(data, "feud_until")
	player.feud_against = DictRead.get_int(data, "feud_against", -1)
	player.feud_began = DictRead.get_int(data, "feud_began")
	for mask: String in DictRead.get_string_array(data, "explored"):
		player.explored.append(_unpacked_mask(mask))
	player.known_sites = _read_pairs(data, "known_sites")
	for entry: Variant in DictRead.get_array(data, "marks"):
		var at: Array = entry if entry is Array else []
		if at.size() == 3:
			player.marks.append(Vector3i(roundi(DictRead.to_float(at[0])), roundi(DictRead.to_float(at[1])), roundi(DictRead.to_float(at[2]))))
	var told: Dictionary = DictRead.get_dict(data, "shares")
	for key: Variant in told:
		var both: Array = DictRead.get_array(told, str(key))
		if both.size() == 2:
			player.shares[str(key)] = Vector2i(roundi(DictRead.to_float(both[0])), roundi(DictRead.to_float(both[1])))
	player.ruler = DictRead.get_int(data, "ruler", UNKNOWN_RULER)
	player.moods = ClassMood.read(DictRead.get_dict(data, "moods"))
	player.paid = DictRead.get_int(data, "paid", 100)
	player.wages = DictRead.get_int(data, "wages")
	if data.has("rebellion"):
		player.rebellion = RebellionState.from_dict(DictRead.get_dict(data, "rebellion"))
	player.calm_until = DictRead.get_int(data, "calm_until")
	player.bold = DictRead.get_int(data, "bold")
	player.bold_until = DictRead.get_int(data, "bold_until")
	for told_unit: Dictionary in DictRead.get_dict_array(data, "prisoners"):
		player.prisoners.append(UnitState.from_dict(told_unit))
	player.traitors = maxi(DictRead.get_int(data, "traitors"), 0)
	player.usurped = maxi(DictRead.get_int(data, "usurped"), 0)
	player.crowned_at = maxi(DictRead.get_int(data, "crowned_at"), 0)
	player.fallen = DictRead.get_bool(data, "fallen", false)
	player.warned = _read_pairs(data, "warned")
	player.alarms = _read_pairs(data, "alarms")
	for site_id: Variant in DictRead.get_array(data, "searched"):
		player.searched.append(roundi(DictRead.to_float(site_id)))
	var ruled: Dictionary = DictRead.get_dict(data, "standings")
	for race: Variant in ruled:
		player.standings[str(race)] = DictRead.get_string(ruled, str(race))
	player.caravan_step = maxi(DictRead.get_int(data, "caravan_step"), 0)
	player.caravan_lost = DictRead.get_int(data, "caravan_lost")
	player.wrongs = _read_pairs(data, "wrongs")
	player.wronged_when = _read_pairs(data, "wronged_when")
	for entry: Variant in DictRead.get_array(data, "wronged_at"):
		var told_at: Array = entry if entry is Array else []
		if told_at.size() == 4:
			player.wronged_at[roundi(DictRead.to_float(told_at[0]))] = WorldPos.at(roundi(DictRead.to_float(told_at[3])),
				Vector2i(roundi(DictRead.to_float(told_at[1])), roundi(DictRead.to_float(told_at[2]))))
	player.cube_back = maxi(DictRead.get_int(data, "cube_back"), 0)
	for dreamt: Variant in DictRead.get_array(data, "dreams"):
		var dream: Array = dreamt if dreamt is Array else []
		if dream.size() == 3:
			player.dreams.append(Vector3i(roundi(DictRead.to_float(dream[0])), roundi(DictRead.to_float(dream[1])), roundi(DictRead.to_float(dream[2]))))
	player.stars_until = DictRead.get_int(data, "stars_until", -1)
	player.herald_xp = maxi(DictRead.get_int(data, "herald_xp"), 0)
	for who: Variant in DictRead.get_array(data, "barred"):
		player.barred.append(roundi(DictRead.to_float(who)))
	player.tributes = _read_pairs(data, "tributes")
	player.raided = _read_pairs(data, "raided")
	player.cove_at = maxi(DictRead.get_int(data, "cove_at"), 0)
	var hired: Array = DictRead.get_array(data, "hired")
	if hired.size() == 3:
		player.hired_by = roundi(DictRead.to_float(hired[0]))
		player.hired_against = roundi(DictRead.to_float(hired[1]))
		player.hired_until = roundi(DictRead.to_float(hired[2]))
	player.no_caravans = DictRead.get_bool(data, "no_caravans", false)
	var related: Dictionary = DictRead.get_dict(data, "kin")
	for race: Variant in related:
		player.kin[str(race)] = DictRead.get_string(related, str(race))
	var ruled_since: Dictionary = DictRead.get_dict(data, "standings_set")
	for race: Variant in ruled_since:
		player.standings_set[str(race)] = DictRead.get_int(ruled_since, str(race))
	var set_taxes: Dictionary = DictRead.get_dict(data, "taxes")
	for key: Variant in set_taxes:
		player.taxes[str(key)] = clampi(DictRead.get_int(set_taxes, str(key)), 0, 100)
	var ready: Dictionary = DictRead.get_dict(data, "ready_at")
	for key: Variant in ready.keys():
		player.ready_at[str(key)] = DictRead.get_int(ready, str(key))
	player.eliminated = DictRead.get_bool(data, "eliminated", false)
	player.secrets = DictRead.get_string_array(data, "secrets")
	player.rituals_done = DictRead.get_string_array(data, "rituals_done")
	player.offers = DictRead.get_string_array(data, "offers")
	var goals: Dictionary = DictRead.get_dict(data, "goal_months")
	for key: Variant in goals.keys():
		player.goal_months[str(key)] = DictRead.get_int(goals, str(key))
	var stock: Dictionary = DictRead.get_dict(data, "resources")
	for key: Variant in stock.keys():
		var resource_id: String = str(key)
		player.resources[resource_id] = DictRead.get_int(stock, resource_id)
	return player
