class_name ConquestBot
extends RefCounted
## A simple AI that expands: it recruits at its citadels and sends armies after the most worthwhile target
## they can beat, on any world it can reach through gates: free sites first, then guarded sites, lairs and the
## guards of gates. Weak armies wait at home for recruits.
##
## Responsible for: playing a whole turn for one player through ordinary commands (no special access).
## It is the Phase 1 rival and drives the "tame one world" gate test. The full AI arrives in Phase 3.

## An army attacks only when it is this many times stronger than the target (by [method army_power]).
const SAFETY: float = 1.6
## Big enough to search the whole map in one pathfinding pass.
const WHOLE_MAP: int = 100000
## Armies the bot aims for: a base number plus one per this many sites held, up to a cap. It recruits a
## commander when below that and rich enough; new commanders gather troops at home until they can win.
const BASE_ARMIES: int = 2
const SITES_PER_ARMY: int = 5
const MAX_ARMIES: int = 6


## Plays [param player_id]'s turn (recruiting and moving) and ends it. Returns everything that happened.
## [param attack_players]: whether rival players' armies count as targets (off in Phase 1).
static func play_turn(core: GameCore, player_id: int, attack_players: bool = false) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	events.append_array(_recruit(core, player_id))
	for army: ArmyState in core.state.armies_of(player_id):
		if core.state.get_army(army.id) != null:
			events.append_array(_move_army(core, player_id, army, attack_players))
	events.append_array(_recruit(core, player_id))
	events.append_array(core.submit(EndTurnCommand.create(player_id)).events)
	return events


## Plays every AI turn that is due, stopping at the next human player.
## Stops after one full round when every player is an AI, so an all-AI game cannot loop forever.
static func run_ai_turns(core: GameCore) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var turns_left: int = core.state.players.size()
	while core.state.current().is_ai and turns_left > 0:
		turns_left -= 1
		events.append_array(play_turn(core, core.state.current().id))
	return events


## Fighting value of an army: each unit's [method UnitDef.power], scaled by its remaining health.
static func army_power(content: ContentDB, army: ArmyState) -> float:
	var total: float = 0.0
	for unit: UnitState in army.units:
		var def: UnitDef = content.get_unit(unit.def_id)
		if def != null:
			total += def.power() * float(unit.hp) / float(def.hp)
	return total


static func _recruit(core: GameCore, player_id: int) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var state: GameState = core.state
	var player: PlayerState = state.players[player_id]
	var faction: FactionDef = core.content.get_faction(player.faction_id)
	for site: SiteState in state.sites_of(player_id):
		var site_def: SiteDef = core.content.get_site(site.def_id)
		if site_def == null or not site_def.recruit:
			continue
		while site.slots_left(site_def.recruit_slots, state.turn) > 0:
			var leaderless: bool = state.armies_of(player_id).is_empty()
			var choice: String = _commander_choice(core, faction, player, leaderless)
			if choice.is_empty() and RecruitCommand.army_here(state, site, player_id) != null:
				choice = _best_troop(core, faction, player)
			if choice.is_empty():
				break
			var result: CommandResult = core.submit(RecruitCommand.create(player_id, site.id, choice))
			if not result.ok:
				break
			events.append_array(result.events)
	return events


## A commander to recruit: always when [param needed] and affordable, otherwise only when rich and short of armies.
static func _commander_choice(core: GameCore, faction: FactionDef, player: PlayerState, needed: bool) -> String:
	if not needed and core.state.armies_of(player.id).size() >= wanted_armies(core.state, player.id):
		return ""
	for unit_id: String in faction.recruits:
		var def: UnitDef = core.content.get_unit(unit_id)
		if def == null or not def.commander:
			continue
		var reserve: Dictionary[String, int] = {}
		for resource_id: String in def.cost:
			reserve[resource_id] = def.cost[resource_id] * (1 if needed else 3)
		if Economy.can_afford(player, reserve):
			return unit_id
	return ""


## The affordable troop group with the most fighting power.
static func _best_troop(core: GameCore, faction: FactionDef, player: PlayerState) -> String:
	var best: String = ""
	var best_power: float = 0.0
	for unit_id: String in faction.recruits:
		var def: UnitDef = core.content.get_unit(unit_id)
		if def == null or def.commander or not Economy.can_afford(player, def.cost):
			continue
		var group_power: float = def.power() * def.recruit_count
		if group_power > best_power:
			best_power = group_power
			best = unit_id
	return best


static func _move_army(core: GameCore, player_id: int, army: ArmyState, attack_players: bool) -> Array[GameEvent]:
	if army.ap <= 0:
		return []
	var state: GameState = core.state
	var here: Vector3i = Pathfinder.node(army.pos)
	var far: Pathfinder.Reach = Pathfinder.reachable(MovementRules.graph_of(core.content, state), here, WHOLE_MAP,
		MovementRules.blocked_for(state, player_id))
	var target: Vector3i = _pick_target(core, player_id, army, far, attack_players)
	if target == here:
		return []
	var near: Pathfinder.Reach = core.reach_of(army.id)
	var goal: Vector3i = target
	if not near.can_reach(target) and not near.can_attack(target):
		# Walk as far along the long path as this month allows (through gates too).
		goal = here
		for step: Vector3i in far.path_to(target):
			if near.can_reach(step):
				goal = step
			else:
				break
	if goal == here:
		return []
	return core.submit(MoveCommand.create(player_id, army.id, Pathfinder.pos_of(goal))).events


## The best place to head for, on any world: the most valuable beatable target per action point of distance,
## or home to regroup.
static func _pick_target(core: GameCore, player_id: int, army: ArmyState, far: Pathfinder.Reach, attack_players: bool) -> Vector3i:
	var state: GameState = core.state
	var power: float = army_power(core.content, army)
	var here: Vector3i = Pathfinder.node(army.pos)
	var best: Vector3i = here
	var best_score: float = 0.0
	for site_id: int in state.site_ids_sorted():
		var site: SiteState = state.sites[site_id]
		if site.owner == player_id:
			continue
		var defenders: Array[ArmyState] = ConquestRules.hostile_armies_at(state, site.pos, player_id)
		var guard_power: float = 0.0
		var guarded_by_player: bool = false
		for defender: ArmyState in defenders:
			guard_power += army_power(core.content, defender)
			guarded_by_player = guarded_by_player or defender.owner >= 0
		if guarded_by_player and not attack_players:
			continue
		if site.owner >= 0 and not attack_players:
			continue
		if guard_power * SAFETY > power:
			continue
		var value: float = _site_value(core.content, state, site)
		if value <= 0.0 and defenders.is_empty():
			continue
		var distance: int = far.cost_to(Pathfinder.node(site.pos))
		if distance < 0:
			continue
		var score: float = (value + 5.0) / (1.0 + distance) / (1.0 + guard_power / 200.0)
		if score > best_score:
			best_score = score
			best = Pathfinder.node(site.pos)
	return _home(core, player_id, army, far) if best == here else best


## How many armies the bot wants with the sites it holds now.
static func wanted_armies(state: GameState, player_id: int) -> int:
	return mini(BASE_ARMIES + floori(float(state.sites_of(player_id).size()) / SITES_PER_ARMY), MAX_ARMIES)


## What taking [param site] is worth: its income (after its world's rules) and any bounty.
static func _site_value(content: ContentDB, state: GameState, site: SiteState) -> float:
	var def: SiteDef = content.get_site(site.def_id)
	if def == null:
		return 0.0
	var value: float = 0.0
	var paid: Dictionary[String, int] = WorldRules.site_income(content, state, site)
	for resource_id: String in paid:
		value += paid[resource_id] * 3.0
	for resource_id: String in def.bounty:
		value += def.bounty[resource_id]
	return value


## The nearest own recruiting site, where reinforcements arrive; the army's own place when none is reachable.
static func _home(core: GameCore, player_id: int, army: ArmyState, far: Pathfinder.Reach) -> Vector3i:
	var here: Vector3i = Pathfinder.node(army.pos)
	var best: Vector3i = here
	var best_distance: int = -1
	for site: SiteState in core.state.sites_of(player_id):
		var def: SiteDef = core.content.get_site(site.def_id)
		if def == null or not def.recruit:
			continue
		var at: Vector3i = Pathfinder.node(site.pos)
		if at == here:
			return here
		var distance: int = far.cost_to(at)
		if distance >= 0 and (best_distance < 0 or distance < best_distance):
			best_distance = distance
			best = at
	return best
