class_name Pirates
extends RefCounted
## Pirates ([PiracyDef]): an NPC faction that sails out of its coves, robs merchants and raids the coasts.
##
## - Each cove has a fleet. It rests at home, then goes for merchants, at sea best of all, else along the coast or a little way inland, or for a place
##   near the water. On the way it also attacks others at sea who are weaker than it. While it has nothing to go for it lies in wait near a place
##   where merchants trade.
## - To get at what lies on land it goes ashore and leaves its ships behind on the water. Whoever takes them strands the pirates: they become bandits.
## - What it robs it carries ([member BandState.goods]) and brings home, where it pays for lost men, and for more ships as they grow rich. From a place
##   where people live it drags some of them along: at home they are sold as slaves, to rulers who keep some if there are any, else far away.
##   Whoever beats the fleet or takes the cove has the loot, and sets the captives free.
## - They are enemies of everybody. **Who pays them** is left alone for some time ([member PlayerState.tributes]); when it is over, or their peace is
##   broken, they come again. **Who hires them** names an enemy who is not stronger than they are, the dearer the stronger it is: for some months
##   they go for that one's coasts, and leave their employer alone. Nobody gives them orders.
##
## **When all their coves are taken** they are gone, but not for ever: after some years they have a new one, on an island if there is a free one
## ([method _come_back]).
##
## Their state is a [BandState]: errand [constant BandState.REST], [constant BandState.RAID] or [constant BandState.HOME]; home the cove, mark the site
## or the army they are after, looked the months they are out, ships where theirs lie while they are ashore.

## Merchants at sea, beside the water and inland: how much rather they go for them. And for a place of the one they are hired against.
const LIKED: Vector3i = Vector3i(6, 2, 1)
const HIRED: int = 20
## How many of the targets drawn are looked at more closely before they wait another month.
const TRIES: int = 6


# --- Who they are ---

## The seat of the pirates; null when they are not in this game.
static func seat_of(content: ContentDB, state: GameState) -> PlayerState:
	return NpcFactions.seat_of(state, content.pirates.id) if content.pirates != null else null


static func is_seat(content: ContentDB, state: GameState, player_id: int) -> bool:
	return content.pirates != null and player_id >= 0 and state.players[player_id].npc and state.players[player_id].faction_id == content.pirates.id


## Whether [param army] is one of their fleets.
static func are(content: ContentDB, army: ArmyState) -> bool:
	return army.band != null and army.owner >= 0 and content.pirates != null and army.band.def_id == content.pirates.piracy.band


## The coves they still hold.
static func coves_of(content: ContentDB, state: GameState, seat: PlayerState) -> Array[SiteState]:
	return state.sites_of(seat.id).filter(func(site: SiteState) -> bool: return content.pirates.piracy.coves.has(site.def_id))


static func fleets_of(content: ContentDB, state: GameState, seat: PlayerState) -> Array[ArmyState]:
	return state.armies_of(seat.id, true).filter(func(army: ArmyState) -> bool: return are(content, army))


## Whether they leave player [param who] alone this month: it paid them, or they work for it.
static func spares(state: GameState, seat: PlayerState, who: int) -> bool:
	return who == seat.id or (seat.tributes.has(who) and seat.tributes[who] >= state.turn) or (seat.hired_by == who and at_work(state, seat))


## Whether somebody has hired them.
static func at_work(state: GameState, seat: PlayerState) -> bool:
	return seat.hired_by >= 0 and seat.hired_until >= state.turn


## The strength of all who fight for player [param who]: armies and garrisons.
static func strength_of(content: ContentDB, state: GameState, who: int) -> float:
	var total: float = NpcFactions.power_of(content, state.armies_of(who, true))
	for site: SiteState in state.sites_of(who):
		var kind: SiteDef = content.get_site(site.def_id)
		for unit_id: String in kind.garrison if site.building == 0 else ({} as Dictionary[String, int]):
			total += content.get_unit(unit_id).power() * kind.garrison[unit_id]
	return total


# --- Deals ---

## What player [param who] pays to be left alone.
static func tribute_of(content: ContentDB, state: GameState, who: int) -> int:
	return content.pirates.piracy.tribute + content.pirates.piracy.per_site * state.sites_of(who).size()


## What it costs to send them against player [param against].
static func hire_price(content: ContentDB, state: GameState, against: int) -> int:
	return content.pirates.piracy.hire + roundi(strength_of(content, state, against) * content.pirates.piracy.per_power / 100.0)


## Whether player [param who] keeps slaves: those soldiers it can recruit.
static func keeps_slaves(content: ContentDB, who: PlayerState) -> bool:
	var faction: FactionDef = content.get_faction(who.faction_id)
	return faction != null and Array(faction.recruits).any(func(unit_id: String) -> bool: return Classes.is_slave(content.get_unit(unit_id)))


## Whether player [param who] buys captives from them: those who keep slaves, and cults, which hold them for their rituals ([Cult]).
static func buys(content: ContentDB, who: PlayerState) -> bool:
	return keeps_slaves(content, who) or Cult.of(content, who) != null


## Where [param buyer] has the captives brought: a cult to its home, else to the first of its docks and pens; everybody else to their home, where people
## live. Null for nowhere.
static func place_for(content: ContentDB, state: GameState, buyer: PlayerState) -> SiteState:
	var home: SiteState = state.get_site(buyer.home_site)
	home = home if home != null and home.owner == buyer.id else null
	var cult: CultDef = Cult.of(content, buyer)
	if cult == null:
		return home if home != null and Population.region_at(state, home.pos) != null else null
	if home != null and cult.homes.has(home.def_id):
		return home
	for site: SiteState in state.sites_of(buyer.id):
		if cult.homes.has(site.def_id) and site.building == 0:
			return site
	return null


## How many captives they have for sale.
static func for_sale(content: ContentDB, state: GameState, seat: PlayerState) -> int:
	var count: int = 0
	for cove: SiteState in coves_of(content, state, seat):
		count += Horde.count(cove.captives)
	return count


## Player [param buyer] gets [param some] of their captives for gold: a cult holds them, for all others they become slaves in the region of its home.
## Returns how many.
static func sell_to(content: ContentDB, state: GameState, seat: PlayerState, buyer: PlayerState, some: int) -> int:
	var place: SiteState = place_for(content, state, buyer)
	var price: int = content.pirates.piracy.price
	var gold: int = buyer.resources["gold"] if buyer.resources.has("gold") else 0
	var left: int = mini(some, floori(gold / float(price))) if price > 0 else some
	if place == null or left <= 0:
		return 0
	var sold: Dictionary[String, int] = {}
	for cove: SiteState in coves_of(content, state, seat):
		left -= Cult._take(cove.captives, left, sold)
	var count: int = Horde.count(sold)
	if Cult.of(content, buyer) != null:
		for race: String in sold:
			place.captives[race] = (place.captives[race] if place.captives.has(race) else 0) + sold[race]
	else:
		var region: RegionMap.Region = Population.region_at(state, place.pos)
		region.free[Classes.SLAVE] = (region.free[Classes.SLAVE] if region.free.has(Classes.SLAVE) else 0) + count
	Economy.pay(buyer, {"gold": count * price} as Dictionary[String, int])
	Economy.add(seat, {"gold": count * price} as Dictionary[String, int])
	return count


## Whether player [param who] has a place that a fleet from one of their coves could raid.
static func can_raid(content: ContentDB, state: GameState, seat: PlayerState, who: int) -> bool:
	var rules: PiracyDef = content.pirates.piracy
	var fleet: ArmyState = ArmyState.new()
	fleet.band = BandState.create(rules.band, -1, BandState.REST)
	for cove: SiteState in coves_of(content, state, seat):
		fleet.pos = Merchants._berth(content, state, cove, cove.pos)
		if fleet.pos != null and state.sites_of(who).any(func(site: SiteState) -> bool:
				return site.pos.world == cove.pos.world and _gap(site.pos, cove.pos) <= rules.reach and Bands.worth_of(content, site, content.bands[rules.band]) > 0 \
					and _landing(content, state, fleet, site.pos) != null):
			return true
	return false


# --- The month ---

## A fleet for each cove when a game begins.
static func start(content: ContentDB, state: GameState) -> void:
	var seat: PlayerState = seat_of(content, state)
	if seat == null:
		return
	_growl(content, state, seat)
	for cove: SiteState in coves_of(content, state, seat):
		_launch(content, state, seat, cove, true)


static func month_passed(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var seat: PlayerState = seat_of(content, state)
	if seat == null:
		return events
	events.append_array(_keep_word(content, state, seat))
	_growl(content, state, seat)
	var coves: Array[SiteState] = coves_of(content, state, seat)
	if coves.is_empty():
		events.append_array(_come_back(content, state, seat))
	else:
		seat.cove_at = 0
	var fleets: Array[ArmyState] = fleets_of(content, state, seat)
	for cove: SiteState in coves:
		if not fleets.any(func(army: ArmyState) -> bool: return army.band.home == cove.id):
			_launch(content, state, seat, cove, false)
	for army: ArmyState in fleets:
		if army.attack_target == null:
			events.append_array(_month(content, state, seat, army, coves))
	_sell(content, state, seat, coves)
	return events


## Peace that was paid for ends when its time is over, or when the other side broke it.
static func _keep_word(content: ContentDB, state: GameState, seat: PlayerState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for who: int in seat.tributes.keys():
		var broken: bool = Relations.at_war(content, state, seat.id, who)
		if broken or seat.tributes[who] < state.turn:
			seat.tributes.erase(who)
			events.append(GameEvent.make(GameEvent.PIRATES_BACK, {"player": who, "broken": broken}))
	if seat.hired_by >= 0 and not at_work(state, seat):
		seat.hired_by = -1
		seat.hired_against = -1
	return events


## They are at war with everybody who has not paid.
static func _growl(content: ContentDB, state: GameState, seat: PlayerState) -> void:
	for other: PlayerState in state.players:
		if other != seat and not other.eliminated and not seat.tributes.has(other.id) and not Relations.at_war(content, state, seat.id, other.id):
			Relations.set_level(content, state, seat.id, other.id, Relations.HOSTILE)


## They have no cove: the time runs until they have a new one, with its guard and some gold. A fleet follows when they can pay for it.
static func _come_back(content: ContentDB, state: GameState, seat: PlayerState) -> Array[GameEvent]:
	var rules: PiracyDef = content.pirates.piracy
	if seat.cove_at == 0:
		seat.cove_at = state.turn + maxi(state.rng.range_int(rules.returns.x, rules.returns.y), 1)
	if state.turn < seat.cove_at:
		return []
	var kind: SiteDef = content.get_site(rules.coves[0])
	var at: WorldPos = _new_place(content, state)
	if at == null:
		# Everything is taken: they look again next month.
		return []
	var cove: SiteState = SiteState.create(state.new_id(), kind, at)
	cove.owner = seat.id
	state.sites[cove.id] = cove
	TownNames.fill(content, state)
	NpcFactions.raise(content, state, seat.id, at, kind.post)
	seat.resources["gold"] = maxi(seat.resources["gold"] if seat.resources.has("gold") else 0, rules.fresh_gold)
	seat.cove_at = 0
	return [GameEvent.make(GameEvent.PIRATES_RETURNED, {"site": cove.id, "pos": at.to_dict()})]


## So many tiles are looked at for a new cove, and an island is land of at most so many.
const LOOKED_AT: int = 1500
const ISLAND: int = 300
## No site of anybody is nearer to a new cove than this; with no such place left, than the second.
const ALONE: Array[int] = [4, 2, 1]


## Where a new cove can be: beside the open sea, in no region that somebody commands, with nobody near; on an island if one is found. Null for nowhere.
static func _new_place(content: ContentDB, state: GameState) -> WorldPos:
	var world: int = state.world_index_of(content.pirates.worlds[0])
	if world < 0:
		return null
	var map: WorldMap = state.worlds[world]
	var seas: PackedInt32Array = Landmass.of(content, map, Merchants._open(content, true))
	var lands: PackedInt32Array = Landmass.of(content, map, Merchants._open(content, false))
	for alone: int in ALONE:
		var second: WorldPos = null
		for _try: int in LOOKED_AT:
			var at: WorldPos = WorldPos.at(world, Vector2i(state.rng.range_int(1, map.width - 2), state.rng.range_int(1, map.height - 2)))
			var land: int = lands[at.cell.y * map.width + at.cell.x]
			if land == 0 or not Pathfinder.STRAIGHT.any(func(step: Vector2i) -> bool: return seas[0] > 0 and seas[(at.cell.y + step.y) * map.width + at.cell.x + step.x] == seas[0]):
				continue
			if not state.sites_within(world, Bands._square(at.cell, alone)).is_empty() or not state.armies_within(world, Bands._square(at.cell, 1)).is_empty():
				continue
			if state.regions and Population.commander_of(content, state, world, map.regions.region_at(at.cell)) != GameState.NOBODY:
				continue
			if lands.count(land) <= ISLAND:
				return at
			second = at if second == null else second
		if second != null:
			return second
	return null


## A fleet for [param cove]: free when the game begins, else for gold, whole or not at all.
static func _launch(content: ContentDB, state: GameState, seat: PlayerState, cove: SiteState, free: bool) -> void:
	var rules: PiracyDef = content.pirates.piracy
	var at: WorldPos = Merchants._berth(content, state, cove, cove.pos)
	var units: Dictionary[String, int] = rules.crew.duplicate()
	units[rules.ship] = 1
	var price: Dictionary[String, int] = _price(content, units)
	if at == null or not (free or Economy.can_afford(seat, price)):
		return
	if not free:
		Economy.pay(seat, price)
	var army: ArmyState = NpcFactions.raise(content, state, seat.id, at, units)
	army.band = BandState.create(rules.band, cove.id, BandState.REST)
	army.band.idle = state.rng.range_int(rules.rest.x, rules.rest.y)


static func _price(content: ContentDB, units: Dictionary[String, int]) -> Dictionary[String, int]:
	var total: Dictionary[String, int] = {}
	for unit_id: String in units:
		var each: Dictionary[String, int] = content.pirates.price_of(content.get_unit(unit_id))
		for good: String in each:
			total[good] = (total[good] if total.has(good) else 0) + each[good] * units[unit_id]
	return total


static func _month(content: ContentDB, state: GameState, seat: PlayerState, army: ArmyState, coves: Array[SiteState]) -> Array[GameEvent]:
	var band: BandState = army.band
	if Ships.on_water(content, state, army.pos):
		band.ships = null
	elif band.ships == null or _waiting(content, state, army) == null:
		return _strand(content, state, army)
	var home: SiteState = state.get_site(band.home)
	if home == null or not coves.has(home):
		home = null
		for cove: SiteState in coves:
			if home == null or _gap(cove.pos, army.pos) < _gap(home.pos, army.pos):
				home = cove
		if home == null:
			return _strand(content, state, army)
		band.home = home.id
		if band.errand == BandState.REST:
			_turn_home(band)
	# With something aboard they stay out for half their time at most, with captives not at all.
	if band.errand == BandState.RAID and (not band.captives.is_empty() or (not band.goods.is_empty() and band.looked * 2 >= content.pirates.piracy.out)):
		_turn_home(band)
	match band.errand:
		BandState.REST:
			if _gap(army.pos, home.pos) <= 1:
				_refill(content, state, seat, army)
				band.idle -= 1
				if band.idle <= 0 and state.turn >= content.pirates.piracy.after:
					if _set_out(content, state, seat, army):
						band.looked = 0
						return _hunt(content, state, seat, army, home)
					band.idle = 1
				return []
			_turn_home(band)
		BandState.RAID:
			return _hunt(content, state, seat, army, home)
	return _homeward(content, state, seat, army, home)


static func _turn_home(band: BandState) -> void:
	band.errand = BandState.HOME
	band.mark = -1
	band.goal = null
	band.whisper = null
	band.lose_way()


## Those who fell are replaced, and with gold to spare another ship with its crew joins.
static func _refill(content: ContentDB, state: GameState, seat: PlayerState, army: ArmyState) -> void:
	var rules: PiracyDef = content.pirates.piracy
	var ships: int = army.count_of(rules.ship)
	var whole: bool = ships > 0
	for unit_id: String in rules.crew:
		for _missing: int in rules.crew[unit_id] * maxi(ships, 1) - army.count_of(unit_id):
			whole = _enlist(content, state, seat, army, unit_id) and whole
	if ships == 0 or (whole and ships < rules.ships and Economy.can_afford(seat, _price(content, rules.crew.merged({rules.ship: 1} as Dictionary[String, int])))):
		_enlist(content, state, seat, army, rules.ship)
	army.rest(content)


static func _enlist(content: ContentDB, state: GameState, seat: PlayerState, army: ArmyState, unit_id: String) -> bool:
	var price: Dictionary[String, int] = _price(content, {unit_id: 1})
	if not Economy.can_afford(seat, price):
		return false
	Economy.pay(seat, price)
	army.units.append(UnitState.create(state.new_id(), content.get_unit(unit_id)))
	return true


## Some of the captives at home are sold: to a computer player who keeps slaves, else far away for half as much. People decide for themselves
## ([PirateDealCommand]).
static func _sell(content: ContentDB, state: GameState, seat: PlayerState, coves: Array[SiteState]) -> void:
	var rules: PiracyDef = content.pirates.piracy
	var some: int = ceili(for_sale(content, state, seat) * rules.sold / 100.0)
	if some <= 0:
		return
	for buyer: PlayerState in state.players:
		if buyer.is_ai and not buyer.npc and not buyer.eliminated and keeps_slaves(content, buyer) \
				and (buyer.resources["gold"] if buyer.resources.has("gold") else 0) > some * rules.price * 4:
			some -= sell_to(content, state, seat, buyer, some)
	var gone: Dictionary[String, int] = {}
	for cove: SiteState in coves:
		some -= Cult._take(cove.captives, some, gone)
	Economy.add(seat, {"gold": floori(Horde.count(gone) * rules.price / 2.0)} as Dictionary[String, int])


# --- What they go for ---

## Picks what [param army] goes for next: merchants, or a place near the water. False when there is nothing.
static func _set_out(content: ContentDB, state: GameState, seat: PlayerState, army: ArmyState) -> bool:
	var rules: PiracyDef = content.pirates.piracy
	var first: bool = not at_work(state, seat) and state.rng.range_int(1, 100) <= rules.robs
	for merchants: bool in [first, not first]:
		var found: int = _some_merchants(content, state, seat, army) if merchants else _some_place(content, state, seat, army)
		if found >= 0:
			army.band.errand = BandState.RAID
			army.band.mark = found
			army.band.goal = null
			army.band.lose_way()
			return true
	return false


## Every fleet at sea goes for the nearest place of player [param who] now, as long as it can beat who is there (for the debug panel).
static func send_against(content: ContentDB, state: GameState, who: int) -> void:
	var seat: PlayerState = seat_of(content, state)
	for army: ArmyState in fleets_of(content, state, seat) if seat != null else ([] as Array[ArmyState]):
		var nearest: SiteState = null
		for site: SiteState in state.sites_of(who):
			if army.band.ships == null and site.pos.world == army.pos.world and _worth(content, state, seat, site) > 0 and _stronger(content, state, army, site.pos) \
					and (nearest == null or _gap(site.pos, army.pos) < _gap(nearest.pos, army.pos)) and _landing(content, state, army, site.pos) != null:
				nearest = site
		if nearest != null:
			army.band.errand = BandState.RAID
			army.band.mark = nearest.id
			army.band.looked = 0
			army.band.lose_way()


static func _some_merchants(content: ContentDB, state: GameState, seat: PlayerState, army: ArmyState) -> int:
	var found: Array[ArmyState] = []
	var weights: Array[int] = []
	for other: ArmyState in state.armies_within(army.pos.world, Bands._square(army.pos.cell, content.pirates.piracy.reach)):
		var worth: int = _liking(content, state, seat, army, other) if Merchants.are(content, other) else 0
		if worth > 0:
			found.append(other)
			weights.append(maxi(floori(worth * 1000.0 / (10 + _gap(army.pos, other.pos))), 1))
	var picked: int = _draw(state, weights, func(index: int) -> bool: return _landing(content, state, army, found[index].pos) != null)
	return found[picked].id if picked >= 0 else -1


static func _some_place(content: ContentDB, state: GameState, seat: PlayerState, army: ArmyState) -> int:
	var found: Array[SiteState] = []
	var weights: Array[int] = []
	for site: SiteState in state.sites_within(army.pos.world, Bands._square(army.pos.cell, content.pirates.piracy.reach)):
		var worth: int = _worth(content, state, seat, site)
		if worth > 0 and _stronger(content, state, army, site.pos):
			found.append(site)
			weights.append(maxi(floori(worth * 100.0 * (HIRED if at_work(state, seat) and site.owner == seat.hired_against else 1) / (10 + _gap(army.pos, site.pos))), 1))
	var picked: int = _draw(state, weights, func(index: int) -> bool: return _landing(content, state, army, found[index].pos) != null)
	return found[picked].id if picked >= 0 else -1


## An index drawn by [param weights] for which [param fits]; -1 for none.
static func _draw(state: GameState, weights: Array[int], fits: Callable) -> int:
	for _try: int in TRIES:
		var total: int = 0
		for weight: int in weights:
			total += weight
		if total <= 0:
			return -1
		var roll: int = state.rng.range_int(1, total)
		var index: int = 0
		while roll > weights[index]:
			roll -= weights[index]
			index += 1
		if fits.call(index):
			return index
		weights[index] = 0
	return -1


## How much they want to raid [param site]; 0 for not at all.
static func _worth(content: ContentDB, state: GameState, seat: PlayerState, site: SiteState) -> int:
	if site.owner < 0 or site.unseen_by(seat.id) or spares(state, seat, site.owner) or not Relations.can_attack(content, state, seat.id, site.owner):
		return 0
	return Bands.worth_of(content, site, content.bands[content.pirates.piracy.band])


## How much they want to attack [param other]; 0 for not at all: not those in a site, nor whom they spare, and on land only merchants.
static func _liking(content: ContentDB, state: GameState, seat: PlayerState, army: ArmyState, other: ArmyState) -> int:
	if other.owner < 0 or spares(state, seat, other.owner) or not Relations.can_attack(content, state, seat.id, other.owner) or Veil.hides(content, state, other) \
			or state.site_at(other.pos) != null or Ships.adrift(content, other):
		return 0
	var at_sea: bool = Ships.on_water(content, state, other.pos)
	if not (at_sea or Merchants.are(content, other)) or not _stronger(content, state, army, other.pos):
		return 0
	if not Merchants.are(content, other):
		return 1
	return LIKED.x if at_sea else (LIKED.y if Ships.wet_sides(content, state, other.pos) > 0 else LIKED.z)


static func _stronger(content: ContentDB, state: GameState, army: ArmyState, at: WorldPos) -> bool:
	var site: SiteState = state.site_at(at)
	var against: float = NpcFactions.power_of(content, ConquestRules.hostile_armies_at(content, state, at, army.owner)) + ConquestRules.garrison_power(content, state, site, army.owner)
	return NpcFactions.power_of(content, [army]) >= content.pirates.piracy.odds * against * ConquestRules.wall_factor(content, site)


# --- At sea and ashore ---

## A month on the hunt: whoever they see and like best, else what they set out for.
static func _hunt(content: ContentDB, state: GameState, seat: PlayerState, army: ArmyState, home: SiteState) -> Array[GameEvent]:
	var band: BandState = army.band
	band.looked += 1
	var goal: WorldPos = null
	if band.looked <= content.pirates.piracy.out:
		goal = _in_sight(content, state, seat, army)
		if goal == null:
			goal = _marked(content, state, seat, army)
		if goal == null and band.ships == null and _set_out(content, state, seat, army):
			goal = _marked(content, state, seat, army)
	var spot: WorldPos = _spot(content, state, army, goal) if goal != null else null
	if spot == null and goal == null and band.ships == null and band.looked <= content.pirates.piracy.out:
		return _lie_in_wait(content, state, army)
	if spot == null:
		_turn_home(band)
		return _homeward(content, state, seat, army, home)
	return _go_for(content, state, army, goal, spot)


## A month's way to [param spot], from where they get at [param goal]: they attack it, or go ashore, when they are there.
static func _go_for(content: ContentDB, state: GameState, army: ArmyState, goal: WorldPos, spot: WorldPos) -> Array[GameEvent]:
	var events: Array[GameEvent] = _move(content, state, army, spot)
	if _gap(army.pos, goal) <= 1:
		events.append(_attack(content, state, army, goal))
	elif army.band.ships == null and army.pos.equals(spot):
		events.append_array(_go_ashore(content, state, army, goal))
	return events


## [param army] sails to the water near a place where merchants trade, by chance, the likelier the more it pays and the nearer it is, and waits there.
static func _lie_in_wait(content: ContentDB, state: GameState, army: ArmyState) -> Array[GameEvent]:
	var band: BandState = army.band
	if band.whisper == null and content.guild != null:
		var places: Array[SiteState] = Merchants.places_of(content, state).filter(func(site: SiteState) -> bool:
			return site.pos.world == army.pos.world and _gap(site.pos, army.pos) <= content.pirates.piracy.reach)
		var weights: Array[int] = []
		for site: SiteState in places:
			# Best where ships call.
			var calls: int = 5 if Merchants._berth(content, state, site, site.pos) != null else 1
			weights.append(maxi(floori(content.guild.trade.pays[site.def_id] * calls * 100.0 / (10 + _gap(site.pos, army.pos))), 1))
		var spots: Array[WorldPos] = []
		_draw(state, weights, func(index: int) -> bool:
			var spot: WorldPos = _landing(content, state, army, places[index].pos)
			if spot != null:
				spots.append(spot)
			return spot != null)
		band.whisper = spots[0] if not spots.is_empty() else null
	return _move(content, state, army, band.whisper) if band.whisper != null else ([] as Array[GameEvent])


## The army in sight they like best, the nearest first; null for none.
static func _in_sight(content: ContentDB, state: GameState, seat: PlayerState, army: ArmyState) -> WorldPos:
	var far: int = content.pirates.piracy.sight if army.band.ships == null else content.pirates.piracy.ashore
	var best: WorldPos = null
	var most: int = 0
	for other: ArmyState in state.armies_within(army.pos.world, Bands._square(army.pos.cell, far)):
		var worth: int = _liking(content, state, seat, army, other) * 100
		worth = worth - _gap(other.pos, army.pos) if worth > 0 else 0
		if worth > most and _spot(content, state, army, other.pos) != null:
			most = worth
			best = other.pos
	return best


## Where the site or the merchants are for which [param army] set out; null when they are not worth it any more.
static func _marked(content: ContentDB, state: GameState, seat: PlayerState, army: ArmyState) -> WorldPos:
	var site: SiteState = state.get_site(army.band.mark)
	if site != null:
		return site.pos if _worth(content, state, seat, site) > 0 and _stronger(content, state, army, site.pos) else null
	var other: ArmyState = state.get_army(army.band.mark)
	return other.pos if other != null and other.pos.world == army.pos.world and _liking(content, state, seat, army, other) > 0 else null


## Where [param army] has to be to get at [param goal]: on the water beside it or at the coast near it, or on land beside it. Null for no way.
static func _spot(content: ContentDB, state: GameState, army: ArmyState, goal: WorldPos) -> WorldPos:
	return _landing(content, state, army, goal) if army.band.ships == null else _beside(content, state, army, goal)


## The free tile of the ocean from which [param army] gets at [param goal]: beside it, or else at most [member PiracyDef.ashore] tiles away with a way over
## land; the nearest to there, then to them. Null for none.
static func _landing(content: ContentDB, state: GameState, army: ArmyState, goal: WorldPos) -> WorldPos:
	var map: WorldMap = state.worlds[goal.world]
	var seas: PackedInt32Array = Landmass.of(content, map, Merchants._open(content, true))
	var lands: PackedInt32Array = Landmass.of(content, map, Merchants._open(content, false))
	var here: int = seas[army.pos.cell.y * map.width + army.pos.cell.x]
	var there: int = lands[goal.cell.y * map.width + goal.cell.x]
	var best: WorldPos = null
	var least: int = 1 << 30
	var far: int = content.pirates.piracy.ashore if there > 0 else 1
	for y: int in range(maxi(goal.cell.y - far, 0), mini(goal.cell.y + far + 1, map.height)):
		for x: int in range(maxi(goal.cell.x - far, 0), mini(goal.cell.x + far + 1, map.width)):
			var at: WorldPos = WorldPos.at(goal.world, Vector2i(x, y))
			var way: int = _gap(at, goal) * 1000 + _gap(at, army.pos)
			if here == 0 or seas[y * map.width + x] != here or way >= least or at.equals(goal):
				continue
			if not at.equals(army.pos) and not state.armies_at(at).is_empty():
				continue
			if _gap(at, goal) > 1 and _coast(content, state, at, goal, lands, there) == null:
				continue
			best = at
			least = way
	return best


## The free tile of land beside [param at] on land number [param land] that is nearest to [param goal]; null for none.
static func _coast(_content: ContentDB, state: GameState, at: WorldPos, goal: WorldPos, lands: PackedInt32Array, land: int) -> WorldPos:
	var map: WorldMap = state.worlds[at.world]
	var best: WorldPos = null
	for step: Vector2i in Pathfinder.STRAIGHT + Pathfinder.DIAGONAL:
		var beach: WorldPos = WorldPos.at(at.world, at.cell + step)
		if map.in_bounds(beach.cell) and lands[beach.cell.y * map.width + beach.cell.x] == land and state.site_at(beach) == null and state.armies_at(beach).is_empty() \
				and (best == null or _gap(beach, goal) < _gap(best, goal)):
			best = beach
	return best


## The free tile of land beside [param goal] nearest to [param army], where it stands itself if it is beside it; null for none.
static func _beside(content: ContentDB, state: GameState, army: ArmyState, goal: WorldPos) -> WorldPos:
	if _gap(army.pos, goal) <= 1:
		return army.pos
	var lands: PackedInt32Array = Landmass.of(content, state.worlds[goal.world], Merchants._open(content, false))
	return _coast(content, state, goal, army.pos, lands, lands[army.pos.cell.y * state.worlds[goal.world].width + army.pos.cell.x])


## A month's way to [param spot].
static func _move(content: ContentDB, state: GameState, army: ArmyState, spot: WorldPos) -> Array[GameEvent]:
	if spot.equals(army.pos):
		return []
	army.band.goal = spot.duplicate_pos()
	return Gatherers._walk(content, state, army)


## They attack [param goal] when the month ends. From their ships, these wait where they are now.
static func _attack(content: ContentDB, state: GameState, army: ArmyState, goal: WorldPos) -> GameEvent:
	if army.band.ships == null and not Ships.on_water(content, state, goal):
		army.band.ships = army.pos.duplicate_pos()
	army.band.lose_way()
	army.attack_target = goal.duplicate_pos()
	army.attack_order = state.new_id()
	army.spend_all()
	return GameEvent.make(GameEvent.ATTACK_ORDERED, {"army": army.id, "owner": army.owner, "target": goal.to_dict(), "from": army.pos.to_dict()})


## They leave their ships and step onto the land, on their way to [param goal].
static func _go_ashore(content: ContentDB, state: GameState, army: ArmyState, goal: WorldPos) -> Array[GameEvent]:
	var map: WorldMap = state.worlds[goal.world]
	var lands: PackedInt32Array = Landmass.of(content, map, Merchants._open(content, false))
	var beach: WorldPos = _coast(content, state, army.pos, goal, lands, lands[goal.cell.y * map.width + goal.cell.x])
	if beach == null:
		return []
	Ships.leave(content, state, army)
	army.band.ships = army.pos.duplicate_pos()
	return [_step(army, beach)]


static func _step(army: ArmyState, to: WorldPos) -> GameEvent:
	var from: WorldPos = army.pos
	army.pos = to.duplicate_pos()
	army.spend_all()
	army.band.goal = null
	army.band.lose_way()
	return GameEvent.make(GameEvent.ARMY_MOVED, {"army": army.id, "from": from.to_dict(), "to": to.to_dict(), "path": [[to.cell.x, to.cell.y, to.world]]})


## The ships of [param army] that wait for it; null when they are gone.
static func _waiting(content: ContentDB, state: GameState, army: ArmyState) -> ArmyState:
	for other: ArmyState in state.armies_at(army.band.ships):
		if other.owner == army.owner and other.band == null and Ships.places(content, other) > 0:
			return other
	return null


## Back to the ships, then home; there they unload.
static func _homeward(content: ContentDB, state: GameState, seat: PlayerState, army: ArmyState, home: SiteState) -> Array[GameEvent]:
	var band: BandState = army.band
	if band.ships != null:
		var landing: WorldPos = _beside(content, state, army, band.ships)
		var back: Array[GameEvent] = _move(content, state, army, landing) if landing != null else ([] as Array[GameEvent])
		if _gap(army.pos, band.ships) <= 1:
			var ships: ArmyState = _waiting(content, state, army)
			army.units.append_array(ships.units)
			state.remove_army(ships.id)
			back.append(_step(army, band.ships))
			band.ships = null
		return back
	band.looked += 1
	# On the way they take what comes near, but not for ever.
	var prey: WorldPos = _in_sight(content, state, seat, army) if band.looked <= content.pirates.piracy.out * 2 else null
	if prey != null:
		return _go_for(content, state, army, prey, _spot(content, state, army, prey))
	var berth: WorldPos = Merchants._berth(content, state, home, army.pos)
	var events: Array[GameEvent] = _move(content, state, army, berth) if berth != null and _gap(army.pos, home.pos) > 1 else ([] as Array[GameEvent])
	if _gap(army.pos, home.pos) <= 1:
		Economy.add(seat, band.goods)
		band.goods.clear()
		Horde._deliver(army, home)
		band.errand = BandState.REST
		band.goal = null
		band.whisper = null
		band.mark = -1
		band.lose_way()
		band.idle = state.rng.range_int(content.pirates.piracy.rest.x, content.pirates.piracy.rest.y)
	return events


## [param army] has no ships ashore, or no cove to go home to. On land they become bandits; at sea they scatter. Their captives are free.
static func _strand(content: ContentDB, state: GameState, army: ArmyState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	if not army.band.captives.is_empty():
		events.append(Horde.set_free(state, army.band.captives, army.pos, army.owner, GameState.NOBODY))
	var kind: String = content.pirates.piracy.stranded
	if not Ships.on_water(content, state, army.pos) and content.bands.has(kind):
		var bandits: ArmyState = ArmyState.new()
		bandits.id = state.new_id()
		bandits.owner = GameState.NEUTRAL
		bandits.pos = army.pos.duplicate_pos()
		bandits.units = army.units
		bandits.items = army.items
		bandits.band = BandState.create(kind, -1, BandState.RAID)
		bandits.rest(content)
		state.armies[bandits.id] = bandits
	state.remove_army(army.id)
	return events


# --- Loot ---

## [param army] plunders [param site] and goes home with gold and people. It never keeps the place. Returns the event.
static func plunder(content: ContentDB, state: GameState, army: ArmyState, site: SiteState) -> Array[GameEvent]:
	if site.owner < 0:
		return []
	var rules: PiracyDef = content.pirates.piracy
	var holder: PlayerState = state.players[site.owner]
	var taken: Dictionary[String, int] = {}
	for good: String in rules.takes:
		var amount: int = mini(rules.takes[good] * army.size(), holder.resources[good] if holder.resources.has(good) else 0)
		if amount > 0:
			taken[good] = amount
			holder.resources[good] -= amount
	carry(army, taken)
	var people: int = 0
	var race: String = ""
	var region: RegionMap.Region = Population.region_at(state, site.pos)
	if region != null and content.get_site(site.def_id).housing > 0:
		race = Population.main_race(region)
		var ships: ArmyState = _waiting(content, state, army) if army.band.ships != null else null
		var room: int = Cult.room_of(content, army) + (Cult.room_of(content, ships) - ships.size() if ships != null else 0)
		people = mini(ceili(Horde._takeable(region) * rules.people / 100.0), room)
		if people > 0:
			region.free[race] -= people
			army.band.captives[race] = (army.band.captives[race] if army.band.captives.has(race) else 0) + people
	_turn_home(army.band)
	state.players[army.owner].raided[holder.id] = state.turn
	return [GameEvent.make(GameEvent.SITE_RAIDED, {"site": site.id, "owner": holder.id, "band": army.band.def_id, "taken": taken, "died": 0, "people": people, "race": race,
		"lost": false, "pos": site.pos.to_dict()})]


## [param army] carries [param goods] along.
static func carry(army: ArmyState, goods: Dictionary[String, int]) -> void:
	for good: String in goods:
		army.band.goods[good] = (army.band.goods[good] if army.band.goods.has(good) else 0) + goods[good]


static func _gap(a: WorldPos, b: WorldPos) -> int:
	return maxi(absi(a.cell.x - b.cell.x), absi(a.cell.y - b.cell.y))
