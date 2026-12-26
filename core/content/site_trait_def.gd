class_name SiteTraitDef
extends RefCounted
## One trait a site can have, from data/site_traits.json: a name, what it means, a picture, and what it does.

var id: String = ""
var name: String = ""
var description: String = ""
## The picture's name in the interface's icons; the id unless the data says otherwise.
var icon: String = ""
## Independents of this kind (data/bands.json) gather here over time: the site is a camp of theirs ([Independents]).
var band: String = ""
## How far its holder sees from it, in tiles; 0 for as far as from any site ([Sight]).
var sight: int = 0
## Armies of its holder that end a month there heal this many percent of their hit points instead of the usual; 0 for no
## change ([Economy]).
var heal: int = 0
## Armies of its holder that end a month there get this trait (data/traits.json) for so many months; "" for none.
var grants: String = ""
var grant_months: int = 0
## Every mercenary offer turns up this many percent more often for its holder ([Mercenaries]).
var offers_percent: int = 0
## This offer (data/mercenaries.json) stands open to its holder until somebody hired it, once for each such site.
var offer: String = ""

## Its song draws armies that end a month within so many tiles (0: it has none) up to [member lure_tiles] tiles toward it, and drowns some of
## those who come beside it: [member lure_drowns] percent of the soldiers who do not resist ([Lures]).
var lure_range: int = 0
var lure_tiles: int = 0
var lure_drowns: int = 0


static func from_dict(data: Dictionary, errors: PackedStringArray) -> SiteTraitDef:
	var def: SiteTraitDef = SiteTraitDef.new()
	def.id = DictRead.get_string(data, "id")
	def.name = DictRead.get_string(data, "name", def.id)
	def.description = DictRead.get_string(data, "description")
	def.icon = DictRead.get_string(data, "icon", def.id)
	def.band = DictRead.get_string(data, "band")
	def.sight = clampi(DictRead.get_int(data, "sight"), 0, 20)
	def.heal = clampi(DictRead.get_int(data, "heal"), 0, 100)
	def.offers_percent = maxi(DictRead.get_int(data, "offers_percent"), 0)
	def.offer = DictRead.get_string(data, "offer")
	var lure: Dictionary = DictRead.get_dict(data, "lure")
	def.lure_range = clampi(DictRead.get_int(lure, "range"), 0, 10)
	def.lure_tiles = clampi(DictRead.get_int(lure, "tiles", 1), 0, 10)
	def.lure_drowns = clampi(DictRead.get_int(lure, "drowns"), 0, 100)
	var granted: Dictionary = DictRead.get_dict(data, "grants")
	def.grants = DictRead.get_string(granted, "trait")
	def.grant_months = maxi(DictRead.get_int(granted, "months", 1), 1)
	if def.id.is_empty():
		errors.append("site trait entry without an id")
	return def
