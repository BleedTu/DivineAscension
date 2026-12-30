class_name FactionDef
extends RefCounted
## One playable faction from data/factions.json.

## How bands of the faction fetch goods from sites that are not its own ([Gatherers]).
class Gathering:
	## Its entry in data/bands.json (its name).
	var band: String = ""
	var count: int = 1
	## Unit id -> how many; mostly no soldiers.
	var units: Dictionary[String, int] = {}
	## The kinds of its own sites where they live, in order of preference, and the kinds of sites where they gather.
	var from: PackedStringArray = PackedStringArray()
	var sites: PackedStringArray = PackedStringArray()
	## How many months they stay at one, and how many they rest at home before they set out again: [least, most].
	var stay: Vector2i = Vector2i(3, 4)
	var rest: Vector2i = Vector2i(4, 12)

## Bands of the faction that hunt on a certain ground ([Warbands]).
class Warband:
	## Its entry in data/bands.json (its name).
	var band: String = ""
	## What a band can be made of (unit id -> how many), one of these at random.
	var packs: Array[Dictionary] = []
	## The kinds of its own sites where they live: a band for each such site, or one in all.
	var from: PackedStringArray = PackedStringArray()
	var each: bool = false
	## The terrain they hunt on, within so many tiles of their home (or of the site they raid).
	var ground: PackedStringArray = PackedStringArray()
	var radius: int = 8
	## How much stronger than what they attack they must be.
	var odds: float = 1.2
	## Months out hunting, and months at home between: [least, most].
	var stay: Vector2i = Vector2i(6, 12)
	var rest: Vector2i = Vector2i(1, 2)
	## A raid: only against the faction with this id, around its nearest site. "" for hunters of everybody.
	var against: String = ""
	## Whether they take sites of enemies on their ground.
	var takes_sites: bool = false
	## It looks for the faction's lost treasure ([Relics]) instead of raiding the nearest place.
	var searches: bool = false
	## Guards of their home and the land around it: they leave animals alone that hunt nobody.
	var watch: bool = false

## Its rulers ([Dynasty]): the units a queen and an heir are, the site where they are crowned, and how many months the throne stands empty:
## [least, most].
class Line:
	var queen: String = ""
	var heir: String = ""
	var palace: String = ""
	var months: Vector2i = Vector2i(2, 4)

## A treasure it lost ([Relics]): the item, the site it belongs to, the kinds of site one of which hides it, and the standing whoever brings it
## back wins.
class Relic:
	var item: String = ""
	var temple: String = ""
	var hidden_in: PackedStringArray = PackedStringArray()
	var standing: int = 50

var id: String = ""
var name: String = ""
## Placeholder colour for tokens and borders.
var color: Color = Color.WHITE
## Unit id of the starting commander.
var commander: String = ""
## Starting troops as unit id -> count, in file order.
var start_units: Dictionary[String, int] = {}
## Troops that stand guard at its home at the start instead of going with its commander, likewise.
var start_guard: Dictionary[String, int] = {}
var start_resources: Dictionary[String, int] = {}
## Units this faction can recruit at its sites (commanders included).
var recruits: PackedStringArray = PackedStringArray()
## The builders each of its players starts with, in games with regions ([method Builders.start]): unit ids.
var start_builders: PackedStringArray = PackedStringArray()
## The faction's own resources collected each month from the sites it holds: site id -> resource id -> amount.
var gathers: Dictionary[String, Dictionary] = {}
## How it stands with other factions when a game starts ([Relations]): faction id -> level (irredeemable,
## hostile, friendly, allied; neutral when not named).
var relations: Dictionary[String, String] = {}
## An NPC faction ([NpcFactions]): not chosen by players; it joins every game that has one of its [member worlds],
## owns the sites that name it, keeps their posts manned from its own treasury and takes no turns.
var npc: bool = false
## Serving an NPC overlord ([Imperium]): the Senator under the Empire; null for a free faction.
var subject: SubjectDef = null
## How its ruler issues decrees to its subjects ([Decrees]); null for none.
var decrees: DecreesDef = null
## The coalitions of its subjects and its Senate ([Coalitions], [Senate]); null for none.
var coalitions: CoalitionsDef = null
var senate: SenateDef = null
## An NPC faction with a seat for every site of kind [member seat_site] (the NPC senators, one per villa),
## named from [member seat_names] in turn; empty for one seat.
var seat_site: String = ""
var seat_names: PackedStringArray = PackedStringArray()
## NPC subjects only: how they start feuds with fellow subjects ([NpcSenators]): the percent chance a month, how
## far the target's home may be, how much stronger their patrol must be, and months before they give up.
var feud_chance: int = 0
var feud_within: int = 12
var feud_odds: float = 1.5
var feud_months: int = 12
## It serves a god through what its hero carries; null for everyone else.
var cult: CultDef = null
## Whether it is picked by itself as the opponent in a new game.
var rival: bool = true
## The site its players start on instead of the world's (the Senator's villa); "" for the world's.
var start_site: String = ""
var worlds: PackedStringArray = PackedStringArray()
## What it pays for a unit when it is not the unit's own cost (unit id -> resource -> amount).
var prices: Dictionary[String, Dictionary] = {}
## NPC factions: how many patrols it keeps walking its lands, what each is made of (unit id -> count), and the
## kinds of its sites where a new one is raised, in order of preference.
var patrol_count: int = 0
var patrol_units: Dictionary[String, int] = {}
var patrol_from: PackedStringArray = PackedStringArray()
## A guild of merchants ([Merchants]); null for everyone else. And an NPC faction that is only in games where a site names it.
var trade: TradeDef = null
var needs_site: bool = false
## How pirates live ([Pirates]); null for everyone else.
var piracy: PiracyDef = null
## Its bands that gather elsewhere; null for none.
var gathering: Gathering = null
## Its bands that hunt.
var warbands: Array[Warband] = []
## At war with everybody from the start and for good.
var hostile_to_all: bool = false
## Whoever attacks it once (not whom it attacks itself) is its enemy for good ([constant Relations.IRREDEEMABLE]); its patrols then go for their sites on its world too.
var never_forgives: bool = false
## Null for those without. And whether each soldier it pays for comes from the people of its race ([method NpcFactions.take_people]).
var dynasty: Line = null
var relic: Relic = null
var from_people: bool = false
## How its people live and defend their land; null for those without.
var realm: RealmDef = null
## It is never born and grows only by turning others; null for everyone else.
var horde: HordeDef = null
## Its patrols attack every army with a unit of one of these tags, whatever its owner's standing.
var hates: PackedStringArray = PackedStringArray()


static func from_dict(data: Dictionary, errors: PackedStringArray) -> FactionDef:
	var def: FactionDef = FactionDef.new()
	def.id = DictRead.get_string(data, "id")
	def.name = DictRead.get_string(data, "name", def.id)
	def.color = Color.from_string(DictRead.get_string(data, "color"), Color.WHITE)
	def.commander = DictRead.get_string(data, "commander")
	for entry: Dictionary in DictRead.get_dict_array(data, "start_units"):
		def.start_units[DictRead.get_string(entry, "unit")] = DictRead.get_int(entry, "count", 1)
	for entry: Dictionary in DictRead.get_dict_array(data, "start_guard"):
		def.start_guard[DictRead.get_string(entry, "unit")] = DictRead.get_int(entry, "count", 1)
	var resources: Dictionary = DictRead.get_dict(data, "start_resources")
	for key: Variant in resources.keys():
		var resource_id: String = str(key)
		def.start_resources[resource_id] = DictRead.get_int(resources, resource_id)
	def.recruits = DictRead.get_string_array(data, "recruits")
	def.start_builders = DictRead.get_string_array(data, "start_builders")
	var gathered: Dictionary = DictRead.get_dict(data, "gathers")
	for key: Variant in gathered.keys():
		var amounts: Dictionary = DictRead.get_dict(gathered, str(key))
		var typed: Dictionary[String, int] = {}
		for resource: Variant in amounts.keys():
			typed[str(resource)] = DictRead.get_int(amounts, str(resource))
		def.gathers[str(key)] = typed
	def.npc = DictRead.get_bool(data, "npc", false)
	def.start_site = DictRead.get_string(data, "start_site")
	if data.has("subject"):
		def.subject = SubjectDef.from_dict(DictRead.get_dict(data, "subject"), def.id, errors)
	if data.has("decrees"):
		def.decrees = DecreesDef.from_dict(DictRead.get_dict(data, "decrees"), def.id, errors)
	if data.has("coalitions"):
		def.coalitions = CoalitionsDef.from_dict(DictRead.get_dict(data, "coalitions"), def.id, errors)
	if data.has("senate"):
		def.senate = SenateDef.from_dict(DictRead.get_dict(data, "senate"), def.id, errors)
	var seats: Dictionary = DictRead.get_dict(data, "seats")
	def.seat_site = DictRead.get_string(seats, "site")
	def.seat_names = DictRead.get_string_array(seats, "names")
	var feuds: Dictionary = DictRead.get_dict(data, "feuds")
	def.feud_chance = clampi(DictRead.get_int(feuds, "chance"), 0, 100)
	def.feud_within = maxi(DictRead.get_int(feuds, "within", def.feud_within), 1)
	def.feud_odds = maxf(DictRead.get_float(feuds, "odds", def.feud_odds), 0.0)
	def.feud_months = maxi(DictRead.get_int(feuds, "months", def.feud_months), 1)
	def.worlds = DictRead.get_string_array(data, "worlds")
	var priced: Dictionary = DictRead.get_dict(data, "prices")
	for key: Variant in priced.keys():
		var amounts: Dictionary = DictRead.get_dict(priced, str(key))
		var typed: Dictionary[String, int] = {}
		for resource: Variant in amounts.keys():
			typed[str(resource)] = DictRead.get_int(amounts, str(resource))
		def.prices[str(key)] = typed
	var patrols: Dictionary = DictRead.get_dict(data, "patrols")
	def.patrol_count = maxi(DictRead.get_int(patrols, "count"), 0)
	var patrolling: Dictionary = DictRead.get_dict(patrols, "units")
	for key: Variant in patrolling.keys():
		def.patrol_units[str(key)] = DictRead.get_int(patrolling, str(key))
	def.patrol_from = DictRead.get_string_array(patrols, "from")
	def.hostile_to_all = DictRead.get_bool(data, "hostile_to_all", false)
	for given: Dictionary in DictRead.get_dict_array(data, "warbands"):
		var kind: Warband = Warband.new()
		kind.band = DictRead.get_string(given, "band")
		for entry: Dictionary in DictRead.get_dict_array(given, "packs"):
			var pack: Dictionary[String, int] = {}
			for key: Variant in entry:
				pack[str(key)] = maxi(DictRead.get_int(entry, str(key)), 1)
			kind.packs.append(pack)
		kind.from = DictRead.get_string_array(given, "from")
		kind.each = DictRead.get_bool(given, "each", false)
		kind.ground = DictRead.get_string_array(given, "ground")
		kind.radius = clampi(DictRead.get_int(given, "radius", 8), 1, 30)
		kind.odds = maxf(DictRead.get_float(given, "odds", 1.2), 0.1)
		kind.stay = _range(given, "stay", kind.stay)
		kind.rest = _range(given, "rest", kind.rest)
		kind.against = DictRead.get_string(given, "against")
		kind.takes_sites = DictRead.get_bool(given, "takes_sites", false)
		kind.searches = DictRead.get_bool(given, "searches", false)
		kind.watch = DictRead.get_bool(given, "watch", false)
		if kind.packs.is_empty():
			errors.append("faction '%s': a warband without packs" % def.id)
		else:
			def.warbands.append(kind)
	def.never_forgives = DictRead.get_bool(data, "never_forgives", false)
	def.hates = DictRead.get_string_array(data, "hates")
	def.from_people = DictRead.get_bool(data, "from_people", false)
	def.rival = DictRead.get_bool(data, "rival", true)
	if data.has("cult"):
		def.cult = CultDef.from_dict(DictRead.get_dict(data, "cult"), "faction '%s'" % def.id, errors)
	if data.has("horde"):
		def.horde = HordeDef.from_dict(DictRead.get_dict(data, "horde"))
	if data.has("realm"):
		def.realm = RealmDef.from_dict(DictRead.get_dict(data, "realm"))
	if data.has("dynasty"):
		var given: Dictionary = DictRead.get_dict(data, "dynasty")
		def.dynasty = Line.new()
		def.dynasty.queen = DictRead.get_string(given, "queen")
		def.dynasty.heir = DictRead.get_string(given, "heir")
		def.dynasty.palace = DictRead.get_string(given, "palace")
		def.dynasty.months = _range(given, "months", def.dynasty.months)
	if data.has("relic"):
		var given: Dictionary = DictRead.get_dict(data, "relic")
		def.relic = Relic.new()
		def.relic.item = DictRead.get_string(given, "item")
		def.relic.temple = DictRead.get_string(given, "temple")
		def.relic.hidden_in = DictRead.get_string_array(given, "hidden_in")
		def.relic.standing = clampi(DictRead.get_int(given, "standing", 50), 0, 100)
	if data.has("trade"):
		def.trade = TradeDef.from_dict(DictRead.get_dict(data, "trade"))
	if data.has("piracy"):
		def.piracy = PiracyDef.from_dict(DictRead.get_dict(data, "piracy"))
	def.needs_site = DictRead.get_bool(data, "needs_site", false)
	if data.has("gathering"):
		var given: Dictionary = DictRead.get_dict(data, "gathering")
		def.gathering = Gathering.new()
		def.gathering.band = DictRead.get_string(given, "band")
		def.gathering.count = maxi(DictRead.get_int(given, "count", 1), 0)
		var members: Dictionary = DictRead.get_dict(given, "units")
		for key: Variant in members:
			def.gathering.units[str(key)] = maxi(DictRead.get_int(members, str(key)), 0)
		def.gathering.from = DictRead.get_string_array(given, "from")
		def.gathering.sites = DictRead.get_string_array(given, "sites")
		def.gathering.stay = _range(given, "stay", def.gathering.stay)
		def.gathering.rest = _range(given, "rest", def.gathering.rest)
	var standing: Dictionary = DictRead.get_dict(data, "relations")
	for key: Variant in standing.keys():
		var shown: String = DictRead.get_string(standing, str(key))
		if not Relations.LEVELS.has(shown):
			errors.append("faction '%s': relation to '%s' must be one of %s" % [def.id, str(key), ", ".join(Relations.LEVELS)])
			continue
		def.relations[str(key)] = shown
	if def.id.is_empty():
		errors.append("faction entry without an id")
	if def.commander.is_empty():
		errors.append("faction '%s': no commander" % def.id)
	return def


static func _range(data: Dictionary, key: String, fallback: Vector2i) -> Vector2i:
	var given: Array = DictRead.get_array(data, key)
	if given.size() != 2:
		return fallback
	var least: int = maxi(roundi(DictRead.to_float(given[0])), 1)
	return Vector2i(least, maxi(roundi(DictRead.to_float(given[1])), least))


## What it pays for one unit [param def]: its price here, else the unit's own cost.
func price_of(def: UnitDef) -> Dictionary[String, int]:
	if prices.has(def.id):
		var found: Dictionary[String, int] = {}
		found.assign(prices[def.id])
		return found
	return def.cost


## What this faction gathers each month from a site of [param site_id], by resource.
func gathered_at(site_id: String) -> Dictionary[String, int]:
	var amounts: Dictionary[String, int] = {}
	if gathers.has(site_id):
		amounts.assign(gathers[site_id])
	return amounts
