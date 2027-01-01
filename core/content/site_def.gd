class_name SiteDef
extends RefCounted
## One kind of map site from data/sites.json: what it pays, whether units are recruited there, who guards it, and
## whether players can build it.

## How players build it ([BuildCommand]).
class Build:
	## The terrain it stands on.
	var terrain: PackedStringArray = PackedStringArray()
	var cost: Dictionary[String, int] = {}
	var months: int = 1
	## How full the region must be, in percent of its places ([Housing]), before its people found this.
	var full: int = 0
	## On how many of its four sides there must be water a ship can sail on ([Ships]).
	var water: int = 0

## The ships built there ([BuildShipCommand]).
class Yard:
	var kinds: PackedStringArray = PackedStringArray()
	## Only with a builder on the spot.
	var builder: bool = false

## What shows on the sea above a site ([Fishing]).
class Above:
	## One of [constant Fishing.SIGNS].
	var shows: String = ""
	## Of a ground to fish: what it is called and what it gives each month.
	var name: String = ""
	var catch_each: Dictionary[String, int] = {}

## A raiding party a camp sends out, one at a time of each.
class Party:
	## How many go (least, most), and with how many percent a month.
	var size: Vector2i = Vector2i.ONE
	var chance: int = 20

## A building of a cult ([Cult]), whose workers are captives ([member SiteState.captives]).
class Thralls:
	## So many are brought when it is begun.
	var build: int = 0
	## So many make its income once, and at most this many find work there; 0: it makes nothing by their work.
	var each: int = 0
	var most: int = 0
	## A pool ([method Cult.asked]): the least and the most captives the stars ask for, what an offering costs besides, for how many captives
	## one lot is drawn, and the lots.
	var asks: Vector2i = Vector2i.ZERO
	var fee: Dictionary[String, int] = {}
	var per_lot: int = 10
	var lots: Array[Lot] = []
	## An altar: how many are offered to the artifact each month, and what so many bring.
	var offers: int = 0
	var gain: Dictionary[String, int] = {}

	## The captives brought for it are used up when it is begun.
	var spent: bool = false
	## A loom: the large units it makes of small Deep Ones, one a month.
	var weaves: Array[Weave] = []
	## A reef: its holder's armies and sites on the tiles so near fight behind this layout (data/battlefield.json) beneath the sea.
	var layout: String = ""
	## A reef or a gate: how many tiles it reaches. A gate keeps the weight of the deep sea off its holder's armies there.
	var guards: int = 0
	var gate: bool = false
	## A cradle: every load of sleepers dreams of one far place a month, and next month's stars are known.
	var dreams: bool = false

	## A false light: enemy fleets this many tiles away follow it and cannot sail on. For so many months each of them may wake, with so many
	## percent a month; then it is wrecked.
	var lures: int = 0
	var months: int = 3
	var wakes: int = 10

	## A chapel: how much it corrupts its region each month, in tenths of a percent ([Infiltration]).
	var corrupts: int = 0

	func is_pool() -> bool:
		return not lots.is_empty()

## So many small Deep Ones become one of these in a loom.
class Weave:
	var unit: String = ""
	var takes: int = 1
	var cost: Dictionary[String, int] = {}

## What may come out of a pool: so many (least, most) of these units (id -> share), as often as its weight among the lots.
class Lot:
	var weight: int = 1
	var count: Vector2i = Vector2i.ONE
	var units: Dictionary[String, int] = {}

## What a settlement can grow into, or a building be enlarged to ([GrowCommand]).
class Grows:
	## The id of the larger site.
	var into: String = ""
	var cost: Dictionary[String, int] = {}
	var months: int = 1
	## How many people must live in the region (a settlement; a building needs the larger one's workers).
	var people: int = 0

## What whoever comes first takes there, once and for all ([Treasures]).
class Plunder:
	## Resource -> the least and the most of it.
	var goods: Dictionary[String, Vector2i] = {}
	## The kind of site it is afterwards; "": it is gone.
	var leaves: String = ""


var id: String = ""
var name: String = ""
## Letter on the placeholder marker until assets/sites/<id>.png exists.
var symbol: String = "?"
var color: Color = Color.WHITE
## Light the site gives off on the map (lit windows, a gate's shimmer), as strong as its alpha; transparent for
## none. How much it shows depends on the world's light (glow in data/worlds.json look).
var glow: Color = Color(0, 0, 0, 0)
## Paid to the owner every month, by resource id.
var income: Dictionary[String, int] = {}
## Units may be recruited here.
var recruit: bool = false
## Groups that can be recruited here each month.
var recruit_slots: int = 1
## Where regions have a population ([Population]): the people who live there when a game starts, the workers it needs to
## make anything, and how many groups of troops (no commanders) are recruited there each month though it is no home.
var people: int = 0
## Of which race they are (data/regions.json); "": the usual one. Beneath the sea only those of a race named here live anywhere. And how many more
## of them are elites from the start.
var race: String = ""
var elites: int = 0
var workers: int = 0
## How many elites must supervise it, where it needs workers ([Supervisors]).
var supervisors: int = 0
## How many commoners it houses ([Housing]), and the larger kind it can become, a settlement or a building; null for none.
var housing: int = 0
var grows: Grows = null
## Goods its holder pays for it each month there, by resource; unpaid it makes half ([Provision]).
var upkeep: Dictionary[String, int] = {}
var levy_slots: int = 0
## How many soldiers of its holder must stand there for it to give control, sight and recruits ([Garrisons]); 0: none.
var crew: int = 0
## Null when it cannot be built.
var build: Build = null
## Only a cult has it; null for every other site.
var thralls: Thralls = null
## It is built in secret, in regions of others too: nobody sees it until it is discovered ([member SiteState.hidden]).
var secret: bool = false
## Whoever starts a game there starts at the coast, beside open sea.
var coast: bool = false
## Null when no ships are built there.
var ships: Yard = null
## How many tiles away its boats fish ([Fishing]); 0: it has none.
var fishing: int = 0
## Of a site beneath the sea: what shows on the water above it; null for nothing.
var above: Above = null
## Its holder outfits caravans there ([RaiseCaravanCommand]).
var market: bool = false
## The terrain around it that makes it earn more ([Yields]): what it, or the smaller building it grew from, is built on. Only of
## those with workers.
var ground: PackedStringArray = PackedStringArray()
## Independent group (data/independents.json) guarding it when the map is made; "" for none.
var guard: String = ""
## How likely that group is there, in percent.
var guard_chance: int = 100
## Emptied by whoever comes first; null for every other site.
var plunder: Plunder = null
## It lies beneath the ground, where nobody sees it: no site on the map, and only a shovel gets at it ([Treasures]).
var buried: bool = false
## False for sites nobody can hold, such as gates between worlds.
var capturable: bool = true
## Marks holy ground. No rule uses it yet.
var holy: bool = false
## Troops (unit id -> count) defending the site for its owner in every battle against a rival.
var garrison: Dictionary[String, int] = {}
## Loot table (data/items.json) rolled the first time the site is taken from the wild, and the chance in percent.
var loot: String = ""
var loot_chance: int = 0
## Battle layout (data/battlefield.json) added to battlefields fought here; "" for none.
var battle_layout: String = ""
## Lair settings; [member is_lair] is false when the site is not a lair.
var is_lair: bool = false
## The raiding parties of this camp, the first one first; empty: as its band does it ([member BandDef.sends]). [member keeps] always stay.
var parties: Array[Party] = []
var keeps: int = 1
var grow_every: int = 0
var grow_unit: String = ""
## How many come each time.
var grow_count: int = 1
var max_units: int = 0
## Now and then ([member rare_percent]) this unit comes instead of [member grow_unit]; "" for never.
var rare_unit: String = ""
var rare_percent: int = 0
var bounty: Dictionary[String, int] = {}
## It erupts ([Perils]): each month with [member erupt_chance] percent it begins to rumble, and a month later burns
## armies up to [member erupt_range] tiles away for [member erupt_percent] of their hit points. 0: never.
var erupt_chance: int = 0
var erupt_percent: int = 0
var erupt_range: int = 1
## It runs dry: every [member dry_every] months of being held it pays 1 less of each resource; 0: never.
var dry_every: int = 0
## Site this lair turns into once cleared; "" removes it.
var cleared_into: String = ""
## Drawn as a landmark instead of a plaque: this decoration picture (assets/decor/<landmark>.png, such as a
## tall mountain), grown by [member landmark_scale], with the site's name above it; "" for a plaque.
## Held by NPC faction [member faction] when a game starts ([NpcFactions]), which keeps [member post] there: the
## army (unit id -> count, its commander first) it mans the site with and fills up from its treasury.
var faction: String = ""
var post: Dictionary[String, int] = {}
## Entering it as a player its owner may not attack (a friend or ally): with at most [member escort] units
## (0: any number), and never when [member forbidden].
var escort: int = 0
var forbidden: bool = false
## A forbidden site still open to the owner's subjects of this rank or higher ([Imperium]); 0 for none.
var open_from_rank: int = 0
var landmark: String = ""
## Its traits (data/site_traits.json), and the independents who gather there because of one of them ([SiteTraitDef]); ""
## for none.
var traits: PackedStringArray = PackedStringArray()
var band: String = ""
var landmark_scale: float = 1.0


static func from_dict(data: Dictionary, errors: PackedStringArray) -> SiteDef:
	var def: SiteDef = SiteDef.new()
	def.id = DictRead.get_string(data, "id")
	def.name = DictRead.get_string(data, "name", def.id)
	def.symbol = DictRead.get_string(data, "symbol", "?")
	def.color = Color.from_string(DictRead.get_string(data, "color"), Color.WHITE)
	def.glow = Color.from_string(DictRead.get_string(data, "glow"), Color(0, 0, 0, 0))
	def.income = _int_dict(DictRead.get_dict(data, "income"))
	def.recruit = DictRead.get_bool(data, "recruit", false)
	def.recruit_slots = maxi(DictRead.get_int(data, "recruit_slots", 1), 1)
	def.people = maxi(DictRead.get_int(data, "people"), 0)
	def.race = DictRead.get_string(data, "race")
	def.elites = maxi(DictRead.get_int(data, "elites"), 0)
	def.workers = maxi(DictRead.get_int(data, "workers"), 0)
	def.supervisors = maxi(DictRead.get_int(data, "supervisors", 1), 0) if def.workers > 0 else 0
	def.housing = maxi(DictRead.get_int(data, "housing"), 0)
	if data.has("grows"):
		var larger: Dictionary = DictRead.get_dict(data, "grows")
		def.grows = Grows.new()
		def.grows.into = DictRead.get_string(larger, "into")
		def.grows.cost = _int_dict(DictRead.get_dict(larger, "cost"))
		def.grows.months = maxi(DictRead.get_int(larger, "months", 1), 1)
		def.grows.people = maxi(DictRead.get_int(larger, "people"), 0)
	def.upkeep = _int_dict(DictRead.get_dict(data, "upkeep"))
	if not def.upkeep.is_empty() and def.workers <= 0:
		errors.append("site '%s': upkeep needs workers, who make less without it" % def.id)
	def.levy_slots = maxi(DictRead.get_int(data, "levy_slots"), 0)
	def.crew = maxi(DictRead.get_int(data, "crew"), 0)
	if data.has("build"):
		var given: Dictionary = DictRead.get_dict(data, "build")
		def.build = Build.new()
		def.build.terrain = DictRead.get_string_array(given, "terrain")
		def.build.cost = _int_dict(DictRead.get_dict(given, "cost"))
		def.build.months = maxi(DictRead.get_int(given, "months", 1), 1)
		def.build.full = maxi(DictRead.get_int(given, "full"), 0)
		def.build.water = clampi(DictRead.get_int(given, "water"), 0, 4)
		if def.build.terrain.is_empty():
			errors.append("site '%s': build needs terrain to stand on" % def.id)
	if data.has("captives"):
		var held: Dictionary = DictRead.get_dict(data, "captives")
		def.thralls = Thralls.new()
		def.thralls.build = maxi(DictRead.get_int(held, "build"), 0)
		def.thralls.each = maxi(DictRead.get_int(held, "each"), 0)
		def.thralls.most = maxi(DictRead.get_int(held, "most"), 0)
		def.thralls.asks = MindsDef._pair(held, "asks", Vector2i.ZERO, 0)
		def.thralls.per_lot = maxi(DictRead.get_int(held, "per_lot", 10), 1)
		for given: Dictionary in DictRead.get_dict_array(held, "lots"):
			var lot: Lot = Lot.new()
			lot.weight = maxi(DictRead.get_int(given, "weight", 1), 0)
			lot.count = MindsDef._pair(given, "count", Vector2i.ONE, 1)
			lot.units = _int_dict(DictRead.get_dict(given, "units"))
			def.thralls.lots.append(lot)
		def.thralls.fee = _int_dict(DictRead.get_dict(held, "fee"))
		def.thralls.spent = DictRead.get_bool(held, "spent", false)
		def.thralls.layout = DictRead.get_string(held, "layout")
		def.thralls.guards = maxi(DictRead.get_int(held, "guards"), 0)
		def.thralls.lures = maxi(DictRead.get_int(held, "lures"), 0)
		def.thralls.months = maxi(DictRead.get_int(held, "months", 3), 1)
		def.thralls.wakes = clampi(DictRead.get_int(held, "wakes", 10), 0, 100)
		def.thralls.corrupts = maxi(DictRead.get_int(held, "corrupts"), 0)
		def.thralls.gate = DictRead.get_bool(held, "gate", false)
		def.thralls.dreams = DictRead.get_bool(held, "dreams", false)
		for given: Dictionary in DictRead.get_dict_array(held, "weaves"):
			var weave: Weave = Weave.new()
			weave.unit = DictRead.get_string(given, "unit")
			weave.takes = maxi(DictRead.get_int(given, "takes", 1), 1)
			weave.cost = _int_dict(DictRead.get_dict(given, "cost"))
			def.thralls.weaves.append(weave)
		def.thralls.offers = maxi(DictRead.get_int(held, "offers"), 0)
		def.thralls.gain = _int_dict(DictRead.get_dict(held, "gain"))
	if data.has("ships"):
		var yard: Dictionary = DictRead.get_dict(data, "ships")
		def.ships = Yard.new()
		def.ships.kinds = DictRead.get_string_array(yard, "kinds")
		def.ships.builder = DictRead.get_bool(yard, "builder", false)
	def.fishing = clampi(DictRead.get_int(data, "fishing"), 0, 20)
	if data.has("above"):
		var over: Dictionary = DictRead.get_dict(data, "above")
		def.above = Above.new()
		def.above.shows = DictRead.get_string(over, "sign")
		def.above.name = DictRead.get_string(over, "name")
		def.above.catch_each = _int_dict(DictRead.get_dict(over, "catch"))
		if not Fishing.SIGNS.has(def.above.shows):
			errors.append("site '%s': unknown sign '%s' above it (%s)" % [def.id, def.above.shows, ", ".join(Fishing.SIGNS)])
	def.market = DictRead.get_bool(data, "market", false)
	def.secret = DictRead.get_bool(data, "secret", false)
	def.coast = DictRead.get_bool(data, "coast", false)
	def.guard = DictRead.get_string(data, "guard")
	def.guard_chance = clampi(DictRead.get_int(data, "guard_chance", 100), 0, 100)
	def.buried = DictRead.get_bool(data, "buried", false)
	if data.has("plunder"):
		var taken: Dictionary = DictRead.get_dict(data, "plunder")
		def.plunder = Plunder.new()
		def.plunder.leaves = DictRead.get_string(taken, "leaves")
		var goods: Dictionary = DictRead.get_dict(taken, "goods")
		for resource_id: Variant in goods:
			def.plunder.goods[str(resource_id)] = MindsDef._pair(goods, str(resource_id), Vector2i.ZERO, 0)
	def.landmark = DictRead.get_string(data, "landmark")
	def.traits = DictRead.get_string_array(data, "traits")
	def.landmark_scale = clampf(DictRead.get_float(data, "landmark_scale", 1.0), 0.3, 4.0)
	def.battle_layout = DictRead.get_string(data, "battle_layout")
	def.capturable = DictRead.get_bool(data, "capturable", true)
	def.holy = DictRead.get_bool(data, "holy", false)
	def.garrison = _int_dict(DictRead.get_dict(data, "garrison"))
	def.faction = DictRead.get_string(data, "faction")
	def.post = _int_dict(DictRead.get_dict(data, "post"))
	def.escort = maxi(DictRead.get_int(data, "escort", 0), 0)
	def.forbidden = DictRead.get_bool(data, "forbidden", false)
	def.open_from_rank = maxi(DictRead.get_int(data, "open_from_rank"), 0)
	def.loot = DictRead.get_string(data, "loot")
	def.loot_chance = clampi(DictRead.get_int(data, "loot_chance", 100 if not def.loot.is_empty() else 0), 0, 100)
	var lair: Dictionary = DictRead.get_dict(data, "lair")
	if not lair.is_empty():
		def.is_lair = true
		def.grow_every = DictRead.get_int(lair, "grow_every", 3)
		def.grow_unit = DictRead.get_string(lair, "grow_unit")
		def.grow_count = maxi(DictRead.get_int(lair, "grow_count", 1), 1)
		def.max_units = DictRead.get_int(lair, "max_units", 10)
		var rare: Dictionary = DictRead.get_dict(lair, "rare")
		def.rare_unit = DictRead.get_string(rare, "unit")
		def.rare_percent = clampi(DictRead.get_int(rare, "percent", 15), 0, 100)
		def.bounty = _int_dict(DictRead.get_dict(lair, "bounty"))
		def.cleared_into = DictRead.get_string(lair, "cleared_into")
		def.keeps = maxi(DictRead.get_int(lair, "keeps", 1), 1)
		for given: Dictionary in DictRead.get_dict_array(lair, "parties"):
			var party: Party = Party.new()
			var size: Array = DictRead.get_array(given, "size")
			if size.size() == 2:
				var least: int = maxi(roundi(DictRead.to_float(size[0])), 1)
				party.size = Vector2i(least, maxi(roundi(DictRead.to_float(size[1])), least))
			else:
				errors.append("site '%s': a raiding party needs a size [least, most]" % def.id)
			party.chance = clampi(DictRead.get_int(given, "chance", 20), 0, 100)
			def.parties.append(party)
		if def.grow_every < 1:
			errors.append("site '%s': grow_every must be at least 1" % def.id)
	var erupts: Dictionary = DictRead.get_dict(data, "erupts")
	def.erupt_chance = clampi(DictRead.get_int(erupts, "chance"), 0, 100)
	def.erupt_percent = clampi(DictRead.get_int(erupts, "percent"), 0, 100)
	def.erupt_range = clampi(DictRead.get_int(erupts, "range", 1), 0, 5)
	def.dry_every = maxi(DictRead.get_int(data, "dry_every"), 0)
	if def.id.is_empty():
		errors.append("site entry without an id")
	return def


## Whether it is a camp: a lair its independents come back to, as long as nobody guards it ([Independents]).
func is_camp() -> bool:
	return is_lair and not band.is_empty()


## What it pays after [param worked] months of being held: less and less when it runs dry.
func income_after(worked: int) -> Dictionary[String, int]:
	if dry_every <= 0:
		return income.duplicate()
	var left: Dictionary[String, int] = {}
	var spent: int = floori(worked / float(dry_every))
	for resource_id: String in income:
		if income[resource_id] > spent:
			left[resource_id] = income[resource_id] - spent
	return left


## Whether it runs dry and has nothing left after [param worked] months.
func dry_after(worked: int) -> bool:
	return dry_every > 0 and income_after(worked).is_empty()


static func _int_dict(source: Dictionary) -> Dictionary[String, int]:
	var result: Dictionary[String, int] = {}
	for key: Variant in source.keys():
		var resource_id: String = str(key)
		result[resource_id] = DictRead.get_int(source, resource_id)
	return result
