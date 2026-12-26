class_name Alarm
extends RefCounted
## NPC factions that defend their land together ([member RealmDef.within]). An enemy on the move near one of their sites, or who fought them this month, calls
## every patrol and band of soldiers around. They do not run at it one by one:
##
## - when those who can strike this month are strong enough together, they all attack at once;
## - else they gather at their site nearest to the enemy, and wait there until enough of them are there. Not more go than it takes;
## - when nobody strong enough came after some months ([member RealmDef.patience]), they go back to their patrols. They still strike when the enemy comes
##   within reach of enough of them.
##
## The guards of the sites themselves stay at their posts. Whoever is called ([member PlayerState.called]) does nothing else that month.

## More go than are needed, by this much, in case some are held up.
const SPARE: float = 1.25


## [param fought]: what happened in this month's battles.
static func month_passed(content: ContentDB, state: GameState, fought: Array[GameEvent]) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for player: PlayerState in state.players:
		var faction: FactionDef = content.get_faction(player.faction_id) if player.npc and not player.eliminated and not player.fallen else null
		if faction == null or faction.realm == null or faction.realm.within <= 0:
			continue
		var threats: Array[WorldPos] = _threats(content, state, player, faction.realm, fought)
		var still: Dictionary[int, bool] = {}
		for at: WorldPos in threats:
			events.append_array(_answer(content, state, player, faction.realm, at, still))
		for army_id: int in player.alarms.keys():
			if not still.has(army_id):
				player.alarms.erase(army_id)
	return events


## Where enemies stand that they know of: near one of their sites, or after a battle with them. The nearest to a site first.
static func _threats(content: ContentDB, state: GameState, player: PlayerState, realm: RealmDef, fought: Array[GameEvent]) -> Array[WorldPos]:
	var found: Array[WorldPos] = []
	var known: Dictionary[Vector3i, bool] = {}
	var near: Dictionary[Vector3i, int] = {}
	var strikers: Dictionary[int, bool] = {}
	for event: GameEvent in fought:
		if event.type == GameEvent.BATTLE and DictRead.get_array(event.data, "owners").has(player.id):
			for army_id: int in DictRead.get_array(event.data, "attackers"):
				strikers[army_id] = true
	var eyes: Eyes = null
	for army_id: int in strikers:
		var army: ArmyState = state.get_army(army_id)
		if army != null and _is_enemy(content, state, player, army) and not known.has(Pathfinder.node(army.pos)):
			known[Pathfinder.node(army.pos)] = true
			near[Pathfinder.node(army.pos)] = 0
			found.append(army.pos)
	for site: SiteState in state.sites_of(player.id):
		for army: ArmyState in state.armies_within(site.pos.world, Rect2i(site.pos.cell - Vector2i.ONE * realm.near, Vector2i.ONE * (realm.near * 2 + 1))):
			if not _is_enemy(content, state, player, army) or at_home(state, army):
				continue
			var node: Vector3i = Pathfinder.node(army.pos)
			if known.has(node):
				near[node] = mini(near[node], Gatherers._gap(site.pos, army.pos))
				continue
			if eyes == null:
				eyes = Eyes.of_player(content, state, player)
			if eyes.sees_army(content, state, army):
				known[node] = true
				near[node] = Gatherers._gap(site.pos, army.pos)
				found.append(army.pos)
	found.sort_custom(func(a: WorldPos, b: WorldPos) -> bool:
		var first: Vector3i = Pathfinder.node(a)
		var second: Vector3i = Pathfinder.node(b)
		return near[first] < near[second] or (near[first] == near[second] and first < second))
	return found


## Whether [param army] stands on a place of its own side: guards at their posts threaten nobody.
static func at_home(state: GameState, army: ArmyState) -> bool:
	var site: SiteState = state.site_at(army.pos)
	return site != null and site.owner == army.owner


## Whether [param army] belongs to somebody they are at war with, or to a band of independents that are no animals.
static func _is_enemy(content: ContentDB, state: GameState, player: PlayerState, army: ArmyState) -> bool:
	if army.owner < 0:
		return army.band != null and not Bands.is_animals(content, army) and army.band.errand != BandState.LURED
	return army.owner != player.id and Relations.at_war(content, state, player.id, army.owner)


static func _answer(content: ContentDB, state: GameState, player: PlayerState, realm: RealmDef, at: WorldPos, still: Dictionary[int, bool]) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var foes: Array[ArmyState] = ConquestRules.hostile_armies_at(content, state, at, player.id)
	var helping: Array[ArmyState] = helpers(content, state, player, at, realm.within)
	if foes.is_empty() or helping.is_empty():
		return events
	var held: SiteState = state.site_at(at)
	var needed: float = realm.odds * (NpcFactions.power_of(content, foes) + ConquestRules.garrison_power(content, state, held, player.id)) \
		* ConquestRules.wall_factor(content, held)
	var first: int = foes[0].id
	var began: bool = not player.alarms.has(first)
	if began:
		player.alarms[first] = state.turn
	still[first] = true
	# Only as many as it takes, the nearest first.
	var group: Array[ArmyState] = []
	var together: float = 0.0
	for army: ArmyState in helping:
		if together < needed * SPARE:
			group.append(army)
			together += NpcFactions.power_of(content, [army])
	var reaches: Dictionary[int, Pathfinder.Reach] = {}
	var striking: Array[ArmyState] = []
	var strength: float = 0.0
	for army: ArmyState in group:
		if Gatherers._gap(army.pos, at) > army.ap + 1:
			continue
		reaches[army.id] = MovementRules.reach_of(content, state, army)
		if reaches[army.id].can_attack(Pathfinder.node(at)):
			striking.append(army)
			strength += NpcFactions.power_of(content, [army])
	if strength >= needed:
		for army: ArmyState in striking:
			player.called[army.id] = true
			_break_off(army)
			events.append_array(MoveCommand.create(player.id, army.id, at).apply(content, state))
		return events
	if state.turn - player.alarms[first] >= realm.patience:
		return events
	var rally: SiteState = null
	for site: SiteState in state.sites_of(player.id):
		if site.pos.world == at.world and (rally == null or Gatherers._gap(site.pos, at) < Gatherers._gap(rally.pos, at)):
			rally = site
	if rally == null:
		return events
	for army: ArmyState in group:
		player.called[army.id] = true
		_break_off(army)
		if not army.pos.equals(rally.pos):
			events.append_array(go(content, state, player, army, rally.pos))
	if began and foes[0].owner >= 0:
		events.append(GameEvent.make(GameEvent.ALARM_RAISED, {"faction": player.id, "against": foes[0].owner, "army": first, "pos": at.to_dict(),
			"site": rally.id, "bands": group.size()}))
	return events


## The armies of [param player] within [param tiles] of [param at] that can come, the nearest first: its patrols, and its bands of soldiers unless they
## are on a long way.
static func helpers(content: ContentDB, state: GameState, player: PlayerState, at: WorldPos, tiles: int) -> Array[ArmyState]:
	var faction: FactionDef = content.get_faction(player.faction_id)
	var kinds: Dictionary[String, bool] = {}
	for kind: FactionDef.Warband in faction.warbands:
		kinds[kind.band] = kind.watch
	var found: Array[ArmyState] = []
	for army: ArmyState in state.armies_within(at.world, Rect2i(at.cell - Vector2i.ONE * tiles, Vector2i.ONE * (tiles * 2 + 1))):
		if army.owner != player.id or army.attack_target != null or army.units.is_empty() or player.called.has(army.id):
			continue
		if player.patrols.has(army.id) or (army.band != null and kinds.has(army.band.def_id) and (kinds[army.band.def_id] or army.band.errand == BandState.REST)):
			found.append(army)
	found.sort_custom(func(a: ArmyState, b: ArmyState) -> bool:
		var first: int = Gatherers._gap(a.pos, at)
		var second: int = Gatherers._gap(b.pos, at)
		return first < second or (first == second and a.id < b.id))
	return found


## [param army] goes as near to [param goal] as it gets this month.
static func go(content: ContentDB, state: GameState, player: PlayerState, army: ArmyState, goal: WorldPos) -> Array[GameEvent]:
	if army.ap <= 0:
		return []
	var reach: Pathfinder.Reach = MovementRules.reach_of(content, state, army)
	var nodes: Array[Vector3i] = reach.costs.keys()
	nodes.sort()
	return NpcFactions.approach(content, state, player, army, reach, nodes, goal)


## It leaves the way it was going; afterwards it plans anew.
static func _break_off(army: ArmyState) -> void:
	if army.band != null:
		army.band.goal = null
		army.band.lose_way()
