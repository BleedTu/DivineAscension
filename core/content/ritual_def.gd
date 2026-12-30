class_name RitualDef
extends RefCounted
## One ritual from data/rituals.json.
##
## Every ritual has a type: what happens when it is cast. The type is fixed in code; its settings (which unit,
## how many, what resources) come from the ritual's "effect". Separately, its "conditions" say who may cast it,
## where and when: any commander or only casters, on which sites, after which secret, once only, and any other
## requirement. So a new ritual is usually just data: pick a type, set its effect, set its conditions.
##
## Types:
## - summoning: units join the casting army (effect: unit, count, and optional counts by the kind of site the
##   army stands on, e.g. Raise Levies).
## - healing: every unit of the army back to full health, and its wounds treated (effect: cures, "rest" by
##   default: the wounds that heal with rest; "all": every wound, lost limbs too; "none").
## - blessing: the player gains resources (effect: resources).
## - forging: the army gets an item (effect: item).
## - bestowal: every unit of the army gets a trait (effect: trait from data/traits.json, months; 0 or no
##   months: for good).
## - opening: a passage opens from the caster's tile to another world (effect: world, site).
## - travel: the casting army goes to another world, to the same spot or the nearest open ground there
##   (effect: world, or "any" to choose any world of the game when casting).
## - sacrifice: captives here die for the Cube of the caster ([Cult]; effect: count, the most at once; others: who dies besides, and
##   resources gained). With a unit it takes exactly so many and makes one of them, a commander, whom no Cube counts. With rises: exactly so many,
##   and the cultist who sacrifices them may rise himself. With boon: exactly so many, and the god answers with a blessing or a curse ([Offering]).
## - waking: captives here, as many as the caster chooses, die and stand up again as effect unit, but effect fails (least, most) percent of them who only
##   die. It costs the caster a hit point for every effect blood people, and its movement is paid over several months ([Rites]).
## - calling: on the water something answers out of the deep and joins the army, or only fish come; the stars decide ([CallingDef], [Calling]).
## - dreaming: until the next month ends the player sees a region they pick, through the dreams of the people there ([member PlayerState.dreams]).
## - reading: a Deep One of the army reads the stars for captives (effect: count; [Stars]).
## - changing: for effect months the captives at the dock where the army stands drink changed water and become Deep Ones ([Cult]).
## - cloaking: the dock the army stands on is hidden from everybody else until somebody comes near ([Veil]).
## - razing: the camp the army stands on, held by its player, is destroyed for good, and the tile is free again.

const SUMMON: String = "summoning"
const HEAL: String = "healing"
const GAIN: String = "blessing"
const ITEM: String = "forging"
const OPEN_WAY: String = "opening"
const TRAVEL: String = "travel"
const BESTOW: String = "bestowal"
const TRAIN: String = "training"
const RAZE: String = "razing"
const SACRIFICE: String = "sacrifice"
const CHANGE: String = "changing"
const CLOAK: String = "cloaking"
const READ: String = "reading"
const DREAM: String = "dreaming"
const WAKE: String = "waking"
const CALL: String = "calling"
## travel effect world: the caster chooses the world.
const ANY_WORLD: String = "any"
## In the order the ritual menu lists them.
const TYPES: PackedStringArray = ["summoning", "healing", "blessing", "forging", "bestowal", "opening", "travel", "training", "sacrifice", "waking", "calling", "changing", "cloaking", "reading", "dreaming", "razing"]
## Older names of the types, still read.
const OLD_NAMES: Dictionary[String, String] = {"summon": "summoning", "raise": "summoning", "heal": "healing",
	"gain": "blessing", "item": "forging", "open_way": "opening"}

var id: String = ""
var name: String = ""
## Training: every unit of kind [member from] in the army becomes [member unit], when there are at least
## [member at_least]; [member cost_each] more per unit trained; [member deaths] percent (a range, rolled) die, also of those a waking makes.
var from: String = ""
var at_least: int = 0
var cost_each: Dictionary[String, int] = {}
var deaths: Vector2i = Vector2i.ZERO
## Faction that may cast it; "" for every faction.
var faction: String = ""
var cost: Dictionary[String, int] = {}
## Action points the casting army spends.
var ap: int = 1
## It takes the whole month: the army must not have moved, and spends all its points.
var whole_month: bool = false
## One of [constant TYPES].
var kind: String = ""
## summoning: what and how many.
var unit: String = ""
var count: int = 1
## sacrifice: others who die besides the captives.
var others: int = 0
## sacrifice: the caster does it for himself ([member CultDef.paths]).
var rises: bool = false
## calling: who may answer; null for all other rituals.
var calling: CallingDef = null
## waking: how many people one hit point of the caster is enough for.
var blood: int = 0
## sacrifice: the god answers it.
var boon: bool = false
## summoning: how many by the kind of site the army stands on (site id -> count); [member count] elsewhere.
var counts: Dictionary[String, int] = {}
## summoning: they are people of the region the army stands in ([Population]), like recruits (levies).
var from_people: bool = false
## blessing: resources added.
var gain: Dictionary[String, int] = {}
## forging: the item given to the casting army.
var item: String = ""
## Raise of the Chaos level each time it is cast.
var chaos: int = 0
## opening: the world a passage is opened to, and the site placed at both of its ends.
var world: String = ""
var site: String = ""
## healing: which wounds it treats ("rest", "all", or "" for none; [method Wounds.treat]).
var cures: String = "rest"
## bestowal: the trait every unit of the army gets, and for how many months (0: for good).
var trait_id: String = ""
var months: int = 0

## Conditions.
## Every commander may cast it, not only casters.
var any_commander: bool = false
## Only commanders of these kinds may cast it (unit ids); empty for no such limit.
var commanders: PackedStringArray = PackedStringArray()
## The casting army must stand on a site of one of these kinds that its player holds; empty for anywhere.
var sites: PackedStringArray = PackedStringArray()
## Hidden, and not castable, until the player learns this secret (data/secrets.json); "" for always known.
var secret: String = ""
## The race that must be kin of the player ([Marriage]) for them to know it; "" for none.
var kin: String = ""
## Conditions the player must meet to cast it, besides paying its cost (see [RequirementDef]).
var requires: Array[RequirementDef] = []
## Each player may cast it only once.
var once: bool = false


static func from_dict(data: Dictionary, errors: PackedStringArray) -> RitualDef:
	var def: RitualDef = RitualDef.new()
	def.id = DictRead.get_string(data, "id")
	def.name = DictRead.get_string(data, "name", def.id)
	def.faction = DictRead.get_string(data, "faction")
	def.cost = _int_dict(DictRead.get_dict(data, "cost"))
	def.ap = maxi(DictRead.get_int(data, "ap", 1), 0)
	def.whole_month = DictRead.get_bool(data, "whole_month", false)
	def.chaos = DictRead.get_int(data, "chaos")
	var effect: Dictionary = DictRead.get_dict(data, "effect")
	def.kind = DictRead.get_string(data, "type", DictRead.get_string(effect, "kind"))
	def.kind = OLD_NAMES.get(def.kind, def.kind)
	def.unit = DictRead.get_string(effect, "unit")
	def.item = DictRead.get_string(effect, "item")
	def.count = maxi(DictRead.get_int(effect, "count", 1), 1)
	if def.kind == SACRIFICE:
		def.count = maxi(DictRead.get_int(effect, "count"), 0)
		def.boon = DictRead.get_bool(effect, "boon", false)
		def.rises = DictRead.get_bool(effect, "rises", false)
		def.others = maxi(DictRead.get_int(effect, "others"), 0)
	def.counts = _int_dict(DictRead.get_dict(effect, "counts"))
	def.from_people = DictRead.get_bool(effect, "from_people", false)
	def.gain = _int_dict(DictRead.get_dict(effect, "resources"))
	def.world = DictRead.get_string(effect, "world")
	def.site = DictRead.get_string(effect, "site")
	def.trait_id = DictRead.get_string(effect, "trait")
	def.months = maxi(DictRead.get_int(effect, "months"), 0)
	def.from = DictRead.get_string(effect, "from")
	def.at_least = maxi(DictRead.get_int(effect, "at_least", 1), 1)
	def.cost_each = _int_dict(DictRead.get_dict(effect, "cost_each"))
	def.blood = maxi(DictRead.get_int(effect, "blood"), 0)
	var dying: Array = DictRead.get_array(effect, "deaths" if def.kind != WAKE else "fails")
	if dying.size() == 2:
		def.deaths = Vector2i(clampi(roundi(DictRead.to_float(dying[0])), 0, 100), clampi(roundi(DictRead.to_float(dying[1])), 0, 100))
	if def.kind == CALL:
		def.calling = CallingDef.from_dict(effect)
	if def.kind == WAKE and (def.unit.is_empty() or def.blood == 0):
		errors.append("ritual '%s': waking needs effect unit and blood" % def.id)
	if def.kind == TRAIN and (def.from.is_empty() or def.unit.is_empty()):
		errors.append("ritual '%s': training needs effect from and unit" % def.id)
	def.cures = DictRead.get_string(effect, "cures", "rest")
	if def.cures == "none":
		def.cures = ""
	elif not ["rest", "all"].has(def.cures):
		errors.append("ritual '%s': cures must be rest, all or none" % def.id)
	# Conditions live in their own block (older files had them at the top level).
	var conditions: Dictionary = DictRead.get_dict(data, "conditions") if data.has("conditions") else data
	def.any_commander = DictRead.get_string(conditions, "commander", "caster") == "any" \
		or DictRead.get_bool(conditions, "any_commander", false)
	def.sites = DictRead.get_string_array(conditions, "sites")
	def.commanders = DictRead.get_string_array(conditions, "commanders")
	def.secret = DictRead.get_string(conditions, "secret")
	def.kin = DictRead.get_string(conditions, "kin")
	def.requires = RequirementDef.list_from(conditions, "requires", "ritual '%s'" % def.id, errors)
	def.once = DictRead.get_bool(conditions, "once", false)
	if def.id.is_empty():
		errors.append("ritual entry without an id")
	if not TYPES.has(def.kind):
		errors.append("ritual '%s': unknown type '%s'" % [def.id, def.kind])
	return def


## What casting costs with [param army]: the cost, and for a training [member cost_each] for every unit trained.
func cost_with(army: ArmyState) -> Dictionary[String, int]:
	var total: Dictionary[String, int] = cost.duplicate()
	if kind != TRAIN:
		return total
	var trained: int = trainees(army).size()
	for resource: String in cost_each:
		total[resource] = (total[resource] if total.has(resource) else 0) + cost_each[resource] * trained
	return total


## The units of [param army] a training ritual trains.
func trainees(army: ArmyState) -> Array[UnitState]:
	var found: Array[UnitState] = []
	if army == null or from.is_empty():
		return found
	for unit_state: UnitState in army.units:
		if unit_state.def_id == from:
			found.append(unit_state)
	return found


## How many units a summoning gives on a site of kind [param site_id] ("" off sites).
func count_at(site_id: String) -> int:
	return counts[site_id] if counts.has(site_id) else count


## "Summoning", "Healing" ... for menus.
static func type_name(type_id: String) -> String:
	return Lang.t(type_id.capitalize())


## Whether a player of [param faction_id] may cast it.
func open_to(faction_id: String) -> bool:
	return faction.is_empty() or faction == faction_id


## Whether [param player] knows this ritual: open to their faction and its secret learned.
func known_by(player: PlayerState) -> bool:
	return open_to(player.faction_id) and (secret.is_empty() or player.secrets.has(secret)) and (kin.is_empty() or player.kin.has(kin))


static func _int_dict(source: Dictionary) -> Dictionary[String, int]:
	var result: Dictionary[String, int] = {}
	for key: Variant in source.keys():
		result[str(key)] = DictRead.get_int(source, str(key))
	return result
