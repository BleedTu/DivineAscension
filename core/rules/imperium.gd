class_name Imperium
extends RefCounted
## Serving an NPC overlord: the Senator ([member FactionDef.subject]) under the Empire. Placeholders throughout.
##
## - Taxes: each month, right after income, the subject pays the tax of its rank (the noble's when it lost its
##   title) on the gold it earned, into the overlord's real treasury.
## - Favor and rank: favor comes from services ([ImperialCommand]), each with its own cooldown so none can be
##   abused: gold given and armies given (they join the overlord's forces). It fades slowly as months pass. Its rank is the highest whose favor
##   it has, at least 1. Favor below [member SubjectDef.lose_title_below] costs the title for good: it is a noble,
##   taxed harder and allowed only so many troops in all its armies.
## - Imperial armies: from a rank on it may ask for one of the overlord's patrols, which serves it for some
##   months, and now and then one is given without asking; from a higher rank it may buy one for a dear price.
##   Asking and buying spend favor, so the rank may fall with it.
##   When their months are over they go back to the overlord.
## - The damage ledger: feuds are allowed, but the value of units killed and sites taken from the overlord or
##   fellow subjects within a year is counted; past what is tolerated the overlord demands that much in gold.
##   Unpaid by its deadline, the subject is declared a rebel for good: it serves nobody, the overlord's armies
##   lent to it go back, the two are irredeemable, and the overlord's patrols hunt it ([NpcFactions]).
## - Rank opens doors: a site with [member SiteDef.open_from_rank] is open to its subjects of that rank.
##
## Responsible for: the rules of serving. Paying and checks for each service are [ImperialCommand]'s.

const GIVE_GOLD: String = "give_gold"
const GIVE_ARMY: String = "give_army"
const ASK_ARMY: String = "ask_army"
const BUY_ARMY: String = "buy_army"
const PAY: String = "pay_compensation"
const VOTE: String = "vote"
const SERVICES: PackedStringArray = [GIVE_GOLD, GIVE_ARMY, ASK_ARMY, BUY_ARMY, PAY, VOTE]


## What [param player]'s faction owes its overlord, or null when it serves nobody.
static func subject_def(content: ContentDB, player: PlayerState) -> SubjectDef:
	var faction: FactionDef = content.get_faction(player.faction_id)
	return faction.subject if faction != null else null


## The overlord's seat in this game, or null when [param player] serves nobody here (a rebel serves nobody).
static func overlord(content: ContentDB, state: GameState, player: PlayerState) -> PlayerState:
	return null if player.rebel else lord_seat(content, state, player)


## The seat of the faction [param player]'s faction serves, rebel or not; null when there is none in this game.
static func lord_seat(content: ContentDB, state: GameState, player: PlayerState) -> PlayerState:
	var def: SubjectDef = subject_def(content, player)
	if def == null:
		return null
	var seat: PlayerState = NpcFactions.seat_of(state, def.of)
	return seat if seat != null and not seat.eliminated else null


## The players who serve [param lord] now, by id.
static func subjects_of(content: ContentDB, state: GameState, lord: PlayerState) -> Array[PlayerState]:
	var found: Array[PlayerState] = []
	for player: PlayerState in state.players:
		var serving: PlayerState = overlord(content, state, player) if not player.eliminated else null
		if serving != null and serving.id == lord.id:
			found.append(player)
	return found


## The rebels [param lord] hunts, by id.
static func rebels_of(content: ContentDB, state: GameState, lord: PlayerState) -> Array[PlayerState]:
	var found: Array[PlayerState] = []
	for player: PlayerState in state.players:
		if player.rebel and not player.eliminated:
			var seat: PlayerState = lord_seat(content, state, player)
			if seat != null and seat.id == lord.id:
				found.append(player)
	return found


static func is_subject(content: ContentDB, state: GameState, player: PlayerState) -> bool:
	return overlord(content, state, player) != null


## [param player]'s rank: 1 up, 0 for a noble or one who serves nobody.
static func rank_of(content: ContentDB, state: GameState, player: PlayerState) -> int:
	if player.noble or not is_subject(content, state, player):
		return 0
	return maxi(subject_def(content, player).rank_at(player.favor), 1)


## The name of [param player]'s rank ("Noble" once the title is lost), "" for one who serves nobody.
static func rank_name(content: ContentDB, state: GameState, player: PlayerState) -> String:
	if player.rebel and lord_seat(content, state, player) != null:
		return Lang.t("Rebel")
	if not is_subject(content, state, player):
		return ""
	if player.noble:
		return Lang.t("Noble")
	return subject_def(content, player).ranks[rank_of(content, state, player) - 1].name


## The share of its gold income [param player] pays in tax, in percent (0 for one who serves nobody).
static func tax_percent(content: ContentDB, state: GameState, player: PlayerState) -> int:
	if not is_subject(content, state, player):
		return 0
	var def: SubjectDef = subject_def(content, player)
	var lord: PlayerState = overlord(content, state, player)
	var relief: int = lord.relief if state.turn < lord.relief_until else 0
	if player.noble:
		return maxi(def.noble_tax - relief, 0)
	return maxi(def.ranks[rank_of(content, state, player) - 1].tax - relief, 0)


## How many more troops [param player] may have in all its armies; -1 for no limit (only a noble has one).
static func troop_room(content: ContentDB, state: GameState, player: PlayerState) -> int:
	if not player.noble or not is_subject(content, state, player):
		return -1
	var troops: int = 0
	for army: ArmyState in state.armies_of(player.id):
		troops += army.units.size()
	return maxi(subject_def(content, player).noble_army_cap - troops, 0)


## Whether [param player] may take [param count] more troops.
static func can_take(content: ContentDB, state: GameState, player: PlayerState, count: int) -> bool:
	var room: int = troop_room(content, state, player)
	return room < 0 or count <= room


## Whether [param service] may be asked of [param player] this month (its cooldown is over).
static func ready(state: GameState, player: PlayerState, service: String) -> bool:
	return state.turn >= (player.ready_at[service] if player.ready_at.has(service) else 0)


## Takes every subject's tax from the gold of [param income] (the month's [constant GameEvent.INCOME] events)
## into its overlord's treasury.
static func collect_taxes(content: ContentDB, state: GameState, income: Array[GameEvent]) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for player: PlayerState in state.players:
		player.taxed = 0
	for event: GameEvent in income:
		if event.type != GameEvent.INCOME:
			continue
		var player: PlayerState = state.players[DictRead.get_int(event.data, "player")]
		var lord: PlayerState = overlord(content, state, player)
		if lord == null:
			continue
		var gold: int = DictRead.get_int(DictRead.get_dict(event.data, "income"), "gold")
		var percent: int = tax_percent(content, state, player)
		var tax: int = mini(floori(gold * percent / 100.0), player.resources["gold"] if player.resources.has("gold") else 0)
		if tax <= 0:
			continue
		var paid: Dictionary[String, int] = {"gold": tax}
		Economy.pay(player, paid)
		Economy.add(lord, paid)
		player.taxed = tax
		events.append(GameEvent.make(GameEvent.TAX_PAID, {"player": player.id, "to": lord.id, "gold": tax, "percent": percent}))
	return events


## [param player] gains [param amount] favor (less when negative): its rank follows, and too little costs the title.
static func gain_favor(content: ContentDB, state: GameState, player: PlayerState, amount: int, why: String) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	if not is_subject(content, state, player) or amount == 0:
		return events
	var before: int = rank_of(content, state, player)
	player.favor += amount
	events.append(GameEvent.make(GameEvent.FAVOR_CHANGED, {"player": player.id, "amount": amount, "favor": player.favor,
		"why": why, "from_rank": before, "rank": rank_of(content, state, player)}))
	if not player.noble and player.favor < subject_def(content, player).lose_title_below:
		player.noble = true
		events.append(GameEvent.make(GameEvent.TITLE_LOST, {"player": player.id}))
	if why == "decree":
		events.append_array(Coalitions.share_favor(content, state, player, amount))
	return events


## The favor [param army] is worth given to the overlord.
static func army_favor(content: ContentDB, player: PlayerState, army: ArmyState) -> int:
	var def: SubjectDef = subject_def(content, player)
	return floori(NpcFactions.power_of(content, [army]) / def.power_per_favor) if def != null else 0


## Gives [param gold] to the overlord.
static func give_gold(content: ContentDB, state: GameState, player: PlayerState, gold: int) -> Array[GameEvent]:
	var def: SubjectDef = subject_def(content, player)
	var paid: Dictionary[String, int] = {"gold": gold}
	Economy.pay(player, paid)
	Economy.add(overlord(content, state, player), paid)
	player.ready_at[GIVE_GOLD] = state.turn + def.gold_cooldown
	return gain_favor(content, state, player, floori(gold / float(def.gold_per_favor)), "gold")


## Gives [param army] to the overlord: it joins its forces, a patrol when it has a commander.
static func give_army(content: ContentDB, state: GameState, player: PlayerState, army: ArmyState) -> Array[GameEvent]:
	var def: SubjectDef = subject_def(content, player)
	var lord: PlayerState = overlord(content, state, player)
	var favor: int = army_favor(content, player, army)
	army.owner = lord.id
	army.attack_target = null
	player.loans.erase(army.id)
	if not army.leaderless():
		lord.patrols[army.id] = -1
	player.ready_at[GIVE_ARMY] = state.turn + def.army_cooldown
	return gain_favor(content, state, player, favor, "army")


## The overlord's patrol it would lend [param player], or null when it has none free.
static func free_patrol(content: ContentDB, state: GameState, player: PlayerState) -> ArmyState:
	var lord: PlayerState = overlord(content, state, player)
	if lord == null:
		return null
	var ids: Array[int] = lord.patrols.keys()
	ids.sort()
	for army_id: int in ids:
		var army: ArmyState = state.get_army(army_id)
		if army != null and army.owner == lord.id and army.attack_target == null and not army.leaderless():
			return army
	return null


## One of the overlord's patrols serves [param player] for its months; [param why] is "asked" or "given".
static func lend(content: ContentDB, state: GameState, player: PlayerState, army: ArmyState, why: String) -> Array[GameEvent]:
	var def: SubjectDef = subject_def(content, player)
	var lord: PlayerState = overlord(content, state, player)
	lord.patrols.erase(army.id)
	army.owner = player.id
	player.loans[army.id] = state.turn + def.lend_months
	var events: Array[GameEvent] = [GameEvent.make(GameEvent.ARMY_LENT, {"player": player.id, "army": army.id,
		"until": player.loans[army.id], "why": why})]
	if why == "asked":
		player.ready_at[ASK_ARMY] = state.turn + def.ask_cooldown
		events.append_array(gain_favor(content, state, player, -def.ask_favor, "asked"))
	return events


## Buys an army of the overlord's (its patrol's units) for [member SubjectDef.buy_price], at [param site].
static func buy(content: ContentDB, state: GameState, player: PlayerState, site: SiteState) -> Array[GameEvent]:
	var def: SubjectDef = subject_def(content, player)
	var lord: PlayerState = overlord(content, state, player)
	var faction: FactionDef = content.get_faction(lord.faction_id)
	Economy.pay(player, def.buy_price)
	Economy.add(lord, def.buy_price)
	var army: ArmyState = NpcFactions.raise(content, state, player.id, site.pos, faction.patrol_units)
	player.loans[army.id] = state.turn + def.buy_months
	player.ready_at[BUY_ARMY] = state.turn + def.buy_cooldown
	var events: Array[GameEvent] = [GameEvent.make(GameEvent.ARMY_LENT, {"player": player.id, "army": army.id,
		"until": player.loans[army.id], "why": "bought"})]
	events.append_array(gain_favor(content, state, player, -def.buy_favor, "bought"))
	return events


## How much favor [param player] loses this month as time passes (0 when it has none).
static func fading(content: ContentDB, player: PlayerState) -> int:
	var def: SubjectDef = subject_def(content, player)
	if def == null or player.favor <= 0:
		return 0
	return mini(maxi(floori(player.favor * def.fade_percent / 100.0), def.fade_least), player.favor)


## The month passes for every subject: its favor fades a little, armies whose months are over go back, and now
## and then the overlord gives one of its patrols to a subject of high enough rank that has none.
static func month_passed(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for player: PlayerState in state.players:
		var lord: PlayerState = overlord(content, state, player)
		if lord != null and not player.eliminated:
			events.append_array(gain_favor(content, state, player, -fading(content, player), "time"))
			events.append_array(reckon(content, state, player, lord))
			lord = overlord(content, state, player)
		var ids: Array[int] = player.loans.keys()
		ids.sort()
		for army_id: int in ids:
			var army: ArmyState = state.get_army(army_id)
			if army == null or army.owner != player.id:
				player.loans.erase(army_id)
			elif state.turn >= player.loans[army_id] or lord == null:
				player.loans.erase(army_id)
				if lord == null:
					continue
				army.owner = lord.id
				army.attack_target = null
				if not army.leaderless():
					lord.patrols[army.id] = -1
				events.append(GameEvent.make(GameEvent.ARMY_RETURNED, {"player": player.id, "army": army_id, "to": lord.id}))
		if lord == null or player.eliminated or not player.loans.is_empty():
			continue
		var def: SubjectDef = subject_def(content, player)
		if rank_of(content, state, player) < def.gift_from_rank or state.rng.range_int(1, 100) > def.gift_chance:
			continue
		var patrol: ArmyState = free_patrol(content, state, player)
		if patrol != null:
			events.append_array(lend(content, state, player, patrol, "given"))
	return events


## How many of [param lord_id]'s armies serve its subjects now.
static func lent_out(content: ContentDB, state: GameState, lord_id: int) -> int:
	var count: int = 0
	for player: PlayerState in state.players:
		var lord: PlayerState = overlord(content, state, player)
		if lord == null or lord.id != lord_id:
			continue
		for army_id: int in player.loans:
			var army: ArmyState = state.get_army(army_id)
			count += 1 if army != null and army.owner == player.id else 0
	return count


## Whether an army of [param owner_id] may enter a forbidden site of kind [param def]: a subject of its owner's
## faction of rank [member SiteDef.open_from_rank] or more.
static func may_enter(content: ContentDB, state: GameState, owner_id: int, def: SiteDef) -> bool:
	if def.open_from_rank <= 0 or owner_id < 0:
		return false
	var player: PlayerState = state.players[owner_id]
	var subject: SubjectDef = subject_def(content, player)
	return subject != null and subject.of == def.faction and rank_of(content, state, player) >= def.open_from_rank


## The value of a unit of kind [param def_id] for the damage ledger: its price (all resources), or its power when
## it has none.
static func unit_value(content: ContentDB, def_id: String) -> int:
	var def: UnitDef = content.get_unit(def_id)
	if def == null:
		return 0
	var total: int = 0
	for resource: String in def.cost:
		total += def.cost[resource]
	return ceili(total / float(maxi(def.recruit_count, 1))) if total > 0 else roundi(def.power())


## The value of a site for the damage ledger: its income for [member SubjectDef.site_months] months.
static func site_value(content: ContentDB, subject: SubjectDef, site: SiteState) -> int:
	var def: SiteDef = content.get_site(site.def_id)
	var total: int = 0
	if def != null:
		for resource: String in def.income:
			total += def.income[resource]
	return total * subject.site_months


## Whether harm to [param victim_id] goes into [param player]'s ledger: the victim is its overlord or serves it
## too, and did not start a feud with [param player] within the ledger's months (striking back is not counted).
static func counts_against(content: ContentDB, state: GameState, player: PlayerState, victim_id: int) -> bool:
	if not is_fellow(content, state, player, victim_id):
		return false
	var victim: PlayerState = state.players[victim_id]
	return victim.feud_against != player.id or state.turn - victim.feud_began >= subject_def(content, player).ledger_months


## Whether [param victim_id] is [param player]'s overlord or serves it too.
static func is_fellow(content: ContentDB, state: GameState, player: PlayerState, victim_id: int) -> bool:
	var lord: PlayerState = overlord(content, state, player)
	if lord == null or victim_id < 0 or victim_id == player.id:
		return false
	if victim_id == lord.id:
		return true
	var victim_lord: PlayerState = overlord(content, state, state.players[victim_id])
	return victim_lord != null and victim_lord.id == lord.id


## Writes this month's battles and captures (the events of [method ConquestRules.resolve_attacks]) into the
## attackers' ledgers.
static func record_damage(content: ContentDB, state: GameState, events: Array[GameEvent]) -> void:
	for event: GameEvent in events:
		if event.type == GameEvent.BATTLE:
			var owners: Array = DictRead.get_array(event.data, "owners")
			if owners.size() < 2:
				continue
			var attacker: int = roundi(DictRead.to_float(owners[Battle.ATTACKER]))
			var defender: int = roundi(DictRead.to_float(owners[Battle.DEFENDER]))
			if attacker < 0 or not counts_against(content, state, state.players[attacker], defender):
				continue
			var dead: Dictionary[int, bool] = {}
			for unit_id: Variant in DictRead.get_array(event.data, "dead"):
				dead[roundi(DictRead.to_float(unit_id))] = true
			var value: int = 0
			for unit: Dictionary in DictRead.get_dict_array(event.data, "units"):
				if DictRead.get_int(unit, "side") == Battle.DEFENDER and dead.has(DictRead.get_int(unit, "uid")):
					value += unit_value(content, DictRead.get_string(unit, "def"))
			_owe(state, state.players[attacker], value)
		elif event.type == GameEvent.SITE_CAPTURED:
			var taker: int = DictRead.get_int(event.data, "player", -1)
			var site: SiteState = state.sites[DictRead.get_int(event.data, "site")] if state.sites.has(DictRead.get_int(event.data, "site")) else null
			if taker >= 0 and site != null and counts_against(content, state, state.players[taker], DictRead.get_int(event.data, "from", -1)):
				_owe(state, state.players[taker], site_value(content, subject_def(content, state.players[taker]), site))


static func _owe(state: GameState, player: PlayerState, value: int) -> void:
	if value > 0:
		player.damage[state.turn] = (player.damage[state.turn] if player.damage.has(state.turn) else 0) + value


## The value in [param player]'s ledger within its window.
static func ledger_total(content: ContentDB, state: GameState, player: PlayerState) -> int:
	var def: SubjectDef = subject_def(content, player)
	var total: int = 0
	if def == null:
		return 0
	for month: int in player.damage:
		if month > state.turn - def.ledger_months:
			total += player.damage[month]
	return total


## The month's reckoning of [param player]'s ledger: old entries are forgotten, too much damage brings a demand,
## and a demand unpaid by its deadline makes a rebel.
static func reckon(content: ContentDB, state: GameState, player: PlayerState, lord: PlayerState) -> Array[GameEvent]:
	var def: SubjectDef = subject_def(content, player)
	for month: int in player.damage.keys():
		if month <= state.turn - def.ledger_months:
			player.damage.erase(month)
	if player.owed > 0:
		return declare_rebel(content, state, player) if state.turn >= player.owed_by else []
	var total: int = ledger_total(content, state, player)
	if total <= def.tolerated:
		return []
	player.owed = total
	player.owed_by = state.turn + def.pay_months
	return [GameEvent.make(GameEvent.COMPENSATION_DEMANDED, {"player": player.id, "to": lord.id, "gold": total, "until": player.owed_by})]


## Pays the compensation [param player] owes: the ledger is clean again.
static func pay_compensation(content: ContentDB, state: GameState, player: PlayerState) -> Array[GameEvent]:
	var lord: PlayerState = overlord(content, state, player)
	var paid: Dictionary[String, int] = {"gold": player.owed}
	Economy.pay(player, paid)
	Economy.add(lord, paid)
	var event: GameEvent = GameEvent.make(GameEvent.COMPENSATION_PAID, {"player": player.id, "to": lord.id, "gold": player.owed})
	player.owed = 0
	player.damage.clear()
	return [event]


## [param player] is a rebel for good: its overlord's armies go back, the two are irredeemable, and its
## termination is ordered.
static func declare_rebel(content: ContentDB, state: GameState, player: PlayerState) -> Array[GameEvent]:
	var lord: PlayerState = lord_seat(content, state, player)
	var events: Array[GameEvent] = []
	if lord == null or player.rebel:
		return events
	var ids: Array[int] = player.loans.keys()
	ids.sort()
	for army_id: int in ids:
		var army: ArmyState = state.get_army(army_id)
		if army != null and army.owner == player.id:
			army.owner = lord.id
			army.attack_target = null
			if not army.leaderless():
				lord.patrols[army.id] = -1
			events.append(GameEvent.make(GameEvent.ARMY_RETURNED, {"player": player.id, "army": army_id, "to": lord.id}))
	player.loans.clear()
	player.rebel = true
	player.owed = 0
	var before: String = Relations.level(content, state, player.id, lord.id)
	Relations.set_level(content, state, player.id, lord.id, Relations.IRREDEEMABLE)
	var turned: GameEvent = Relations.changed(content, state, lord.id, player.id, before, "rebel")
	events.append(GameEvent.make(GameEvent.REBEL_DECLARED, {"player": player.id, "by": lord.id}))
	if turned != null:
		events.append(turned)
	return events


## Where [param army] of [param lord] goes to hunt its rebels: the nearest rebel site or army on its world;
## null when there is none. Of an army that [param eyes] do not see (null: they see everything) it hears only roughly where it is ([method
## Director.whisper]).
static func hunted(content: ContentDB, state: GameState, lord: PlayerState, army: ArmyState, eyes: Eyes = null) -> WorldPos:
	var best: WorldPos = null
	var unseen: bool = false
	var best_gap: int = 0
	for rebel: PlayerState in rebels_of(content, state, lord):
		var places: Array[WorldPos] = []
		for site: SiteState in state.sites_of(rebel.id):
			places.append(site.pos)
		for other: ArmyState in state.armies_of(rebel.id):
			places.append(other.pos)
		for pos: WorldPos in places:
			var gap: int = maxi(absi(pos.cell.x - army.pos.cell.x), absi(pos.cell.y - army.pos.cell.y))
			if pos.world == army.pos.world and (best == null or gap < best_gap):
				best = pos
				best_gap = gap
				unseen = eyes != null and state.site_at(pos) == null and not eyes.sees(pos)
	if unseen:
		return Director.whisper(content, state, army.pos, best, Traits.walk_costs(content, army))
	return best
