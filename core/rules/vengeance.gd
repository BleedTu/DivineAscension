class_name Vengeance
extends RefCounted
## How an independent people pays back a player who harasses it ([VengeanceDef]), as the Naga do.
##
## - They remember every wrong ([method wronged]): a caravan attacked, any other army of theirs, a site taken. They forget slowly, and only
##   while they are left in peace.
## - From some wrongs on they send hunters: guards called from the outposts near where it happened, and warriors hired beside them, all paid from
##   their own gold and food. When the stores have not enough, a band that raids or searches the sunken cities is called back and goes instead
##   ([member VengeanceDef.recall_bands]). They search
##   the sea there for the one who did it, attack what they are strong enough for, and go home after some months or when too many fell.
## - Whoever goes on regularly, or attacks them outright, sees them come ashore: warriors swim to the coast nearest to one of the player's places,
##   climb out of the sea, attack who stands near and plunder what nobody guards. The land dries them out ([method Perils.dries]): they flee
##   back into the sea when too many are dead, when they are too weak, or when they have been there long enough. They keep nothing they take.
##
## Their state is a [BandState]: errand [constant BandState.RAID] on the way to the coast, [constant BandState.PROWL] while they hunt,
## [constant BandState.HOME]; grudge: whom they are after; folk: how many set out; idle: the months left; looked: the months ashore; mark: the
## place they want; known: what they have plundered.

## How far they notice somebody, in tiles.
const SCENT: int = 6
## How far from the sea a place may lie that they come for, and how many of the nearest are looked at.
const INLAND: int = 9
const LOOKED_AT: int = 6
## How many months they wait ashore when the way is closed.
const PATIENCE: int = 1
## They do not set out with fewer than so many percent of a whole band.
const ENOUGH: int = 60


static func of(content: ContentDB, player: PlayerState) -> VengeanceDef:
	var realm: RealmDef = Caravans.realm_of(content, player)
	return realm.vengeance if realm != null else null


## [param by] did [param foe] harm at [param pos]: attacked an [param army] of theirs, or took a site (null).
static func wronged(content: ContentDB, state: GameState, by: int, foe: int, pos: WorldPos, army: ArmyState = null) -> void:
	if by < 0 or foe < 0 or by == foe or state.players[by].npc:
		return
	var them: PlayerState = state.players[foe]
	var rules: VengeanceDef = of(content, them)
	if rules == null:
		return
	var points: int = rules.site
	if army != null:
		if army.band != null and (army.band.def_id == rules.hunters.band or army.band.def_id == rules.raiders.band):
			# Whoever defends themselves does no wrong.
			return
		points = rules.caravan if army.band != null and army.band.def_id == Caravans.realm_of(content, them).caravan else rules.army
	them.wrongs[by] = (them.wrongs[by] if them.wrongs.has(by) else 0) + points
	them.wronged_when[by] = state.turn
	if state.worlds[pos.world].above >= 0:
		them.wronged_at[by] = pos.duplicate_pos()


## Whether [param army] is on such a raid: it plunders places instead of taking them.
static func raids(content: ContentDB, state: GameState, army: ArmyState) -> bool:
	if army.band == null or army.owner < 0:
		return false
	var rules: VengeanceDef = of(content, state.players[army.owner])
	return rules != null and army.band.def_id == rules.raiders.band and state.worlds[army.pos.world].above < 0


static func month_passed(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for player: PlayerState in state.players:
		var rules: VengeanceDef = of(content, player) if player.npc else null
		if rules == null or rules.hunters.band.is_empty() or rules.raiders.band.is_empty():
			continue
		for by: int in player.wrongs.keys():
			if state.turn - (player.wronged_when[by] if player.wronged_when.has(by) else 0) > rules.peace:
				player.wrongs[by] -= rules.fade
			if player.wrongs[by] <= 0 or state.players[by].eliminated:
				player.wrongs.erase(by)
				player.wronged_when.erase(by)
		var hunting: bool = false
		var raiding: bool = false
		for army: ArmyState in state.armies_of(player.id, true).duplicate():
			if army.band == null or not [rules.hunters.band, rules.raiders.band].has(army.band.def_id):
				continue
			var hunts: bool = army.band.def_id == rules.hunters.band
			hunting = hunting or hunts
			raiding = raiding or not hunts
			if army.attack_target == null:
				events.append_array(_hunt(content, state, player, rules, army) if hunts else _raid(content, state, player, rules, army))
		var worst: int = -1
		for by: int in player.wrongs:
			if Relations.at_war(content, state, player.id, by) and (worst < 0 or player.wrongs[by] > player.wrongs[worst]):
				worst = by
		if worst < 0:
			continue
		if not raiding and player.wrongs[worst] >= rules.land_from:
			var target: SiteState = _land_target(content, state, player, rules, worst, null)
			if target != null and _send(content, state, player, rules, rules.raiders, worst, WorldPos.at(Depths.beneath(state, target.pos.world), target.pos.cell), events):
				# That is paid back now; the hunters go on.
				player.wrongs[worst] -= rules.land_from - rules.hunt_from
				continue
		if not hunting and player.wrongs[worst] >= rules.hunt_from and player.wronged_at.has(worst):
			_send(content, state, player, rules, rules.hunters, worst, player.wronged_at[worst], events)
	return events


# --- Gathering ---

## Gathers [param party] against player [param against] at their place nearest to [param aim]: guards from the outposts near by first, the others
## hired. False when they have no place there, or cannot pay for enough.
static func _send(content: ContentDB, state: GameState, player: PlayerState, rules: VengeanceDef, party: VengeanceDef.Party, against: int,
		aim: WorldPos, events: Array[GameEvent]) -> bool:
	var realm: RealmDef = Caravans.realm_of(content, player)
	var muster: SiteState = null
	for site: SiteState in state.sites_of(player.id):
		if (rules.recall.has(site.def_id) or realm.core.has(site.def_id)) and site.pos.world == aim.world and not site.emptied \
				and (muster == null or Gatherers._gap(site.pos, aim) < Gatherers._gap(muster.pos, aim)):
			muster = site
	if muster == null:
		return false
	var faction: FactionDef = content.get_faction(player.faction_id)
	var called: Array[UnitState] = []
	var from: Array[ArmyState] = []
	var missing: Dictionary[String, int] = party.units.duplicate()
	for site: SiteState in state.sites_of(player.id):
		if not rules.recall.has(site.def_id) or site.pos.world != muster.pos.world or Gatherers._gap(site.pos, muster.pos) > rules.recall_within:
			continue
		for guard: ArmyState in state.armies_at(site.pos):
			if guard.owner != player.id or guard.band != null or player.patrols.has(guard.id):
				continue
			var stay: int = rules.recall_keep
			for unit: UnitState in guard.units:
				if stay > 0:
					stay -= 1
				elif missing.has(unit.def_id) and missing[unit.def_id] > 0:
					missing[unit.def_id] -= 1
					called.append(unit)
					if not from.has(guard):
						from.append(guard)
	if (called.size() + _hireable(content, player, faction, missing)) * 100 < party.size() * ENOUGH:
		return _call_back(content, state, player, rules, party, against, aim, events)
	for guard: ArmyState in from:
		guard.units = guard.units.filter(func(unit: UnitState) -> bool: return not called.has(unit))
	var army: ArmyState = NpcFactions._new_army(state, player.id, muster.pos)
	Warbands._refill(content, state, player, faction, missing, army)
	army.units.append_array(called)
	army.rest(content)
	_set_out(content, state, player, rules, party, army, muster.id, against, aim, events)
	return true


## How many of [param wanted] their gold and food pay for, one kind after the other.
static func _hireable(content: ContentDB, player: PlayerState, faction: FactionDef, wanted: Dictionary[String, int]) -> int:
	var left: Dictionary[String, int] = player.resources.duplicate()
	var count: int = 0
	for unit_id: String in wanted:
		var price: Dictionary[String, int] = faction.price_of(content.get_unit(unit_id))
		for _i: int in wanted[unit_id]:
			for good: String in price:
				if (left[good] if left.has(good) else 0) < price[good]:
					return count
			for good: String in price:
				left[good] -= price[good]
			count += 1
	return count


## No gold or no food for new soldiers: the strongest of the bands that are out at the sunken cities goes instead, from where it is. False when none
## is out there, or it is no strong band any more.
static func _call_back(content: ContentDB, state: GameState, player: PlayerState, rules: VengeanceDef, party: VengeanceDef.Party, against: int,
		aim: WorldPos, events: Array[GameEvent]) -> bool:
	var best: ArmyState = null
	for army: ArmyState in state.armies_of(player.id, true):
		if army.band != null and rules.recall_bands.has(army.band.def_id) and army.attack_target == null and army.pos.world == aim.world \
				and Relics.carried(content, player, army) == null and (best == null or army.size() > best.size()):
			best = army
	if best == null or best.size() * 200 < party.size() * ENOUGH:
		return false
	_set_out(content, state, player, rules, party, best, best.band.home, against, aim, events)
	return true


static func _set_out(content: ContentDB, state: GameState, player: PlayerState, rules: VengeanceDef, party: VengeanceDef.Party, army: ArmyState, home: int,
		against: int, aim: WorldPos, events: Array[GameEvent]) -> void:
	army.band = BandState.create(party.band, home, BandState.PROWL if party == rules.hunters else BandState.RAID)
	army.band.grudge = against
	army.band.folk = army.size()
	army.band.idle = state.rng.range_int(party.stay.x, party.stay.y)
	if party == rules.hunters:
		# The way there does not count.
		army.band.idle += ceili(Gatherers._gap(army.pos, aim) / float(maxi(army.max_ap(content), 1)))
	events.append(_told(player, army, "hunters" if party == rules.hunters else "raid"))


static func _told(player: PlayerState, army: ArmyState, what: String) -> GameEvent:
	return GameEvent.make(GameEvent.VENGEANCE, {"player": army.band.grudge, "faction": player.id, "what": what, "count": army.size(), "pos": army.pos.to_dict()})


# --- Beneath the sea ---

static func _hunt(content: ContentDB, state: GameState, player: PlayerState, rules: VengeanceDef, army: ArmyState) -> Array[GameEvent]:
	var band: BandState = army.band
	band.idle -= 1
	if band.errand == BandState.PROWL and (band.idle <= 0 or army.size() * 100 < band.folk * rules.hunters.flees or state.players[band.grudge].eliminated):
		_turn_home(band)
	if band.errand == BandState.HOME:
		return _go_home(content, state, player, army)
	var prey: WorldPos = _prey(content, state, army, rules.hunters)
	if prey != null:
		return _go_for(content, state, army, prey)
	var where: WorldPos = player.wronged_at[band.grudge] if player.wronged_at.has(band.grudge) else army.pos
	if band.goal == null or band.goal.equals(army.pos) or not state.armies_at(band.goal).is_empty():
		var near: bool = Gatherers._gap(army.pos, where) <= rules.hunters.radius
		band.goal = _next_ground(content, state, army, where, rules.hunters) if near or state.site_at(where) != null or not state.armies_at(where).is_empty() \
			else where.duplicate_pos()
		band.lose_way()
	return Gatherers._walk(content, state, army) if band.goal != null else [] as Array[GameEvent]


## A tile of the ground [param party] searches within its radius of [param middle]; null when none was found.
static func _next_ground(content: ContentDB, state: GameState, army: ArmyState, middle: WorldPos, party: VengeanceDef.Party) -> WorldPos:
	var kind: FactionDef.Warband = FactionDef.Warband.new()
	kind.ground = party.ground
	kind.radius = party.radius
	return Warbands._next_ground(content, state, army, middle, kind)


## Where the nearest army or place of their foe is that [param army] is strong enough for; null for none.
static func _prey(content: ContentDB, state: GameState, army: ArmyState, party: VengeanceDef.Party) -> WorldPos:
	var own: float = NpcFactions.power_of(content, [army])
	var near: Rect2i = Rect2i(army.pos.cell - Vector2i.ONE * SCENT, Vector2i.ONE * (SCENT * 2 + 1))
	var best: WorldPos = null
	for other: ArmyState in state.armies_within(army.pos.world, near):
		if other.owner != army.band.grudge or (best != null and Gatherers._gap(other.pos, army.pos) >= Gatherers._gap(best, army.pos)) \
				or Stealth.hidden_from(content, state, army.owner, other):
			continue
		if own >= party.odds * _defence(content, state, other.pos, army.owner):
			best = other.pos
	for site: SiteState in state.sites_within(army.pos.world, near):
		if site.owner == army.band.grudge and not site.unseen_by(army.owner) and not army.band.known.has(site.id) and content.get_site(site.def_id).capturable \
				and (best == null or Gatherers._gap(site.pos, army.pos) < Gatherers._gap(best, army.pos)) \
				and not ConquestRules.garrisoned_against(content, state, site, army.owner) and own >= party.odds * _defence(content, state, site.pos, army.owner):
			best = site.pos
	return best.duplicate_pos() if best != null else null


static func _defence(content: ContentDB, state: GameState, pos: WorldPos, against: int) -> float:
	return NpcFactions.power_of(content, ConquestRules.hostile_armies_at(content, state, pos, against)) * ConquestRules.wall_factor(content, state.site_at(pos))


## [param army] goes for [param prey]: an attack when somebody stands there, else it enters the place.
static func _go_for(content: ContentDB, state: GameState, army: ArmyState, prey: WorldPos) -> Array[GameEvent]:
	var move: Bands.Move = Bands._walk_to(content, state, army, prey, {})
	if move == null:
		return []
	army.band.lose_way()
	army.band.goal = null
	var events: Array[GameEvent] = Bands._carry_out(state, move)
	if move.target == null and army.pos.equals(prey):
		events.append_array(ConquestRules.enter(content, state, army))
	return events


static func _turn_home(band: BandState) -> void:
	band.errand = BandState.HOME
	band.goal = null
	band.lose_way()


## Beneath the sea to the nearest place of their own, where they are common people again.
static func _go_home(content: ContentDB, state: GameState, player: PlayerState, army: ArmyState) -> Array[GameEvent]:
	var home: SiteState = _nearest_home(state, player, army.pos)
	if home == null:
		return []
	if army.pos.equals(home.pos):
		Population.settle(content, state, home.pos, army.units)
		state.remove_army(army.id)
		return []
	if army.band.goal == null or not army.band.goal.equals(home.pos):
		army.band.goal = home.pos.duplicate_pos()
		army.band.lose_way()
	return Gatherers._walk(content, state, army)


static func _nearest_home(state: GameState, player: PlayerState, from: WorldPos) -> SiteState:
	var home: SiteState = null
	for site: SiteState in state.sites_of(player.id):
		if site.pos.world == from.world and not site.emptied and Population.region_at(state, site.pos) != null \
				and (home == null or Gatherers._gap(site.pos, from) < Gatherers._gap(home.pos, from)):
			home = site
	return home


# --- Onto the land ---

static func _raid(content: ContentDB, state: GameState, player: PlayerState, rules: VengeanceDef, army: ArmyState) -> Array[GameEvent]:
	var band: BandState = army.band
	if state.worlds[army.pos.world].above < 0:
		return _ashore(content, state, player, rules, army)
	if army.size() * 100 < band.folk * rules.raiders.flees:
		# Too few are left of them already.
		_turn_home(band)
	if band.errand == BandState.HOME:
		return _go_home(content, state, player, army)
	var target: SiteState = state.get_site(band.mark)
	if target == null or target.owner != band.grudge or band.goal == null:
		target = _land_target(content, state, player, rules, band.grudge, army)
		var door: WorldPos = _door(content, state, army, target.pos, target.pos) if target != null else null
		if door == null:
			_turn_home(band)
			return _go_home(content, state, player, army)
		band.mark = target.id
		band.goal = door
		band.lose_way()
	if not army.pos.equals(band.goal):
		return Gatherers._walk(content, state, army)
	if not Bands._lets_through(content, state, army, army.pos):
		# Somebody waits right above, or it froze: another way.
		band.goal = null
		return []
	var events: Array[GameEvent] = _through(content, state, army)
	band.errand = BandState.PROWL
	band.goal = null
	band.looked = 0
	events.append(_told(player, army, "ashore"))
	return events


## [param army] comes up, or goes down again, where it is, for the whole month.
static func _through(content: ContentDB, state: GameState, army: ArmyState) -> Array[GameEvent]:
	var from: WorldPos = army.pos.duplicate_pos()
	army.pos = Depths.other_side(content, state, army.pos)
	army.spend_all()
	return [GameEvent.make(GameEvent.ARMY_MOVED, {"army": army.id, "from": from.to_dict(), "to": army.pos.to_dict(),
		"path": [[army.pos.cell.x, army.pos.cell.y, army.pos.world]]})]


static func _ashore(content: ContentDB, state: GameState, player: PlayerState, rules: VengeanceDef, army: ArmyState) -> Array[GameEvent]:
	var band: BandState = army.band
	var events: Array[GameEvent] = []
	if band.errand != BandState.HOME:
		band.looked += 1
		if band.looked > band.idle or army.size() * 100 < band.folk * rules.raiders.flees or _health(content, army) < rules.hurt:
			_turn_home(band)
			events.append(_told(player, army, "left"))
	if band.errand != BandState.HOME:
		var prey: WorldPos = _prey(content, state, army, rules.raiders)
		if prey == null:
			var target: SiteState = _land_target(content, state, player, rules, band.grudge, army)
			prey = target.pos if target != null else null
		if prey != null:
			var went: Array[GameEvent] = _go_for(content, state, army, prey)
			if went.is_empty() and army.attack_target == null:
				# Farther than they can go at once.
				if band.goal == null or not band.goal.equals(prey):
					band.goal = prey
					band.lose_way()
				went = Gatherers._walk(content, state, army)
			if not went.is_empty() or army.attack_target != null or band.idled < PATIENCE:
				band.idled = 0 if not went.is_empty() or army.attack_target != null else band.idled + 1
				return went
		_turn_home(band)
		events.append(_told(player, army, "left"))
	if band.goal == null or not Bands._lets_through(content, state, army, band.goal):
		var home: SiteState = _nearest_home(state, player, WorldPos.at(Depths.beneath(state, army.pos.world), army.pos.cell))
		band.goal = _door(content, state, army, army.pos, home.pos if home != null else null)
		band.lose_way()
	if band.goal == null:
		return events
	events.append_array(_through(content, state, army) if army.pos.equals(band.goal) else Gatherers._walk(content, state, army))
	if state.worlds[army.pos.world].above >= 0:
		band.goal = null
		band.lose_way()
	return events


## How many percent of their health [param army]'s units have left.
static func _health(content: ContentDB, army: ArmyState) -> int:
	var have: int = 0
	var most: int = 0
	for unit: UnitState in army.units:
		have += unit.hp
		most += content.get_unit(unit.def_id).hp
	return floori(have * 100.0 / maxi(most, 1))


## The place on land of player [param against] they come for: near the coast, not plundered yet, and as weakly guarded as any; null when they are strong
## enough for none. [param army]: the raiders, null before they gather.
static func _land_target(content: ContentDB, state: GameState, player: PlayerState, rules: VengeanceDef, against: int, army: ArmyState) -> SiteState:
	var own: float = NpcFactions.power_of(content, [army]) if army != null else NpcFactions.power_of(content, [_whole(content, rules.raiders)])
	# From where: they stand, or any of their own places, of which the nearest counts.
	var starts: Array[Vector2i] = []
	if army != null:
		starts.append(army.pos.cell)
	else:
		for own_site: SiteState in state.sites_of(player.id):
			if rules.recall.has(own_site.def_id) or Caravans.realm_of(content, player).core.has(own_site.def_id):
				starts.append(own_site.pos.cell)
	var near: Array[SiteState] = []
	var gaps: Dictionary[int, int] = {}
	for site: SiteState in state.sites_of(against):
		if site.unseen_by(player.id) or state.worlds[site.pos.world].above >= 0 or Depths.beneath(state, site.pos.world) < 0 or not content.get_site(site.def_id).capturable \
				or (army != null and (army.band.known.has(site.id) or (state.worlds[army.pos.world].above < 0 and army.pos.world != site.pos.world))) \
				or not Bands._by_the_sea(content, state, site.pos, INLAND) or ConquestRules.garrisoned_against(content, state, site, player.id):
			continue
		near.append(site)
		gaps[site.id] = 100000
		for start: Vector2i in starts:
			gaps[site.id] = mini(gaps[site.id], SeaLife.gap(start, site.pos.cell))
	near.sort_custom(func(a: SiteState, b: SiteState) -> bool: return gaps[a.id] < gaps[b.id] or (gaps[a.id] == gaps[b.id] and a.id < b.id))
	# Whom to ask for the way there: those who are out, or somebody at home.
	var scout: ArmyState = army
	if scout == null:
		var home: SiteState = _nearest_home(state, player, WorldPos.at(Depths.beneath(state, near[0].pos.world), near[0].pos.cell)) if not near.is_empty() else null
		if home == null:
			return null
		scout = _whole(content, rules.raiders)
		scout.pos = home.pos.duplicate_pos()
	for site: SiteState in near.slice(0, LOOKED_AT):
		if own >= rules.raiders.odds * _defence(content, state, site.pos, player.id) \
				and (scout.pos.world == site.pos.world or _door(content, state, scout, site.pos, site.pos) != null):
			return site
	return null


## A band of [param party] as it should be, in no game.
static func _whole(content: ContentDB, party: VengeanceDef.Party) -> ArmyState:
	var all: ArmyState = ArmyState.new()
	for unit_id: String in party.units:
		for _i: int in party.units[unit_id]:
			all.units.append(UnitState.create(-1, content.get_unit(unit_id)))
	return all


## Where [param army] leaves its world: the tile nearest to [param near] that the sea joins with the other one, that it can get to and from which it
## gets to [param onward] there; null for none.
static func _door(content: ContentDB, state: GameState, army: ArmyState, near: WorldPos, onward: WorldPos) -> WorldPos:
	var map: WorldMap = state.worlds[army.pos.world]
	var costs: Dictionary[String, int] = Gatherers._costs(content, army)
	for ring: int in range(0, (INLAND + 3 if near == onward else Bands.DOOR_TILES) + 1):
		var best: WorldPos = null
		for y: int in range(near.cell.y - ring, near.cell.y + ring + 1):
			for x: int in range(near.cell.x - ring, near.cell.x + ring + 1, 1 if absi(y - near.cell.y) == ring else maxi(ring * 2, 1)):
				var at: WorldPos = WorldPos.at(army.pos.world, Vector2i(x, y))
				if map.in_bounds(at.cell) and (best == null or Gatherers._gap(at, army.pos) < Gatherers._gap(best, army.pos)) \
						and Bands._lets_through(content, state, army, at) and Landmass.joined(content, map, costs, army.pos.cell, at.cell) \
						and (onward == null or Landmass.joined(content, state.worlds[onward.world], costs, at.cell, onward.cell)):
					best = at
		if best != null:
			return best
	return null


## The raiders in [param army] stand on [param site] with nobody left to guard it: they carry off what they can, kill some of its people, and go on.
static func plunder(content: ContentDB, state: GameState, army: ArmyState, site: SiteState) -> Array[GameEvent]:
	if army.band.known.has(site.id):
		return []
	var rules: VengeanceDef = of(content, state.players[army.owner])
	army.band.known.append(site.id)
	var taken: Dictionary[String, int] = {}
	var holder: PlayerState = state.players[site.owner] if site.owner >= 0 else null
	for good: String in rules.takes if holder != null else ({} as Dictionary[String, int]):
		var amount: int = mini(rules.takes[good] * army.size(), holder.resources[good] if holder.resources.has(good) else 0)
		if amount > 0:
			taken[good] = amount
			holder.resources[good] -= amount
	var died: int = 0
	var land: RegionMap = Population.on(state, site.pos.world)
	if land != null and holder != null:
		died = Classes.bury(content, state, Vector2i(site.pos.world, land.region_at(site.pos.cell)), floori(rules.kills * army.size() / 10.0))
	return [GameEvent.make(GameEvent.SITE_RAIDED, {"site": site.id, "owner": site.owner, "band": army.band.def_id, "taken": taken, "died": died, "lost": false,
		"pos": site.pos.to_dict()})]
