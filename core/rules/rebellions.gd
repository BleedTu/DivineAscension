class_name Rebellions
extends RefCounted
## People who rise against their ruler (numbers: data/rebellions.json; where they come from: [Classes]).
##
## - Outbreak ([method break_out]): always when the rebellion of a class is complete, but only one at a time for each player,
##   and none for some calm months after the last is over. The others wait, but not forever: when one has lasted a year, the next
##   breaks out beside it, up to three at once ([method may_break_out]). Commoners rise up region by region;
##   slaves all at once, in every region of the player and out of their armies ([method _slaves_rise]). Soldiers rise all at
##   once too ([Mutiny]). Elites rise region by region, but take no land: they hide and raid ([EliteRaids]). Leaders rise with
##   their armies and want the throne ([Usurpers]).
## - The rebels are people of the region who left it. They fight for a seat of their own ([member PlayerState.rebellion]),
##   which takes no turns, as several bands with a leader each, spread over their camp and the sites they took at once with
##   part of the ruler's control. Slaves have no camp. What the bands do each month: [RebelMoves].
## - They grow while they hold their camp or a site ([method joining]), up to a few times their strength at the start. That
##   strength ([method points_of]) counts fighters, sites, their camp and their control of the region.
## - One that lasts gets worse: unrest spreads to all other people of the ruler ([method spreading]), after a year the rebels raid the
##   regions beside theirs ([method Mutiny.raid]) and can grow further ([method most_of]).
## - Beaten ([method scatter]), the survivors flee to the other rebels; without any, or beaten again, they give up and go
##   home: they are people of the region again, and slaves are slaves again.
## - It ends ([method month_passed]) when they are nearly gone (they give up), when they have controlled most of the region
##   for some months (it is theirs from then on, and they defend it), when the region obeys somebody else, or when the ruler
##   gives in ([GiveInCommand]): that costs goods and mostly a promise, brings no calm months, and makes others bolder.
##   Slaves want freedom: all those in the player's regions become commoners, and some of them go away.

const GOLD: String = "gold"
# How it ends ([constant GameEvent.REBELLION_ENDED]).
const BEATEN: String = "beaten"
const APPEASED: String = "appeased"
const WON: String = "won"
const LOST: String = "lost"
# What the people want besides goods ([method wish_of]).
const ROOM: String = "room"
const BUILDING: String = "building"
## Fewer slaves than this from one army or region join the others instead of making a band.
const FEW: int = 5
## A region in open rebellion counts as if it had so many people less when other rebels look for theirs.
const BURNING: int = 1000000


## The seats of all rebels who fight [param player] now, the oldest rebellion first. Those who won are no longer rebels.
static func all_against(state: GameState, player: int) -> Array[PlayerState]:
	var found: Array[PlayerState] = []
	for seat: PlayerState in state.players:
		if seat.rebellion != null and not seat.eliminated and not seat.rebellion.free and seat.rebellion.against == player:
			found.append(seat)
	found.sort_custom(func(a: PlayerState, b: PlayerState) -> bool:
		return a.rebellion.began < b.rebellion.began or (a.rebellion.began == b.rebellion.began and a.id < b.id))
	return found


## The seat of the rebels who have fought [param player] longest; null when nobody does.
static func against(state: GameState, player: int) -> PlayerState:
	var all: Array[PlayerState] = all_against(state, player)
	return all[0] if not all.is_empty() else null


## For how many whole months the rebels of [param seat] have fought.
static func age_of(state: GameState, seat: PlayerState) -> int:
	return state.turn - seat.rebellion.began


## In how many months another rebellion may break out against [param player], calm aside: 0 for now, -1 for not before one of
## those now is over.
static func may_break_out(content: ContentDB, state: GameState, player: int) -> int:
	var all: Array[PlayerState] = all_against(state, player)
	if all.is_empty():
		return 0
	if all.size() >= content.rebellions.at_once:
		return -1
	return maxi(content.rebellions.stack_after - age_of(state, all[-1]), 0)


## By how many percent all rebellion grows faster among the people of [param player] because one has lasted so long.
static func spreading(content: ContentDB, state: GameState, player: int) -> int:
	var oldest: PlayerState = against(state, player)
	if oldest == null:
		return 0
	return clampi((age_of(state, oldest) + 2 - content.rebellions.unrest_from) * content.rebellions.unrest, 0, content.rebellions.unrest_most)


## Whether the rebels of [param seat] have fought long enough to raid and to grow further.
static func lasts(content: ContentDB, state: GameState, seat: PlayerState) -> bool:
	return not seat.rebellion.free and age_of(state, seat) >= content.rebellions.raids_from


## How strong the rebels of [param seat] can get, in percent of what they started with.
static func most_of(content: ContentDB, state: GameState, seat: PlayerState) -> int:
	if seat.rebellion.free:
		return 100
	return content.rebellions.lasting_most if lasts(content, state, seat) else content.rebellions.most


## Whether region [param place] is in open rebellion against whoever ruled it (elites who raid it hold none of it).
static func burns(state: GameState, place: Vector2i) -> bool:
	for seat: PlayerState in state.players:
		if seat.rebellion != null and not seat.eliminated and not seat.rebellion.free and seat.rebellion.place == place and not EliteRaids.runs(seat):
			return true
	return false


## By how many percent all rebellion grows faster among the people of [param player], who gave in to rebels before, or lets them
## go on for long.
static func boldness(content: ContentDB, state: GameState, player: PlayerState) -> int:
	return _bold(state, player) + spreading(content, state, player.id) + player.traitors * content.rebellions.treachery if player != null else 0


static func _bold(state: GameState, player: PlayerState) -> int:
	return player.bold if state.turn < player.bold_until else 0


## The month passes for all rebellions, after [param happened]: promises, growth, how they end, and new ones.
static func month_passed(content: ContentDB, state: GameState, happened: Array[GameEvent]) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	if not state.regions or content.rebellions.kinds.is_empty():
		return events
	_keep_promises(content, state, happened, events)
	for id: int in state.players.size():
		var seat: PlayerState = state.players[id]
		if seat.rebellion != null and not seat.eliminated:
			events.append_array(_go_on(content, state, seat))
	for id: int in state.players.size():
		var player: PlayerState = state.players[id]
		if not Provision.active(state, player) or state.turn < player.calm_until or may_break_out(content, state, id) != 0:
			continue
		var risen: Array[String] = []
		for seat: PlayerState in all_against(state, id):
			risen.append(seat.rebellion.class_id)
		if not risen.has(ClassesDef.LEADERS) and Usurpers.head(content, state, id) != null:
			# They are the most dangerous.
			events.append_array(Usurpers.rise(content, state, id))
			continue
		# Slaves first, then soldiers, then elites (one region of them at a time): it takes slaves years to get this far, and unhappy commoners, who rise in every region apart, could
		# keep both waiting forever.
		var place: Vector2i = _slaves_heart(content, state, id) if not risen.has(ClassesDef.SLAVES) else Classes.ALL
		if place != Classes.ALL:
			events.append_array(break_out(content, state, id, ClassesDef.SLAVES, place))
			continue
		place = Mutiny.heart(content, state, id) if not risen.has(ClassesDef.SOLDIERS) else Classes.ALL
		if place != Classes.ALL:
			events.append_array(break_out(content, state, id, ClassesDef.SOLDIERS, place))
			continue
		place = EliteRaids.ripest(content, state, id) if not risen.has(ClassesDef.ELITES) else Classes.ALL
		if place != Classes.ALL:
			events.append_array(break_out(content, state, id, ClassesDef.ELITES, place))
			continue
		place = _ripest(content, state, id)
		if place != Classes.ALL:
			events.append_array(break_out(content, state, id, ClassesDef.COMMONERS, place))
	return events


# --- The outbreak ---

## The region of [param player] whose commoners rise up next, the unhappiest first; [constant Classes.ALL] for none.
static func _ripest(content: ContentDB, state: GameState, player: int) -> Vector2i:
	var best: Vector2i = Classes.ALL
	var least: int = 101
	if not content.rebellions.kinds.has(ClassesDef.COMMONERS):
		return best
	for place: Vector2i in Classes.regions_of(content, state, player):
		var moods: Dictionary[String, ClassMood] = state.worlds[place.x].regions.list[place.y].moods
		if not burns(state, place) and moods.has(ClassesDef.COMMONERS) and moods[ClassesDef.COMMONERS].rebellion >= Classes.FULL_REBELLION \
				and moods[ClassesDef.COMMONERS].happiness < least and Classes.commoners_in(content, state, place) >= content.rebellions.least:
			best = place
			least = moods[ClassesDef.COMMONERS].happiness
	return best


## The region of [param player] where most of their slaves are, at work, free or in armies, when they are ready to rise up;
## [constant Classes.ALL] when they are not, too few, or when no region obeys the player.
static func _slaves_heart(content: ContentDB, state: GameState, player: int) -> Vector2i:
	var moods: Dictionary[String, ClassMood] = state.players[player].moods
	if not content.rebellions.kinds.has(ClassesDef.SLAVES) or not moods.has(ClassesDef.SLAVES) \
			or moods[ClassesDef.SLAVES].rebellion < Classes.FULL_REBELLION:
		return Classes.ALL
	var places: Array[Vector2i] = Classes.regions_of(content, state, player)
	var in_armies: Dictionary[Vector2i, int] = {}
	var all: int = 0
	for army: ArmyState in state.armies_of(player, true):
		var map: RegionMap = Population.on(state, army.pos.world)
		if map != null:
			var here: Vector2i = Vector2i(army.pos.world, map.region_at(army.pos.cell))
			var slaves: int = _slaves_of(content, army).size()
			in_armies[here] = (in_armies[here] if in_armies.has(here) else 0) + slaves
			all += slaves
	var best: Vector2i = Classes.ALL
	var most: int = -BURNING - 1
	for place: Vector2i in places:
		var working: int = Classes.slaves_in(content, state, place)
		var here: int = working + (in_armies[place] if in_armies.has(place) else 0)
		all += working
		# Where others fight already only when there is no other region.
		here -= BURNING if burns(state, place) else 0
		if here > most:
			most = here
			best = place
	return best if all >= content.rebellions.least else Classes.ALL


static func _slaves_of(content: ContentDB, army: ArmyState) -> Array[UnitState]:
	return army.units.filter(func(unit: UnitState) -> bool: return Classes.is_slave(content.get_unit(unit.def_id)))


## The people of [param class_id] in region [param place] rise against [param player] (all the player's slaves, whose heart
## [param place] is). Returns the news.
static func break_out(content: ContentDB, state: GameState, player: int, class_id: String, place: Vector2i) -> Array[GameEvent]:
	if class_id == ClassesDef.SLAVES:
		return _slaves_rise(content, state, player, place)
	if class_id == ClassesDef.SOLDIERS:
		return Mutiny.rise(content, state, player, place)
	if class_id == ClassesDef.ELITES:
		return EliteRaids.rise(content, state, player, place)
	var rules: RebellionsDef = content.rebellions
	var kind: RebellionsDef.Kind = rules.kinds[class_id]
	var people: int = Classes.commoners_in(content, state, place)
	var count: int = clampi(roundi(people * state.rng.range_int(kind.joins.x, kind.joins.y) / 100.0), mini(rules.least, people), people)
	var seat: PlayerState = _new_seat(content, state, player, place)
	var rebellion: RebellionState = _begin(content, state, seat, player, class_id, place)
	var share: int = state.rng.range_int(kind.takes.x, kind.takes.y)
	var seized: Array[SiteState] = _seize(content, state, player, place, share)
	_take_over(seized, seat.id)
	var spots: Array[WorldPos] = []
	var camp_at: WorldPos = _camp_spot(content, state, player, place, seized)
	if camp_at != null:
		var camp: SiteState = SiteState.create(state.new_id(), content.get_site(rules.camp), camp_at)
		camp.owner = seat.id
		state.sites[camp.id] = camp
		rebellion.camp = camp.id
		spots.append(camp_at)
	for site: SiteState in seized:
		spots.append(site.pos)
	count = _take(content, state, place, count)
	var bands: int = _bands_for(content, kind, count, leader_of(content, rebellion))
	spots = _spread(content, state, place, spots, bands)
	var left: int = count
	for index: int in bands:
		var size: int = ceili(left / float(bands - index))
		left -= size
		_raise(content, state, seat.id, spots[index % spots.size()], kind, size)
	_share_control(content, state, place, player, seat.id, spots, share)
	rebellion.start = maxi(points_of(content, state, seat), 1)
	return [GameEvent.make(GameEvent.REBELLION_STARTED, {"player": player, "by": seat.id, "class": class_id, "world": place.x,
		"region": place.y, "count": count, "bands": bands, "sites": seized.size(), "camp": rebellion.camp, "pos": spots[0].to_dict()})]


## The slaves of [param player] rise, wherever they are in the world of region [param place], which they want: many of those in
## each region, as bands there, and many of those in each army, as a band beside it. Returns the news.
static func _slaves_rise(content: ContentDB, state: GameState, player: int, place: Vector2i) -> Array[GameEvent]:
	var kind: RebellionsDef.Kind = content.rebellions.kinds[ClassesDef.SLAVES]
	var joins: int = state.rng.range_int(kind.joins.x, kind.joins.y)
	var share: int = state.rng.range_int(kind.takes.x, kind.takes.y)
	var places: Array[Vector2i] = Classes.regions_of(content, state, player)
	var armies: Array[ArmyState] = state.armies_of(player, true).duplicate()
	var seat: PlayerState = _new_seat(content, state, player, place)
	var rebellion: RebellionState = _begin(content, state, seat, player, ClassesDef.SLAVES, place)
	var seized: Array[SiteState] = _seize(content, state, player, place, share)
	_take_over(seized, seat.id)
	var bands: Array[ArmyState] = []
	# Those too few for a band of their own go to the others in the heart of it.
	var few: int = 0
	for army: ArmyState in armies:
		var slaves: Array[UnitState] = _slaves_of(content, army)
		var going: int = roundi(slaves.size() * joins / 100.0) if army.pos.world == place.x else 0
		if going == 0:
			continue
		var beside: WorldPos = _beside(content, state, army.pos)
		var gone: Array[UnitState] = slaves.slice(slaves.size() - going)
		army.units = army.units.filter(func(unit: UnitState) -> bool: return not gone.has(unit))
		Items.drop_from_dead(army)
		if army.is_empty():
			state.remove_army(army.id)
		if beside == null or going < FEW:
			few += going
			continue
		while not gone.is_empty():
			# One of them leads the others.
			var band: ArmyState = _raise(content, state, seat.id, beside, kind, 1)
			gone.pop_back()
			while not gone.is_empty() and Leadership.room(content, band) > 0:
				band.units.append(gone.pop_back())
			band.rest(content)
			bands.append(band)
	for from: Vector2i in places:
		var going: int = roundi(Classes.slaves_in(content, state, from) * joins / 100.0) if from.x == place.x else 0
		if from != place and going < FEW:
			few += _take(content, state, from, going, true)
		elif from != place:
			bands.append_array(_raise_bands(content, state, seat.id, from, [], kind, _take(content, state, from, going, true)))
	var home: Array[WorldPos] = []
	for site: SiteState in seized:
		home.append(site.pos)
	var here: int = _take(content, state, place, roundi(Classes.slaves_in(content, state, place) * joins / 100.0), true) + few
	bands.append_array(_raise_bands(content, state, seat.id, place, home, kind, here))
	var count: int = 0
	for band: ArmyState in bands:
		count += band.size()
		if band.pos.world == place.x and state.worlds[place.x].regions.region_at(band.pos.cell) == place.y:
			home.append(band.pos)
	if home.is_empty():
		home.append(WorldPos.at(place.x, state.worlds[place.x].regions.list[place.y].centre))
	_share_control(content, state, place, player, seat.id, home, share)
	rebellion.start = maxi(points_of(content, state, seat), 1)
	return [GameEvent.make(GameEvent.REBELLION_STARTED, {"player": player, "by": seat.id, "class": ClassesDef.SLAVES, "world": place.x,
		"region": place.y, "count": count, "bands": bands.size(), "sites": seized.size(), "camp": -1, "pos": home[0].to_dict()})]


## [param count] rebels as bands in region [param place]: on [param spots] and free land.
static func _raise_bands(content: ContentDB, state: GameState, seat: int, place: Vector2i, spots: Array[WorldPos], kind: RebellionsDef.Kind,
		count: int) -> Array[ArmyState]:
	var made: Array[ArmyState] = []
	if count <= 0:
		return made
	var bands: int = _bands_for(content, kind, count, leader_of(content, state.players[seat].rebellion))
	var found: Array[WorldPos] = _spread(content, state, place, spots, bands)
	var left: int = count
	for index: int in bands:
		var size: int = ceili(left / float(bands - index))
		left -= size
		made.append(_raise(content, state, seat, found[index % found.size()], kind, size))
	return made


## How many bands [param count] rebels make: as many as fit the number, but no more people in one than its leader can lead.
static func _bands_for(content: ContentDB, kind: RebellionsDef.Kind, count: int, leader: String) -> int:
	var bands: int = clampi(ceili(count / float(kind.band)), kind.bands.x, kind.bands.y)
	return maxi(clampi(bands, 1, maxi(floori(count / 3.0), 1)), ceili(count / float(content.get_unit(leader).leadership + 1)))


static func _begin(content: ContentDB, state: GameState, seat: PlayerState, player: int, class_id: String, place: Vector2i) -> RebellionState:
	var rebellion: RebellionState = RebellionState.new()
	rebellion.against = player
	rebellion.class_id = class_id
	rebellion.place = place
	rebellion.began = state.turn
	if class_id == ClassesDef.COMMONERS or class_id == ClassesDef.SLAVES:
		var race: String = Population.main_race(state.worlds[place.x].regions.list[place.y])
		rebellion.race = race if Governance.other_race(content, state.players[player], race) else ""
	seat.rebellion = rebellion
	return rebellion


static func _take_over(sites: Array[SiteState], seat: int) -> void:
	for site: SiteState in sites:
		site.owner = seat
		site.shut = false


## A free tile beside [param pos]; null when there is none.
static func _beside(content: ContentDB, state: GameState, pos: WorldPos) -> WorldPos:
	for direction: Vector2i in Pathfinder.STRAIGHT + Pathfinder.DIAGONAL:
		var next: WorldPos = WorldPos.at(pos.world, pos.cell + direction)
		if state.worlds[pos.world].in_bounds(next.cell) and _is_free(content, state, next):
			return next
	return null


## A seat for new rebels against [param player]: one whose rebellion is over, else a new one. It is neutral toward everyone
## but their old ruler.
static func _new_seat(content: ContentDB, state: GameState, player: int, place: Vector2i) -> PlayerState:
	var seat: PlayerState = null
	for old: PlayerState in state.players:
		if seat == null and old.eliminated and old.faction_id == content.rebellions.faction:
			seat = old
	if seat == null:
		seat = PlayerState.new()
		seat.id = state.players.size()
		state.players.append(seat)
	var faction: FactionDef = content.get_faction(content.rebellions.faction)
	seat.faction_id = faction.id
	seat.is_ai = true
	seat.npc = true
	seat.eliminated = false
	seat.resources = Economy.starting_stock(content, faction)
	seat.name = Lang.t("Rebels of %s") % content.regions.name_of(state.worlds[place.x].regions.list[place.y].words)
	for world: int in state.worlds.size():
		var map: RegionMap = RegionControl.on(state, world)
		if map != null:
			map.fit(state.players.size())
	for other: PlayerState in state.players:
		if other != seat:
			state.relation_acts.erase(Relations.key(seat.id, other.id))
			Relations.set_level(content, state, seat.id, other.id, Relations.IRREDEEMABLE if other.id == player else Relations.NEUTRAL)
	return seat


## Which sites of [param player] in region [param place] the rebels take at once, worth about [param share] percent of
## what the player holds there: any without troops or a garrison but the player's home; its main tile only when there is nothing else.
static func _seize(content: ContentDB, state: GameState, player: int, place: Vector2i, share: int) -> Array[SiteState]:
	var centre: Vector2i = state.worlds[place.x].regions.list[place.y].centre
	var open: Array[SiteState] = []
	var main: Array[SiteState] = []
	var all: float = 0.0
	for site: SiteState in RegionControl.sites_in(content, state, place.x, place.y):
		var def: SiteDef = content.get_site(site.def_id)
		if def == null:
			continue
		all += worth_of(content, def) if site.owner == player else 0.0
		if site.owner != player or not def.capturable or not def.garrison.is_empty() or site.building > 0 \
				or site.id == state.players[player].home_site or not state.armies_at(site.pos).is_empty():
			continue
		(main if site.pos.cell == centre else open).append(site)
	if open.is_empty():
		return main
	var taken: Array[SiteState] = []
	var worth: float = 0.0
	var most: int = ceili(open.size() * 0.6)
	while not open.is_empty() and taken.size() < most and worth < all * share / 100.0:
		var site: SiteState = open.pop_at(state.rng.range_int(0, open.size() - 1))
		worth += worth_of(content, content.get_site(site.def_id))
		taken.append(site)
	taken.sort_custom(func(a: SiteState, b: SiteState) -> bool:
		var of_a: float = worth_of(content, content.get_site(a.def_id))
		var of_b: float = worth_of(content, content.get_site(b.def_id))
		return of_a > of_b or (of_a == of_b and a.id < b.id))
	return taken


## What [param def] makes in a month, in the worth of gold.
static func worth_of(content: ContentDB, def: SiteDef) -> float:
	var worth: float = 0.0
	for resource_id: String in def.income if def.capturable else ({} as Dictionary[String, int]):
		worth += def.income[resource_id] * content.resource_value(resource_id)
	return worth


## [param spots] and, when [param bands] are more, free land of region [param place] for the others, each as far from all of
## them as can be.
static func _spread(content: ContentDB, state: GameState, place: Vector2i, spots: Array[WorldPos], bands: int) -> Array[WorldPos]:
	var found: Array[WorldPos] = spots.duplicate()
	var map: RegionMap = state.worlds[place.x].regions
	var free: Array[WorldPos] = []
	for tile: int in map.tiles_of(place.y) if bands > spots.size() or spots.is_empty() else PackedInt32Array():
		var pos: WorldPos = WorldPos.at(place.x, Vector2i(tile % map.width, floori(tile / float(map.width))))
		if _is_free(content, state, pos):
			free.append(pos)
	while found.size() < bands and not free.is_empty():
		var best: WorldPos = null
		var most: int = 0
		for pos: WorldPos in free:
			var near: int = 1000
			for other: WorldPos in found:
				near = mini(near, _gap(other.cell, pos.cell))
			if near > most:
				most = near
				best = pos
		if best == null:
			break
		found.append(best)
	if found.is_empty():
		found.append(WorldPos.at(place.x, map.list[place.y].centre))
	return found


## Whether [param pos] is dry land where nobody and nothing is.
static func _is_free(content: ContentDB, state: GameState, pos: WorldPos) -> bool:
	var world: WorldMap = state.worlds[pos.world]
	var terrain: TerrainDef = content.get_terrain(world.terrain_at(pos.cell))
	if terrain == null or not terrain.passable or state.site_at(pos) != null or not state.armies_at(pos).is_empty():
		return false
	return not (content.regions.divisions.has(world.def_id) and content.regions.divisions[world.def_id].water.has(world.terrain_at(pos.cell)))


## Where the rebels of region [param place] make their camp: free land near the sites they took, away from the ruler's troops
## and home; null when there is none.
static func _camp_spot(content: ContentDB, state: GameState, player: int, place: Vector2i, seized: Array[SiteState]) -> WorldPos:
	var map: RegionMap = state.worlds[place.x].regions
	var home: SiteState = state.get_site(state.players[player].home_site)
	var threats: Array[Vector2i] = []
	if home != null and home.pos.world == place.x:
		threats.append(home.pos.cell)
	for army: ArmyState in state.armies_of(player):
		if army.pos.world == place.x:
			threats.append(army.pos.cell)
	var best: Array[WorldPos] = []
	var best_score: int = -1000000
	for tile: int in map.tiles_of(place.y):
		var cell: Vector2i = Vector2i(tile % map.width, floori(tile / float(map.width)))
		var pos: WorldPos = WorldPos.at(place.x, cell)
		if cell == map.list[place.y].centre or not _is_free(content, state, pos):
			continue
		var score: int = 0
		for threat: Vector2i in threats:
			score = mini(score, mini(_gap(threat, cell), 4) - 4)
		var near: int = 99
		for site: SiteState in seized:
			near = mini(near, _gap(site.pos.cell, cell))
		score = score * 10 - (absi(near - 2) if not seized.is_empty() else 0)
		if score > best_score:
			best_score = score
			best.clear()
		if score == best_score:
			best.append(pos)
	return best[state.rng.range_int(0, best.size() - 1)] if not best.is_empty() else null


static func _gap(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))


## [param count] commoners, or [param slaves], leave region [param place], the free ones first, then those at work. Returns how
## many did.
static func _take(content: ContentDB, state: GameState, place: Vector2i, count: int, slaves: bool = false) -> int:
	var sources: Array[Dictionary] = [state.worlds[place.x].regions.list[place.y].free]
	for site: SiteState in RegionControl.sites_in(content, state, place.x, place.y):
		sources.append(site.workers)
	var taken: int = 0
	for source: Dictionary[String, int] in sources:
		for race: String in source.keys():
			if state.worlds[place.x].regions.list[place.y].enslaves(race) != slaves:
				continue
			var some: int = mini(source[race], count - taken)
			source[race] -= some
			taken += some
	return taken


## A band of [param size] rebels at [param pos]: a leader and the others.
static func _raise(content: ContentDB, state: GameState, seat: int, pos: WorldPos, kind: RebellionsDef.Kind, size: int) -> ArmyState:
	var army: ArmyState = Builders.raise(content, state, pos, seat, content.get_unit(leader_of(content, state.players[seat].rebellion)))
	for index: int in size - 1:
		army.units.append(UnitState.create(state.new_id(), content.get_unit(_fighter(content, state.players[seat].rebellion, kind, index))))
	army.rest(content)
	return army


## The rebels control about [param share] percent of the region at once: the land nearest to [param spots], also what nobody
## held there, and where that is not enough, a part of what [param player] has everywhere else. Slaves and soldiers,
## who rise right beside the player's troops, take nothing where those stand, nor the home.
static func _share_control(content: ContentDB, state: GameState, place: Vector2i, player: int, seat: int, spots: Array[WorldPos], share: int) -> void:
	var map: RegionMap = state.worlds[place.x].regions
	var kept: Dictionary[Vector2i, bool] = {}
	var amid: bool = state.players[seat].rebellion.class_id != ClassesDef.COMMONERS
	for army: ArmyState in state.armies_of(player, true):
		if amid and army.pos.world == place.x:
			kept[army.pos.cell] = true
	var home: SiteState = state.get_site(state.players[player].home_site)
	if amid and home != null and home.pos.world == place.x:
		kept[home.pos.cell] = true
	var tiles: Array[Vector2i] = []
	for tile: int in map.tiles_of(place.y):
		var cell: Vector2i = Vector2i(tile % map.width, floori(tile / float(map.width)))
		if kept.has(cell):
			continue
		var near: int = 1000000
		for spot: WorldPos in spots:
			near = mini(near, (spot.cell - cell).length_squared())
		tiles.append(Vector2i(near, tile))
	tiles.sort()
	var theirs: PackedByteArray = map.strength[seat].duplicate()
	var rulers: PackedByteArray = map.strength[player].duplicate()
	var near_land: int = 0
	var step: int = maxi(ceili(tiles.size() / 30.0), 1)
	var missing: int = share
	while missing > 0 and near_land < tiles.size() * share / 100.0:
		for index: int in range(near_land, mini(near_land + step, tiles.size())):
			var tile: int = tiles[index].y
			theirs[tile] = maxi(theirs[tile], maxi(rulers[tile], 50))
			rulers[tile] = 0
		near_land = mini(near_land + step, tiles.size())
		map.set_strength(seat, theirs.duplicate())
		map.set_strength(player, rulers.duplicate())
		missing = share - RegionControl.control_of(content, state, seat, place.x, place.y)
	var left: int = RegionControl.control_of(content, state, player, place.x, place.y)
	if missing <= 0 or left <= 0:
		return
	for index: int in range(near_land, tiles.size()):
		var tile: int = tiles[index].y
		var some: int = roundi(rulers[tile] * minf(missing / float(left), 1.0))
		theirs[tile] = mini(theirs[tile] + some, 100)
		rulers[tile] -= some
	map.set_strength(seat, theirs)
	map.set_strength(player, rulers)


# --- Each month ---

## How strong the rebels of [param seat] are, in points: their fighters, the sites they hold, their camp, and their control
## of the region.
static func points_of(content: ContentDB, state: GameState, seat: PlayerState) -> int:
	var rules: RebellionsDef = content.rebellions
	var points: int = fighters_of(state, seat.id)
	for site: SiteState in state.sites_of(seat.id):
		points += rules.camp_points if site.id == seat.rebellion.camp else rules.site_points
	var place: Vector2i = seat.rebellion.place
	return points + roundi(RegionControl.control_of(content, state, seat.id, place.x, place.y) * rules.control_points / 100.0)


static func fighters_of(state: GameState, seat: int) -> int:
	var count: int = 0
	for army: ArmyState in state.armies_of(seat, true):
		count += army.size()
	return count


## Whether the rebels of [param rebellion] are slaves: not when they won, for then they are free.
static func _enslaved(rebellion: RebellionState) -> bool:
	return rebellion.class_id == ClassesDef.SLAVES and not rebellion.free


## The people of their region who may join the rebels of [param rebellion].
static func _others(content: ContentDB, state: GameState, rebellion: RebellionState) -> int:
	if Mutiny.runs(rebellion):
		return Mutiny.loyal_in(content, state, rebellion.against, rebellion.place)
	if rebellion.class_id == ClassesDef.ELITES:
		return state.worlds[rebellion.place.x].regions.list[rebellion.place.y].elite_people()
	return Classes.slaves_in(content, state, rebellion.place) if _enslaved(rebellion) else Classes.commoners_in(content, state, rebellion.place)


## How many more commoners (or slaves, with slaves) join the rebels of [param seat] this month: more the more of the region they control and the
## unhappier the people are; none without a site or camp, or when they are as strong as they can get.
static func joining(content: ContentDB, state: GameState, seat: PlayerState) -> int:
	var rebellion: RebellionState = seat.rebellion
	var most: int = most_of(content, state, seat)
	var strength: int = percent_of(content, state, seat)
	if strength >= most or _gathering(content, state, seat).is_empty():
		return 0
	var place: Vector2i = rebellion.place
	var people: int = _others(content, state, rebellion)
	var moods: Dictionary[String, ClassMood] = state.worlds[place.x].regions.list[place.y].moods
	# Nobody asks slaves how they feel: they are as unhappy as can be.
	var happiness: int = 0 if _enslaved(rebellion) else moods[ClassesDef.COMMONERS].happiness if moods.has(ClassesDef.COMMONERS) else content.classes.start
	var control: int = RegionControl.control_of(content, state, seat.id, place.x, place.y)
	var angry: int = 100 - happiness
	if Mutiny.runs(rebellion):
		var felt: Dictionary[String, ClassMood] = state.players[rebellion.against].moods
		angry = Mutiny.temptation(felt[ClassesDef.SOLDIERS].happiness if felt.has(ClassesDef.SOLDIERS) else content.classes.start)
	var joined: int = ceili(people * content.rebellions.kinds[rebellion.class_id].grows * (50 + control) * angry / 1000000.0)
	return mini(joined, ceili((most - strength) * rebellion.start / 100.0))


## The strength of the rebels of [param seat] in percent of what they started with.
static func percent_of(content: ContentDB, state: GameState, seat: PlayerState) -> int:
	return floori(points_of(content, state, seat) * 100.0 / seat.rebellion.start)


## Where people can join the rebels of [param seat]: the sites they hold in the region, their camp first.
static func _gathering(content: ContentDB, state: GameState, seat: PlayerState) -> Array[SiteState]:
	var found: Array[SiteState] = []
	for site: SiteState in RegionControl.sites_in(content, state, seat.rebellion.place.x, seat.rebellion.place.y):
		if site.owner == seat.id:
			if site.id == seat.rebellion.camp:
				found.push_front(site)
			else:
				found.append(site)
	return found


static func _go_on(content: ContentDB, state: GameState, seat: PlayerState) -> Array[GameEvent]:
	var rules: RebellionsDef = content.rebellions
	var rebellion: RebellionState = seat.rebellion
	var place: Vector2i = rebellion.place
	if state.armies_of(seat.id, true).is_empty() and (state.sites_of(seat.id).is_empty() or rebellion.free or Mutiny.runs(rebellion)):
		return [_end(content, state, seat, BEATEN)]
	# Whoever fought for their garrison is outside now.
	rebellion.inside.clear()
	var news: Array[GameEvent] = _grow(content, state, seat)
	var age: int = age_of(state, seat)
	if not rebellion.free and (age == rules.unrest_from - 1 or age == rules.raids_from):
		news.append(GameEvent.make(GameEvent.REBELLION_LASTS, {"player": rebellion.against, "by": seat.id, "class": rebellion.class_id, "world": place.x,
			"region": place.y, "raids": age == rules.raids_from}))
	rebellion.strength = percent_of(content, state, seat)
	if rebellion.free:
		return news + (Usurpers.keep_peace(content, state, seat) if Usurpers.settled(seat) else ([] as Array[GameEvent]))
	if rebellion.strength <= rules.give_up:
		return news + ([_end(content, state, seat, BEATEN)] as Array[GameEvent])
	if Usurpers.runs(seat):
		return news + Usurpers.go_on(content, state, seat)
	if EliteRaids.runs(seat):
		# They want no land, so they cannot win it; they go on as long as there is somebody to rob.
		return news + (([_end(content, state, seat, LOST)] if EliteRaids.idle(content, state, seat) else []) as Array[GameEvent])
	var master: int = Population.commander_of(content, state, place.x, place.y)
	if state.players[rebellion.against].eliminated or (master >= 0 and master != seat.id and master != rebellion.against and not all_against(state, rebellion.against).has(state.players[master])):
		return news + ([_break_free(content, state, seat, LOST)] as Array[GameEvent])
	var theirs: bool = master == seat.id and RegionControl.control_of(content, state, seat.id, place.x, place.y) >= rules.win_control
	rebellion.holding = rebellion.holding + 1 if theirs else 0
	if rebellion.holding >= rules.win_months:
		return news + ([_break_free(content, state, seat, WON)] as Array[GameEvent])
	return news


## More people join: the bands at their camp and sites as far as the leaders can lead them, then a new band.
static func _grow(content: ContentDB, state: GameState, seat: PlayerState) -> Array[GameEvent]:
	if Mutiny.runs(seat.rebellion):
		return Mutiny.desert(content, state, seat, joining(content, state, seat), _gathering(content, state, seat))
	if EliteRaids.runs(seat):
		return EliteRaids.month_passed(content, state, seat)
	var kind: RebellionsDef.Kind = content.rebellions.kinds[seat.rebellion.class_id]
	var left: int = _take(content, state, seat.rebellion.place, joining(content, state, seat), _enslaved(seat.rebellion))
	if left <= 0:
		return []
	var sites: Array[SiteState] = _gathering(content, state, seat)
	for site: SiteState in sites:
		for army: ArmyState in state.armies_at(site.pos):
			if army.owner != seat.id or army.leaderless() or seat.rebellion.fleeing.has(army.id):
				continue
			var room: int = mini(Leadership.room(content, army), left)
			for _i: int in room:
				army.units.append(UnitState.create(state.new_id(), content.get_unit(_fighter(content, seat.rebellion, kind, army.size() - 1))))
			left -= maxi(room, 0)
	if left > 0 and state.armies_of(seat.id).size() < content.rebellions.most_bands:
		_raise(content, state, seat.id, sites[0].pos, kind, left)
	elif left > 0:
		_add_free(state, seat.rebellion.place, _people_of(content, seat.rebellion), left)
	return []


## Who leads the bands of [param rebellion], and what the [param index]th of the others fights as: strangers to their ruler as their race does.
static func leader_of(content: ContentDB, rebellion: RebellionState) -> String:
	var race: RaceDef = content.races[rebellion.race] if rebellion != null and content.races.has(rebellion.race) else null
	return race.rebel_leader if race != null and not race.rebel_leader.is_empty() else content.rebellions.leader


static func _fighter(content: ContentDB, rebellion: RebellionState, kind: RebellionsDef.Kind, index: int) -> String:
	var race: RaceDef = content.races[rebellion.race] if rebellion != null and content.races.has(rebellion.race) else null
	return RebellionsDef.pick(race.rebel_troops, index) if race != null and not race.rebel_troops.is_empty() else kind.troop_at(index)


## As what the rebels of [param rebellion] are counted among the people of their region.
static func _people_of(content: ContentDB, rebellion: RebellionState) -> String:
	if not rebellion.race.is_empty():
		return rebellion.race
	return Classes.SLAVE if _enslaved(rebellion) else content.regions.people_race


static func _add_free(state: GameState, place: Vector2i, race: String, count: int) -> void:
	var free: Dictionary[String, int] = state.worlds[place.x].regions.list[place.y].free
	free[race] = (free[race] if free.has(race) else 0) + count


# --- Beaten in battle ---

## What becomes of the survivors of [param army], beaten rebels whose army is about to be gone: they flee to the other rebels
## as a band of their own, or give up when there are none, or when they were already fleeing. Elites lose
## what they carry to player [param victor]. Returns the news.
static func scatter(content: ContentDB, state: GameState, army: ArmyState, victor: int = GameState.NOBODY) -> Array[GameEvent]:
	var seat: PlayerState = state.players[army.owner] if army.owner >= 0 else null
	if seat == null or seat.rebellion == null:
		return []
	var lost: Array[GameEvent] = EliteRaids.drop(content, state, seat, army.id, victor)
	if army.is_empty():
		return lost
	var told: Dictionary = {"player": seat.rebellion.against, "by": seat.id, "count": army.size(), "pos": army.pos.to_dict()}
	var way: WorldPos = _way_out(content, state, seat, army) if not seat.rebellion.fleeing.has(army.id) and _has_others(state, seat, army) else null
	seat.rebellion.fleeing.erase(army.id)
	if way == null:
		go_home(content, state, seat, army.units)
		return lost + ([GameEvent.make(GameEvent.REBELS_GAVE_UP, told)] as Array[GameEvent])
	var band: ArmyState = ArmyState.new()
	band.id = state.new_id()
	band.owner = seat.id
	band.pos = way
	band.units = army.units.duplicate()
	band.leader_id = army.leader_id if army.has_unit(army.leader_id) else 0
	Items.follow(army, band)
	state.armies[band.id] = band
	seat.rebellion.fleeing.append(band.id)
	return lost + ([GameEvent.make(GameEvent.REBELS_FLED, told)] as Array[GameEvent])


## Whether the rebels of [param seat] have anybody or anything left but [param army] and its tile.
static func _has_others(state: GameState, seat: PlayerState, army: ArmyState) -> bool:
	for other: ArmyState in state.armies_of(seat.id, true):
		if other.pos.world == army.pos.world and not other.pos.equals(army.pos) and not seat.rebellion.fleeing.has(other.id):
			return true
	for site: SiteState in state.sites_of(seat.id):
		if site.pos.world == army.pos.world and not site.pos.equals(army.pos):
			return true
	return false


## A free tile beside [param army] for those who flee, the one nearest to other rebels; null when there is none.
static func _way_out(content: ContentDB, state: GameState, seat: PlayerState, army: ArmyState) -> WorldPos:
	var goal: WorldPos = refuge(state, seat, army, true)
	if goal == null:
		return null
	var map: WorldMap = state.worlds[army.pos.world]
	var best: WorldPos = null
	for direction: Vector2i in Pathfinder.STRAIGHT + Pathfinder.DIAGONAL:
		var pos: WorldPos = WorldPos.at(army.pos.world, army.pos.cell + direction)
		if not map.in_bounds(pos.cell):
			continue
		var terrain: TerrainDef = content.get_terrain(map.terrain_at(pos.cell))
		if terrain == null or not terrain.passable or state.site_at(pos) != null or not state.armies_at(pos).is_empty():
			continue
		if best == null or (goal.cell - pos.cell).length_squared() < (goal.cell - best.cell).length_squared():
			best = pos
	return best


## The nearest band or site of the rebels of [param seat] that [param army] could join, only on another tile with
## [param elsewhere]; null for none.
static func refuge(state: GameState, seat: PlayerState, army: ArmyState, elsewhere: bool = false) -> WorldPos:
	var places: Array[WorldPos] = []
	for other: ArmyState in state.armies_of(seat.id):
		if other != army and not seat.rebellion.fleeing.has(other.id):
			places.append(other.pos)
	for site: SiteState in state.sites_of(seat.id):
		places.append(site.pos)
	var best: WorldPos = null
	for place: WorldPos in places:
		if place.world == army.pos.world and not (elsewhere and place.equals(army.pos)) \
				and (best == null or _gap(place.cell, army.pos.cell) < _gap(best.cell, army.pos.cell)):
			best = place
	return best


## [param units] of the rebels of [param seat] lay down their arms and live in their region again, slaves as slaves;
## mercenaries among rebelling soldiers go for good.
static func go_home(content: ContentDB, state: GameState, seat: PlayerState, units: Array[UnitState]) -> void:
	var place: Vector2i = seat.rebellion.place
	if _enslaved(seat.rebellion):
		_add_free(state, place, _people_of(content, seat.rebellion), units.size())
		return
	if EliteRaids.runs(seat):
		EliteRaids.go_home(content, state, seat, units)
		return
	if seat.rebellion.class_id == ClassesDef.LEADERS:
		Usurpers.go_home(content, state, seat, units)
		return
	if seat.rebellion.class_id == ClassesDef.SOLDIERS:
		units = units.filter(func(unit: UnitState) -> bool: return not content.get_unit(unit.def_id).tags.has(Mutiny.MERCENARY))
	Population.settle(content, state, WorldPos.at(place.x, state.worlds[place.x].regions.list[place.y].centre), units)


# --- The end ---

## The rebellion of [param seat] is over: those left go home, and what they hold goes back to their ruler.
static func _end(content: ContentDB, state: GameState, seat: PlayerState, outcome: String) -> GameEvent:
	var rebellion: RebellionState = seat.rebellion
	var place: Vector2i = rebellion.place
	var ruler: PlayerState = state.players[rebellion.against]
	var returned: int = 0
	var elites: bool = EliteRaids.runs(seat)
	var captives: int = 0
	var goods: Dictionary[String, int] = {}
	if elites:
		# The ruler gets back what they carry; bought off, they keep the goods.
		goods = EliteRaids.goods_of(seat) if outcome == BEATEN else goods
		Economy.add(ruler, goods)
		for haul: HaulState in rebellion.hauls.values():
			captives += EliteRaids.free_captives(content, state, haul)
	for army: ArmyState in state.armies_of(seat.id, true):
		returned += EliteRaids.elites_in(content, army.units) if elites else army.size()
		go_home(content, state, seat, army.units)
		state.remove_army(army.id)
	for site: SiteState in state.sites_of(seat.id):
		if site.def_id == content.rebellions.camp:
			state.remove_site(site.id)
		else:
			site.owner = ruler.id if not ruler.eliminated and not rebellion.free else GameState.NOBODY
	# Raiders may have driven them out of their camp.
	if state.sites.has(rebellion.camp) and state.sites[rebellion.camp].def_id == content.rebellions.camp:
		state.remove_site(rebellion.camp)
	if not rebellion.free:
		_hand_back(state, place, seat.id, ruler.id)
		_calm_down(state, rebellion)
		if outcome == BEATEN and all_against(state, ruler.id).size() <= 1:
			ruler.calm_until = state.turn + content.rebellions.calm
	var told: GameEvent = GameEvent.make(GameEvent.REBELLION_ENDED, {"player": rebellion.against, "by": seat.id, "class": rebellion.class_id,
		"world": place.x, "region": place.y, "outcome": LOST if rebellion.free else outcome, "returned": returned, "free": rebellion.free})
	if elites:
		told.data["people"] = captives
		told.data["taken"] = goods
	seat.rebellion = null
	seat.eliminated = true
	return told


## Those who feel like the rebels of [param rebellion] start anew: the commoners or elites of the region, or all the ruler's slaves or soldiers.
static func _calm_down(state: GameState, rebellion: RebellionState) -> void:
	var moods: Dictionary[String, ClassMood] = state.players[rebellion.against].moods if rebellion.class_id != ClassesDef.COMMONERS and rebellion.class_id != ClassesDef.ELITES \
		else state.worlds[rebellion.place.x].regions.list[rebellion.place.y].moods
	if moods.has(rebellion.class_id):
		moods[rebellion.class_id].rebellion = 0


## What control the rebels had is their ruler's again.
static func _hand_back(state: GameState, place: Vector2i, seat: int, ruler: int) -> void:
	var map: RegionMap = state.worlds[place.x].regions
	var theirs: PackedByteArray = map.strength[seat].duplicate()
	var rulers: PackedByteArray = map.strength[ruler].duplicate()
	for tile: int in map.tiles_of(place.y):
		rulers[tile] = mini(rulers[tile] + theirs[tile], 100)
	theirs.fill(0)
	map.set_strength(seat, theirs)
	map.set_strength(ruler, rulers)


## The rebels of [param seat] fight nobody's rule any more: the region is theirs, or somebody else's.
static func _break_free(content: ContentDB, state: GameState, seat: PlayerState, outcome: String) -> GameEvent:
	var rebellion: RebellionState = seat.rebellion
	if _enslaved(rebellion):
		_calm_down(state, rebellion)
		state.worlds[rebellion.place.x].regions.list[rebellion.place.y].bound.clear()
		_set_free(content, state, rebellion.place, 0)
	var soldiers: bool = rebellion.class_id == ClassesDef.SOLDIERS
	if soldiers:
		_calm_down(state, rebellion)
		rebellion.raided = state.turn
	rebellion.free = true
	# Soldiers make no peace.
	Relations.set_level(content, state, seat.id, rebellion.against, Relations.IRREDEEMABLE if soldiers else Relations.HOSTILE)
	state.relation_acts[Relations.key(seat.id, rebellion.against)] = state.turn
	if all_against(state, rebellion.against).is_empty():
		state.players[rebellion.against].calm_until = state.turn + content.rebellions.calm
	seat.name = (Lang.t("Free soldiers of %s") if soldiers else Lang.t("Free people of %s")) % content.regions.name_of(state.worlds[rebellion.place.x].regions.list[rebellion.place.y].words)
	return GameEvent.make(GameEvent.REBELLION_ENDED, {"player": rebellion.against, "by": seat.id, "class": rebellion.class_id,
		"world": rebellion.place.x, "region": rebellion.place.y, "outcome": outcome, "returned": 0, "free": false})


# --- Giving in ---

## What giving in to the rebels of [param seat] costs now: more the more people the region has and the stronger they are.
static func price_of(content: ContentDB, state: GameState, seat: PlayerState) -> Dictionary[String, int]:
	var price: Dictionary[String, int] = {}
	var kind: RebellionsDef.Kind = content.rebellions.kinds[seat.rebellion.class_id]
	if Usurpers.runs(seat) and not Usurpers.bare(state, seat):
		# They want the region itself.
		return price
	var people: int = _others(content, state, seat.rebellion) if not Usurpers.runs(seat) else 0
	if _enslaved(seat.rebellion):
		people = 0
		for place: Vector2i in Classes.regions_of(content, state, seat.rebellion.against):
			people += Classes.slaves_in(content, state, place)
	people += fighters_of(state, seat.id)
	for good: String in kind.price:
		price[good] = maxi(ceili(people * kind.price[good] * percent_of(content, state, seat) / 10000.0), 1)
	return price


## The slaves of region [param place] become commoners, and [param leaves] percent of them go to a region beside it, one with
## another master if there is any; without a region beside it they are gone. Returns how many were freed, and went away.
static func _set_free(content: ContentDB, state: GameState, place: Vector2i, leaves: int) -> Vector2i:
	var map: RegionMap = state.worlds[place.x].regions
	var region: RegionMap.Region = map.list[place.y]
	var race: String = content.regions.people_race
	var freed: int = 0
	var homes: Array[Dictionary] = [region.free]
	for site: SiteState in RegionControl.sites_in(content, state, place.x, place.y):
		homes.append(site.workers)
	for people: Dictionary[String, int] in homes:
		var some: int = people[Classes.SLAVE] if people.has(Classes.SLAVE) else 0
		if some > 0:
			people.erase(Classes.SLAVE)
			people[race] = (people[race] if people.has(race) else 0) + some
			freed += some
	var left: int = _take(content, state, place, roundi(freed * leaves / 100.0))
	var to: int = -1
	for beside: int in map.neighbours_of(place.y):
		if not map.list[beside].ocean and (to < 0 or (map.list[to].obeys == region.obeys and map.list[beside].obeys != region.obeys)):
			to = beside
	if to >= 0:
		Migration.settle(content, state, Vector2i(place.x, to), race, left, false, content.classes.loyalty_people)
	region.moved -= left
	return Vector2i(freed, left)


## What the people of region [param place] want promised: more homes ([constant ROOM]) when it is crowded, else a larger
## building or settlement ([constant BUILDING]); "" when nothing there can grow.
static func wish_of(content: ContentDB, state: GameState, place: Vector2i) -> String:
	if Housing.of(content, state, place).percent() > 100:
		return ROOM
	var people: int = Housing.people_in(content, state, place)
	for site: SiteState in RegionControl.sites_in(content, state, place.x, place.y):
		var def: SiteDef = content.get_site(site.def_id)
		if def != null and def.grows != null and people >= def.grows.people:
			return BUILDING
	return ""


## The rebels of [param seat] get what they want and go home. Check [GiveInCommand] first.
static func appease(content: ContentDB, state: GameState, seat: PlayerState) -> GameEvent:
	var rules: RebellionsDef = content.rebellions
	var place: Vector2i = seat.rebellion.place
	var ruler: PlayerState = state.players[seat.rebellion.against]
	Economy.pay(ruler, price_of(content, state, seat))
	var slaves: bool = _enslaved(seat.rebellion)
	var elites: bool = EliteRaids.runs(seat)
	var usurpers: bool = Usurpers.runs(seat)
	var leaves: int = rules.kinds[seat.rebellion.class_id].leaves
	var told: GameEvent = Usurpers.settle(content, state, seat) if usurpers else _end(content, state, seat, APPEASED)
	ruler.bold = _bold(state, ruler) + rules.bold
	ruler.bold_until = state.turn + rules.bold_months
	if slaves:
		var freed: Vector2i = Vector2i.ZERO
		var places: Array[Vector2i] = Classes.regions_of(content, state, ruler.id)
		if not places.has(place):
			places.append(place)
		for from: Vector2i in places:
			freed.x += Classes.slaves_in(content, state, from)
		Governance.free_all(content, state, ruler)
		for from: Vector2i in places:
			# Those of other races are counted already, and the others are counted anew as they are freed.
			freed.x -= Classes.slaves_in(content, state, from)
		for from: Vector2i in places:
			freed += _set_free(content, state, from, leaves)
		told.data["freed"] = freed.x
		told.data["left"] = freed.y
		return told
	if elites or usurpers:
		return told
	var wish: String = wish_of(content, state, place)
	var moods: Dictionary[String, ClassMood] = state.worlds[place.x].regions.list[place.y].moods
	if not wish.is_empty() and moods.has(ClassesDef.COMMONERS):
		moods[ClassesDef.COMMONERS].promised = state.turn + rules.promise_months
	return told


## Promises are kept when something in the region was enlarged or a settlement founded, and broken when their time is up:
## then the people are ready to rise up again.
static func _keep_promises(content: ContentDB, state: GameState, happened: Array[GameEvent], events: Array[GameEvent]) -> void:
	var better: Dictionary[Vector2i, bool] = {}
	for event: GameEvent in happened:
		if event.type != GameEvent.SITE_GREW and event.type != GameEvent.BUILDING_DONE:
			continue
		var site: SiteState = state.get_site(DictRead.get_int(event.data, "site"))
		var map: RegionMap = Population.on(state, site.pos.world) if site != null else null
		if map != null and (event.type == GameEvent.SITE_GREW or content.get_site(site.def_id).housing > 0):
			better[Vector2i(site.pos.world, map.region_at(site.pos.cell))] = true
	for world: int in state.worlds.size():
		var map: RegionMap = Population.on(state, world)
		for index: int in map.list.size() if map != null else 0:
			var region: RegionMap.Region = map.list[index]
			var mood: ClassMood = region.moods[ClassesDef.COMMONERS] if region.moods.has(ClassesDef.COMMONERS) else null
			if mood == null or mood.promised == 0:
				continue
			var kept: bool = better.has(Vector2i(world, index))
			if not kept and state.turn < mood.promised:
				continue
			mood.promised = 0
			if not kept:
				mood.rebellion = Classes.FULL_REBELLION
			events.append(GameEvent.make(GameEvent.PROMISE_KEPT if kept else GameEvent.PROMISE_BROKEN, {"player": region.obeys, "world": world, "region": index}))
