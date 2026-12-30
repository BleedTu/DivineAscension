class_name Merchants
extends RefCounted
## Merchants travel between places of trade ([TradeDef]) and carry goods from one to the next.
##
## - **The guild** ([member ContentDB.guild]) is an NPC faction. Its caravans go over land, its ships from coast to coast. They belong nowhere: where they
##   arrive they rest for a while, load and set out for another place, the likelier the more it pays and the nearer it is. When they arrive, the
##   holders of the place they come from and of the place they reach both get gold for it. The guild earns from it too, and pays for new ones when some
##   are lost.
## - It is neutral to most. Its merchants do not go to places of those who are at war with it, nor to those of who took one of its trading
##   islands ([member PlayerState.barred]) until it atones ([AtoneCommand]).
## - **A player's own caravans** set out from a market ([member SiteDef.market], [RaiseCaravanCommand]), sell far away and bring the gold home: the more the farther it was. Nobody gives them orders.
## - Whoever beats merchants takes what they carry ([method ConquestRules._loot]), and raiders of the wild go for them ([member BandDef.robs]).
##
## Their state is a [BandState]: errand [constant BandState.REST], [constant BandState.TRADE] on the way out or [constant BandState.HOME] on the way back
## (own caravans), home the site they come from, mark the one they go to, goods what they carry.

## After so many months without getting nearer they look for another place.
const PATIENCE: int = 4
## Places nearer than this are not worth a journey, in tiles.
const NEAR: int = 4
## How many of the places drawn are looked at more closely before they wait another month.
const TRIES: int = 6


# --- Who they are ---

## The seat of the guild; null when it is not in this game.
static func seat_of(content: ContentDB, state: GameState) -> PlayerState:
	return NpcFactions.seat_of(state, content.guild.id) if content.guild != null else null


## Whether [param army] are merchants of any kind.
static func are(content: ContentDB, army: ArmyState) -> bool:
	return army.band != null and content.guild != null and content.guild.trade.bands().has(army.band.def_id)


## Whether the guild trades no more with player [param player_id].
static func banned(content: ContentDB, state: GameState, player_id: int) -> bool:
	var seat: PlayerState = seat_of(content, state)
	return seat != null and seat.barred.has(player_id)


## [param site] was taken from [param previous] by [param taker]: a trading island of the guild costs its trade for good. Null for anything else.
static func taken(content: ContentDB, state: GameState, site: SiteState, previous: int, taker: int) -> GameEvent:
	var seat: PlayerState = seat_of(content, state)
	if seat == null or previous != seat.id or taker < 0 or seat.barred.has(taker) or not content.guild.trade.bans.has(site.def_id):
		return null
	seat.barred.append(taker)
	return GameEvent.make(GameEvent.MERCHANTS_BANNED, {"player": taker, "site": site.id, "pos": site.pos.to_dict()})


## The trading islands player [param player_id] took and still holds.
static func taken_by(content: ContentDB, state: GameState, player_id: int) -> Array[SiteState]:
	return state.sites_of(player_id).filter(func(site: SiteState) -> bool:
		return content.guild.trade.bans.has(site.def_id) and content.get_site(site.def_id).faction == content.guild.id)


## Player [param player_id] pays, gives back what it took, and the guild trades with it again.
static func forgive(content: ContentDB, state: GameState, player_id: int) -> GameEvent:
	var seat: PlayerState = seat_of(content, state)
	Economy.pay(state.players[player_id], content.guild.trade.atone)
	Economy.add(seat, content.guild.trade.atone)
	var back: Array[SiteState] = taken_by(content, state, player_id)
	for site: SiteState in back:
		site.owner = seat.id
	seat.barred.erase(player_id)
	Relations.set_level(content, state, seat.id, player_id, Relations.NEUTRAL)
	return GameEvent.make(GameEvent.MERCHANTS_BACK, {"player": player_id, "sites": back.map(func(site: SiteState) -> int: return site.id)})


# --- The month ---

## The guild's merchants are spread over the land and the sea when a game begins.
static func start(content: ContentDB, state: GameState) -> void:
	var seat: PlayerState = seat_of(content, state)
	if seat == null:
		return
	var places: Array[SiteState] = places_of(content, state)
	for by_sea: bool in [false, true]:
		for _n: int in _wanted(content, state, places, by_sea):
			_raise(content, state, seat, places, by_sea, true)


static func month_passed(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	if content.guild == null or world_of(content, state) < 0:
		return events
	var places: Array[SiteState] = places_of(content, state)
	var seat: PlayerState = seat_of(content, state)
	if seat != null:
		for by_sea: bool in [false, true]:
			# One lost caravan and one lost ship are replaced each month.
			if _bands_of(state, seat.id, _party(content, by_sea).band).size() < _wanted(content, state, places, by_sea):
				_raise(content, state, seat, places, by_sea, false)
			for army: ArmyState in _bands_of(state, seat.id, _party(content, by_sea).band):
				events.append_array(_travel(content, state, seat, army, places, by_sea))
	for player: PlayerState in state.players:
		if player.npc or player.eliminated:
			continue
		for army: ArmyState in _bands_of(state, player.id, content.guild.trade.own.band):
			events.append_array(_errand(content, state, player, army, places))
	return events


static func world_of(content: ContentDB, state: GameState) -> int:
	return state.world_index_of(content.guild.worlds[0])


## Every place of trade in the world of the guild.
static func places_of(content: ContentDB, state: GameState) -> Array[SiteState]:
	var pays: Dictionary[String, int] = content.guild.trade.pays
	return state.sites_on(world_of(content, state)).filter(func(site: SiteState) -> bool:
		return pays.has(site.def_id) and site.building == 0 and not site.hidden)


static func _party(content: ContentDB, by_sea: bool) -> TradeDef.Party:
	return content.guild.trade.ships if by_sea else content.guild.trade.caravans


static func _bands_of(state: GameState, owner: int, band: String) -> Array[ArmyState]:
	return state.armies_of(owner, true).filter(func(army: ArmyState) -> bool:
		return army.band != null and army.band.def_id == band and army.attack_target == null)


## How many caravans or ships the guild wants.
static func _wanted(content: ContentDB, state: GameState, places: Array[SiteState], by_sea: bool) -> int:
	var party: TradeDef.Party = _party(content, by_sea)
	var many: int = places.size()
	if by_sea:
		many = places.filter(func(site: SiteState) -> bool: return _berth(content, state, site, site.pos) != null).size()
	return 0 if many < 2 else clampi(roundi(many / float(party.places_each)), 1, party.most)


## New merchants of the guild somewhere: free when the game begins, else paid from its treasury.
static func _raise(content: ContentDB, state: GameState, seat: PlayerState, places: Array[SiteState], by_sea: bool, free: bool) -> void:
	var party: TradeDef.Party = _party(content, by_sea)
	if not free:
		var total: Dictionary[String, int] = {}
		for unit_id: String in party.units:
			var price: Dictionary[String, int] = content.guild.price_of(content.get_unit(unit_id))
			for good: String in price:
				total[good] = (total[good] if total.has(good) else 0) + price[good] * party.units[unit_id]
		if not Economy.can_afford(seat, total):
			return
		Economy.pay(seat, total)
	var among: Array[SiteState] = places if not by_sea else places.filter(func(site: SiteState) -> bool: return _berth(content, state, site, site.pos) != null)
	if among.is_empty():
		return
	for _try: int in TRIES:
		var site: SiteState = among[state.rng.range_int(0, among.size() - 1)]
		var at: WorldPos = (_berth(content, state, site, site.pos) if by_sea else _beside(content, state, site, site.pos)) if welcome(content, state, seat.id, site) else null
		if at == null:
			continue
		var army: ArmyState = NpcFactions.raise(content, state, seat.id, at, party.units)
		army.band = BandState.create(party.band, site.id, BandState.REST)
		army.band.idle = state.rng.range_int(1, maxi(content.guild.trade.rest.y, 1))
		return


# --- The guild's journeys ---

static func _travel(content: ContentDB, state: GameState, seat: PlayerState, army: ArmyState, places: Array[SiteState], by_sea: bool) -> Array[GameEvent]:
	var band: BandState = army.band
	var rules: TradeDef = content.guild.trade
	if band.errand == BandState.REST:
		band.idle -= 1
		if band.idle <= 0 and not _set_out(content, state, army, places, _party(content, by_sea), by_sea):
			band.idle = 1
		return []
	var goal: SiteState = state.get_site(band.mark)
	if goal == null or not welcome(content, state, seat.id, goal):
		_wait(band)
		return []
	var events: Array[GameEvent] = []
	if _gap(army.pos, goal.pos) > 1:
		events = _go(content, state, army, goal, by_sea)
	if _gap(army.pos, goal.pos) > 1:
		return events
	for site: SiteState in [state.get_site(band.home), goal] as Array[SiteState]:
		if site != null and site.owner >= 0 and site.owner != seat.id and welcome(content, state, seat.id, site):
			events.append(_pay(state, site, rules.pays[site.def_id] if rules.pays.has(site.def_id) else 0))
	Economy.add(seat, {"gold": rules.profit} as Dictionary[String, int])
	band.home = goal.id
	band.goods.clear()
	_wait(band)
	band.idle = state.rng.range_int(maxi(rules.rest.x, 1), maxi(rules.rest.y, 1))
	return events


## Whether merchants of [param owner] trade at [param site]: not with those they are at war with, nor with who is banned.
static func welcome(content: ContentDB, state: GameState, owner: int, site: SiteState) -> bool:
	if site.owner < 0 or site.owner == owner:
		return true
	if Relations.at_war(content, state, owner, site.owner):
		return false
	var seat: PlayerState = seat_of(content, state)
	return seat == null or not ((owner == seat.id and seat.barred.has(site.owner)) or (site.owner == seat.id and seat.barred.has(owner)))


static func _pay(state: GameState, site: SiteState, gold: int) -> GameEvent:
	Economy.add(state.players[site.owner], {"gold": gold} as Dictionary[String, int])
	return GameEvent.make(GameEvent.MERCHANTS_PAID, {"player": site.owner, "site": site.id, "gold": gold, "pos": site.pos.to_dict()})


## [param army] loads and picks where to go. False when there is nowhere.
static func _set_out(content: ContentDB, state: GameState, army: ArmyState, places: Array[SiteState], party: TradeDef.Party, by_sea: bool) -> bool:
	var goal: SiteState = _choose(content, state, army, places, party.reach, by_sea)
	if goal == null:
		return false
	var band: BandState = army.band
	for good: String in party.goods:
		var some: int = state.rng.range_int(party.goods[good].x, party.goods[good].y)
		if some > 0:
			band.goods[good] = some
	band.errand = BandState.TRADE
	band.mark = goal.id
	band.goal = null
	band.looked = 0
	band.lose_way()
	return true


## The place [param army] goes to: by chance, the likelier the more it pays and the nearer it is; places of others before its own player's. Null for none.
static func _choose(content: ContentDB, state: GameState, army: ArmyState, places: Array[SiteState], reach: int, by_sea: bool) -> SiteState:
	var pays: Dictionary[String, int] = content.guild.trade.pays
	var sites: Array[SiteState] = []
	var weights: Array[int] = []
	for site: SiteState in places:
		var gap: int = _gap(site.pos, army.pos)
		if gap < NEAR or gap > reach or site.id == army.band.home or not welcome(content, state, army.owner, site):
			continue
		sites.append(site)
		weights.append(maxi(roundi(pays[site.def_id] * pays[site.def_id] * 10.0 / (8 + gap) / (4.0 if site.owner == army.owner else 1.0)), 1))
	for _try: int in TRIES:
		if sites.is_empty():
			return null
		var total: int = 0
		for weight: int in weights:
			total += weight
		var roll: int = state.rng.range_int(1, total)
		var index: int = 0
		while index < weights.size() - 1 and roll > weights[index]:
			roll -= weights[index]
			index += 1
		if (_berth(content, state, sites[index], army.pos) if by_sea else _beside(content, state, sites[index], army.pos)) != null:
			return sites[index]
		sites.remove_at(index)
		weights.remove_at(index)
	return null


## A month's way toward [param goal], to a free tile beside it. Who gets no nearer for long gives up.
static func _go(content: ContentDB, state: GameState, army: ArmyState, goal: SiteState, by_sea: bool) -> Array[GameEvent]:
	var band: BandState = army.band
	if band.goal == null or (not band.goal.equals(army.pos) and state.armies_at(band.goal).any(func(other: ArmyState) -> bool: return other.owner != army.owner)):
		band.goal = _berth(content, state, goal, army.pos) if by_sea else _beside(content, state, goal, army.pos)
		band.lose_way()
	var events: Array[GameEvent] = Gatherers._walk(content, state, army) if band.goal != null else ([] as Array[GameEvent])
	band.looked = 0 if not events.is_empty() else band.looked + 1
	if band.looked >= PATIENCE:
		_wait(band)
	return events


static func _wait(band: BandState) -> void:
	band.errand = BandState.REST
	band.idle = 1
	band.mark = -1
	band.goal = null
	band.looked = 0
	band.lose_way()


# --- A player's own caravans ---

static func _errand(content: ContentDB, state: GameState, player: PlayerState, army: ArmyState, places: Array[SiteState]) -> Array[GameEvent]:
	var rules: TradeDef = content.guild.trade
	var band: BandState = army.band
	var home: SiteState = state.get_site(band.home)
	if home == null or home.owner != player.id or not content.get_site(home.def_id).market:
		home = _next_market(content, state, player, army)
		if home == null:
			# Nowhere to come home to: they bring their player what they have and are gone.
			Economy.add(player, band.goods)
			state.remove_army(army.id)
			return []
		band.home = home.id
		band.goal = null
		band.lose_way()
	match band.errand:
		BandState.REST:
			if _gap(army.pos, home.pos) > 1:
				band.errand = BandState.HOME
				return _go(content, state, army, home, false)
			for unit_id: String in rules.own.units:
				for _missing: int in rules.own.units[unit_id] - army.count_of(unit_id):
					army.units.append(UnitState.create(state.new_id(), content.get_unit(unit_id)))
			band.idle -= 1
			if band.idle <= 0 and not _set_out(content, state, army, places, rules.own, false):
				band.idle = 1
			return []
		BandState.HOME:
			var way: Array[GameEvent] = _go(content, state, army, home, false) if _gap(army.pos, home.pos) > 1 else ([] as Array[GameEvent])
			if _gap(army.pos, home.pos) <= 1:
				if not band.goods.is_empty():
					Economy.add(player, band.goods)
					way.append(GameEvent.make(GameEvent.CARAVAN_HOME, {"player": player.id, "site": home.id, "goods": band.goods.duplicate(), "pos": home.pos.to_dict()}))
				band.goods.clear()
				_wait(band)
				band.idle = maxi(rules.rest.x, 1)
			elif band.errand == BandState.REST:
				# No way home yet: on, not to rest here.
				band.errand = BandState.HOME
			return way
	var goal: SiteState = state.get_site(band.mark)
	var events: Array[GameEvent] = []
	if goal == null or not welcome(content, state, player.id, goal):
		band.errand = BandState.HOME
		band.goal = null
		band.lose_way()
		return events
	if _gap(army.pos, goal.pos) > 1:
		events = _go(content, state, army, goal, false)
	if _gap(army.pos, goal.pos) > 1:
		return events
	if goal.owner >= 0 and goal.owner != player.id:
		events.append(_pay(state, goal, rules.pays[goal.def_id]))
	band.goods = {"gold": earns(content, home.pos, goal)}
	band.errand = BandState.HOME
	band.mark = -1
	band.goal = null
	band.looked = 0
	band.lose_way()
	return events


## What a caravan from [param market] earns at [param place].
static func earns(content: ContentDB, market: WorldPos, place: SiteState) -> int:
	var rules: TradeDef = content.guild.trade
	return roundi(rules.pays[place.def_id] * rules.share / 100.0) + rules.per_tile * _gap(market, place.pos)


## How many caravans [param site] has.
static func caravans_of(content: ContentDB, state: GameState, site: SiteState) -> int:
	return _bands_of(state, site.owner, content.guild.trade.own.band).filter(func(army: ArmyState) -> bool: return army.band.home == site.id).size()


static func _next_market(content: ContentDB, state: GameState, player: PlayerState, army: ArmyState) -> SiteState:
	var nearest: SiteState = null
	for site: SiteState in state.sites_of(player.id):
		if site.building == 0 and content.get_site(site.def_id).market and site.pos.world == army.pos.world \
				and _beside(content, state, site, army.pos) != null and (nearest == null or _gap(site.pos, army.pos) < _gap(nearest.pos, army.pos)):
			nearest = site
	return nearest


# --- Where they stop ---

## The free tile beside [param site] that is nearest to [param from] and on the same land; null for none.
static func _beside(content: ContentDB, state: GameState, site: SiteState, from: WorldPos) -> WorldPos:
	return _stop(content, state, site, from, false)


## The same on the ocean, for ships.
static func _berth(content: ContentDB, state: GameState, site: SiteState, from: WorldPos) -> WorldPos:
	return _stop(content, state, site, from, true)


static func _stop(content: ContentDB, state: GameState, site: SiteState, from: WorldPos, by_sea: bool) -> WorldPos:
	var map: WorldMap = state.worlds[site.pos.world]
	var lands: PackedInt32Array = Landmass.of(content, map, _open(content, by_sea))
	# The ocean lies at the border of the map; on land it is where they come from.
	var here: int = lands[0] if by_sea else lands[from.cell.y * map.width + from.cell.x]
	var best: WorldPos = null
	for step: Vector2i in Pathfinder.STRAIGHT + Pathfinder.DIAGONAL:
		var at: WorldPos = WorldPos.at(site.pos.world, site.pos.cell + step)
		if not map.in_bounds(at.cell) or here == 0 or lands[at.cell.y * map.width + at.cell.x] != here:
			continue
		if state.site_at(at) != null or (not at.equals(from) and not state.armies_at(at).is_empty()):
			continue
		if best == null or _gap(at, from) < _gap(best, from):
			best = at
	return best


## What ships, or people on foot, can enter at all.
static func _open(content: ContentDB, by_sea: bool) -> Dictionary[String, int]:
	var costs: Dictionary[String, int] = {}
	for terrain_id: String in content.terrain_order:
		var terrain: TerrainDef = content.terrain[terrain_id]
		costs[terrain_id] = 1 if (Ships.is_water(terrain) if by_sea else terrain.passable) else -1
	return costs


static func _gap(a: WorldPos, b: WorldPos) -> int:
	return maxi(absi(a.cell.x - b.cell.x), absi(a.cell.y - b.cell.y))
