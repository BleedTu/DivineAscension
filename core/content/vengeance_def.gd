class_name VengeanceDef
extends RefCounted
## How an NPC faction pays back whoever harasses it (the "vengeance" of a faction's realm in data/factions.json; the rules are in [Vengeance]).

## A band it sends out: its entry in data/bands.json, whom it is made of, the ground it searches within how many tiles, how much stronger than what
## it attacks it must be, how many months it stays, and with how many percent of its men it turns back.
class Party:
	var band: String = ""
	var units: Dictionary[String, int] = {}
	var ground: PackedStringArray = PackedStringArray()
	var radius: int = 6
	var odds: float = 1.0
	var stay: Vector2i = Vector2i(6, 10)
	var flees: int = 50

	func size() -> int:
		var count: int = 0
		for unit_id: String in units:
			count += units[unit_id]
		return count

## How much each wrong counts (a caravan attacked, any other army of theirs, a site taken), how much is forgotten each month once [member peace]
## months went by without another, and from how much on they send hunters beneath the sea and warriors onto the land.
var caravan: int = 10
var army: int = 15
var site: int = 30
var fade: int = 2
var peace: int = 6
var hunt_from: int = 20
var land_from: int = 50
## The kinds of site whose guards are called for it first, within how many tiles, and how many stay at each.
var recall: PackedStringArray = PackedStringArray()
var recall_within: int = 16
var recall_keep: int = 2
## Bands of theirs (data/bands.json) that are called back from what they do when the stores have not enough to hire anybody.
var recall_bands: PackedStringArray = PackedStringArray()
var hunters: Party = null
## Ashore: they also turn back when they have only [member hurt] percent of their health left; what each of them carries off from a place, and how many
## of its people every ten of them kill.
var raiders: Party = null
var hurt: int = 60
var takes: Dictionary[String, int] = {}
var kills: int = 0


static func from_dict(data: Dictionary) -> VengeanceDef:
	var def: VengeanceDef = VengeanceDef.new()
	def.caravan = maxi(DictRead.get_int(data, "caravan", def.caravan), 0)
	def.army = maxi(DictRead.get_int(data, "army", def.army), 0)
	def.site = maxi(DictRead.get_int(data, "site", def.site), 0)
	def.fade = maxi(DictRead.get_int(data, "fade", def.fade), 0)
	def.peace = maxi(DictRead.get_int(data, "peace", def.peace), 0)
	def.hunt_from = maxi(DictRead.get_int(data, "hunt_from", def.hunt_from), 1)
	def.land_from = maxi(DictRead.get_int(data, "land_from", def.land_from), def.hunt_from)
	def.recall = DictRead.get_string_array(data, "recall")
	def.recall_within = maxi(DictRead.get_int(data, "recall_within", def.recall_within), 0)
	def.recall_keep = maxi(DictRead.get_int(data, "recall_keep", def.recall_keep), 0)
	def.recall_bands = DictRead.get_string_array(data, "recall_bands")
	def.hunters = _party(DictRead.get_dict(data, "hunters"))
	var ashore: Dictionary = DictRead.get_dict(data, "raiders")
	def.raiders = _party(ashore)
	def.hurt = clampi(DictRead.get_int(ashore, "hurt", def.hurt), 0, 100)
	def.takes = RealmDef._counts(ashore, "takes")
	def.kills = maxi(DictRead.get_int(ashore, "kills"), 0)
	return def


static func _party(data: Dictionary) -> Party:
	var party: Party = Party.new()
	party.band = DictRead.get_string(data, "band")
	party.units = RealmDef._counts(data, "units")
	party.ground = DictRead.get_string_array(data, "ground")
	party.radius = clampi(DictRead.get_int(data, "radius", party.radius), 1, 30)
	party.odds = maxf(DictRead.get_float(data, "odds", party.odds), 0.1)
	party.stay = RealmDef._range(data, "stay", party.stay)
	party.flees = clampi(DictRead.get_int(data, "flees", party.flees), 0, 100)
	return party
