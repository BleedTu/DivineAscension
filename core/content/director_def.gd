class_name DirectorDef
extends RefCounted
## How the Game Director paces what the independents do to the players ([Director]), from data/rules.json "director".

const RAID: String = "raid"
const PLUNDERED: String = "plundered"
const SITE_LOST: String = "site_lost"
const ATTACKED: String = "attacked"
const BEATEN: String = "beaten"
const REBELLION: String = "rebellion"
const HUNGER: String = "hunger"

## What each trouble adds to the pressure on a player (0 to 100), and how much of it is gone each month.
var weighs: Dictionary[String, int] = {}
var eases: int = 8
## From this pressure on a breather begins: for so many months (least, most) no new band is sent after them.
var peak: int = 60
var breather: Vector2i = Vector2i(3, 5)
## At least so many months lie between two breathers.
var between: int = 6
## How many bands may be after a player at once: at first, one more every so many months and every so many sites, and never more than most.
var bands_first: int = 2
var bands_months: int = 24
var bands_sites: int = 10
var bands_most: int = 6
## After so many months without trouble the whispers become precise, camps near send raiders more often, and one more band may come.
var calm: int = 5
## The chance, in percent of what it is, that a camp near sends raiders: to a player left in peace too long, and to one who needs a breather.
var likelier: int = 200
var rarer: int = 50
## How much a band wants a site another one is after already, in percent.
var crowd: int = 35
## The luck of who beat something strong: so many percent points more to find an item at a site, for so many months. 0: none.
var luck: int = 2
var luck_months: int = 3


static func from_dict(data: Dictionary) -> DirectorDef:
	var def: DirectorDef = DirectorDef.new()
	var given: Dictionary = DictRead.get_dict(data, "weighs")
	for trouble: Variant in given:
		def.weighs[str(trouble)] = clampi(DictRead.get_int(given, str(trouble)), 0, 100)
	def.eases = clampi(DictRead.get_int(data, "eases", def.eases), 0, 100)
	def.peak = clampi(DictRead.get_int(data, "peak", def.peak), 1, 100)
	def.breather = MindsDef._pair(data, "breather", def.breather, 0)
	def.between = maxi(DictRead.get_int(data, "between", def.between), 0)
	var bands: Dictionary = DictRead.get_dict(data, "bands")
	def.bands_first = maxi(DictRead.get_int(bands, "first", def.bands_first), 0)
	def.bands_months = maxi(DictRead.get_int(bands, "months", def.bands_months), 1)
	def.bands_sites = maxi(DictRead.get_int(bands, "sites", def.bands_sites), 1)
	def.bands_most = maxi(DictRead.get_int(bands, "most", def.bands_most), def.bands_first)
	def.calm = maxi(DictRead.get_int(data, "calm", def.calm), 1)
	# Whatever it changes, it at most doubles or halves.
	def.likelier = clampi(DictRead.get_int(data, "likelier", def.likelier), 100, 200)
	def.rarer = clampi(DictRead.get_int(data, "rarer", def.rarer), 50, 100)
	def.crowd = clampi(DictRead.get_int(data, "crowd", def.crowd), 0, 100)
	def.luck = clampi(DictRead.get_int(data, "luck", def.luck), 0, 10)
	def.luck_months = maxi(DictRead.get_int(data, "luck_months", def.luck_months), 0)
	return def
