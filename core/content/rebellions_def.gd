class_name RebellionsDef
extends RefCounted
## How rebellions go (data/rebellions.json, which explains every field; the rules: [Rebellions]).

## How one class rebels.
class Kind:
	var class_id: String = ""
	## Percent of them who take up arms, and percent of the region they hold at once: (least, most).
	var joins: Vector2i = Vector2i(10, 30)
	var takes: Vector2i = Vector2i(30, 40)
	## About how many follow one leader, and how many leaders there are at the start: (least, most).
	var band: int = 40
	var bands: Vector2i = Vector2i(2, 5)
	## What they fight as: unit id -> parts.
	var troops: Dictionary[String, int] = {}
	## Percent of the others who join each month ([method Rebellions.joining]).
	var grows: int = 4
	## What giving in costs for every 100 of the people, by resource, at the strength they started with.
	var price: Dictionary[String, int] = {}
	## Whether they make a camp.
	var camp: bool = true
	## Soldiers: what one of them takes from a site they plunder, and how many months lie between the raids of those who won.
	var plunder: Dictionary[String, int] = {}
	var raids: int = 6
	## Percent of the slaves set free who go away.
	var leaves: int = 0

	## What the [param index]th of them fights as.
	func troop_at(index: int) -> String:
		var parts: int = 0
		for unit_id: String in troops:
			parts += troops[unit_id]
		var at: int = posmod(index, maxi(parts, 1))
		for unit_id: String in troops:
			at -= troops[unit_id]
			if at < 0:
				return unit_id
		return ""

## Months without a rebellion after one is over.
var calm: int = 6
## Percent of their strength at the start: they grow to [member most], and give up at [member give_up].
var most: int = 300
var give_up: int = 20
## The fewest who rise up.
var least: int = 10
## They have won when they control this much of the region for so many months.
var win_control: int = 60
var win_months: int = 3
## Points of strength for each site they hold, their camp, and 100 percent of the region; a fighter is one.
var site_points: int = 4
var camp_points: int = 12
var control_points: int = 30
var most_bands: int = 8
## They attack those they are this many times as strong as.
var odds: float = 1.3
## The faction they belong to, their camp and what leads them.
var faction: String = ""
var camp: String = ""
var leader: String = ""
## Giving in makes all rebellion grow this many percent faster, for so many months; and how long a promise may take.
var bold: int = 10
var bold_months: int = 24
var promise_months: int = 24
var kinds: Dictionary[String, Kind] = {}


static func from_dict(data: Dictionary, errors: PackedStringArray) -> RebellionsDef:
	var def: RebellionsDef = RebellionsDef.new()
	def.calm = maxi(DictRead.get_int(data, "calm", def.calm), 0)
	def.most = maxi(DictRead.get_int(data, "most", def.most), 100)
	def.give_up = clampi(DictRead.get_int(data, "give_up", def.give_up), 0, 100)
	def.least = maxi(DictRead.get_int(data, "least", def.least), 1)
	var win: Dictionary = DictRead.get_dict(data, "win")
	def.win_control = clampi(DictRead.get_int(win, "control", def.win_control), 1, 100)
	def.win_months = maxi(DictRead.get_int(win, "months", def.win_months), 1)
	var points: Dictionary = DictRead.get_dict(data, "points")
	def.site_points = maxi(DictRead.get_int(points, "site", def.site_points), 0)
	def.camp_points = maxi(DictRead.get_int(points, "camp", def.camp_points), 0)
	def.control_points = maxi(DictRead.get_int(points, "control", def.control_points), 0)
	def.most_bands = maxi(DictRead.get_int(data, "most_bands", def.most_bands), 1)
	def.odds = maxf(DictRead.get_float(data, "odds", def.odds), 0.1)
	def.faction = DictRead.get_string(data, "faction")
	def.camp = DictRead.get_string(data, "camp")
	def.leader = DictRead.get_string(data, "leader")
	var giving: Dictionary = DictRead.get_dict(data, "give_in")
	def.bold = maxi(DictRead.get_int(giving, "bold", def.bold), 0)
	def.bold_months = maxi(DictRead.get_int(giving, "bold_months", def.bold_months), 0)
	def.promise_months = maxi(DictRead.get_int(giving, "promise_months", def.promise_months), 1)
	for entry: Dictionary in DictRead.get_dict_array(data, "kinds"):
		var kind: Kind = Kind.new()
		kind.class_id = DictRead.get_string(entry, "class")
		if not ClassesDef.ORDER.has(kind.class_id):
			errors.append("rebellions.json: unknown class '%s'" % kind.class_id)
			continue
		kind.joins = _span(entry, "joins", kind.joins)
		kind.takes = _span(entry, "takes", kind.takes)
		kind.band = maxi(DictRead.get_int(entry, "band", kind.band), 1)
		kind.bands = _span(entry, "bands", kind.bands).max(Vector2i.ONE)
		kind.grows = clampi(DictRead.get_int(entry, "grows", kind.grows), 0, 100)
		kind.troops = _numbers(DictRead.get_dict(entry, "troops"))
		kind.price = _numbers(DictRead.get_dict(entry, "price"))
		kind.camp = DictRead.get_bool(entry, "camp", true)
		kind.plunder = _numbers(DictRead.get_dict(entry, "plunder"))
		kind.raids = maxi(DictRead.get_int(entry, "raids", kind.raids), 1)
		kind.leaves = clampi(DictRead.get_int(entry, "leaves"), 0, 100)
		if kind.troops.is_empty():
			errors.append("rebellions.json: '%s' fight as nothing (troops)" % kind.class_id)
		def.kinds[kind.class_id] = kind
	return def


## Adds what [param content] does not have to its errors.
func check(content: ContentDB) -> void:
	if kinds.is_empty():
		return
	var chief: UnitDef = content.get_unit(leader)
	if chief == null or not chief.commander:
		content.errors.append("rebellions.json: leader '%s' is no commander" % leader)
	if content.get_site(camp) == null:
		content.errors.append("rebellions.json: unknown camp '%s'" % camp)
	var side: FactionDef = content.get_faction(faction)
	if side == null or not side.npc:
		content.errors.append("rebellions.json: faction '%s' is no NPC faction" % faction)
	for kind: Kind in kinds.values():
		for unit_id: String in kind.troops:
			if content.get_unit(unit_id) == null:
				content.errors.append("rebellions.json: unknown unit '%s'" % unit_id)
		for good: String in kind.price.keys() + kind.plunder.keys():
			if not content.resources.has(good):
				content.errors.append("rebellions.json: unknown resource '%s'" % good)


static func _span(data: Dictionary, key: String, otherwise: Vector2i) -> Vector2i:
	var both: Array = DictRead.get_array(data, key)
	if both.size() != 2:
		return otherwise
	var least_of: int = maxi(roundi(DictRead.to_float(both[0])), 0)
	return Vector2i(least_of, maxi(roundi(DictRead.to_float(both[1])), least_of))


static func _numbers(data: Dictionary) -> Dictionary[String, int]:
	var found: Dictionary[String, int] = {}
	for key: Variant in data:
		found[str(key)] = maxi(DictRead.get_int(data, str(key)), 0)
	return found
