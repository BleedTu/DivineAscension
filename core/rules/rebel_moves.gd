class_name RebelMoves
extends RefCounted
## What rebels ([Rebellions]) do each month, once, like the patrols of the NPC factions:
##
## - those who fled, and those without a leader, walk slowly to the nearest other band or site of theirs and join it; when
##   nobody is left to join, they give up;
## - the others want all of their region and nothing beyond it. Together they attack what they are strong enough for: the
##   sites and armies of whoever they are at war with, and animals, monsters and bandits who roam there. Players they are
##   at peace with they leave alone, until attacked;
## - one band always stays at their camp. A band near a stronger enemy goes back to the camp; one with nothing to attack
##   guards a site of theirs without a guard, or marches on the next one they want;
## - they know the sites of their region, but of the armies there only those they see ([Eyes]); how strong a site is that nobody of theirs
##   sees they only guess ([method Director.guess]), and they attack nothing they have not seen;
## - soldiers ([Mutiny]) plunder what they come past outside the region, and raid from it once they have won;
## - elites hold nothing: they hide and raid ([EliteRaids]);
## - leaders ([Usurpers]) march on their old ruler's home once they are strong enough; given a region of their own, they take land nobody
##   holds beside it;
## - all other rebels raid the regions beside theirs once they have fought for long ([method Rebellions.lasts]).

## Points a month those who flee walk with, at most.
const FLIGHT: int = 2
## How near (tiles) a stronger enemy makes a band draw back.
const NEAR: int = 3

## Something in the region they want.
class Prey:
	var pos: WorldPos = null
	## The power that defends it (a guess unless it is [member seen]), and how much they want it.
	var power: float = 0.0
	var seen: bool = true
	var worth: float = 0.0


static func month_passed(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for id: int in state.players.size():
		var seat: PlayerState = state.players[id]
		if seat.rebellion == null or seat.eliminated:
			continue
		_flee_on(content, state, seat, events)
		if EliteRaids.runs(seat):
			EliteRaids.march(content, state, seat, events)
		else:
			_march(content, state, seat, events)
	return events


# --- Those who fled ---

static func _flee_on(content: ContentDB, state: GameState, seat: PlayerState, events: Array[GameEvent]) -> void:
	for army: ArmyState in state.armies_of(seat.id, true):
		var fleeing: bool = seat.rebellion.fleeing.has(army.id)
		if not (fleeing or army.leaderless()) or army.attack_target != null or _join(content, state, seat, army):
			continue
		var goal: WorldPos = Rebellions.refuge(state, seat, army)
		if goal != null and goal.equals(army.pos):
			# At a site of theirs: a leader takes it over, the others wait there for one.
			if not army.leaderless():
				seat.rebellion.fleeing.erase(army.id)
			continue
		var walked: Array[GameEvent] = []
		if goal != null:
			army.ap = mini(army.ap, FLIGHT)
			var reach: Pathfinder.Reach = MovementRules.reach_of(content, state, army)
			walked = NpcFactions.approach(content, state, seat, army, reach, _sorted(reach.costs), goal)
			if walked.is_empty() and army.ap <= 0:
				continue
		if walked.is_empty():
			events.append(GameEvent.make(GameEvent.REBELS_GAVE_UP, {"player": seat.rebellion.against, "by": seat.id, "count": army.size(), "pos": army.pos.to_dict()}))
			events.append_array(EliteRaids.drop(content, state, seat, army.id, seat.rebellion.against))
			Rebellions.go_home(content, state, seat, army.units)
			seat.rebellion.fleeing.erase(army.id)
			state.remove_army(army.id)
			continue
		events.append_array(walked)
		_join(content, state, seat, army)


## [param army] joins a band on its tile as far as its leader can lead them. True when all of it did: it is gone.
static func _join(content: ContentDB, state: GameState, seat: PlayerState, army: ArmyState) -> bool:
	for other: ArmyState in state.armies_at(army.pos):
		if other == army or other.owner != seat.id or other.leaderless() or seat.rebellion.fleeing.has(other.id):
			continue
		var room: int = Leadership.room(content, other)
		var staying: Array[UnitState] = []
		for unit: UnitState in army.units:
			var points: int = Leadership.points_of(content.get_unit(unit.def_id))
			if points > room:
				staying.append(unit)
				continue
			room -= points
			other.units.append(unit)
		army.units = staying
		Items.follow(army, other)
		if staying.is_empty():
			Items.loot(content, army, other)
			EliteRaids.hand_over(seat, army.id, other.id)
			seat.rebellion.fleeing.erase(army.id)
			state.remove_army(army.id)
			return true
		if not army.has_unit(army.leader_id):
			army.leader_id = 0
	return false


# --- The bands ---

static func _march(content: ContentDB, state: GameState, seat: PlayerState, events: Array[GameEvent]) -> void:
	var camp: SiteState = state.get_site(seat.rebellion.camp)
	var keeper: int = -1
	var bands: Array[ArmyState] = []
	var reaches: Dictionary[int, Pathfinder.Reach] = {}
	for army: ArmyState in state.armies_of(seat.id):
		if seat.rebellion.fleeing.has(army.id) or army.attack_target != null or army.ap <= 0:
			continue
		if keeper < 0 and camp != null and camp.owner == seat.id and army.pos.equals(camp.pos):
			keeper = army.id
			continue
		bands.append(army)
		reaches[army.id] = MovementRules.reach_of(content, state, army)
	if keeper >= 0 and (Usurpers.runs(seat) or (Usurpers.settled(seat) and bands.is_empty())):
		# When they march, nobody stays behind; and one band alone cannot only sit at the camp.
		bands.push_front(state.get_army(keeper))
		reaches[keeper] = MovementRules.reach_of(content, state, bands[0])
	if bands.is_empty():
		return
	var preys: Array[Prey] = _preys(content, state, seat, Eyes.of_player(content, state, seat))
	var busy: Dictionary[int, bool] = {}
	var soldiers: bool = seat.rebellion.class_id == ClassesDef.SOLDIERS
	var robbed: Dictionary[int, bool] = {}
	if Usurpers.runs(seat):
		events.append_array(Usurpers.march(content, state, seat, bands, reaches, busy))
		if keeper >= 0:
			busy[keeper] = true
	if ((soldiers and seat.rebellion.free) or Rebellions.lasts(content, state, seat)) and (keeper >= 0 or bands.size() > 1):
		events.append_array(Mutiny.raid(content, state, seat, bands, reaches, busy, robbed))
	for prey: Prey in preys:
		_strike(content, state, seat, prey, bands, reaches, busy, events)
	for army: ArmyState in bands:
		if busy.has(army.id):
			continue
		var goal: WorldPos = _goal(content, state, seat, army, camp, preys)
		if goal != null and not goal.equals(army.pos):
			# From a stronger enemy they go as fast as they can.
			var tiles: int = Director.ALL if outmatched(content, state, seat, army) else Director.tiles_of(content, state, MindsDef.GOAL)
			events.append_array(NpcFactions.approach(content, state, seat, army, reaches[army.id], _sorted(reaches[army.id].costs), goal, tiles))
		if soldiers and not seat.rebellion.free:
			events.append_array(Mutiny.plunder(content, state, seat, army, robbed))


## What there is to take or beat in the region, the best first; for leaders with a region of their own also land beside it nobody holds.
static func _preys(content: ContentDB, state: GameState, seat: PlayerState, eyes: Eyes) -> Array[Prey]:
	var place: Vector2i = seat.rebellion.place
	var map: RegionMap = state.worlds[place.x].regions
	var found: Array[Prey] = []
	for site: SiteState in RegionControl.sites_in(content, state, place.x, place.y):
		var def: SiteDef = content.get_site(site.def_id)
		if def == null or not def.capturable or site.owner < 0 or not Relations.at_war(content, state, seat.id, site.owner):
			continue
		var prey: Prey = Prey.new()
		prey.pos = site.pos
		prey.power = (NpcFactions.power_of(content, ConquestRules.hostile_armies_at(content, state, site.pos, seat.id)) \
			+ ConquestRules.garrison_power(content, state, site, seat.id)) * ConquestRules.wall_factor(content, site)
		_look_at(content, state, prey, eyes, site)
		prey.worth = 5.0 + Rebellions.worth_of(content, def) + (20.0 if site.pos.cell == map.list[place.y].centre else 0.0)
		found.append(prey)
	for region: int in map.neighbours_of(place.y) if Usurpers.settled(seat) else PackedInt32Array():
		for site: SiteState in RegionControl.sites_in(content, state, place.x, region):
			var def: SiteDef = content.get_site(site.def_id)
			if def == null or not def.capturable or site.owner >= 0:
				continue
			var prey: Prey = Prey.new()
			prey.pos = site.pos
			prey.power = NpcFactions.power_of(content, ConquestRules.hostile_armies_at(content, state, site.pos, seat.id))
			_look_at(content, state, prey, eyes, site)
			prey.worth = 1.0 + Rebellions.worth_of(content, def) / 10.0
			found.append(prey)
	for army: ArmyState in state.armies_on(place.x):
		if army.owner == seat.id or map.region_at(army.pos.cell) != place.y or state.site_at(army.pos) != null \
				or (army.band == null if army.owner < 0 else not Relations.at_war(content, state, seat.id, army.owner)) \
				or not eyes.sees_army(content, state, army) or found.any(func(other: Prey) -> bool: return other.pos.equals(army.pos)):
			continue
		var prey: Prey = Prey.new()
		prey.pos = army.pos
		prey.power = NpcFactions.power_of(content, ConquestRules.hostile_armies_at(content, state, army.pos, seat.id))
		prey.worth = 8.0 if army.owner >= 0 else 3.0
		found.append(prey)
	found.sort_custom(func(a: Prey, b: Prey) -> bool:
		return a.worth > b.worth or (a.worth == b.worth and Pathfinder.node(a.pos) < Pathfinder.node(b.pos)))
	return found


## Whether [param eyes] see [param prey], the site [param site]; if not, its power is only a guess.
static func _look_at(content: ContentDB, state: GameState, prey: Prey, eyes: Eyes, site: SiteState) -> void:
	prey.seen = eyes.sees(prey.pos)
	if not prey.seen:
		prey.power = Director.guess(content, state, prey.power, [site.id])


## Sends as many of the free [param bands] against [param prey] as it takes, when they get there this month and are enough.
static func _strike(content: ContentDB, state: GameState, seat: PlayerState, prey: Prey, bands: Array[ArmyState],
		reaches: Dictionary[int, Pathfinder.Reach], busy: Dictionary[int, bool], events: Array[GameEvent]) -> void:
	if not prey.seen:
		return
	var node: Vector3i = Pathfinder.node(prey.pos)
	var sent: Array[ArmyState] = []
	var power: float = 0.0
	for army: ArmyState in bands:
		var reach: Pathfinder.Reach = reaches[army.id]
		if busy.has(army.id) or not (reach.can_attack(node) or reach.can_reach(node)):
			continue
		sent.append(army)
		power += NpcFactions.power_of(content, [army])
		if power >= prey.power * content.rebellions.odds:
			break
	if sent.is_empty() or power < prey.power * content.rebellions.odds:
		return
	for army: ArmyState in sent:
		busy[army.id] = true
		events.append_array(MoveCommand.create(seat.id, army.id, prey.pos).apply(content, state))


## Where [param army] goes when there is nothing to attack: back to the camp from a stronger enemy, to a site nobody guards,
## or toward what it can take; null to stay.
static func _goal(content: ContentDB, state: GameState, seat: PlayerState, army: ArmyState, camp: SiteState, preys: Array[Prey]) -> WorldPos:
	var own: float = NpcFactions.power_of(content, [army])
	if outmatched(content, state, seat, army):
		return camp.pos if camp != null and camp.owner == seat.id else Rebellions.refuge(state, seat, army)
	var next: WorldPos = null
	for prey: Prey in preys:
		if own >= prey.power * content.rebellions.odds and (next == null or _away(prey.pos, army) < _away(next, army)):
			next = prey.pos
	if next != null and Usurpers.settled(seat):
		return next
	var here: SiteState = state.site_at(army.pos)
	var alone: bool = true
	for other: ArmyState in state.armies_at(army.pos):
		alone = alone and other == army
	if here == null or here.owner != seat.id or not alone:
		var empty: WorldPos = null
		for site: SiteState in state.sites_of(seat.id):
			if site.pos.world == army.pos.world and state.armies_at(site.pos).is_empty() \
					and (empty == null or _away(site.pos, army) < _away(empty, army)):
				empty = site.pos
		if empty != null:
			return empty
	if next == null and Vector2i(army.pos.world, state.worlds[army.pos.world].regions.region_at(army.pos.cell)) != seat.rebellion.place:
		# Back to the others.
		return camp.pos if camp != null and camp.owner == seat.id else Rebellions.refuge(state, seat, army, true)
	return next


## Whether enemies near [param army] are together stronger than it.
static func outmatched(content: ContentDB, state: GameState, seat: PlayerState, army: ArmyState) -> bool:
	var against: float = 0.0
	for foe: ArmyState in state.armies_within(army.pos.world, Rect2i(army.pos.cell - Vector2i.ONE * NEAR, Vector2i.ONE * (NEAR * 2 + 1))):
		if foe.owner >= 0 and Relations.at_war(content, state, seat.id, foe.owner) and not Veil.hides(content, state, foe):
			against += NpcFactions.power_of(content, [foe])
	return against > NpcFactions.power_of(content, [army])


static func _away(pos: WorldPos, army: ArmyState) -> int:
	return (pos.cell - army.pos.cell).length_squared()


static func _sorted(costs: Dictionary[Vector3i, int]) -> Array[Vector3i]:
	var nodes: Array[Vector3i] = costs.keys()
	nodes.sort()
	return nodes
