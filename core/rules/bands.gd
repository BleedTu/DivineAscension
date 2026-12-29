class_name Bands
extends RefCounted
## Independents that move over the map ([BandDef], data/bands.json), once a month like the NPC factions' patrols, while
## [member GameState.roaming] is on.
##
## Camps ([member SiteDef.band]) that nobody holds and that have enough at home send some out:
## - raiders look for a site worth it ([member BandDef.seeks]) among those players and NPC factions hold, attack when they are strong
##   enough, carry off what they can, kill people, and walk home. They go for what they see ([Eyes]) or remember; when they know of
##   nothing, the [Director] whispers to them roughly where there is something, and they look around there. How strong its defenders are they
##   know only when they see it, and turn back from what is too strong;
## - ants attack whoever comes near a nest ([member BandDef.ground]), sites and armies, and drive them out;
## - ants also walk between their nests in small patrols, and now and then a queen leaves with a large guard to dig a
##   new nest a few tiles away. Without her the rest go home.
## A camp has one raiding band out at a time, some sites more of different sizes ([member SiteDef.parties]). One whose camp is gone joins the nearest other of its kind, or goes on
## without one. Coming home to a camp a player left empty, it takes the camp back.
##
## How far they walk in a month depends on what they know ([method Director.tiles_of]). From an army much stronger than theirs they run
## ([method _flee]).
##
## Some live beneath the sea and raid the land above it ([member BandDef.climbs]): they walk below to the coast nearest to their goal, climb
## out of the water there, which takes a whole month, and after the raid go down again as soon as they reach the sea. The food they carry
## home makes their camp grow ([Broods]).
##
## Wild animals appear on forest land from time to time, one kind to a group, and wander about. They attack nobody, but for those that hunt
## ([member BandDef.hunts]), like the sea serpents: they go for armies they smell on the land they live on, the tastiest first, when they
## are strong enough. After too many months without a meal they leave that land, hunt anywhere and dare more, until they have eaten.
##
## Independents never fight each other, and leave the sites of the wild alone.

## Months without getting nearer to its goal (or finding one) before a band thinks again.
const PATIENCE: int = 4
## Months a band without a camp keeps quiet after a raid.
const QUIET_MONTHS: int = 3
## Tiles looked at for a place where animals appear.
const TRIES: int = 40
## How far aside a detour leads, in tiles.
const DETOUR: int = 4
## How much more they want what belongs to who took their camp.
const GRUDGE: int = 3
## How far from its goal a band looks for a place to climb out of the sea, or from itself for one to go down, in tiles.
const DOOR_TILES: int = 24
## How far such a band looks for its way, in action points: around the rocks of the sea floor it can be long.
const FAR_SWIM: int = 130
## How many months of walking hunters look ahead for their way.
const WALK_MONTHS: int = 4
## How near those must come whom a band fears ([member BandDef.fears]), in tiles.
const DREAD_TILES: int = 3


## One band's move this month, decided before anybody moves.
class Move:
	var army: ArmyState = null
	## The tiles it walks over, the last one where it stops; empty when it stays.
	var path: Array[Vector2i] = []
	var cost: int = 0
	## Where it goes instead of walking, on the world above or below; null for none.
	var through: WorldPos = null
	## The tile it attacks from there when the next month ends; null for none.
	var target: WorldPos = null

## Some of a camp leaving.
class Order:
	var site: SiteState = null
	var guard: ArmyState = null
	var count: int = 0
	var errand: String = ""
	var goal: WorldPos = null
	## Which of the camp's raiding parties it is.
	var party: int = 0


## How well each place is defended ([method _defence]) while everybody decides: nobody moves meanwhile, and several bands
## look at the same places. Not used otherwise.
static var _defences: Dictionary[Vector3i, float] = {}
static var _deciding: bool = false
## The camps of each kind of band on each world, found meanwhile ([method _camps]).
static var _camps_now: Dictionary[String, Array] = {}
## What the bands are after while they decide, for the [Director]; null when it has not been worked out.
static var _aims_now: Director.Plan = null


static func month_passed(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	if not state.roaming:
		return events
	_animals_appear(content, state)
	# What each camp has out: errands by camp id.
	var out: Dictionary[int, PackedStringArray] = {}
	# Which of each camp's raiding parties are under way.
	var away: Dictionary[int, PackedInt32Array] = {}
	for army: ArmyState in state.roaming_armies():
		if army.band.home >= 0:
			if not out.has(army.band.home):
				out[army.band.home] = PackedStringArray()
			out[army.band.home].append(army.band.errand)
			if army.band.errand == BandState.RAID or army.band.errand == BandState.HOME:
				if not away.has(army.band.home):
					away[army.band.home] = PackedInt32Array()
				away[army.band.home].append(army.band.party)
	# Everybody decides before anybody leaves or moves: the state's lists of who stands where are made only once.
	_defences.clear()
	_camps_now.clear()
	_deciding = true
	_aims_now = Director.plan_of(state)
	var orders: Array[Order] = []
	for site: SiteState in state.sites_of_kinds(_sending_kinds(content)):
		var guard: ArmyState = _last_guard(state, site.pos) if site.owner < 0 else null
		if guard == null:
			continue
		var order: Order = _order_of(content, state, site, content.bands[content.get_site(site.def_id).band], guard,
			out[site.id] if out.has(site.id) else PackedStringArray(), away[site.id] if away.has(site.id) else PackedInt32Array())
		if order != null:
			orders.append(order)
	for order: Order in orders:
		_leave(content, state, order)
	var moves: Array[Move] = []
	var taken: Dictionary[Vector3i, bool] = {}
	for army: ArmyState in state.roaming_armies():
		if army.attack_target == null and army.ap > 0 and content.bands.has(army.band.def_id) and not Swarm.leads(content, army):
			var move: Move = _decide(content, state, army, content.bands[army.band.def_id], taken)
			if move != null:
				moves.append(move)
				if not move.path.is_empty():
					var stop: Vector2i = move.path[move.path.size() - 1]
					taken[Vector3i(stop.x, stop.y, army.pos.world)] = true
	_deciding = false
	_aims_now = null
	for move: Move in moves:
		events.append_array(_carry_out(state, move))
	# Those who join a guard are taken away together: each change of the armies makes the state list them all anew.
	var joined: Array[int] = []
	for move: Move in moves:
		if move.target == null and move.army.band != null and move.army.band.goal != null and move.army.band.goal.equals(move.army.pos):
			events.append_array(_arrive(content, state, move.army, joined))
	for army_id: int in joined:
		state.remove_army(army_id)
	return events


## The kinds of camps from which anybody ever leaves.
static func _sending_kinds(content: ContentDB) -> PackedStringArray:
	var kinds: PackedStringArray = PackedStringArray()
	for def: SiteDef in content.sites.values():
		if def.is_camp() and content.bands.has(def.band) and _sends_any(def, content.bands[def.band]):
			kinds.append(def.id)
	return kinds


static func _sends_any(kind: SiteDef, def: BandDef) -> bool:
	return not kind.parties.is_empty() or def.sends != null or def.queen != null or def.patrols != null


## The guards on [param pos], the youngest group of them; null for none.
static func _last_guard(state: GameState, pos: WorldPos) -> ArmyState:
	var found: ArmyState = null
	for army: ArmyState in state.armies_at(pos):
		if army.owner == GameState.NEUTRAL and army.band == null:
			found = army
	return found


## The name of the independents in [param army]: its kind of band's, or "" for guards and players' armies.
static func name_of(content: ContentDB, army: ArmyState) -> String:
	return content.bands[army.band.def_id].name if army.band != null and content.bands.has(army.band.def_id) else ""


## Whether [param army] are wild animals.
static func is_animals(content: ContentDB, army: ArmyState) -> bool:
	return army.band != null and content.bands.has(army.band.def_id) and content.bands[army.band.def_id].animals != null


## The guards of the camp at [param site]: independents there who are not on their way anywhere; null when none are.
static func guard_of(state: GameState, site: SiteState) -> ArmyState:
	for army: ArmyState in state.armies_at(site.pos):
		if army.owner == GameState.NEUTRAL and army.band == null:
			return army
	return null


# --- Leaving the camp ---

## Who leaves the camp at [param site] this month, or null for nobody. [param out]: the errands of those already away; [param away]: which of
## its raiding parties are.
static func _order_of(content: ContentDB, state: GameState, site: SiteState, def: BandDef, guard: ArmyState,
		out: PackedStringArray, away: PackedInt32Array) -> Order:
	var kind: SiteDef = content.get_site(site.def_id)
	if not _sends_any(kind, def):
		return null
	var home: int = _ready_count(guard, def)
	var shore: WorldPos = _ashore(state, def, site.pos)
	var order: Order = Order.new()
	order.site = site
	order.guard = guard
	for index: int in kind.parties.size():
		var party: SiteDef.Party = kind.parties[index]
		if away.has(index) or home < kind.keeps + party.size.x or not _chance(state, Director.chance_of(content, state, site.pos, def.hears, party.chance)):
			continue
		order.errand = BandState.RAID
		order.party = index
		order.count = mini(state.rng.range_int(party.size.x, party.size.y), home - kind.keeps)
		return order
	if kind.parties.is_empty() and def.sends != null and home >= def.sends.from and state.turn >= def.sends.after and Hive.raids(content, site) and not out.has(BandState.RAID) and not out.has(BandState.HOME) \
			and not out.has(BandState.PROWL) and (def.ground > 0 or not def.seeks.is_empty() or def.hunts != null):
		if def.ground > 0:
			order.goal = _intruder(content, state, site.pos, def, NpcFactions.power_of(content, [guard]) * def.sends.percent / 100.0)
		if (order.goal != null or def.ground == 0) and _chance(state, Director.chance_of(content, state, shore, def.hears, def.sends.chance) if def.ground == 0 else def.sends.chance):
			order.errand = BandState.RAID if def.hunts == null else BandState.PROWL
			order.count = floori(home * def.sends.percent / 100.0)
			return order
	if def.queen != null and home >= def.queen.from and not out.has(BandState.QUEEN) and _chance(state, def.queen.chance) \
			and _camps(content, state, site.pos.world, def.id).size() < _most(content, state, site.pos.world, def.queen.most):
		order.goal = _new_place(state, site.pos, def.queen)
		if order.goal != null:
			order.errand = BandState.QUEEN
			order.count = floori(home * def.queen.percent / 100.0)
			return order
	if def.patrols != null and home >= def.patrols.from and out.is_empty() and _chance(state, def.patrols.chance):
		var others: Array[SiteState] = []
		for other: SiteState in _camps(content, state, site.pos.world, def.id):
			if other != site and other.owner < 0 and _gap(other.pos, site.pos) <= def.patrols.reach:
				others.append(other)
		if not others.is_empty():
			order.errand = BandState.PATROL
			order.count = def.patrols.size
			order.goal = others[state.rng.range_int(0, others.size() - 1)].pos
			return order
	return null


## Those of the camp's [param guard] that may leave it ([member BandDef.stays]).
static func _ready(guard: ArmyState, def: BandDef) -> Array[UnitState]:
	return guard.units.filter(func(unit: UnitState) -> bool: return not def.stays.has(unit.def_id)) if not def.stays.is_empty() else guard.units.duplicate()


## How many of [method _ready] there are.
static func _ready_count(guard: ArmyState, def: BandDef) -> int:
	var count: int = guard.size()
	for unit_id: String in def.stays:
		count -= guard.count_of(unit_id)
	return count


## The camp [param site] sends raiders out now, whatever the odds and however early it is; nothing when hardly anybody is at home (for the debug
## panel and tests).
static func send_raid(content: ContentDB, state: GameState, site: SiteState) -> void:
	var guard: ArmyState = guard_of(state, site)
	var def: BandDef = content.bands[content.get_site(site.def_id).band]
	if guard == null or def.sends == null or _ready_count(guard, def) < 2:
		return
	var order: Order = Order.new()
	order.site = site
	order.guard = guard
	order.errand = BandState.RAID
	order.count = maxi(floori(_ready_count(guard, def) * def.sends.percent / 100.0), 1)
	_leave(content, state, order)


## A new band of [member Order.count] of the guard's units (at least one, and never all of them).
static func _leave(content: ContentDB, state: GameState, order: Order) -> void:
	var def: BandDef = content.bands[content.get_site(order.site.def_id).band]
	var army: ArmyState = ArmyState.new()
	army.id = state.new_id()
	army.owner = GameState.NEUTRAL
	army.pos = order.site.pos.duplicate_pos()
	army.band = BandState.create(def.id, order.site.id, order.errand)
	army.band.goal = order.goal.duplicate_pos() if order.goal != null else null
	army.band.known = order.site.remembers.duplicate()
	army.band.party = order.party
	army.band.hunger = 1 if order.errand == BandState.PROWL else 0
	if order.errand == BandState.QUEEN:
		army.units.append(UnitState.create(state.new_id(), content.get_unit(def.queen.unit)))
	var leaving: Array[UnitState] = _ready(order.guard, def)
	for _i: int in clampi(order.count, 1, order.guard.size() - 1):
		if def.stays.is_empty():
			army.units.append(order.guard.units.pop_back())
		elif not leaving.is_empty():
			# A camp of many kinds sends some of each.
			var unit: UnitState = leaving.pop_at(state.rng.range_int(0, leaving.size() - 1))
			order.guard.units.erase(unit)
			army.units.append(unit)
	army.rest(content)
	state.armies[army.id] = army


# --- Walking ---

## What [param army] does this month; null for nothing. [param taken]: tiles others stop on this month.
static func _decide(content: ContentDB, state: GameState, army: ArmyState, def: BandDef, taken: Dictionary[Vector3i, bool]) -> Move:
	var band: BandState = army.band
	if band.errand == BandState.WANDER and def.hunts != null:
		return _hunt(content, state, army, def, taken)
	if band.errand == BandState.WANDER:
		return _stray(content, state, army, def, taken, Director.little(content, state)) if _chance(state, def.stray) else null
	var eyes: Eyes = Eyes.of_army(content, state, army, def.sight)
	if band.errand == BandState.LURED:
		# Their way is another one ([method Madness.wander]).
		return null
	var dread: ArmyState = _dreaded(content, state, army, def) if band.errand != BandState.HOME else null
	if dread != null:
		if band.errand == BandState.PROWL:
			_turn_home(state, army)
		return _flee(content, state, army, dread, taken)
	if band.errand == BandState.PROWL:
		if band.hunger > 0 and band.idle < def.hunts.months:
			band.idle += 1
			return _hunt(content, state, army, def, taken)
		_turn_home(state, army)
	var danger: ArmyState = _danger(content, state, army, eyes) if def.flees else null
	if danger != null:
		return _flee(content, state, army, danger, taken)
	match band.errand:
		BandState.QUEEN:
			if not _has_queen(army, def):
				_turn_home(state, army)
			elif band.goal == null or not _free_place(state, band.goal, def.queen):
				band.goal = _new_place(state, army.pos, def.queen)
				if band.goal == null:
					_turn_home(state, army)
		BandState.PATROL:
			var other: SiteState = state.site_at(band.goal) if band.goal != null else null
			if other == null or other.owner >= 0 or not _is_camp_of(content, other, def.id):
				_turn_home(state, army)
	if band.errand == BandState.HOME and not _find_home(content, state, army, def):
		_go_on(band, def)
		return _stroll(content, state, army, def, taken)
	if band.errand == BandState.RAID:
		if band.idle < 0:
			band.idle += 1
			return _stroll(content, state, army, def, taken)
		var prize: WorldPos = _merchants_near(content, state, army, def, eyes) if def.robs > 0 else null
		if prize != null:
			if band.goal == null or not band.goal.equals(prize):
				band.goal = prize
				band.lose_way()
			band.forget_whisper()
			return _go(content, state, army, def, eyes, taken)
		_think(content, state, army, def, eyes)
		if band.aim() == null:
			band.idle += 1
			if band.idle >= PATIENCE or def.ground > 0:
				_turn_home(state, army)
			return _stroll(content, state, army, def, taken)
		if band.goal == null and band.looked > 0:
			# Here it should be: they look around.
			return _stray(content, state, army, def, taken, Director.little(content, state))
	return _go(content, state, army, def, eyes, taken)


## The nearest merchants the raiders in [param army] see and can beat ([member BandDef.robs]); null for none.
static func _merchants_near(content: ContentDB, state: GameState, army: ArmyState, def: BandDef, eyes: Eyes) -> WorldPos:
	var best: WorldPos = null
	for other: ArmyState in state.armies_within(army.pos.world, _square(army.pos.cell, def.robs)):
		if other.owner >= 0 and Merchants.are(content, other) and eyes.sees_army(content, state, other) and state.site_at(other.pos) == null \
				and (best == null or _gap(other.pos, army.pos) < _gap(best, army.pos)) and _strong_enough(content, state, army, def, other.pos) \
				and Landmass.joined(content, state.worlds[army.pos.world], _costs(content, army), army.pos.cell, other.pos.cell):
			best = other.pos
	return best.duplicate_pos() if best != null else null


## What the raiders in [param army] make of what they see, remember and hear: their goal, or where a whisper sends them.
static func _think(content: ContentDB, state: GameState, army: ArmyState, def: BandDef, eyes: Eyes) -> void:
	var band: BandState = army.band
	if band.goal != null:
		if not eyes.sees(band.goal) or _worth_going(content, state, army, def):
			return
		# Now they see that it is too strong, or gone.
		var site: SiteState = state.site_at(band.goal)
		if site != null:
			band.warn(site.id)
		band.goal = null
		band.lose_way()
	var seen: WorldPos = _choose(content, state, army, def, eyes)
	if seen != null:
		band.goal = seen
		band.forget_whisper()
		_go_for(state, band, state.site_at(seen))
		band.lose_way()
		return
	if def.ground > 0:
		return
	if band.whisper != null:
		if band.looked == 0 and _gap(band.whisper, army.pos) > 1:
			return
		band.looked += 1
		if band.looked <= content.minds.lingers:
			return
		band.forget_whisper()
		band.idle += 1
	if band.idle < PATIENCE:
		_listen(content, state, army, def)


## The raiders in [param army] know of nothing near: they go back to a place that was worth it before, or the [Director] tells them of one, most
## of the time only roughly where.
static func _listen(content: ContentDB, state: GameState, army: ArmyState, def: BandDef) -> void:
	var band: BandState = army.band
	if _chance(state, content.minds.returns):
		for site_id: int in band.known:
			var old: SiteState = state.get_site(site_id)
			if old != null and _hunts_on(state, army, def).has(old.pos.world) and not old.pos.equals(army.pos) and Director.has_room(content, state, _aims(state), old.owner):
				band.goal = old.pos.duplicate_pos()
				_go_for(state, band, old)
				band.lose_way()
				return
	var truth: WorldPos = _choose(content, state, army, def, null)
	if truth == null:
		return
	band.lose_way()
	var site: SiteState = state.site_at(truth)
	_go_for(state, band, site)
	if _told_plainly(content, band, def, site):
		band.goal = truth
	else:
		band.whisper = Director.whisper(content, state, army.pos, truth, _costs(content, army), Director.too_calm(content, state, site.owner))
		band.looked = 0


## [param band] is after [param site] now (null: after something else), with fresh patience.
static func _go_for(state: GameState, band: BandState, site: SiteState) -> void:
	band.mark = site.id if site != null else -1
	band.idle = 0
	if site != null:
		_aims(state).add(site)


## What the bands are after now.
static func _aims(state: GameState) -> Director.Plan:
	return _aims_now if _aims_now != null else Director.plan_of(state)


## Whether raiders of [param band] are told plainly of [param site]: they have been there, it belongs to who took their camp, or it is a
## large city and such they look for.
static func _told_plainly(content: ContentDB, band: BandState, def: BandDef, site: SiteState) -> bool:
	return site != null and (def.climbs > 0 or band.known.has(site.id) or site.owner == band.grudge
		or (def.seeks.has(BandDef.LARGE) and content.get_site(site.def_id).housing >= BandDef.LARGE_HOUSING))


## The nearest army under way that [param army] sees and that is much stronger than it; null for none. Those in a stronghold hunt nobody.
static func _danger(content: ContentDB, state: GameState, army: ArmyState, eyes: Eyes) -> ArmyState:
	var nearest: ArmyState = null
	var own: float = -1.0
	for other: ArmyState in state.armies_within(army.pos.world, _square(army.pos.cell, eyes.far())):
		if other.owner < 0 or other.leaderless() or not eyes.sees_army(content, state, other) or state.site_at(other.pos) != null:
			continue
		if own < 0.0:
			own = NpcFactions.power_of(content, [army])
		if (nearest == null or _gap(other.pos, army.pos) < _gap(nearest.pos, army.pos)) \
				and NpcFactions.power_of(content, [other]) > own * content.minds.flees:
			nearest = other
	return nearest


## [param army] runs from [param danger] as fast as it can, toward its camp when that is not the wrong way.
static func _flee(content: ContentDB, state: GameState, army: ArmyState, danger: ArmyState, taken: Dictionary[Vector3i, bool]) -> Move:
	var band: BandState = army.band
	band.lose_way()
	if band.errand == BandState.RAID:
		band.idle += 1
		if band.idle >= PATIENCE:
			_turn_home(state, army)
	var graph: Pathfinder.Graph = Pathfinder.Graph.new()
	graph.content = content
	graph.worlds = state.worlds
	graph.costs = _costs(content, army)
	var blocked: Dictionary[Vector3i, bool] = {Pathfinder.node(danger.pos): true}
	var reach: Pathfinder.Reach = Pathfinder.reachable(graph, Pathfinder.node(army.pos), army.ap, blocked)
	var camp: SiteState = state.get_site(band.home)
	var best: Vector3i = Pathfinder.node(army.pos)
	var most: int = _safety(army.pos, danger, camp)
	var nodes: Array[Vector3i] = reach.costs.keys()
	nodes.sort()
	for node: Vector3i in nodes:
		var pos: WorldPos = Pathfinder.pos_of(node)
		if node.z == army.pos.world and reach.can_reach(node) and _safety(pos, danger, camp) > most and _open(state, pos, taken):
			best = node
			most = _safety(pos, danger, camp)
	if best == Pathfinder.node(army.pos):
		return null
	var move: Move = Move.new()
	move.army = army
	for node: Vector3i in reach.path_to(best):
		move.path.append(Vector2i(node.x, node.y))
	move.cost = reach.cost_to(best)
	return move


static func _safety(pos: WorldPos, danger: ArmyState, camp: SiteState) -> int:
	return _gap(pos, danger.pos) * 3 - (_gap(pos, camp.pos) if camp != null and camp.pos.world == pos.world else 0)


## [param army] is done with its errand: home, the way it came if it still knows it.
static func _turn_home(state: GameState, army: ArmyState) -> void:
	var band: BandState = army.band
	band.errand = BandState.HOME
	band.goal = null
	band.forget_whisper()
	band.idle = 0
	var home: SiteState = state.get_site(band.home)
	var here: int = band.route.find(army.pos.cell)
	if home != null and here >= 0 and home.pos.world == army.pos.world and band.route[0] == home.pos.cell:
		band.route = band.route.slice(0, here + 1)
		band.route.reverse()
		band.at = 0
	else:
		band.lose_way()


## A band without a camp goes on on its own.
static func _go_on(band: BandState, def: BandDef) -> void:
	band.errand = BandState.WANDER if def.seeks.is_empty() else BandState.RAID
	band.home = -1
	band.goal = null
	band.forget_whisper()
	band.idle = -QUIET_MONTHS
	band.lose_way()


## One month's walk along its way to its goal; an attack when it gets there or someone weaker stands in the way.
static func _go(content: ContentDB, state: GameState, army: ArmyState, def: BandDef, eyes: Eyes, taken: Dictionary[Vector3i, bool]) -> Move:
	var band: BandState = army.band
	var move: Move = Move.new()
	move.army = army
	var aim: WorldPos = band.aim()
	if aim.equals(army.pos):
		return move
	var costs: Dictionary[String, int] = _costs(content, army)
	if aim.world != army.pos.world:
		# First to where the sea lets them through.
		if band.door == null or band.door.world != army.pos.world or not _lets_through(content, state, army, band.door):
			band.lose_way()
			band.door = _find_door(content, state, army, aim, costs)
		if band.door != null and band.door.equals(army.pos):
			if army.ap < army.max_ap(content):
				return null
			move.through = Depths.other_side(content, state, army.pos)
			band.lose_way()
			return move
		aim = band.door
	if aim == null or band.route.is_empty() or band.route[band.route.size() - 1] != aim.cell or band.route.find(army.pos.cell) < 0:
		if aim == null or not _plan(content, state, army, aim, costs, eyes, band.errand == BandState.RAID and _chance(state, def.stray), def.climbs > 0):
			# No way there: another goal, or no camp to go home to.
			if band.errand == BandState.HOME:
				_go_on(band, def)
			elif band.errand == BandState.RAID:
				if def.climbs > 0 and band.mark >= 0:
					band.warn(band.mark)
				band.goal = null
				band.forget_whisper()
				band.idle += 1
			else:
				_turn_home(state, army)
			return null
	if band.at >= band.route.size() or band.route[band.at] != army.pos.cell:
		# A way with a detour may cross itself: then it is farther along, never back at the start of the loop.
		band.at = band.route.rfind(army.pos.cell)
	var tiles: int = Director.tiles_of(content, state, MindsDef.GOAL if band.goal != null else MindsDef.WHISPER, def.paces)
	if tiles == 0:
		return null
	if tiles == Director.ASTRAY:
		return _stray(content, state, army, def, taken, Director.little(content, state))
	var map: WorldMap = state.worlds[army.pos.world]
	var stop: int = band.at
	var spent: Array[int] = [0]
	var foes: WorldPos = null
	for index: int in range(band.at + 1, band.route.size()):
		var cost: int = spent[spent.size() - 1] + costs[map.terrain_at(band.route[index])]
		if cost > army.ap or index - band.at > tiles:
			break
		var pos: WorldPos = WorldPos.at(army.pos.world, band.route[index])
		# Past the veiled they walk without noticing them.
		if ConquestRules.hostile_armies_at(content, state, pos, GameState.NEUTRAL).any(func(foe: ArmyState) -> bool: return not Veil.hides(content, state, foe)) \
				or ConquestRules.garrisoned_against(content, state, state.site_at(pos), GameState.NEUTRAL):
			foes = pos
			break
		spent.append(cost)
		stop = index
	if foes != null:
		if _strong_enough(content, state, army, def, foes):
			move.target = foes
		else:
			# Too strong: around them, or somewhere else.
			band.idle += 1
			band.lose_way()
			if foes.equals(aim) or band.idle >= PATIENCE:
				var strong: SiteState = state.site_at(foes)
				if strong != null:
					band.warn(strong.id)
				band.goal = null
				band.forget_whisper()
				band.idle = 0
				if band.errand == BandState.HOME:
					# Somebody took their camp, and they know who.
					band.home = -1
					band.grudge = strong.owner if strong != null and strong.owner >= 0 else -1
			return null
	elif band.goal == null or band.route[stop] != band.goal.cell:
		# Not on a site or on somebody else's tile, if there is a free one before it.
		var free: int = stop
		while free > band.at and not _open(state, WorldPos.at(army.pos.world, band.route[free]), taken):
			free -= 1
		stop = free if free > band.at else stop
	move.path = band.route.slice(band.at + 1, stop + 1)
	move.cost = spent[stop - band.at]
	band.at = stop
	return move


## The worlds where the raiders in [param army] look for something: their own, and the land above the sea they live in.
static func _hunts_on(state: GameState, army: ArmyState, def: BandDef) -> Array[int]:
	var found: Array[int] = [army.pos.world]
	if def.climbs > 0 and state.worlds[army.pos.world].above >= 0:
		found.append(state.worlds[army.pos.world].above)
	return found


## [param pos] on the world whose people a band of kind [param def] raids: above the sea for those who climb out of it.
static func _ashore(state: GameState, def: BandDef, pos: WorldPos) -> WorldPos:
	var above: int = state.worlds[pos.world].above
	return WorldPos.at(above, pos.cell) if def.climbs > 0 and above >= 0 else pos


## Whether there is sea within [param tiles] of [param pos], on the land above it.
static func _by_the_sea(content: ContentDB, state: GameState, pos: WorldPos, tiles: int) -> bool:
	var below: int = Depths.beneath(state, pos.world)
	var sea: SeaDef = Depths.sea_of(content, state, below) if below >= 0 else null
	if sea == null:
		return false
	var map: WorldMap = state.worlds[pos.world]
	var near: Rect2i = _square(pos.cell, tiles).intersection(Rect2i(0, 0, map.width, map.height))
	for y: int in range(near.position.y, near.end.y):
		for x: int in range(near.position.x, near.end.x):
			if sea.is_sea(map.terrain_at(Vector2i(x, y))):
				return true
	return false


## Whether [param army] could leave its world from [param at]: the sea joins the two there, there is ground to stand on, and nobody is on the
## other side.
static func _lets_through(content: ContentDB, state: GameState, army: ArmyState, at: WorldPos) -> bool:
	var other: WorldPos = Depths.other_side(content, state, at)
	if other == null:
		return false
	var surface: WorldPos = other if state.worlds[other.world].above < 0 else at
	var sea: SeaDef = Depths.sea_of(content, state, at.world if surface == other else other.world)
	var ground: TerrainDef = content.get_terrain(state.worlds[other.world].terrain_at(other.cell))
	return sea.is_sea(state.worlds[surface.world].terrain_at(surface.cell)) and ground != null and (ground.passable or surface == other) \
		and (at.equals(army.pos) or state.site_at(at) == null) and state.site_at(other) == null and state.armies_at(other).is_empty()


## Where [param army] leaves its world on its way to [param aim] on the other: where the whole way is shortest, and among such places out of the
## sea as near to its goal as it can, down into it as soon as it can. Null when there is no such place.
static func _find_door(content: ContentDB, state: GameState, army: ArmyState, aim: WorldPos, costs: Dictionary[String, int]) -> WorldPos:
	var here: WorldMap = state.worlds[army.pos.world]
	var there: WorldMap = state.worlds[aim.world]
	var middle: Vector2i = aim.cell if here.above >= 0 else army.pos.cell
	var far: int = maxi(absi(aim.cell.x - army.pos.cell.x), absi(aim.cell.y - army.pos.cell.y))
	var best: WorldPos = null
	var shortest: int = DOOR_TILES * 4
	for away: int in range(0, DOOR_TILES + 1):
		if away + absi(away - far) >= shortest:
			# From here on every way is longer.
			break
		for y: int in range(middle.y - away, middle.y + away + 1):
			# Only the rim of the square: what lies within was looked at before.
			for x: int in range(middle.x - away, middle.x + away + 1, 1 if absi(y - middle.y) == away else maxi(away * 2, 1)):
				var at: WorldPos = WorldPos.at(army.pos.world, Vector2i(x, y))
				var way: int = maxi(absi(x - army.pos.cell.x), absi(y - army.pos.cell.y)) + maxi(absi(x - aim.cell.x), absi(y - aim.cell.y))
				if not here.in_bounds(at.cell) or way >= shortest \
						or not _lets_through(content, state, army, at) or not Landmass.joined(content, here, costs, army.pos.cell, at.cell) \
						or not Landmass.joined(content, there, costs, at.cell, aim.cell):
					continue
				best = at
				shortest = way
	return best


## Plans the way from where [param army] stands to [param aim], around the armies it sees, with [param detour] past some other tile nearby. False when
## there is none.
static func _plan(content: ContentDB, state: GameState, army: ArmyState, aim: WorldPos, costs: Dictionary[String, int], eyes: Eyes,
		detour: bool, swims: bool = false) -> bool:
	var band: BandState = army.band
	band.route.clear()
	band.at = 0
	if aim.world != army.pos.world:
		return false
	var map: WorldMap = state.worlds[army.pos.world]
	var past: Vector2i = army.pos.cell
	if detour:
		var aside: Vector2i = past + Vector2i(state.rng.range_int(-DETOUR, DETOUR), state.rng.range_int(-DETOUR, DETOUR))
		if map.in_bounds(aside) and costs[map.terrain_at(aside)] > 0:
			past = aside
	var graph: Pathfinder.Graph = Pathfinder.Graph.new()
	graph.content = content
	graph.worlds = state.worlds
	graph.costs = costs
	var blocked: Dictionary[Vector3i, bool] = {}
	for other: ArmyState in state.armies_within(army.pos.world, _square(army.pos.cell, eyes.far())):
		if other.owner >= 0 and eyes.sees_army(content, state, other) and not other.pos.equals(aim):
			blocked[Pathfinder.node(other.pos)] = true
	var far: int = maxi(absi(past.x - aim.cell.x), absi(past.y - aim.cell.y))
	var reach: Pathfinder.Reach = Pathfinder.reachable(graph, Vector3i(past.x, past.y, army.pos.world), clampi(far * 2 + 8, 10, 48) if not swims else FAR_SWIM, blocked,
		Pathfinder.node(aim) if past == army.pos.cell else Pathfinder.ANYWHERE)
	if not reach.can_reach(Pathfinder.node(aim)):
		return _plan(content, state, army, aim, costs, eyes, false, swims) if past != army.pos.cell else false
	if past != army.pos.cell:
		var back: Array[Vector3i] = reach.path_to(Pathfinder.node(army.pos))
		if back.is_empty():
			return _plan(content, state, army, aim, costs, eyes, false, swims)
		back.reverse()
		for node: Vector3i in back:
			band.route.append(Vector2i(node.x, node.y))
	band.route.append(past)
	for node: Vector3i in reach.path_to(Pathfinder.node(aim)):
		band.route.append(Vector2i(node.x, node.y))
	return true


## What a band that knows of nothing does: it rests, or strolls.
static func _stroll(content: ContentDB, state: GameState, army: ArmyState, def: BandDef, taken: Dictionary[Vector3i, bool]) -> Move:
	var tiles: int = Director.tiles_of(content, state, MindsDef.NOTHING, def.paces)
	if tiles == 0:
		return null
	return _stray(content, state, army, def, taken, tiles if tiles != Director.ASTRAY else Director.little(content, state))


## A walk of at most [param tiles] tiles without aim; animals keep to the land they live on as long as there is some.
static func _stray(content: ContentDB, state: GameState, army: ArmyState, def: BandDef, taken: Dictionary[Vector3i, bool], tiles: int) -> Move:
	var costs: Dictionary[String, int] = _costs(content, army)
	var map: WorldMap = state.worlds[army.pos.world]
	var move: Move = Move.new()
	move.army = army
	var at: Vector2i = army.pos.cell
	while move.path.size() < tiles:
		var steps: Array[Vector2i] = []
		var at_home: Array[Vector2i] = []
		for direction: Vector2i in Pathfinder.STRAIGHT + Pathfinder.DIAGONAL:
			var next: Vector2i = at + direction
			if not map.in_bounds(next) or next == army.pos.cell or move.path.has(next):
				continue
			var terrain_id: String = map.terrain_at(next)
			if costs[terrain_id] < 0 or move.cost + costs[terrain_id] > army.ap or not _open(state, WorldPos.at(army.pos.world, next), taken):
				continue
			steps.append(next)
			if def.animals != null and def.animals.terrain.has(terrain_id) and not _is_hungry(army, def):
				at_home.append(next)
			elif _is_hungry(army, def) and not _near_shunned(content, state, WorldPos.at(army.pos.world, next), def.hunts):
				# Hungry hunters go anywhere, but not near those they fear as long as there is another way.
				at_home.append(next)
		if not at_home.is_empty():
			steps = at_home
		if steps.is_empty():
			break
		at = steps[state.rng.range_int(0, steps.size() - 1)]
		move.cost += costs[map.terrain_at(at)]
		move.path.append(at)
	army.band.lose_way()
	return move if not move.path.is_empty() else null


## Moves the army of [param move] and gives the order to attack. Returns the events.
static func _carry_out(state: GameState, move: Move) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var army: ArmyState = move.army
	army.walk(move.cost)
	if not move.path.is_empty():
		var from: WorldPos = army.pos
		army.pos = WorldPos.at(from.world, move.path[move.path.size() - 1])
		var walked: Array[Array] = []
		for cell: Vector2i in move.path:
			walked.append([cell.x, cell.y, from.world])
		events.append(GameEvent.make(GameEvent.ARMY_MOVED, {"army": army.id, "from": from.to_dict(), "to": army.pos.to_dict(), "path": walked}))
	if move.through != null:
		var left: WorldPos = army.pos
		army.pos = move.through
		army.spend_all()
		events.append(GameEvent.make(GameEvent.ARMY_MOVED, {"army": army.id, "from": left.to_dict(), "to": army.pos.to_dict(),
			"path": [[army.pos.cell.x, army.pos.cell.y, army.pos.world]]}))
	if move.target != null:
		army.attack_target = move.target.duplicate_pos()
		army.attack_order = state.new_id()
		army.spend_all()
		events.append(GameEvent.make(GameEvent.ATTACK_ORDERED, {"army": army.id, "owner": army.owner, "target": move.target.to_dict(),
			"from": army.pos.to_dict()}))
	return events


## Whether nobody and no site is at [param pos], and none of the [param taken] tiles is it.
static func _open(state: GameState, pos: WorldPos, taken: Dictionary[Vector3i, bool]) -> bool:
	return not taken.has(Pathfinder.node(pos)) and state.site_at(pos) == null and state.armies_at(pos).is_empty()


## Action points a step for [param army] by terrain id, all of them; -1 for what it cannot enter.
static func _costs(content: ContentDB, army: ArmyState) -> Dictionary[String, int]:
	var key: String = Traits._kinds_of(army)
	var known: Traits.Walk = content.walks[key] if not key.is_empty() and content.walks.has(key) else null
	if known != null and not known.every.is_empty():
		return known.every.duplicate()
	var costs: Dictionary[String, int] = Traits.walk_costs(content, army)
	for terrain_id: String in content.terrain_order:
		if not costs.has(terrain_id):
			var terrain: TerrainDef = content.terrain[terrain_id]
			costs[terrain_id] = terrain.move_cost if terrain.passable else -1
	if not key.is_empty():
		known = content.walks[key]
		known.every = costs.duplicate()
	return costs


# --- Hunting ---

## What the hunters in [param army] do this month: go for prey they smell, go back to the land they live on when they are full, or wander.
static func _hunt(content: ContentDB, state: GameState, army: ArmyState, def: BandDef, taken: Dictionary[Vector3i, bool]) -> Move:
	army.band.hunger += 1
	var prey: ArmyState = _prey(content, state, army, def)
	army.band.goal = prey.pos.duplicate_pos() if prey != null else null
	if prey != null:
		var chase: Move = _walk_to(content, state, army, prey.pos, taken)
		if chase != null:
			return chase
	var carrion: WorldPos = Abyss.carrion(content, state, army, def)
	if carrion != null:
		if carrion.equals(army.pos):
			army.band.hunger = 0
			return null
		army.band.goal = carrion.duplicate_pos()
		var to_feed: Move = _walk_to(content, state, army, carrion, taken)
		if to_feed != null:
			return to_feed
	var map: WorldMap = state.worlds[army.pos.world]
	if def.animals != null and not _is_hungry(army, def) and not def.animals.terrain.has(map.terrain_at(army.pos.cell)):
		var home: WorldPos = _nearest_ground(content, state, army, def)
		if home != null:
			return _walk_to(content, state, army, home, taken)
	return _stray(content, state, army, def, taken, Director.little(content, state)) if _chance(state, def.stray) else null


static func _is_hungry(army: ArmyState, def: BandDef) -> bool:
	return def.hunts != null and army.band.hunger >= def.hunts.hungry


## The nearest army within [constant DREAD_TILES] with somebody in it that [param army] fears ([member BandDef.fears]), seen or not; null for none.
static func _dreaded(content: ContentDB, state: GameState, army: ArmyState, def: BandDef) -> ArmyState:
	var nearest: ArmyState = null
	if def.fears.is_empty():
		return nearest
	for other: ArmyState in state.armies_within(army.pos.world, _square(army.pos.cell, DREAD_TILES)):
		if (nearest == null or _gap(other.pos, army.pos) < _gap(nearest.pos, army.pos)) and other.squads().any(func(squad: ArmyState.Squad) -> bool:
				return Array(content.get_unit(squad.def_id).tags).any(func(tag: String) -> bool: return def.fears.has(tag))) \
				and not Veil.hides(content, state, other):
			nearest = other
	return nearest


## The army the hunters in [param army] go for: one they smell and are strong enough for, on the land they live on unless they are hungry;
## what they like best first, then the nearest. Null for none.
static func _prey(content: ContentDB, state: GameState, army: ArmyState, def: BandDef) -> ArmyState:
	var hungry: bool = _is_hungry(army, def)
	if def.hunts.only_hungry and not hungry:
		return null
	var strength: float = NpcFactions.power_of(content, [army])
	var map: WorldMap = state.worlds[army.pos.world]
	var best: ArmyState = null
	var best_worth: int = 0
	for other: ArmyState in state.armies_within(army.pos.world, _square(army.pos.cell, def.hunts.scent)):
		if other.owner < 0 or state.site_at(other.pos) != null or (def.animals != null and not hungry and not def.animals.terrain.has(map.terrain_at(other.pos.cell))):
			continue
		if Veil.hides(content, state, other) and not Veil.pierces(content, state, army, other):
			continue
		if strength < NpcFactions.power_of(content, ConquestRules.hostile_armies_at(content, state, other.pos, GameState.NEUTRAL)) * (def.hunts.bold if hungry else def.hunts.odds):
			continue
		var worth: int = 100 - _gap(other.pos, army.pos)
		if not def.hunts.tastes.is_empty() and other.units.any(func(unit: UnitState) -> bool: return content.get_unit(unit.def_id).tags.has(def.hunts.tastes)):
			worth += 100
		if worth > best_worth:
			best_worth = worth
			best = other
	return best


## A month's walk of [param army] toward [param to], as far as it gets; an attack when enemies are there and it comes beside them. Null when
## there is no way, or it stays where it is.
static func _walk_to(content: ContentDB, state: GameState, army: ArmyState, to: WorldPos, taken: Dictionary[Vector3i, bool], months: int = WALK_MONTHS) -> Move:
	var graph: Pathfinder.Graph = Pathfinder.Graph.new()
	graph.content = content
	graph.worlds = state.worlds
	graph.costs = _costs(content, army)
	var reach: Pathfinder.Reach = Pathfinder.reachable(graph, Pathfinder.node(army.pos), army.ap * months, {}, Pathfinder.node(to))
	if not reach.can_reach(Pathfinder.node(to)):
		return null
	var way: Array[Vector2i] = []
	for node: Vector3i in reach.path_to(Pathfinder.node(to)):
		way.append(Vector2i(node.x, node.y))
	return _along(content, state, army, way, to, taken, graph.costs)


## [method _walk_to] when the [param way] to [param to] is known: the tiles from the next one on.
static func _along(content: ContentDB, state: GameState, army: ArmyState, whole: Array[Vector2i], to: WorldPos, taken: Dictionary[Vector3i, bool],
		costs: Dictionary[String, int]) -> Move:
	var foes: bool = not ConquestRules.hostile_armies_at(content, state, to, army.owner).is_empty()
	var way: Array[Vector2i] = whole.duplicate()
	if foes:
		way.pop_back()
	var move: Move = Move.new()
	move.army = army
	var map: WorldMap = state.worlds[army.pos.world]
	var swarming: bool = Swarm.leads(content, army)
	var spent: int = 0
	var steps: Array[Vector2i] = []
	for cell: Vector2i in way:
		spent += costs[map.terrain_at(cell)]
		# A swarm squeezes past what it cannot rest on, however slow the ground, rather than wait there forever.
		if spent > army.ap and not (swarming and move.path.is_empty()):
			break
		steps.append(cell)
		# Free tiles only, but for the goal itself when nobody stands there; those of a swarm stand close together.
		if _open(state, WorldPos.at(army.pos.world, cell), taken) or (swarming and Swarm.may_stand(content, state, WorldPos.at(army.pos.world, cell))) or (not foes and cell == to.cell and state.armies_at(to).is_empty()):
			move.path.assign(steps)
			move.cost = mini(spent, army.ap)
	if foes and move.path.size() == way.size():
		move.target = to.duplicate_pos()
	return move if not move.path.is_empty() or move.target != null else null


## The nearest tile of the land the animals in [param army] live on that they can get to; null for none near.
static func _nearest_ground(content: ContentDB, state: GameState, army: ArmyState, def: BandDef) -> WorldPos:
	var graph: Pathfinder.Graph = Pathfinder.Graph.new()
	graph.content = content
	graph.worlds = state.worlds
	graph.costs = _costs(content, army)
	var reach: Pathfinder.Reach = Pathfinder.reachable(graph, Pathfinder.node(army.pos), army.ap * WALK_MONTHS, {})
	var map: WorldMap = state.worlds[army.pos.world]
	var best: Vector3i = Pathfinder.node(army.pos)
	var least: int = -1
	var nodes: Array[Vector3i] = reach.costs.keys()
	nodes.sort()
	for node: Vector3i in nodes:
		if node.z == army.pos.world and reach.can_reach(node) and def.animals.terrain.has(map.terrain_at(Vector2i(node.x, node.y))) \
				and (least < 0 or reach.cost_to(node) < least):
			least = reach.cost_to(node)
			best = node
	return Pathfinder.pos_of(best) if least > 0 else null


## Whether a camp of those that [param hunts] keep away from is near [param pos].
static func _near_shunned(content: ContentDB, state: GameState, pos: WorldPos, hunts: BandDef.Hunts) -> bool:
	for site: SiteState in state.sites_within(pos.world, _square(pos.cell, hunts.shun)):
		var kind: SiteDef = content.get_site(site.def_id)
		if kind != null and site.owner < 0 and hunts.shuns.has(kind.band):
			return true
	return false


# --- What they want ---

## Whether the raiders in [param army] should keep going where they go.
static func _worth_going(content: ContentDB, state: GameState, army: ArmyState, def: BandDef) -> bool:
	if army.band.goal == null or not _strong_enough(content, state, army, def, army.band.goal):
		return false
	var site: SiteState = state.site_at(army.band.goal)
	if site != null and site.owner >= 0:
		return true
	if def.seeks.has(BandDef.ITEMS) and state.ground.has(Pathfinder.node(army.band.goal)):
		return true
	return def.ground > 0 and not ConquestRules.hostile_armies_at(content, state, army.band.goal, GameState.NEUTRAL).is_empty()


## A site for the raiders in [param army], at random, the better and nearer the likelier; null when none is worth it. Among those [param eyes]
## see, or (null) all that the [Director] can tell them of ([member BandDef.hears]) and that they can
## get to: it knows the ways, too.
static func _choose(content: ContentDB, state: GameState, army: ArmyState, def: BandDef, eyes: Eyes) -> WorldPos:
	if def.ground > 0:
		var camp: SiteState = state.get_site(army.band.home)
		return _intruder(content, state, camp.pos if camp != null else army.pos, def, NpcFactions.power_of(content, [army]))
	var strength: float = NpcFactions.power_of(content, [army])
	var plan: Director.Plan = _aims(state) if eyes == null else null
	var costs: Dictionary[String, int] = {}
	if eyes == null:
		costs = _costs(content, army)
	var sites: Array[SiteState] = []
	var weights: PackedInt32Array = PackedInt32Array()
	var total: int = 0
	var band_warned: Array[int] = army.band.warned
	var near: Array[SiteState] = []
	for world: int in _hunts_on(state, army, def):
		near.append_array(state.sites_within(world, _square(army.pos.cell, eyes.far() if eyes != null else def.hears)))
	for site: SiteState in near:
		if site.owner < 0 or site.unseen_by(army.owner) or site.pos.equals(army.pos) or (eyes != null and not eyes.sees(site.pos)) \
				or (eyes == null and not Landmass.joined(content, state.worlds[site.pos.world], costs, army.pos.cell, site.pos.cell)) \
				or (def.climbs > 0 and band_warned.has(site.id)) or (def.climbs > 0 and state.worlds[site.pos.world].above < 0 and not _by_the_sea(content, state, site.pos, def.climbs)):
			continue
		var worth: int = worth_of(content, site, def) * (GRUDGE if site.owner == army.band.grudge else 1)
		var need: float = def.odds * _defence(content, state, site.pos) if worth > 0 else 0.0
		if worth <= 0 or strength < need:
			continue
		# What they see they choose for themselves; of what they do not, the Director tells them as it sees fit.
		var liked: float = Director.weight(content, state, plan, site, army.size(), strength, need) if eyes == null else 1.0
		if liked <= 0.0:
			continue
		sites.append(site)
		weights.append(maxi(floori(worth * liked * 100.0 / (4 + _gap(army.pos, site.pos))), 1))
		total += weights[weights.size() - 1]
	var places: Array[WorldPos] = []
	for site: SiteState in sites:
		places.append(site.pos)
	if def.seeks.has(BandDef.ITEMS) and eyes != null:
		# What lies on the ground where they can see it.
		var piles: Array[Vector3i] = state.ground.keys()
		piles.sort()
		for node: Vector3i in piles:
			var pos: WorldPos = WorldPos.at(node.z, Vector2i(node.x, node.y))
			if not eyes.sees(pos) or pos.equals(army.pos) or strength < def.odds * _defence(content, state, pos):
				continue
			places.append(pos)
			weights.append(maxi(floori(def.seeks[BandDef.ITEMS] * mini(state.ground[node].size(), 3) * 100.0 / (4 + _gap(army.pos, pos))), 1))
			total += weights[weights.size() - 1]
	if places.is_empty():
		return null
	var roll: int = state.rng.range_int(1, total)
	for index: int in places.size():
		roll -= weights[index]
		if roll <= 0:
			return places[index].duplicate_pos()
	return null


## How much a band of kind [param def] wants [param site] ([member BandDef.seeks]).
static func worth_of(content: ContentDB, site: SiteState, def: BandDef) -> int:
	var kind: SiteDef = content.get_site(site.def_id)
	if kind == null or not kind.capturable or site.building > 0:
		return 0
	var worth: int = 0
	for wanted: String in def.seeks:
		if wanted == BandDef.SETTLEMENT:
			worth += def.seeks[wanted] if kind.housing > 0 else 0
		elif wanted == BandDef.LARGE:
			worth += def.seeks[wanted] if kind.housing >= BandDef.LARGE_HOUSING else 0
		elif kind.income.has(wanted):
			worth += def.seeks[wanted] * kind.income[wanted]
	return worth


## The nearest site or army of a player (or an NPC faction) within [member BandDef.ground] of [param around] that
## [param strength] is enough against; null when there is none.
static func _intruder(content: ContentDB, state: GameState, around: WorldPos, def: BandDef, strength: float) -> WorldPos:
	var places: Array[WorldPos] = []
	var near: Rect2i = _square(around.cell, def.ground)
	for site: SiteState in state.sites_within(around.world, near):
		var kind: SiteDef = content.get_site(site.def_id)
		if site.owner >= 0 and not site.unseen_by(GameState.NEUTRAL) and kind != null and kind.capturable:
			places.append(site.pos)
	for army: ArmyState in state.armies_within(around.world, near):
		if army.owner >= 0 and not Veil.hides(content, state, army):
			places.append(army.pos)
	var best: WorldPos = null
	for place: WorldPos in places:
		if (best == null or _gap(place, around) < _gap(best, around)) and strength >= def.odds * _defence(content, state, place):
			best = place
	return best.duplicate_pos() if best != null else null


static func _strong_enough(content: ContentDB, state: GameState, army: ArmyState, def: BandDef, at: WorldPos) -> bool:
	return NpcFactions.power_of(content, [army]) >= def.odds * _defence(content, state, at)


static func _defence(content: ContentDB, state: GameState, at: WorldPos) -> float:
	var node: Vector3i = Pathfinder.node(at)
	if _deciding and _defences.has(node):
		return _defences[node]
	var defence: float = (NpcFactions.power_of(content, ConquestRules.hostile_armies_at(content, state, at, GameState.NEUTRAL)) \
		+ ConquestRules.garrison_power(content, state, state.site_at(at), GameState.NEUTRAL)) * ConquestRules.wall_factor(content, state.site_at(at))
	if _deciding:
		_defences[node] = defence
	return defence


# --- Getting there ---

## The band [param army] came to its tile, by walking or by winning a battle for it. Returns the events.
static func arrive(content: ContentDB, state: GameState, army: ArmyState) -> Array[GameEvent]:
	var joined: Array[int] = []
	var events: Array[GameEvent] = _arrive(content, state, army, joined)
	for army_id: int in joined:
		state.remove_army(army_id)
	return events


## [method arrive]; the ids of armies that joined a guard, still to be removed, go to [param joined].
static func _arrive(content: ContentDB, state: GameState, army: ArmyState, joined: Array[int]) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	if army.band == null or not content.bands.has(army.band.def_id):
		return events
	var def: BandDef = content.bands[army.band.def_id]
	var band: BandState = army.band
	if def.hunts != null and (band.errand == BandState.WANDER or band.errand == BandState.PROWL):
		# They won, and they eat.
		band.hunger = 0
		band.goal = null
		return events
	var site: SiteState = state.site_at(army.pos)
	site = null if site != null and site.unseen_by(army.owner) else site
	var there: bool = band.goal != null and band.goal.equals(army.pos)
	if site == null:
		if there and band.errand == BandState.RAID and def.seeks.has(BandDef.ITEMS):
			Items.take_all(content, state, army)
		if there and band.errand == BandState.QUEEN and _has_queen(army, def) and _free_place(state, army.pos, def.queen):
			events.append(_found_camp(content, state, army, def))
		elif there and band.errand == BandState.RAID:
			_turn_home(state, army)
		return events
	if _is_camp_of(content, site, def.id):
		var taken_back: bool = site.owner >= 0
		if taken_back:
			events.append(come_back(site, def.id))
		if taken_back or band.errand == BandState.HOME:
			if _settle(content, state, army, site):
				joined.append(army.id)
		elif there and band.errand == BandState.PATROL:
			_turn_home(state, army)
		return events
	if site.owner >= 0 and there:
		events.append(_raid(content, state, army, def, site))
	return events


## The camp [param site] belongs to its independents again. Returns the event.
static func come_back(site: SiteState, band_id: String) -> GameEvent:
	var from: int = site.owner
	site.owner = GameState.NOBODY
	site.lair_age = 0
	Broods.forget(site)
	return GameEvent.make(GameEvent.CAMP_RETURNED, {"site": site.id, "from": from, "band": band_id, "pos": site.pos.to_dict()})


## The band stays at the camp [param site]: it joins the guard there, or becomes it. An ant queen is only one more ant.
## True when it joined: the army is to be removed.
static func _settle(content: ContentDB, state: GameState, army: ArmyState, site: SiteState) -> bool:
	var guard: ArmyState = guard_of(state, site)
	Broods.bring(army, site)
	if army.band.errand == BandState.HOME:
		# What they have seen the whole camp knows, also what others of it told before.
		var told: Array[int] = army.band.known.duplicate()
		for site_id: int in site.remembers:
			if not told.has(site_id) and not army.band.warned.has(site_id):
				told.append(site_id)
		site.remembers = told.slice(0, content.minds.remembers)
	if guard == null:
		army.band = null
		return false
	guard.units.append_array(army.units)
	for item: ItemState in army.items:
		item.bearer = ItemState.BAGGAGE
		item.place = 0
		guard.items.append(item)
	army.items = []
	return true


## The queen in [param army] digs in: a new camp of the kind she came from, guarded by those who came with her.
static func _found_camp(content: ContentDB, state: GameState, army: ArmyState, def: BandDef) -> GameEvent:
	var old: SiteState = state.get_site(army.band.home)
	var kind: SiteDef = content.get_site(old.def_id) if old != null and _is_camp_of(content, old, def.id) else null
	if kind == null:
		for other: SiteDef in content.sites.values():
			if kind == null and other.band == def.id:
				kind = other
	var site: SiteState = SiteState.create(state.new_id(), kind, army.pos.duplicate_pos())
	site.looted = true
	state.sites[site.id] = site
	army.units = army.units.filter(func(unit: UnitState) -> bool: return unit.def_id != def.queen.unit)
	army.band = null
	if army.is_empty():
		state.remove_army(army.id)
	return GameEvent.make(GameEvent.CAMP_FOUNDED, {"site": site.id, "band": def.id, "pos": site.pos.to_dict()})


## [param army] plunders [param site] and turns home. Returns the event.
static func _raid(content: ContentDB, state: GameState, army: ArmyState, def: BandDef, site: SiteState) -> GameEvent:
	var holder: PlayerState = state.players[site.owner]
	var kind: SiteDef = content.get_site(site.def_id)
	var taken: Dictionary[String, int] = {}
	for good: String in def.takes:
		var amount: int = mini(def.takes[good] * army.size(), holder.resources[good] if holder.resources.has(good) else 0)
		if amount > 0:
			taken[good] = amount
			holder.resources[good] -= amount
	var died: int = 0
	var land: RegionMap = Population.on(state, site.pos.world)
	if land != null and def.kills > 0 and (kind.housing > 0 or kind.workers > 0):
		died = Classes.bury(content, state, Vector2i(site.pos.world, land.region_at(site.pos.cell)), def.kills * army.size())
	var lost: bool = def.drives_out and kind.garrison.is_empty() and not kind.recruit and holder.home_site != site.id
	if lost:
		Population.release(state, site)
		site.owner = GameState.NOBODY
	if def.brood != null:
		army.band.food += (taken["food"] if taken.has("food") else 0) + died * def.brood.meat
	army.band.remember(site.id, content.minds.remembers)
	_turn_home(state, army)
	if army.band.home < 0 and def.brood == null:
		_go_on(army.band, def)
	return GameEvent.make(GameEvent.SITE_RAIDED, {"site": site.id, "owner": holder.id, "band": def.id, "taken": taken, "died": died,
		"lost": lost, "pos": site.pos.to_dict()})


# --- Camps ---

static func _is_camp_of(content: ContentDB, site: SiteState, band_id: String) -> bool:
	var def: SiteDef = content.get_site(site.def_id)
	return def != null and def.is_camp() and def.band == band_id


static func _camps(content: ContentDB, state: GameState, world: int, band_id: String) -> Array[SiteState]:
	var found: Array[SiteState] = []
	var key: String = "%d %s" % [world, band_id]
	if _deciding and _camps_now.has(key):
		found.assign(_camps_now[key])
		return found
	for site: SiteState in state.sites_on(world):
		if _is_camp_of(content, site, band_id):
			found.append(site)
	if _deciding:
		_camps_now[key] = found.duplicate()
	return found


## Sets the goal of [param army] to its camp, or to the nearest wild one of its kind when that is gone. False without any.
static func _find_home(content: ContentDB, state: GameState, army: ArmyState, def: BandDef) -> bool:
	var camp: SiteState = state.get_site(army.band.home)
	var worlds: Array[int] = [army.pos.world]
	if def.climbs > 0:
		worlds.append(state.worlds[army.pos.world].above if state.worlds[army.pos.world].above >= 0 else Depths.beneath(state, army.pos.world))
	if camp == null or not _is_camp_of(content, camp, def.id) or not worlds.has(camp.pos.world):
		camp = null
		var others: Array[SiteState] = []
		for world: int in worlds:
			others.append_array(_camps(content, state, world, def.id))
		for other: SiteState in others:
			if other.owner < 0 and (camp == null or _gap(other.pos, army.pos) < _gap(camp.pos, army.pos)):
				camp = other
	army.band.home = camp.id if camp != null else -1
	army.band.goal = camp.pos.duplicate_pos() if camp != null else null
	return camp != null


## A free tile for a new camp [member BandDef.Queen.near] to [member BandDef.Queen.far] tiles from [param from], at
## random; null when there is none.
static func _new_place(state: GameState, from: WorldPos, queen: BandDef.Queen) -> WorldPos:
	var free: Array[WorldPos] = []
	for dy: int in range(-queen.far, queen.far + 1):
		for dx: int in range(-queen.far, queen.far + 1):
			var pos: WorldPos = WorldPos.at(from.world, from.cell + Vector2i(dx, dy))
			if maxi(absi(dx), absi(dy)) >= queen.near and _free_place(state, pos, queen):
				free.append(pos)
	return free[state.rng.range_int(0, free.size() - 1)] if not free.is_empty() else null


## Whether a queen can dig at [param pos]: the right land, no site on it or beside it and nobody's army there.
static func _free_place(state: GameState, pos: WorldPos, queen: BandDef.Queen) -> bool:
	var map: WorldMap = state.worlds[pos.world]
	if not map.in_bounds(pos.cell) or not queen.terrain.has(map.terrain_at(pos.cell)):
		return false
	if not state.sites_within(pos.world, _square(pos.cell, 1)).is_empty():
		return false
	for army: ArmyState in state.armies_at(pos):
		if army.owner >= 0:
			return false
	return true


static func _has_queen(army: ArmyState, def: BandDef) -> bool:
	return def.queen != null and army.has_kind(def.queen.unit)


# --- Animals ---

## On each world with land for them a group of wild animals may appear, and then none for a while.
static func _animals_appear(content: ContentDB, state: GameState) -> void:
	for world: int in state.worlds.size():
		var rest: int = state.wildlife_rest[world] if state.wildlife_rest.has(world) else 0
		if rest > 0:
			state.wildlife_rest[world] = rest - 1
			continue
		if state.worlds[world].above >= 0:
			SeaLife.month_passed(content, state, world)
			continue
		if not _chance(state, content.wildlife_chance):
			continue
		var living: int = 0
		for army: ArmyState in state.roaming_armies():
			living += 1 if army.pos.world == world and is_animals(content, army) else 0
		if living < _most(content, state, world, content.wildlife_most) and _spawn_animals(content, state, world):
			state.wildlife_rest[world] = content.wildlife_rest


## A group on some free tile of [param world] where any animals live. False when no such tile was found.
static func _spawn_animals(content: ContentDB, state: GameState, world: int) -> bool:
	var map: WorldMap = state.worlds[world]
	for _try: int in TRIES:
		var pos: WorldPos = WorldPos.at(world, Vector2i(state.rng.range_int(0, map.width - 1), state.rng.range_int(0, map.height - 1)))
		var kinds: Array[BandDef] = []
		var total: int = 0
		for def: BandDef in content.bands.values():
			if def.animals != null and def.animals.terrain.has(map.terrain_at(pos.cell)) and (def.animals.most == 0 or living_of(state, world, def.id) < _most(content, state, world, def.animals.most)):
				kinds.append(def)
				total += def.animals.weight
		if total <= 0 or state.site_at(pos) != null or not state.armies_at(pos).is_empty():
			continue
		var roll: int = state.rng.range_int(1, total)
		for def: BandDef in kinds:
			roll -= def.animals.weight
			if roll <= 0:
				spawn_animals(content, state, def, pos)
				return true
	return false


## How many groups of the kind [param band_id] roam [param world].
static func living_of(state: GameState, world: int, band_id: String) -> int:
	var count: int = 0
	for army: ArmyState in state.roaming_armies():
		count += 1 if army.pos.world == world and army.band.def_id == band_id else 0
	return count


## A group of the animals [param def] at [param pos].
static func spawn_animals(content: ContentDB, state: GameState, def: BandDef, pos: WorldPos) -> ArmyState:
	var army: ArmyState = ArmyState.new()
	army.id = state.new_id()
	army.owner = GameState.NEUTRAL
	army.pos = pos.duplicate_pos()
	army.band = BandState.create(def.id, -1, BandState.WANDER)
	for _i: int in state.rng.range_int(def.animals.count.x, def.animals.count.y):
		army.units.append(UnitState.create(state.new_id(), content.get_unit(def.animals.unit)))
	army.rest(content)
	state.armies[army.id] = army
	return army


# --- Small things ---

## [param count] for a world of the base size, grown with the side of [param world]'s map.
static func _most(content: ContentDB, state: GameState, world: int, count: int) -> int:
	var map: WorldMap = state.worlds[world]
	var def: WorldDef = content.get_world(map.def_id)
	if def == null or def.width <= 0 or def.height <= 0:
		return count
	return WorldDef.scaled(count, WorldDef.SIDE, map.width * map.height / float(def.width * def.height))


static func _chance(state: GameState, percent: int) -> bool:
	return percent > 0 and state.rng.range_int(1, 100) <= percent


static func _gap(a: WorldPos, b: WorldPos) -> int:
	return maxi(absi(a.cell.x - b.cell.x), absi(a.cell.y - b.cell.y)) if a.world == b.world else 1000


static func _square(cell: Vector2i, range_of: int) -> Rect2i:
	return Rect2i(cell - Vector2i(range_of, range_of), Vector2i.ONE * (range_of * 2 + 1))
