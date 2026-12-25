class_name Warbands
extends RefCounted
## Bands of an NPC faction that hunt on a certain ground ([member FactionDef.warbands]): the packs of the ancient Deep Ones, one for each of
## their Sunken Cities, that attack whatever comes into the Drowned Ruins; and the raids of the Naga against them.
##
## A band rests at home, goes out for some months and hunts within some tiles of its home (or, on a raid, of a site of those it raids), comes
## home, gets back whom it lost as far as the treasury pays for them, and goes out again. It attacks who stands on its ground, is an enemy,
## and is weaker than it by [member FactionDef.Warband.odds]: armies and roaming independents, and it takes sites of enemies there where nobody
## stands guard when it may. With fewer than half of its units left it goes home early; so does a raid that meets somebody stronger.
##
## Its state is a [BandState]: errand [constant BandState.REST], [constant BandState.PROWL] or [constant BandState.HOME]; party: which of its
## packs it is; mark: the site around which it hunts.

## How far a band notices others, in tiles.
const SCENT: int = 4
## How near somebody stronger must come for a raid to turn back, in tiles.
const DANGER_TILES: int = 2
## Tiles looked at for the next one to walk to.
const TRIES: int = 30


static func month_passed(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for player: PlayerState in state.players:
		var faction: FactionDef = content.get_faction(player.faction_id) if player.npc and not player.eliminated else null
		if faction == null:
			continue
		for kind: FactionDef.Warband in faction.warbands:
			_gather(content, state, player, faction, kind)
			for army: ArmyState in state.armies_of(player.id, true).duplicate():
				if army.band != null and army.band.def_id == kind.band and army.attack_target == null:
					events.append_array(_month(content, state, player, faction, kind, army))
	return events


## Raises the bands that are missing, each paid whole: one for every home, or one in all.
static func _gather(content: ContentDB, state: GameState, player: PlayerState, faction: FactionDef, kind: FactionDef.Warband) -> void:
	var homes: Array[SiteState] = state.sites_of(player.id).filter(func(site: SiteState) -> bool: return kind.from.has(site.def_id))
	var taken: Dictionary[int, bool] = {}
	for army: ArmyState in state.armies_of(player.id, true):
		if army.band != null and army.band.def_id == kind.band:
			taken[army.band.home] = true
	if not kind.each and not taken.is_empty():
		return
	for home: SiteState in homes:
		if taken.has(home.id):
			continue
		var pack: int = state.rng.range_int(0, kind.packs.size() - 1)
		var members: Dictionary[String, int] = kind.packs[pack]
		var total: Dictionary[String, int] = {}
		for unit_id: String in members:
			_add(total, faction.price_of(content.get_unit(unit_id)), members[unit_id])
		if not Economy.can_afford(player, total):
			return
		Economy.pay(player, total)
		var army: ArmyState = NpcFactions.raise(content, state, player.id, home.pos, members)
		army.band = BandState.create(kind.band, home.id, BandState.REST)
		army.band.party = pack
		army.band.idle = state.rng.range_int(1, kind.rest.x)
		if not kind.each:
			return


static func _add(total: Dictionary[String, int], price: Dictionary[String, int], times: int) -> void:
	for good: String in price:
		total[good] = (total[good] if total.has(good) else 0) + price[good] * times


static func _month(content: ContentDB, state: GameState, player: PlayerState, faction: FactionDef, kind: FactionDef.Warband, army: ArmyState) -> Array[GameEvent]:
	var band: BandState = army.band
	var home: SiteState = state.get_site(band.home)
	if home == null or home.owner != player.id:
		home = _nearest_home(state, player, kind, army)
		band.home = home.id if home != null else -1
		if home == null and band.errand != BandState.PROWL:
			# Without a home they hunt where they are.
			band.errand = BandState.PROWL
	if band.errand == BandState.PROWL and home != null:
		var full: int = 0
		var members: Dictionary[String, int] = kind.packs[band.party]
		for unit_id: String in members:
			full += members[unit_id]
		if army.units.size() * 2 < full or band.idle <= 0 or (not kind.against.is_empty() and _outmatched(content, state, army)):
			_go_home(band)
	match band.errand:
		BandState.REST:
			if not army.pos.equals(home.pos):
				_go_home(band)
				return _month_home(content, state, army, home, kind)
			_refill(content, state, player, faction, kind.packs[band.party], army)
			band.idle -= 1
			if band.idle <= 0:
				_set_out(content, state, army, home, kind)
			return []
		BandState.HOME:
			return _month_home(content, state, army, home, kind)
	band.idle -= 1
	var prey: WorldPos = _prey(content, state, army, kind)
	if prey != null:
		var move: Bands.Move = Bands._walk_to(content, state, army, prey, {})
		if move != null:
			band.lose_way()
			band.goal = null
			var events: Array[GameEvent] = Bands._carry_out(state, move)
			if move.target == null and army.pos.equals(prey):
				events.append_array(ConquestRules.enter(content, state, army))
			return events
	var hunted: SiteState = state.get_site(band.mark)
	var middle: WorldPos = hunted.pos if hunted != null else army.pos
	if band.goal == null or band.goal.equals(army.pos) or not state.armies_at(band.goal).is_empty():
		band.goal = _next_ground(content, state, army, middle, kind)
		band.lose_way()
	return Gatherers._walk(content, state, army) if band.goal != null else [] as Array[GameEvent]


static func _month_home(content: ContentDB, state: GameState, army: ArmyState, home: SiteState, kind: FactionDef.Warband) -> Array[GameEvent]:
	if not army.pos.equals(home.pos):
		army.band.goal = home.pos.duplicate_pos()
		return Gatherers._walk(content, state, army)
	army.band.errand = BandState.REST
	army.band.goal = null
	army.band.idle = state.rng.range_int(kind.rest.x, kind.rest.y)
	return []


static func _go_home(band: BandState) -> void:
	band.errand = BandState.HOME
	band.goal = null
	band.lose_way()


## The band goes out: around its home, or around the nearest site of those it raids; it stays at home while there is none.
static func _set_out(content: ContentDB, state: GameState, army: ArmyState, home: SiteState, kind: FactionDef.Warband) -> void:
	var band: BandState = army.band
	var target: SiteState = home
	if not kind.against.is_empty():
		target = null
		var costs: Dictionary[String, int] = Gatherers._costs(content, army)
		var raided: PlayerState = NpcFactions.seat_of(state, kind.against)
		for site: SiteState in state.sites_of(raided.id) if raided != null else ([] as Array[SiteState]):
			if site.pos.world == army.pos.world and Landmass.joined(content, state.worlds[army.pos.world], costs, army.pos.cell, site.pos.cell) \
					and (target == null or Gatherers._gap(site.pos, army.pos) < Gatherers._gap(target.pos, army.pos)):
				target = site
	if target == null:
		band.idle = kind.rest.x
		return
	band.errand = BandState.PROWL
	band.mark = target.id
	band.goal = null
	band.idle = state.rng.range_int(kind.stay.x, kind.stay.y)
	if not kind.against.is_empty():
		# The way there and back does not count.
		band.idle += ceili(Gatherers._gap(target.pos, army.pos) / float(maxi(army.max_ap(content), 1))) * 2
	band.lose_way()


## Those of the band who fell are replaced, one kind after the other, as far as the treasury has enough.
static func _refill(content: ContentDB, state: GameState, player: PlayerState, faction: FactionDef, pack: Dictionary[String, int], army: ArmyState) -> void:
	for unit_id: String in pack:
		var def: UnitDef = content.get_unit(unit_id)
		var missing: int = pack[unit_id]
		for unit: UnitState in army.units:
			missing -= 1 if unit.def_id == unit_id else 0
		for _i: int in missing:
			var price: Dictionary[String, int] = faction.price_of(def)
			if not Economy.can_afford(player, price):
				return
			Economy.pay(player, price)
			NpcFactions._enlist(content, state, army, def)


static func _nearest_home(state: GameState, player: PlayerState, kind: FactionDef.Warband, army: ArmyState) -> SiteState:
	var nearest: SiteState = null
	for site: SiteState in state.sites_of(player.id):
		if kind.from.has(site.def_id) and site.pos.world == army.pos.world \
				and (nearest == null or Gatherers._gap(site.pos, army.pos) < Gatherers._gap(nearest.pos, army.pos)):
			nearest = site
	return nearest


## Where the nearest enemy is that [param army] goes for, or a site of theirs without anybody; null for none.
static func _prey(content: ContentDB, state: GameState, army: ArmyState, kind: FactionDef.Warband) -> WorldPos:
	var map: WorldMap = state.worlds[army.pos.world]
	var near: Rect2i = Rect2i(army.pos.cell - Vector2i.ONE * SCENT, Vector2i.ONE * (SCENT * 2 + 1))
	var own: float = NpcFactions.power_of(content, [army])
	var best: WorldPos = null
	for other: ArmyState in state.armies_within(army.pos.world, near):
		var site: SiteState = state.site_at(other.pos)
		if not Gatherers._is_foe(content, state, army, other) or not kind.ground.has(map.terrain_at(other.pos.cell)) or not _wants(state, kind, other.owner) \
				or (site != null and (not kind.takes_sites or ConquestRules.garrisoned_against(content, state, site, army.owner))):
			continue
		if (best == null or Gatherers._gap(other.pos, army.pos) < Gatherers._gap(best, army.pos)) \
				and own >= kind.odds * NpcFactions.power_of(content, ConquestRules.hostile_armies_at(content, state, other.pos, army.owner)):
			best = other.pos
	if kind.takes_sites:
		for site: SiteState in state.sites_within(army.pos.world, near):
			var def: SiteDef = content.get_site(site.def_id)
			if site.owner >= 0 and site.owner != army.owner and def != null and def.capturable and kind.ground.has(map.terrain_at(site.pos.cell)) \
					and state.armies_at(site.pos).is_empty() and Relations.at_war(content, state, army.owner, site.owner) \
					and not ConquestRules.garrisoned_against(content, state, site, army.owner) \
					and (best == null or Gatherers._gap(site.pos, army.pos) < Gatherers._gap(best, army.pos)):
				best = site.pos
	return best.duplicate_pos() if best != null else null


## Whether a band goes for those of [param owner]: a raid only for the faction it is against.
static func _wants(state: GameState, kind: FactionDef.Warband, owner: int) -> bool:
	return kind.against.is_empty() or (owner >= 0 and state.players[owner].faction_id == kind.against)


## Whether an enemy near [param army] is stronger than it and might come for it.
static func _outmatched(content: ContentDB, state: GameState, army: ArmyState) -> bool:
	var own: float = NpcFactions.power_of(content, [army])
	for other: ArmyState in state.armies_within(army.pos.world, Rect2i(army.pos.cell - Vector2i.ONE * DANGER_TILES, Vector2i.ONE * (DANGER_TILES * 2 + 1))):
		if Gatherers._is_foe(content, state, army, other) and state.site_at(other.pos) == null and NpcFactions.power_of(content, [other]) > own:
			return true
	return false


## A free tile of the band's ground within its reach of [param middle]; null when none was found.
static func _next_ground(content: ContentDB, state: GameState, army: ArmyState, middle: WorldPos, kind: FactionDef.Warband) -> WorldPos:
	var map: WorldMap = state.worlds[middle.world]
	var costs: Dictionary[String, int] = Gatherers._costs(content, army)
	for _try: int in TRIES:
		var pos: WorldPos = WorldPos.at(middle.world, middle.cell + Vector2i(state.rng.range_int(-kind.radius, kind.radius), state.rng.range_int(-kind.radius, kind.radius)))
		if map.in_bounds(pos.cell) and kind.ground.has(map.terrain_at(pos.cell)) and state.site_at(pos) == null and state.armies_at(pos).is_empty() \
				and Landmass.joined(content, map, costs, army.pos.cell, pos.cell):
			return pos
	return null
