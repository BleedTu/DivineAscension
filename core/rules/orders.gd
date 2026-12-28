class_name Orders
extends RefCounted
## What armies do by themselves when their player ends the turn, before the month passes ([method carry_out]).
##
## - An army with a planned way ([member ArmyState.goal]) walks along it as far as it gets, month after month until it is there. Those on
##   one tile with the same goal go together. It never attacks by itself: in front of an enemy its way ends.
## - It stops for the month when an enemy who moves about comes up near its way whom its player was not told of yet
##   ([member ArmyState.told]), and goes on the month after, unless told otherwise.
## - A builder with plans ([member ArmyState.works]) walks to the first, builds it and stays until it is finished, then goes on to the
##   next. What cannot be built when they get there is dropped, with the reason. Sent away by hand they wait
##   ([member ArmyState.waits]) until they are planned something, sent on, or stand where they are to build.
##
## Players and AI players without plans notice nothing of this.

## How near (tiles) to an army or its way of this month an enemy makes it stop.
const NEAR: int = 3
# Why a way ended or was interrupted ([constant GameEvent.WAY_STOPPED]).
const ENEMY: String = "enemy"
const FOE_AT_GOAL: String = "attack"
const BLOCKED: String = "blocked"


static func carry_out(content: ContentDB, state: GameState, player: int) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var parties: Dictionary[String, Array] = {}
	for army: ArmyState in state.armies_of(player):
		if army.goal == null and army.works.is_empty():
			continue
		if army.attack_target != null:
			continue
		if army.goal == null:
			events.append_array(_ready_builder(content, state, army))
			if army.works.is_empty() or at_work(content, state, army) or army.waits:
				continue
		var goal: WorldPos = goal_of(content, state, army)
		if goal == null or goal.equals(army.pos):
			continue
		var key: String = "%s>%s" % [Pathfinder.node(army.pos), Pathfinder.node(goal)]
		if not parties.has(key):
			parties[key] = []
		parties[key].append(army)
	for party: Array in parties.values():
		var armies: Array[ArmyState] = []
		armies.assign(party)
		events.append_array(_walk(content, state, player, armies))
		for army: ArmyState in armies:
			if army.goal == null and not army.works.is_empty() and state.armies.has(army.id):
				# There already: they start this month.
				events.append_array(_ready_builder(content, state, army))
	return events


## Where [param army] goes by itself: its planned way, else its next building; null for nowhere.
static func goal_of(content: ContentDB, state: GameState, army: ArmyState) -> WorldPos:
	if army.goal != null:
		return army.goal
	if army.works.is_empty() or army.waits or at_work(content, state, army):
		return null
	return army.works[0].pos


## Whether [param army] is a builder with work to do where they stand.
static func at_work(content: ContentDB, state: GameState, army: ArmyState) -> bool:
	var site: SiteState = state.site_at(army.pos)
	return site != null and site.owner == army.owner and Builders.leads(content, army) and Builders.work_at(content, site)


# --- Ways ---

static func _walk(content: ContentDB, state: GameState, player: int, armies: Array[ArmyState]) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var goal: WorldPos = goal_of(content, state, armies[0])
	var routes: Array[Route] = []
	for army: ArmyState in armies:
		var route: Route = Route.find(content, state, army, goal)
		if route == null:
			for lost: ArmyState in armies:
				events.append(_stopped(lost, BLOCKED, goal))
				_forget(lost)
			return events
		routes.append(route)
	# As far as the slowest gets this month, but never into an enemy.
	var most: int = routes[0].steps.size()
	for route: Route in routes:
		var steps: int = 0
		while steps < route.steps.size() and route.months[steps] == 1 and not (route.attacking and steps == route.steps.size() - 1):
			steps += 1
		most = mini(most, steps)
	var way: Array[Vector3i] = routes[0].steps.slice(0, most)
	if routes[0].attacking and most == routes[0].steps.size() - 1 and most == 0:
		for army: ArmyState in armies:
			events.append(_stopped(army, FOE_AT_GOAL, goal))
			_forget(army)
		return events
	var foe: ArmyState = null
	var stop: int = most
	for walked: int in range(0, most + 1):
		var here: WorldPos = armies[0].pos if walked == 0 else Pathfinder.pos_of(way[walked - 1])
		foe = _stranger(content, state, player, armies, here, way.slice(walked), walked == 0)
		if foe != null:
			stop = walked
			break
	if stop > 0:
		for army: ArmyState in armies:
			var waits: bool = army.waits
			var move: MoveCommand = MoveCommand.create(player, army.id, Pathfinder.pos_of(way[stop - 1]))
			if move.validate(content, state).ok:
				events.append_array(move.apply(content, state))
			army.waits = waits
	if foe != null:
		for army: ArmyState in armies:
			army.told.append(foe.id)
		events.append(_stopped(armies[0], ENEMY, foe.pos, foe.owner))
	elif routes[0].attacking and most == routes[0].steps.size() - 1:
		for army: ArmyState in armies:
			events.append(_stopped(army, FOE_AT_GOAL, goal))
			_forget(army)
	return events


static func _forget(army: ArmyState) -> void:
	if army.goal != null:
		army.goal = null
	elif not army.works.is_empty():
		army.waits = true


static func _stopped(army: ArmyState, why: String, at: WorldPos, by: int = GameState.NOBODY) -> GameEvent:
	return GameEvent.make(GameEvent.WAY_STOPPED, {"player": army.owner, "army": army.id, "why": why, "pos": at.to_dict(), "by": by})


## An enemy who moves about, near [param here] or the [param way] left, whom none of [param armies] was told of: seen by their player now
## ([param now]), or by the armies once they stand on [param here]; null for none.
static func _stranger(content: ContentDB, state: GameState, player: int, armies: Array[ArmyState], here: WorldPos, way: Array[Vector3i], now: bool) -> ArmyState:
	for other: ArmyState in state.armies_on(here.world):
		if armies[0].told.has(other.id) or not _threatens(content, state, player, other):
			continue
		var away: Vector2i = (other.pos.cell - here.cell).abs()
		if now:
			if Stealth.hidden_from(content, state, player, other):
				continue
		elif Vector2(away).length() > content.sight_army + 0.5 or (Stealth.concealed(content, state, other) and maxi(away.x, away.y) > Stealth.SPOTTING_RANGE) \
				or Veil.hides(content, state, other):
			continue
		if maxi(away.x, away.y) <= NEAR or way.any(func(step: Vector3i) -> bool:
				return step.z == here.world and maxi(absi(step.x - other.pos.cell.x), absi(step.y - other.pos.cell.y)) <= NEAR):
			return other
	return null


## Whether [param other] is an enemy of [param player] who moves about: a rival at war with them, or a roaming band.
static func _threatens(content: ContentDB, state: GameState, player: int, other: ArmyState) -> bool:
	if other.owner >= 0:
		return other.owner != player and Relations.at_war(content, state, player, other.owner)
	return other.band != null


## The enemies [param army]'s player can see near it now: they know of them when they plan.
static func known_near(content: ContentDB, state: GameState, army: ArmyState) -> Array[int]:
	var found: Array[int] = []
	for other: ArmyState in state.armies_on(army.pos.world):
		if _threatens(content, state, army.owner, other) and not Stealth.hidden_from(content, state, army.owner, other):
			found.append(other.id)
	return found


# --- Builders ---

## Drops finished plans and those that cannot be built any more, and starts the next one when [param army] stands there.
static func _ready_builder(content: ContentDB, state: GameState, army: ArmyState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	while not army.works.is_empty():
		var plan: BuildPlan = army.works[0]
		var site: SiteState = state.site_at(plan.pos)
		if site != null and site.owner == army.owner and site.def_id == plan.def_id:
			if site.building > 0:
				return events
			army.works.pop_front()
			continue
		var building: SiteDef = content.get_site(plan.def_id)
		var why: String = Lang.t("There is a site on this tile already.") if site != null else ""
		if why.is_empty() and army.pos.equals(plan.pos):
			army.waits = false
			why = BuildCommand.refusal_at(content, state, army.owner, plan.pos, building)
			if why.is_empty():
				events.append_array(BuildCommand.create(army.owner, army.id, plan.def_id).apply(content, state))
				return events
		if why.is_empty():
			return events
		army.works.pop_front()
		events.append(GameEvent.make(GameEvent.BUILD_PLAN_DROPPED, {"player": army.owner, "army": army.id, "def": plan.def_id, "pos": plan.pos.to_dict(), "why": why}))
	return events


## Starts the first plan of builder [param army] at once when they stand there ([PlanBuildingCommand]).
static func start_here(content: ContentDB, state: GameState, army: ArmyState) -> Array[GameEvent]:
	if army.works.is_empty() or not army.works[0].pos.equals(army.pos) or at_work(content, state, army):
		return []
	return _ready_builder(content, state, army)
