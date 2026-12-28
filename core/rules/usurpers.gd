class_name Usurpers
extends RefCounted
## The leaders' rebellion ([Rebellions]): commanders who turn against their ruler with their armies and want the throne.
##
## - Outbreak ([method rise]): the most rebellious leader begins it once complete ([method head]); leaders who are nearly as rebellious
##   and traitors join with their armies. Of the troops under each, most follow ([method following]): the more, the less happy and
##   loyal the soldiers are. The rest stay, without a commander. A leader with too few hires men with what the leaders own.
## - They take the nearest region of the ruler where troops can be recruited, but not the home ([method ground_of]), make a camp there and
##   win over its people like rebelling commoners. A ruler with nothing but the home region has them camp at its edge
##   ([method bare]).
## - Together strong enough, they gather at the camp and march on the home ([method march]). Who holds it for some months, or while
##   the old ruler dies, takes the throne ([method crown]): the faction goes on under the usurper, without the old ruler.
## - A leader who falls is dead; without any of them the others give up. Those who give up are prisoners of their ruler
##   ([member PlayerState.prisoners]), who has them executed or spares them ([method judge]). Mercy makes them loyal for good, or traitors.
## - Giving in ([method settle]): the region is theirs, with all in it. They keep peace for some time and may take land nobody
##   holds beside it. Leaders without a region take gold and serve again.

## [member GameState.victory] when the usurper goes on without the player.
const VICTORY: String = "usurped"
## Percent of the home region they control at the outbreak when they have no other.
const FOOTHOLD: int = 10
## How near their camp (tiles) all must be before they march together.
const GATHER: int = 3
## Marching, they turn back when they are weaker than this part of what they need.
const FALTER: float = 0.7
## The loyalty of the leaders who won the throne together, to the new ruler.
const COMRADES: int = 80


## Whether the rebels of [param seat] are leaders who still fight for the throne.
static func runs(seat: PlayerState) -> bool:
	return seat.rebellion != null and seat.rebellion.class_id == ClassesDef.LEADERS and not seat.rebellion.free


## Whether the rebels of [param seat] are leaders who were given a region of their own.
static func settled(seat: PlayerState) -> bool:
	return seat.rebellion != null and seat.rebellion.class_id == ClassesDef.LEADERS and seat.rebellion.free


# --- Who rises, and where ---

## The leader of [param player] who begins the rebellion now, the least loyal of those who are ready; null for nobody.
static func head(content: ContentDB, state: GameState, player: int) -> UnitState:
	var moods: Dictionary[String, ClassMood] = state.players[player].moods
	var throne: SiteState = throne_of(content, state, player)
	if not content.rebellions.kinds.has(ClassesDef.LEADERS) or not moods.has(ClassesDef.LEADERS) or throne == null \
			or Population.on(state, throne.pos.world) == null:
		return null
	var found: UnitState = null
	for leader: UnitState in _leaders_in(content, state, player, throne.pos.world):
		if Classes.risk_of(content, moods[ClassesDef.LEADERS], leader) >= Classes.FULL_REBELLION \
				and (found == null or Classes.loyalty_of(content, leader) < Classes.loyalty_of(content, found)):
			found = leader
	return found


## The leaders of [param player] in world [param world].
static func _leaders_in(content: ContentDB, state: GameState, player: int, world: int) -> Array[UnitState]:
	return Classes.leaders_of(content, state, player).filter(func(leader: UnitState) -> bool: return army_of(state, player, leader.id).pos.world == world)


## The army of [param player] that unit [param unit_id] is in; null for none.
static func army_of(state: GameState, player: int, unit_id: int) -> ArmyState:
	for army: ArmyState in state.armies_of(player, true):
		if army.has_unit(unit_id):
			return army
	return null


## Who else joins [param chief]: the leaders of [param player] in the same world who are rebellious enough, and every traitor.
static func _joining(content: ContentDB, state: GameState, player: int, chief: UnitState, world: int) -> Array[UnitState]:
	var from: int = content.rebellions.kinds[ClassesDef.LEADERS].joins_from * 100
	var mood: ClassMood = state.players[player].moods[ClassesDef.LEADERS]
	return _leaders_in(content, state, player, world).filter(func(leader: UnitState) -> bool:
		return leader != chief and (Classes.risk_of(content, mood, leader) >= from or Traits.unit_has(content, leader, TraitDef.TREACHEROUS)))


## The site whose holder rules the people of [param player]: their home, else the one that is worth most; null for none.
static func throne_of(content: ContentDB, state: GameState, player: int) -> SiteState:
	var home: SiteState = state.get_site(state.players[player].home_site)
	if home != null and home.owner == player:
		return home
	var best: SiteState = null
	var most: float = -1.0
	for site: SiteState in state.sites_of(player):
		var def: SiteDef = content.get_site(site.def_id)
		if def == null or not def.capturable or site.building > 0:
			continue
		var worth: float = Rebellions.worth_of(content, def) + (1000.0 if _recruits(def) else 0.0)
		if worth > most:
			most = worth
			best = site
	return best


static func _recruits(def: SiteDef) -> bool:
	return def != null and (def.recruit or def.levy_slots > 0)


## The region rebels who start from [param from] take: the nearest that obeys [param player] and has a site of theirs where troops are
## recruited, not the one with the throne; the region of the throne when there is no other.
static func ground_of(content: ContentDB, state: GameState, player: int, from: WorldPos) -> Vector2i:
	var throne: SiteState = throne_of(content, state, player)
	var map: RegionMap = state.worlds[throne.pos.world].regions
	var home: Vector2i = Vector2i(throne.pos.world, map.region_at(throne.pos.cell))
	var best: Vector2i = home
	var near: int = Rebellions.BURNING * 2
	for place: Vector2i in Classes.regions_of(content, state, player):
		if place == home or place.x != home.x:
			continue
		for site: SiteState in RegionControl.sites_in(content, state, place.x, place.y):
			if site.owner != player or site.building > 0 or not _recruits(content.get_site(site.def_id)):
				continue
			# Where others fight already only when there is no other region.
			var gap: int = Rebellions._gap(site.pos.cell, from.cell) + (Rebellions.BURNING if Rebellions.burns(state, place) else 0)
			if gap < near:
				near = gap
				best = place
	return best


## Whether the rebels of [param seat] have no region of their own: they camp where the throne is.
static func bare(state: GameState, seat: PlayerState) -> bool:
	var throne: SiteState = state.get_site(seat.rebellion.throne)
	return throne != null and Vector2i(throne.pos.world, state.worlds[throne.pos.world].regions.region_at(throne.pos.cell)) == seat.rebellion.place


# --- The outbreak ---

## Percent of the troops of [param player] who follow a leader who rebels: the more, the unhappier and the less loyal they are.
static func following(content: ContentDB, player: PlayerState) -> int:
	var kind: RebellionsDef.Kind = content.rebellions.kinds[ClassesDef.LEADERS]
	var mood: ClassMood = player.moods[ClassesDef.SOLDIERS] if player.moods.has(ClassesDef.SOLDIERS) else Classes.fresh(content, player.faction_id, ClassesDef.SOLDIERS)
	return kind.joins.x + roundi((kind.joins.y - kind.joins.x) * (200 - mood.happiness - mood.loyalty) / 200.0)


## Whole gold pieces the leaders of [param player] own together.
static func wealth_of(content: ContentDB, state: GameState, player: PlayerState) -> int:
	var mood: ClassMood = Classes.mood_of(content, state, player, ClassesDef.LEADERS, Classes.ALL)
	return floori(mood.wealth * Classes.leaders_of(content, state, player.id).size() / (100.0 * Classes.FINE))


## The leaders of [param player] rise under the one who is ready ([method head]). Returns the news.
static func rise(content: ContentDB, state: GameState, player: int) -> Array[GameEvent]:
	var rules: RebellionsDef = content.rebellions
	var kind: RebellionsDef.Kind = rules.kinds[ClassesDef.LEADERS]
	var ruler: PlayerState = state.players[player]
	var chief: UnitState = head(content, state, player)
	var throne: SiteState = throne_of(content, state, player)
	var from: WorldPos = army_of(state, player, chief.id).pos
	var place: Vector2i = ground_of(content, state, player, from)
	var rebels: Array[UnitState] = [chief]
	rebels.append_array(_joining(content, state, player, chief, place.x))
	var follow: int = following(content, ruler)
	var all: int = Classes.leaders_of(content, state, player).size()
	var gold: int = wealth_of(content, state, ruler)
	var seat: PlayerState = Rebellions._new_seat(content, state, player, place)
	var rebellion: RebellionState = Rebellions._begin(content, state, seat, player, ClassesDef.LEADERS, place)
	rebellion.throne = throne.id
	for leader: UnitState in rebels:
		rebellion.leaders.append(leader.id)
	var landless: bool = bare(state, seat)
	var share: int = FOOTHOLD if landless else state.rng.range_int(kind.takes.x, kind.takes.y)
	var seized: Array[SiteState] = []
	if not landless:
		seized = _seize(content, state, player, place, share)
	Rebellions._take_over(seized, seat.id)
	var camp_at: WorldPos = _edge(content, state, place, throne.pos) if landless else Rebellions._camp_spot(content, state, player, place, seized)
	var spots: Array[WorldPos] = []
	if camp_at != null:
		var camp: SiteState = SiteState.create(state.new_id(), content.get_site(rules.camp), camp_at)
		camp.owner = seat.id
		state.sites[camp.id] = camp
		rebellion.camp = camp.id
		spots.append(camp_at)
	for site: SiteState in seized:
		spots.append(site.pos)
	if spots.is_empty():
		spots = Rebellions._spread(content, state, place, spots, 1)
	var bands: Array[ArmyState] = []
	for army: ArmyState in state.armies_of(player, true).duplicate():
		var going: Array[UnitState] = army.units.filter(func(unit: UnitState) -> bool: return rebels.has(unit))
		if not going.is_empty():
			bands.append(_leave(content, state, seat, army, going, follow, spots[0]))
	var troops: int = 0
	var hired: int = 0
	for band: ArmyState in bands:
		if band.has_unit(chief.id):
			# The first to slip away: the others follow to the camp.
			band.pos = spots[0].duplicate_pos()
			band.leader_id = chief.id
		troops += band.units.filter(func(unit: UnitState) -> bool: return not rebels.has(unit)).size()
	for band: ArmyState in bands:
		var men: int = clampi(floori(Leadership.of(content, band) / 2.0) - Leadership.used(content, band), 0, floori(gold / float(kind.hire_price)))
		for _i: int in men:
			band.units.append(UnitState.create(state.new_id(), content.get_unit(kind.hired)))
		gold -= men * kind.hire_price
		hired += men
		band.rest(content)
	if ruler.moods.has(ClassesDef.LEADERS):
		var mood: ClassMood = ruler.moods[ClassesDef.LEADERS]
		mood.wealth = maxi(mood.wealth - ceili(hired * kind.hire_price * 100.0 * Classes.FINE / maxi(all, 1)), 0)
	Rebellions._share_control(content, state, place, player, seat.id, spots, share)
	rebellion.start = maxi(Rebellions.points_of(content, state, seat), 1)
	return [GameEvent.make(GameEvent.REBELLION_STARTED, {"player": player, "by": seat.id, "class": ClassesDef.LEADERS, "world": place.x,
		"region": place.y, "count": troops, "men": hired, "leaders": rebels.size(), "chief": chief.def_id, "bands": bands.size(), "sites": seized.size(),
		"camp": rebellion.camp, "pos": spots[0].to_dict()})]


## The sites they take at once: first the one that recruits, when no troops guard it, then as commoners do.
static func _seize(content: ContentDB, state: GameState, player: int, place: Vector2i, share: int) -> Array[SiteState]:
	var taken: Array[SiteState] = Rebellions._seize(content, state, player, place, share)
	for site: SiteState in RegionControl.sites_in(content, state, place.x, place.y):
		var def: SiteDef = content.get_site(site.def_id)
		if site.owner == player and site.building == 0 and _recruits(def) and def.garrison.is_empty() and state.armies_at(site.pos).is_empty() \
				and not taken.has(site):
			taken.push_front(site)
	return taken


## Free land of region [param place] as far from [param from] as can be; null for none.
static func _edge(content: ContentDB, state: GameState, place: Vector2i, from: WorldPos) -> WorldPos:
	var map: RegionMap = state.worlds[place.x].regions
	var best: WorldPos = null
	var far: int = -1
	for tile: int in map.tiles_of(place.y):
		var pos: WorldPos = WorldPos.at(place.x, Vector2i(tile % map.width, floori(tile / float(map.width))))
		var gap: int = Rebellions._gap(pos.cell, from.cell)
		if gap > far and pos.cell != map.list[place.y].centre and Rebellions._is_free(content, state, pos):
			far = gap
			best = pos
	return best


## The rebels [param going] leave [param army] with [param follow] percent of its troops, or of the part they led when loyal commanders are
## in it too. Returns their band, beside it or at [param otherwise].
static func _leave(content: ContentDB, state: GameState, seat: PlayerState, army: ArmyState, going: Array[UnitState], follow: int, otherwise: WorldPos) -> ArmyState:
	var band: ArmyState = ArmyState.new()
	band.id = state.new_id()
	band.owner = seat.id
	band.units = going.duplicate()
	band.leader_id = going[0].id
	var troops: Array[UnitState] = army.units.filter(func(unit: UnitState) -> bool: return not content.get_unit(unit.def_id).commander)
	var part: float = Leadership.of(content, band) / float(maxi(Leadership.of(content, army), 1))
	var count: int = roundi(troops.size() * follow * part / 100.0)
	state.rng.shuffle(troops)
	var gone: Array[UnitState] = troops.slice(0, count)
	gone.append_array(going)
	army.units = army.units.filter(func(unit: UnitState) -> bool: return not gone.has(unit))
	Mutiny._fill(content, band, gone.filter(func(unit: UnitState) -> bool: return not going.has(unit)))
	# Whoever they cannot lead stays after all.
	for unit: UnitState in gone:
		if not band.units.has(unit):
			army.units.append(unit)
	Items.follow(army, band)
	var beside: WorldPos = Rebellions._beside(content, state, army.pos)
	band.pos = (beside if beside != null else otherwise).duplicate_pos()
	state.armies[band.id] = band
	if army.is_empty():
		state.remove_army(army.id)
	elif not army.has_unit(army.leader_id):
		army.leader_id = 0
		for unit: UnitState in army.units:
			if army.leader_id == 0 and content.get_unit(unit.def_id).commander:
				army.leader_id = unit.id
		army.attack_target = null
		army.goal = null
		if army.leader_id == 0:
			army.spend_all()
	# A tower may lack soldiers now ([Garrisons]).
	ArmyState.moves += 1
	return band


# --- Each month ---

## The leaders of [param seat] who still live, the one who began it first.
static func alive(state: GameState, seat: PlayerState) -> Array[UnitState]:
	var found: Array[UnitState] = []
	for id: int in seat.rebellion.leaders:
		var army: ArmyState = army_of(state, seat.id, id)
		for unit: UnitState in army.units if army != null else ([] as Array[UnitState]):
			if unit.id == id:
				found.append(unit)
	return found


## The month passes for the rebels of [param seat]: whether they hold the throne, and whether they won it, or lost all their leaders.
static func go_on(content: ContentDB, state: GameState, seat: PlayerState) -> Array[GameEvent]:
	var rebellion: RebellionState = seat.rebellion
	var ruler: PlayerState = state.players[rebellion.against]
	if ruler.eliminated:
		return [Rebellions._break_free(content, state, seat, Rebellions.LOST)]
	if alive(state, seat).is_empty():
		return [Rebellions._end(content, state, seat, Rebellions.BEATEN)]
	var throne: SiteState = state.get_site(rebellion.throne)
	if throne == null or (throne.owner != seat.id and throne.owner != ruler.id):
		# Somebody else took it: they want what is left.
		throne = throne_of(content, state, ruler.id)
		rebellion.throne = throne.id if throne != null else -1
		rebellion.marching = false
	rebellion.holding = rebellion.holding + 1 if throne != null and throne.owner == seat.id else 0
	if rebellion.holding == 0:
		return []
	var months: int = content.rebellions.kinds[ClassesDef.LEADERS].throne_months - rebellion.holding
	if months <= 0 or Classes.ruler_of(state, ruler.id) == null:
		return crown(content, state, seat)
	return [GameEvent.make(GameEvent.THRONE_HELD, {"player": ruler.id, "by": seat.id, "months": months, "pos": throne.pos.to_dict()})]


## Those in [param bands] who go for the throne are marked in [param busy]: all of them, once they are together strong enough and have
## gathered at their camp. Who holds it stays there. Returns the news.
static func march(content: ContentDB, state: GameState, seat: PlayerState, bands: Array[ArmyState], reaches: Dictionary[int, Pathfinder.Reach],
		busy: Dictionary[int, bool]) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var rebellion: RebellionState = seat.rebellion
	var throne: SiteState = state.get_site(rebellion.throne)
	if throne == null:
		return events
	if throne.owner == seat.id:
		for band: ArmyState in bands:
			if band.pos.equals(throne.pos):
				busy[band.id] = true
		return events
	var here: Array[ArmyState] = bands.filter(func(band: ArmyState) -> bool: return band.pos.world == throne.pos.world)
	var own: float = NpcFactions.power_of(content, here)
	var guards: float = guard_of(content, state, seat, throne)
	if not Eyes.of_player(content, state, seat).sees(throne.pos):
		# They hear about how strong it is.
		guards = Director.guess(content, state, guards, [throne.id])
	var need: float = guards * content.rebellions.odds
	if rebellion.marching and own < need * FALTER:
		rebellion.marching = false
	if here.is_empty() or (not rebellion.marching and own < need):
		return events
	var camp: SiteState = state.get_site(rebellion.camp)
	var goal: WorldPos = throne.pos
	if not rebellion.marching:
		var meet: WorldPos = camp.pos if camp != null and camp.owner == seat.id else here[0].pos
		rebellion.marching = here.all(func(band: ArmyState) -> bool: return Rebellions._gap(band.pos.cell, meet.cell) <= GATHER)
		goal = goal if rebellion.marching else meet
	var node: Vector3i = Pathfinder.node(throne.pos)
	var near: Array[ArmyState] = here.filter(func(band: ArmyState) -> bool: return reaches[band.id].can_attack(node) or reaches[band.id].can_reach(node))
	var strikes: bool = rebellion.marching and not near.is_empty() and NpcFactions.power_of(content, near) >= need
	for band: ArmyState in here:
		busy[band.id] = true
		if strikes and near.has(band):
			events.append_array(MoveCommand.create(seat.id, band.id, throne.pos).apply(content, state))
		else:
			events.append_array(NpcFactions.approach(content, state, seat, band, reaches[band.id], RebelMoves._sorted(reaches[band.id].costs), goal))
	return events


## The power that defends [param throne] against the rebels of [param seat], behind its walls.
static func guard_of(content: ContentDB, state: GameState, seat: PlayerState, throne: SiteState) -> float:
	return (NpcFactions.power_of(content, ConquestRules.hostile_armies_at(content, state, throne.pos, seat.id))
		+ ConquestRules.garrison_power(content, state, throne, seat.id)) * ConquestRules.wall_factor(content, throne)


# --- The throne ---

## The seat of the leaders who would take over from [param player], who has nothing left; null for nobody.
static func heir(state: GameState, player: int) -> PlayerState:
	for seat: PlayerState in Rebellions.all_against(state, player):
		if runs(seat) and not alive(state, seat).is_empty():
			return seat
	return null


## The rebels of [param seat] win: their old ruler dies, and the faction goes on under the first of them, with all that both have.
static func crown(content: ContentDB, state: GameState, seat: PlayerState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var rebellion: RebellionState = seat.rebellion
	var player: PlayerState = state.players[rebellion.against]
	var winners: Array[UnitState] = alive(state, seat)
	var old: UnitState = Classes.ruler_of(state, player.id)
	if old != null:
		var court: ArmyState = army_of(state, player.id, old.id)
		court.units = court.units.filter(func(unit: UnitState) -> bool: return unit != old)
		Items.drop_from_dead(court)
		if court.leader_id == old.id:
			var next: Array[UnitState] = court.units.filter(func(unit: UnitState) -> bool: return content.get_unit(unit.def_id).commander)
			if next.is_empty():
				events.append(ConquestRules.leave_behind(state, court))
			else:
				court.leader_id = next[0].id
	for army: ArmyState in state.armies_of(seat.id, true).duplicate():
		army.owner = player.id
		army.attack_target = null
	_give_back(content, state, seat, player.id)
	player.ruler = winners[0].id
	for leader: UnitState in winners:
		leader.loyalty = COMRADES
	for class_id: String in [ClassesDef.LEADERS, ClassesDef.SOLDIERS]:
		if player.moods.has(class_id):
			player.moods[class_id].rebellion = 0
			player.moods[class_id].happiness = maxi(player.moods[class_id].happiness, content.classes.start)
	player.calm_until = state.turn + content.rebellions.calm
	player.usurped = state.turn + 1
	events.append(GameEvent.make(GameEvent.USURPED, {"player": player.id, "by": seat.id, "unit": winners[0].id, "def": winners[0].def_id,
		"old": old.def_id if old != null else ""}))
	seat.rebellion = null
	seat.eliminated = true
	return events


## All land and sites of the rebels of [param seat] belong to [param player] again; their camp is gone.
static func _give_back(content: ContentDB, state: GameState, seat: PlayerState, player: int) -> void:
	for site: SiteState in state.sites_of(seat.id).duplicate():
		if site.def_id == content.rebellions.camp:
			state.remove_site(site.id)
		else:
			site.owner = player
	var map: RegionMap = state.worlds[seat.rebellion.place.x].regions
	for region: int in map.list.size():
		if map.is_present(seat.id, region):
			Rebellions._hand_back(state, Vector2i(seat.rebellion.place.x, region), seat.id, player)


# --- Giving in ---

## The rebels of [param seat] get what they want. Without a region ([method bare]) they take the gold and serve again with their armies;
## the others get their region with all sites in it and keep peace for some time. Check [GiveInCommand] first.
static func settle(content: ContentDB, state: GameState, seat: PlayerState) -> GameEvent:
	var rebellion: RebellionState = seat.rebellion
	var ruler: PlayerState = state.players[rebellion.against]
	var place: Vector2i = rebellion.place
	var landless: bool = bare(state, seat)
	var told: GameEvent = GameEvent.make(GameEvent.REBELLION_ENDED, {"player": ruler.id, "by": seat.id, "class": rebellion.class_id, "world": place.x,
		"region": place.y, "outcome": Rebellions.APPEASED, "returned": Rebellions.fighters_of(state, seat.id), "free": false, "landless": landless})
	Rebellions._calm_down(state, rebellion)
	if landless:
		for army: ArmyState in state.armies_of(seat.id, true).duplicate():
			army.owner = ruler.id
			army.attack_target = null
		_give_back(content, state, seat, ruler.id)
		seat.rebellion = null
		seat.eliminated = true
		return told
	var map: RegionMap = state.worlds[place.x].regions
	var camp: SiteState = state.get_site(rebellion.camp)
	var spot: WorldPos = camp.pos if camp != null and camp.owner == seat.id else Rebellions._spread(content, state, place, [], 1)[0]
	for site: SiteState in state.sites_of(seat.id).duplicate():
		if map.region_at(site.pos.cell) != place.y:
			site.owner = ruler.id
	for army: ArmyState in state.armies_of(seat.id, true):
		army.attack_target = null
		if map.region_at(army.pos.cell) != place.y:
			army.pos = spot.duplicate_pos()
	for site: SiteState in RegionControl.sites_in(content, state, place.x, place.y):
		if site.owner == ruler.id:
			site.owner = seat.id
	Rebellions._hand_back(state, place, ruler.id, seat.id)
	rebellion.free = true
	rebellion.holding = 0
	rebellion.marching = false
	rebellion.fleeing.clear()
	rebellion.peace = state.turn + content.rebellions.kinds[ClassesDef.LEADERS].peace
	Relations.set_level(content, state, seat.id, ruler.id, Relations.NEUTRAL)
	seat.name = Lang.t("Free lords of %s") % content.regions.name_of(map.list[place.y].words)
	return told


## The peace of leaders who were given a region ends when its time is up. Returns the news.
static func keep_peace(content: ContentDB, state: GameState, seat: PlayerState) -> Array[GameEvent]:
	var rebellion: RebellionState = seat.rebellion
	if rebellion.peace == 0 or state.turn < rebellion.peace:
		return []
	rebellion.peace = 0
	Relations.set_level(content, state, seat.id, rebellion.against, Relations.HOSTILE)
	return [GameEvent.make(GameEvent.PEACE_OVER, {"player": rebellion.against, "by": seat.id, "world": rebellion.place.x, "region": rebellion.place.y})]


# --- Prisoners ---

## Rebels of [param seat] among [param units] lay down their arms: the leaders are prisoners of their ruler (those who were free
## already go their way), soldiers settle in the region, mercenaries leave.
static func go_home(content: ContentDB, state: GameState, seat: PlayerState, units: Array[UnitState]) -> void:
	var rebellion: RebellionState = seat.rebellion
	var others: Array[UnitState] = []
	for unit: UnitState in units:
		if rebellion.leaders.has(unit.id):
			rebellion.leaders.erase(unit.id)
			if not rebellion.free and not state.players[rebellion.against].eliminated:
				state.players[rebellion.against].prisoners.append(unit)
		elif not content.get_unit(unit.def_id).tags.has(Mutiny.MERCENARY):
			others.append(unit)
	var place: Vector2i = rebellion.place
	Population.settle(content, state, WorldPos.at(place.x, state.worlds[place.x].regions.list[place.y].centre), others)


## Where a prisoner of [param player] who is spared stands up again: the home, else beside the ruler or any army; null for nowhere.
static func court_of(content: ContentDB, state: GameState, player: int) -> WorldPos:
	var throne: SiteState = throne_of(content, state, player)
	if throne != null:
		return throne.pos
	for army: ArmyState in state.armies_of(player, true):
		return army.pos
	return null


## [param player] has the prisoner [param unit_id] executed, which makes all other leaders less loyal, or spares them: they serve again,
## changed for good by mercy or only waiting for the next chance. Returns the news. Check [JudgeCommand] first.
static func judge(content: ContentDB, state: GameState, player: int, unit_id: int, spare: bool) -> Array[GameEvent]:
	var kind: RebellionsDef.Kind = content.rebellions.kinds[ClassesDef.LEADERS]
	var ruler: PlayerState = state.players[player]
	var prisoner: UnitState = null
	for unit: UnitState in ruler.prisoners:
		prisoner = unit if unit.id == unit_id else prisoner
	ruler.prisoners.erase(prisoner)
	var told: GameEvent = GameEvent.make(GameEvent.LEADER_JUDGED, {"player": player, "unit": unit_id, "def": prisoner.def_id, "spared": spare, "trait": ""})
	if not spare:
		for leader: UnitState in Classes.leaders_of(content, state, player):
			leader.loyalty = maxi(Classes.loyalty_of(content, leader) - kind.fear, 0)
		return [told]
	var given: String = kind.reformed if state.rng.range_int(1, 100) <= kind.reform else kind.traitor
	prisoner.traits.erase(kind.reformed)
	prisoner.traits.erase(kind.traitor)
	prisoner.traits[given] = Traits.FOREVER
	prisoner.loyalty = 100 if given == kind.reformed else kind.pardoned
	var army: ArmyState = ArmyState.new()
	army.id = state.new_id()
	army.owner = player
	army.pos = court_of(content, state, player).duplicate_pos()
	army.units = [prisoner]
	army.leader_id = prisoner.id
	army.rest(content)
	state.armies[army.id] = army
	ruler.traitors = traitors_among(content, Classes.leaders_of(content, state, player))
	told.data["trait"] = given
	return [told]


static func traitors_among(content: ContentDB, leaders: Array[UnitState]) -> int:
	return leaders.filter(func(leader: UnitState) -> bool: return Traits.unit_has(content, leader, TraitDef.TREACHEROUS)).size()
