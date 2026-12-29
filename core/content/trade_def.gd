class_name TradeDef
extends RefCounted
## How a guild of merchants trades (data/factions.json "trade"), and what players' own caravans do ([Merchants]).

## Its caravans, its ships, or a player's caravans.
class Party:
	## The entry of data/bands.json that names them.
	var band: String = ""
	## Who goes along: unit id -> count. No commanders: nobody gives them orders.
	var units: Dictionary[String, int] = {}
	## One for every so many places of trade it could go to, and at most so many. For a player's: at most so many from each market.
	var places_each: int = 5
	var most: int = 20
	## How far they go, in tiles.
	var reach: int = 25
	## What they carry: resource -> the least and the most.
	var goods: Dictionary[String, Vector2i] = {}

## Where merchants trade: site id -> the gold its holder gets when some arrive from there or set out for there.
var pays: Dictionary[String, int] = {}
var caravans: Party = Party.new()
var ships: Party = Party.new()
## What the guild earns with every arrival.
var profit: int = 0
## Months they rest where they arrive: least and most.
var rest: Vector2i = Vector2i(1, 3)
## Whoever takes one of these sites from the guild is banned from its trade for good.
var bans: PackedStringArray = PackedStringArray()
## What who is banned pays to be forgiven ([AtoneCommand]).
var atone: Dictionary[String, int] = {}
## A player's own caravans: the price of one, what it earns in percent of [member pays] and for every tile between its market and there.
var own: Party = Party.new()
var cost: Dictionary[String, int] = {}
var share: int = 300
var per_tile: int = 2


static func from_dict(data: Dictionary) -> TradeDef:
	var def: TradeDef = TradeDef.new()
	def.pays = _numbers(DictRead.get_dict(data, "pays"))
	def.caravans = _party(DictRead.get_dict(data, "caravans"))
	def.ships = _party(DictRead.get_dict(data, "ships"))
	def.profit = maxi(DictRead.get_int(data, "profit"), 0)
	def.rest = IslandsDef.span(data, "rest", def.rest)
	def.bans = DictRead.get_string_array(data, "bans")
	def.atone = _numbers(DictRead.get_dict(data, "atone"))
	var given: Dictionary = DictRead.get_dict(data, "own")
	def.own = _party(given)
	def.cost = _numbers(DictRead.get_dict(given, "cost"))
	def.share = maxi(DictRead.get_int(given, "share", def.share), 0)
	def.per_tile = maxi(DictRead.get_int(given, "per_tile", def.per_tile), 0)
	return def


## The bands that trade.
func bands() -> PackedStringArray:
	return PackedStringArray([caravans.band, ships.band, own.band])


static func _party(data: Dictionary) -> Party:
	var party: Party = Party.new()
	party.band = DictRead.get_string(data, "band")
	party.units = _numbers(DictRead.get_dict(data, "units"))
	party.places_each = maxi(DictRead.get_int(data, "places_each", party.places_each), 1)
	party.most = maxi(DictRead.get_int(data, "most", party.most), 0)
	party.reach = clampi(DictRead.get_int(data, "reach", party.reach), 3, 200)
	var goods: Dictionary = DictRead.get_dict(data, "goods")
	for good: Variant in goods:
		party.goods[str(good)] = IslandsDef.span(goods, str(good), Vector2i.ZERO)
	return party


static func _numbers(data: Dictionary) -> Dictionary[String, int]:
	var found: Dictionary[String, int] = {}
	for key: Variant in data:
		found[str(key)] = maxi(DictRead.get_int(data, str(key)), 0)
	return found
