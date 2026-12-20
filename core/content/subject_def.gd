class_name SubjectDef
extends RefCounted
## How a faction serves an NPC overlord ([Imperium]): the Senator under the Empire. From the "subject" block of
## the faction in data/factions.json. All numbers are placeholders.

## One rank: its name, the favor it needs, and the share of gold income taxed away at it.
class Rank:
	var name: String = ""
	var favor: int = 0
	var tax: int = 0

## The NPC faction it serves.
var of: String = ""
## Ranks from the lowest (1) up; the overlord's ruler is the rank above them all.
var ranks: Array[Rank] = []
## Favor below this costs the title: the subject becomes a noble for good.
var lose_title_below: int = -100
## The noble: its tax and the most troops it may have in all its armies.
var noble_tax: int = 50
var noble_army_cap: int = 30
## Gold given: favor for every this much gold, at least this much at a time, months before the next gift.
var gold_per_favor: int = 10
var gold_least: int = 100
var gold_cooldown: int = 3
## An army given (it joins the overlord's forces): favor for every this much power, months before the next.
var power_per_favor: int = 20
var army_cooldown: int = 6
## Asking for one of the overlord's armies: from which rank, for how many months, months before asking again;
## and the chance each month, from rank [member gift_from_rank], that one is given without asking.
var ask_from_rank: int = 4
var lend_months: int = 6
## The favor an army asked for costs (spent: the rank may fall with it).
var ask_favor: int = 50
var ask_cooldown: int = 12
var gift_from_rank: int = 2
var gift_chance: int = 4
## Buying one of the overlord's armies: from which rank, its price, how many months it serves, months between.
var buy_from_rank: int = 7
var buy_price: Dictionary[String, int] = {}
var buy_months: int = 20
## The favor a bought army costs on top of [member buy_price].
var buy_favor: int = 150
## The damage ledger ([Imperium]): the value of units killed and sites taken from the overlord or fellow subjects
## in the last [member ledger_months] months. Above [member tolerated] the overlord demands that much in gold,
## to be paid within [member pay_months] months; unpaid, the subject is declared a rebel. A site is worth its
## income for [member site_months] months.
var ledger_months: int = 12
var tolerated: int = 400
var pay_months: int = 6
var site_months: int = 12
var buy_cooldown: int = 6
## Favor fades by this percent each month (rounded down, but at least [member fade_least] while above 0), so it
## is worth more used soon than hoarded; it never fades below 0.
var fade_percent: float = 1.0
var fade_least: int = 1


static func from_dict(data: Dictionary, faction_id: String, errors: PackedStringArray) -> SubjectDef:
	var def: SubjectDef = SubjectDef.new()
	def.of = DictRead.get_string(data, "of")
	var last: int = -2147483648
	for entry: Dictionary in DictRead.get_dict_array(data, "ranks"):
		var rank: Rank = Rank.new()
		rank.name = DictRead.get_string(entry, "name")
		rank.favor = DictRead.get_int(entry, "favor")
		rank.tax = clampi(DictRead.get_int(entry, "tax"), 0, 100)
		if rank.favor <= last:
			errors.append("faction '%s': subject ranks must need more favor each" % faction_id)
		last = rank.favor
		def.ranks.append(rank)
	if def.of.is_empty() or def.ranks.is_empty():
		errors.append("faction '%s': a subject needs of and ranks" % faction_id)
	def.lose_title_below = DictRead.get_int(data, "lose_title_below", def.lose_title_below)
	var noble: Dictionary = DictRead.get_dict(data, "noble")
	def.noble_tax = clampi(DictRead.get_int(noble, "tax", def.noble_tax), 0, 100)
	def.noble_army_cap = maxi(DictRead.get_int(noble, "army_cap", def.noble_army_cap), 1)
	var gold: Dictionary = DictRead.get_dict(data, "give_gold")
	def.gold_per_favor = maxi(DictRead.get_int(gold, "gold_per_favor", def.gold_per_favor), 1)
	def.gold_least = maxi(DictRead.get_int(gold, "least", def.gold_least), 1)
	def.gold_cooldown = maxi(DictRead.get_int(gold, "cooldown", def.gold_cooldown), 0)
	var army: Dictionary = DictRead.get_dict(data, "give_army")
	def.power_per_favor = maxi(DictRead.get_int(army, "power_per_favor", def.power_per_favor), 1)
	def.army_cooldown = maxi(DictRead.get_int(army, "cooldown", def.army_cooldown), 0)
	var ask: Dictionary = DictRead.get_dict(data, "lend")
	def.ask_from_rank = DictRead.get_int(ask, "ask_from_rank", def.ask_from_rank)
	def.lend_months = maxi(DictRead.get_int(ask, "months", def.lend_months), 1)
	def.ask_favor = maxi(DictRead.get_int(ask, "favor", def.ask_favor), 0)
	def.ask_cooldown = maxi(DictRead.get_int(ask, "cooldown", def.ask_cooldown), 0)
	def.gift_from_rank = DictRead.get_int(ask, "gift_from_rank", def.gift_from_rank)
	def.gift_chance = clampi(DictRead.get_int(ask, "gift_chance", def.gift_chance), 0, 100)
	var buy: Dictionary = DictRead.get_dict(data, "buy")
	def.buy_from_rank = DictRead.get_int(buy, "from_rank", def.buy_from_rank)
	var price: Dictionary = DictRead.get_dict(buy, "price")
	for key: Variant in price.keys():
		def.buy_price[str(key)] = DictRead.get_int(price, str(key))
	def.buy_months = maxi(DictRead.get_int(buy, "months", def.buy_months), 1)
	def.buy_favor = maxi(DictRead.get_int(buy, "favor", def.buy_favor), 0)
	def.buy_cooldown = maxi(DictRead.get_int(buy, "cooldown", def.buy_cooldown), 0)
	var ledger: Dictionary = DictRead.get_dict(data, "ledger")
	def.ledger_months = maxi(DictRead.get_int(ledger, "months", def.ledger_months), 1)
	def.tolerated = maxi(DictRead.get_int(ledger, "tolerated", def.tolerated), 0)
	def.pay_months = maxi(DictRead.get_int(ledger, "pay_months", def.pay_months), 1)
	def.site_months = maxi(DictRead.get_int(ledger, "site_months", def.site_months), 0)
	var fade: Dictionary = DictRead.get_dict(data, "fade")
	def.fade_percent = maxf(DictRead.get_float(fade, "percent", def.fade_percent), 0.0)
	def.fade_least = maxi(DictRead.get_int(fade, "least", def.fade_least), 0)
	return def


## The rank (1 up) that [param favor] reaches; 0 below the first.
func rank_at(favor: int) -> int:
	var reached: int = 0
	for index: int in ranks.size():
		if favor >= ranks[index].favor:
			reached = index + 1
	return reached
