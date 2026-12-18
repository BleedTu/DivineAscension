class_name RequirementDef
extends RefCounted
## One condition a player must meet, used by win conditions (data/victory.json) and by rituals that need more
## than resources (data/rituals.json "requires"). Each entry names one kind:
##
## - {"hold": site id, "count": N}: holds at least N sites of that kind (on any world).
## - {"resource": resource id, "amount": N}: has at least N of that resource stockpiled.
## - {"unit": unit id, "count": N}: has at least N such units in its armies.
## - {"secret": secret id}: has learned that secret (data/secrets.json).
## - {"world": world id}: has an army on that world.
## See [method VictoryRules.meets].

const HOLD: String = "hold"
const RESOURCE: String = "resource"
const UNIT: String = "unit"
const SECRET: String = "secret"
const WORLD: String = "world"
const KINDS: PackedStringArray = ["hold", "resource", "unit", "secret", "world"]

## One of [constant KINDS].
var kind: String = ""
## The site, resource, unit, secret or world it is about.
var target: String = ""
## How many are needed (sites, units or resources); 1 for secrets and worlds.
var amount: int = 1


static func from_dict(data: Dictionary, owner_name: String, errors: PackedStringArray) -> RequirementDef:
	var def: RequirementDef = RequirementDef.new()
	for kind_name: String in KINDS:
		if data.has(kind_name):
			def.kind = kind_name
			def.target = DictRead.get_string(data, kind_name)
	def.amount = maxi(DictRead.get_int(data, "amount" if def.kind == RESOURCE else "count", 1), 1)
	if def.kind.is_empty() or def.target.is_empty():
		errors.append("%s: a requirement needs one of %s" % [owner_name, ", ".join(KINDS)])
	return def


static func list_from(data: Dictionary, key: String, owner_name: String, errors: PackedStringArray) -> Array[RequirementDef]:
	var found: Array[RequirementDef] = []
	for entry: Dictionary in DictRead.get_dict_array(data, key):
		found.append(from_dict(entry, owner_name, errors))
	return found


## The unknown ids this requirement names, as "kind 'id'" lines; empty when all resolve.
func problems(content: ContentDB) -> PackedStringArray:
	var known: bool = true
	match kind:
		HOLD:
			known = content.sites.has(target)
		UNIT:
			known = content.units.has(target)
		SECRET:
			known = content.secrets.has(target)
		WORLD:
			known = content.worlds.has(target)
	return PackedStringArray() if known else PackedStringArray(["unknown %s '%s'" % [kind, target]])


## A short description for the player, such as "hold 4 of the Heavenly Gate sites".
func describe(content: ContentDB) -> String:
	match kind:
		HOLD:
			var site: SiteDef = content.get_site(target)
			var site_name: String = site.name if site != null else target
			return Lang.t("hold the %s") % site_name if amount == 1 else Lang.t("hold %d of the %s sites") % [amount, site_name]
		RESOURCE:
			return Lang.t("have %d %s") % [amount, target]
		UNIT:
			var unit: UnitDef = content.get_unit(target)
			return Lang.t("have %d %s") % [amount, unit.name if unit != null else target]
		SECRET:
			var secret: SecretDef = content.get_secret(target)
			return Lang.t("know %s") % (secret.name if secret != null else target)
		WORLD:
			var world: WorldDef = content.get_world(target)
			return Lang.t("have an army in %s") % (world.name if world != null else target)
	return target
