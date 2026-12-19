class_name FactionDef
extends RefCounted
## One playable faction from data/factions.json.

var id: String = ""
var name: String = ""
## Placeholder colour for tokens and borders.
var color: Color = Color.WHITE
## Unit id of the starting commander.
var commander: String = ""
## Starting troops as unit id -> count, in file order.
var start_units: Dictionary[String, int] = {}
var start_resources: Dictionary[String, int] = {}
## Units this faction can recruit at its sites (commanders included).
var recruits: PackedStringArray = PackedStringArray()
## The faction's own resources collected each month from the sites it holds: site id -> resource id -> amount.
var gathers: Dictionary[String, Dictionary] = {}
## How it stands with other factions when a game starts ([Relations]): faction id -> level (irredeemable,
## hostile, friendly, allied; neutral when not named).
var relations: Dictionary[String, String] = {}
## An NPC faction ([NpcFactions]): not chosen by players; it joins every game that has one of its [member worlds],
## owns the sites that name it, keeps their posts manned from its own treasury and takes no turns.
var npc: bool = false
var worlds: PackedStringArray = PackedStringArray()
## What it pays for a unit when it is not the unit's own cost (unit id -> resource -> amount).
var prices: Dictionary[String, Dictionary] = {}


static func from_dict(data: Dictionary, errors: PackedStringArray) -> FactionDef:
	var def: FactionDef = FactionDef.new()
	def.id = DictRead.get_string(data, "id")
	def.name = DictRead.get_string(data, "name", def.id)
	def.color = Color.from_string(DictRead.get_string(data, "color"), Color.WHITE)
	def.commander = DictRead.get_string(data, "commander")
	for entry: Dictionary in DictRead.get_dict_array(data, "start_units"):
		def.start_units[DictRead.get_string(entry, "unit")] = DictRead.get_int(entry, "count", 1)
	var resources: Dictionary = DictRead.get_dict(data, "start_resources")
	for key: Variant in resources.keys():
		var resource_id: String = str(key)
		def.start_resources[resource_id] = DictRead.get_int(resources, resource_id)
	def.recruits = DictRead.get_string_array(data, "recruits")
	var gathered: Dictionary = DictRead.get_dict(data, "gathers")
	for key: Variant in gathered.keys():
		var amounts: Dictionary = DictRead.get_dict(gathered, str(key))
		var typed: Dictionary[String, int] = {}
		for resource: Variant in amounts.keys():
			typed[str(resource)] = DictRead.get_int(amounts, str(resource))
		def.gathers[str(key)] = typed
	def.npc = DictRead.get_bool(data, "npc", false)
	def.worlds = DictRead.get_string_array(data, "worlds")
	var priced: Dictionary = DictRead.get_dict(data, "prices")
	for key: Variant in priced.keys():
		var amounts: Dictionary = DictRead.get_dict(priced, str(key))
		var typed: Dictionary[String, int] = {}
		for resource: Variant in amounts.keys():
			typed[str(resource)] = DictRead.get_int(amounts, str(resource))
		def.prices[str(key)] = typed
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
