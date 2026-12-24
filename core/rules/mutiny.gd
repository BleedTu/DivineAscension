class_name Mutiny
extends RefCounted
## The soldiers' rebellion ([Rebellions]): paid troops, mercenaries too, who turn against their ruler with their weapons and
## all they have learned.
##
## - Outbreak ([method rise]): a part of all soldiers, most of them from garrisons without a commander, where more than half can
##   go. Those strong enough attack the loyal soldiers for the site ([member RebellionState.inside]: its walls do not stop them,
##   they come from within); the others leave. In armies they step aside. One soldier leads each band.
## - They make a camp in the region where most soldiers stand, march there, and plunder their ruler's unguarded sites they come past
##   ([method plunder]).
## - While they hold the camp or a site, soldiers in the region desert to them ([method desert]), unless they are happy.
## - They never negotiate. Those who give up become people of the region; mercenaries leave for good.
## - If they win, the region is theirs, they make no peace, and now and then one band raids their old ruler's sites in the regions
##   beside it ([method raid]).

## Percent of one garrison that can go, and of all rebels who come from garrisons, if there are enough.
const GARRISON_PART: int = 60
const FROM_GARRISONS: int = 75
const MERCENARY: String = "mercenary"


## Whether the rebels of [param rebellion] are soldiers who have not won yet.
static func runs(rebellion: RebellionState) -> bool:
	return rebellion.class_id == ClassesDef.SOLDIERS and not rebellion.free


static func soldiers_of(content: ContentDB, army: ArmyState) -> Array[UnitState]:
	return army.units.filter(func(unit: UnitState) -> bool: return Classes.wage_of(content, content.get_unit(unit.def_id)) > 0)


## The region of [param player] where most of their soldiers stand, when they are ready to rise up; [constant Classes.ALL] when
## they are not, too few, or when no region obeys the player.
static func heart(content: ContentDB, state: GameState, player: int) -> Vector2i:
	var moods: Dictionary[String, ClassMood] = state.players[player].moods
	if not content.rebellions.kinds.has(ClassesDef.SOLDIERS) or not moods.has(ClassesDef.SOLDIERS) \
			or moods[ClassesDef.SOLDIERS].rebellion < Classes.FULL_REBELLION:
		return Classes.ALL
	var best: Vector2i = Classes.ALL
	var most: int = -Rebellions.BURNING - 1
	for place: Vector2i in Classes.regions_of(content, state, player):
		var here: int = 0
		for army: ArmyState in armies_in(content, state, player, place):
			here += soldiers_of(content, army).size()
		# Where others fight already only when there is no other region.
		here -= Rebellions.BURNING if Rebellions.burns(state, place) else 0
		if here > most:
			most = here
			best = place
	if best == Classes.ALL:
		return best
	var all: int = 0
	for army: ArmyState in state.armies_of(player, true):
		all += soldiers_of(content, army).size() if army.pos.world == best.x else 0
	return best if all * content.rebellions.kinds[ClassesDef.SOLDIERS].joins.y >= content.rebellions.least * 100 else Classes.ALL


## The armies of [param player] in region [param place], those without a commander first; no builders.
static func armies_in(content: ContentDB, state: GameState, player: int, place: Vector2i) -> Array[ArmyState]:
	var found: Array[ArmyState] = []
	var led: Array[ArmyState] = []
	var map: RegionMap = state.worlds[place.x].regions
	for army: ArmyState in state.armies_of(player, true):
		if army.pos.world == place.x and map.region_at(army.pos.cell) == place.y and not Builders.leads(content, army):
			(found if army.leaderless() else led).append(army)
	found.append_array(led)
	return found


# --- The outbreak ---

## The soldiers of [param player] rise; their camp is in region [param place]. Returns the news.
static func rise(content: ContentDB, state: GameState, player: int, place: Vector2i) -> Array[GameEvent]:
	var rules: RebellionsDef = content.rebellions
	var kind: RebellionsDef.Kind = rules.kinds[ClassesDef.SOLDIERS]
	var going: Dictionary[int, int] = _who_goes(content, state, player, place.x, state.rng.range_int(kind.joins.x, kind.joins.y))
	var share: int = state.rng.range_int(kind.takes.x, kind.takes.y)
	var camp_at: WorldPos = Rebellions._camp_spot(content, state, player, place, [])
	var seat: PlayerState = Rebellions._new_seat(content, state, player, place)
	var rebellion: RebellionState = Rebellions._begin(state, seat, player, ClassesDef.SOLDIERS, place)
	var spots: Array[WorldPos] = []
	if camp_at != null:
		var camp: SiteState = SiteState.create(state.new_id(), content.get_site(rules.camp), camp_at)
		camp.owner = seat.id
		state.sites[camp.id] = camp
		rebellion.camp = camp.id
		spots.append(camp_at)
	else:
		spots = Rebellions._spread(content, state, place, spots, 1)
	var events: Array[GameEvent] = []
	var bands: Array[ArmyState] = []
	var count: int = 0
	# Those too few for a band of their own meet at the camp.
	var few: Array[UnitState] = []
	for army_id: int in going:
		var army: ArmyState = state.get_army(army_id)
		var gone: Array[UnitState] = _leave(content, state, army, going[army_id])
		count += gone.size()
		var beside: WorldPos = Rebellions._beside(content, state, army.pos)
		if beside == null or gone.size() < Rebellions.FEW:
			few.append_array(gone)
			continue
		var made: Array[ArmyState] = _bands(content, state, seat.id, beside, gone)
		if army.leaderless() and _worth_a_fight(content, state, seat.id, army.pos, made):
			for band: ArmyState in made:
				rebellion.inside.append(band.id)
				events.append_array(MoveCommand.create(seat.id, band.id, army.pos).apply(content, state))
		bands.append_array(made)
	if not few.is_empty():
		bands.append_array(_bands(content, state, seat.id, spots[0], few))
	var guarded: bool = bands.any(func(band: ArmyState) -> bool: return band.pos.equals(spots[0]))
	for band: ArmyState in bands:
		if not guarded and band.attack_target == null and band.pos.world == place.x:
			# The first to slip away made the camp.
			band.pos = spots[0].duplicate_pos()
			guarded = true
	Rebellions._share_control(content, state, place, player, seat.id, spots, share)
	rebellion.start = maxi(Rebellions.points_of(content, state, seat), 1)
	events.push_front(GameEvent.make(GameEvent.REBELLION_STARTED, {"player": player, "by": seat.id, "class": ClassesDef.SOLDIERS, "world": place.x,
		"region": place.y, "count": count, "bands": bands.size(), "sites": 0, "camp": rebellion.camp, "pos": spots[0].to_dict()}))
	return events


## How many soldiers leave each army (id) of [param player] in world [param world] when [param percent] of all rise: garrisons
## without a commander first, then all others by their size.
static func _who_goes(content: ContentDB, state: GameState, player: int, world: int, percent: int) -> Dictionary[int, int]:
	var sizes: Dictionary[int, int] = {}
	var garrisons: Array[int] = []
	var all: int = 0
	for army: ArmyState in state.armies_of(player, true):
		var here: int = soldiers_of(content, army).size() if army.pos.world == world else 0
		if here == 0:
			continue
		sizes[army.id] = here
		all += here
		var site: SiteState = state.site_at(army.pos)
		if army.leaderless() and site != null and site.owner == player:
			garrisons.append(army.id)
	var left: int = clampi(roundi(all * percent / 100.0), mini(content.rebellions.least, all), all)
	var going: Dictionary[int, int] = {}
	state.rng.shuffle(garrisons)
	var from_garrisons: int = ceili(left * FROM_GARRISONS / 100.0)
	for army_id: int in garrisons:
		var some: int = mini(ceili(sizes[army_id] * GARRISON_PART / 100.0), from_garrisons)
		if some > 0:
			going[army_id] = some
			from_garrisons -= some
			left -= some
	var others: Array[int] = []
	var pool: int = 0
	for army_id: int in sizes:
		if not garrisons.has(army_id):
			others.append(army_id)
			pool += sizes[army_id]
	var wanted: int = left
	for army_id: int in others:
		var some: int = mini(floori(sizes[army_id] * wanted / float(maxi(pool, 1))), sizes[army_id])
		going[army_id] = some
		left -= some
	# What is still missing, one by one.
	while left > 0:
		for army_id: int in sizes:
			var some: int = going[army_id] if going.has(army_id) else 0
			if left > 0 and some < sizes[army_id]:
				going[army_id] = some + 1
				left -= 1
	for army_id: int in going.keys():
		if going[army_id] == 0:
			going.erase(army_id)
	return going


## [param count] soldiers, any of them, leave [param army], which is gone when nobody is left in it.
static func _leave(content: ContentDB, state: GameState, army: ArmyState, count: int) -> Array[UnitState]:
	var soldiers: Array[UnitState] = soldiers_of(content, army)
	state.rng.shuffle(soldiers)
	var gone: Array[UnitState] = soldiers.slice(0, count)
	army.units = army.units.filter(func(unit: UnitState) -> bool: return not gone.has(unit))
	Items.drop_from_dead(army)
	if army.units.is_empty():
		state.remove_army(army.id)
	# A tower may lack soldiers now ([Garrisons]).
	ArmyState.moves += 1
	return gone


## Bands of [param units] at [param pos]: the most experienced soldiers become their leaders, with what they learned.
static func _bands(content: ContentDB, state: GameState, seat: int, pos: WorldPos, units: Array[UnitState]) -> Array[ArmyState]:
	var made: Array[ArmyState] = []
	var left: Array[UnitState] = units.duplicate()
	left.sort_custom(func(a: UnitState, b: UnitState) -> bool: return a.xp > b.xp or (a.xp == b.xp and a.id < b.id))
	while not left.is_empty():
		var chief: UnitState = left.pop_front()
		var band: ArmyState = Builders.raise(content, state, pos, seat, content.get_unit(content.rebellions.leader))
		band.units[0].xp = chief.xp
		_fill(content, band, left)
		band.rest(content)
		made.append(band)
	return made


## Moves as many of [param left] into [param band] as its leader can lead.
static func _fill(content: ContentDB, band: ArmyState, left: Array[UnitState]) -> void:
	var index: int = 0
	while index < left.size():
		if Leadership.points_of(content.get_unit(left[index].def_id)) <= Leadership.room(content, band):
			band.units.append(left.pop_at(index))
		else:
			index += 1


## Whether [param bands] of rebels, who just left the garrison at [param pos], fight the loyal soldiers for the site.
static func _worth_a_fight(content: ContentDB, state: GameState, seat: int, pos: WorldPos, bands: Array[ArmyState]) -> bool:
	var site: SiteState = state.site_at(pos)
	var def: SiteDef = content.get_site(site.def_id) if site != null else null
	if def == null or not def.capturable or site.building > 0 or site.id == state.players[site.owner].home_site:
		return false
	var loyal: float = NpcFactions.power_of(content, ConquestRules.hostile_armies_at(content, state, pos, seat)) + ConquestRules.garrison_power(content, state, site, seat)
	return NpcFactions.power_of(content, bands) >= loyal * content.rebellions.odds


# --- Deserters ---

## How many soldiers of [param player] stand in region [param place].
static func loyal_in(content: ContentDB, state: GameState, player: int, place: Vector2i) -> int:
	var count: int = 0
	for army: ArmyState in armies_in(content, state, player, place):
		count += soldiers_of(content, army).size()
	return count


## How much soldiers this happy are tempted to desert, 0 to 100: not at all from 50 on.
static func temptation(happiness: int) -> int:
	return maxi(100 - happiness * 2, 0)


## [param count] soldiers in the region desert to the rebels of [param seat] at [param sites], as many as their leaders can lead.
static func desert(content: ContentDB, state: GameState, seat: PlayerState, count: int, sites: Array[SiteState]) -> Array[GameEvent]:
	if count <= 0 or sites.is_empty():
		return []
	var gone: Array[UnitState] = []
	for army: ArmyState in armies_in(content, state, seat.rebellion.against, seat.rebellion.place):
		if gone.size() < count:
			gone.append_array(_leave(content, state, army, mini(count - gone.size(), ceili(soldiers_of(content, army).size() * GARRISON_PART / 100.0))))
	var deserted: int = gone.size()
	if deserted == 0:
		return []
	for site: SiteState in sites:
		for band: ArmyState in state.armies_at(site.pos):
			if band.owner == seat.id and not band.leaderless() and not seat.rebellion.fleeing.has(band.id):
				_fill(content, band, gone)
	if not gone.is_empty():
		_bands(content, state, seat.id, sites[0].pos, gone)
	return [GameEvent.make(GameEvent.SOLDIERS_DESERTED, {"player": seat.rebellion.against, "by": seat.id, "count": deserted, "world": seat.rebellion.place.x,
		"region": seat.rebellion.place.y})]


# --- Plunder ---

## Whether the rebels of [param seat] would plunder [param site]: their old ruler's, unguarded, outside the region they want, with
## something to take.
static func _tempting(content: ContentDB, state: GameState, seat: PlayerState, site: SiteState) -> bool:
	return Vector2i(site.pos.world, state.worlds[site.pos.world].regions.region_at(site.pos.cell)) != seat.rebellion.place and worth_robbing(content, state, seat, site) \
		and content.get_site(site.def_id).garrison.is_empty() and state.armies_at(site.pos).is_empty()


## Whether raiders of [param seat] would rob [param site] if they could: their old ruler's, not the home, with something to take.
static func worth_robbing(content: ContentDB, state: GameState, seat: PlayerState, site: SiteState) -> bool:
	var def: SiteDef = content.get_site(site.def_id)
	return site.owner == seat.rebellion.against and def != null and def.capturable and site.building == 0 \
		and (not def.income.is_empty() or def.housing > 0) and site.id != state.players[site.owner].home_site


## [param army] of the rebels of [param seat] plunders one tempting site beside it, none of [param robbed] (site ids) again this
## month. Returns the news; empty when there was nothing.
static func plunder(content: ContentDB, state: GameState, seat: PlayerState, army: ArmyState, robbed: Dictionary[int, bool]) -> Array[GameEvent]:
	var holder: PlayerState = state.players[seat.rebellion.against]
	for site: SiteState in state.sites_on(army.pos.world):
		if robbed.has(site.id) or Rebellions._gap(site.pos.cell, army.pos.cell) > 1 or not _tempting(content, state, seat, site):
			continue
		robbed[site.id] = true
		var taken: Dictionary[String, int] = {}
		var takes: Dictionary[String, int] = content.rebellions.plunder
		for good: String in takes:
			var amount: int = mini(takes[good] * army.units.size(), holder.resources[good] if holder.resources.has(good) else 0)
			if amount > 0:
				taken[good] = amount
				holder.resources[good] -= amount
		return [GameEvent.make(GameEvent.REBELS_PLUNDERED, {"player": holder.id, "by": seat.id, "site": site.id, "taken": taken, "pos": site.pos.to_dict()})]
	return []


## Soldiers who won, and all rebels who have fought for long ([method Rebellions.lasts]), send one of [param bands] at a time to plunder the regions beside theirs, every so many months. Marks it in
## [param busy].
static func raid(content: ContentDB, state: GameState, seat: PlayerState, bands: Array[ArmyState], reaches: Dictionary[int, Pathfinder.Reach],
		busy: Dictionary[int, bool], robbed: Dictionary[int, bool]) -> Array[GameEvent]:
	var rebellion: RebellionState = seat.rebellion
	var raider: ArmyState = null
	for band: ArmyState in bands:
		if band.id == rebellion.raider:
			raider = band
	if raider == null:
		rebellion.raider = 0
		if state.turn < rebellion.raided + content.rebellions.raids:
			return []
		for band: ArmyState in bands:
			if raider == null or band.units.size() > raider.units.size():
				raider = band
	var target: SiteState = _raid_target(content, state, seat, raider) if raider != null and not RebelMoves.outmatched(content, state, seat, raider) else null
	if target == null:
		rebellion.raider = 0
		rebellion.raided = state.turn
		return []
	rebellion.raider = raider.id
	busy[raider.id] = true
	var events: Array[GameEvent] = plunder(content, state, seat, raider, robbed)
	if events.is_empty():
		var reach: Pathfinder.Reach = reaches[raider.id]
		var nodes: Array[Vector3i] = reach.costs.keys()
		nodes.sort()
		events = NpcFactions.approach(content, state, seat, raider, reach, nodes, target.pos)
		var stuck: bool = events.is_empty()
		var got: Array[GameEvent] = plunder(content, state, seat, raider, robbed)
		if got.is_empty() and not stuck:
			return events
		events.append_array(got)
	# Home again.
	rebellion.raider = 0
	rebellion.raided = state.turn
	return events


## The site in a region beside theirs that pays most for the way [param army] has to it; null for none.
static func _raid_target(content: ContentDB, state: GameState, seat: PlayerState, army: ArmyState) -> SiteState:
	var place: Vector2i = seat.rebellion.place
	var map: RegionMap = state.worlds[place.x].regions
	var best: SiteState = null
	var most: float = 0.0
	for region: int in map.neighbours_of(place.y):
		for site: SiteState in RegionControl.sites_in(content, state, place.x, region):
			if army.pos.world != place.x or not _tempting(content, state, seat, site):
				continue
			var worth: float = (5.0 + Rebellions.worth_of(content, content.get_site(site.def_id))) / (3.0 + Rebellions._gap(site.pos.cell, army.pos.cell))
			if worth > most:
				most = worth
				best = site
	return best
