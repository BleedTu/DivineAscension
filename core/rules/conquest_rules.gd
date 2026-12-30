class_name ConquestRules
extends RefCounted
## What happens when an army arrives somewhere: battles with whoever holds the tile, then capturing the site.
##
## Battles wait for the end of the month. An army ordered to attack ([MoveCommand]) stops next to its target;
## when the month ends, the orders are carried out, earliest first ([method resolve_attacks]):
## - All of one player's armies ordered to attack the same tile fight together, as one side.
## - The defenders are every army on the tile not owned by the attacker (their reinforcements included: a
##   player's armies that moved onto the tile during the month), plus a rival citadel's garrison.
## - A tile attacked by several players sees one battle per player, in order: each later attacker fights
##   whoever holds the tile after the earlier battles (the winner).
## - Carrying out an order means moving in: if nobody hostile is left there, the attackers simply move in.
## - An order whose armies are all gone by then is dropped.
## - (Roadmap: allies, who may join a friend's side instead of fighting the winner.)
##
## Rules after a battle:
## - Dead units are removed from their armies.
## - The beaten defenders are wiped out: their survivors scatter. Rebels flee to the others or go home ([method Rebellions.scatter]).
## - A beaten attacker keeps its survivors (routed ones included) on the tile it attacked from.
## - When an army's commander died, another commander in it takes over. Without one its survivors join the
##   commanders of their player who fought beside them and live, as far as those can lead them; the rest stand on
##   the battle's tile without a commander (where they attacked from, when they were beaten). Neutral armies need none.
## - Capturing a lair clears it: its owner-to-be gets the bounty and the lair becomes its cleared site. A camp
##   ([method SiteDef.is_camp]) stays what it is and pays only the first time: left without troops, its independents
##   come back ([Independents]).
## - Some sites (gates) cannot be held: entering them takes nothing.
## - A site with loot rolls its loot table the first time it is taken from the wild (see [Items]).
## - The winner of a battle takes the items of every army it destroyed; a dead wearer's items fall into its
##   army's baggage.
## - A site with a garrison (citadels) held by a rival is attacked, never just walked into: its garrison fights
##   for the owner beside any armies there. The garrison is not on the map and is whole again for the next battle.
## - A player whose army wins a battle against a unit holding a secret (data/units.json "secret", such as the
##   First Sinner) learns it, unless they know it already.


## Carries out this month's attack orders, earliest first, and clears them. Returns the events.
static func resolve_attacks(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var ordered: Array[ArmyState] = []
	ordered.assign(state.attacking_armies())
	ordered.sort_custom(func(a: ArmyState, b: ArmyState) -> bool: return a.attack_order < b.attack_order)
	# One wave per tile and player, in the order of the wave's first order.
	var waves: Array[Array] = []
	var wave_of: Dictionary[String, int] = {}
	for army: ArmyState in ordered:
		var key: String = "%s|%d" % [Pathfinder.node(army.attack_target), army.owner]
		if not wave_of.has(key):
			wave_of[key] = waves.size()
			waves.append([])
		waves[wave_of[key]].append(army.id)
	var ahead: Dictionary[int, ParallelBattles.Ahead] = ParallelBattles.fight(content, state, waves)
	for index: int in waves.size():
		var wave: Array = waves[index]
		var attackers: Array[ArmyState] = []
		var target: WorldPos = null
		for army_id: int in wave:
			var army: ArmyState = state.get_army(army_id)
			if army != null and army.attack_target != null:
				target = army.attack_target
				attackers.append(army)
		if attackers.is_empty():
			continue
		var wild_before: int = wild_left(content, state, target.world)
		events.append_array(attack(content, state, attackers, target, ahead[index] if ahead.has(index) else null))
		if wild_before > 0 and attackers[0].owner >= 0:
			events.append_array(tame(content, state, target.world, attackers[0].owner))
	for army: ArmyState in ordered + state.attacking_armies():
		# Setting it files the army anew: only for those who still have one.
		if army.attack_target != null and state.get_army(army.id) == army:
			army.attack_target = null
		army.attack_order = 0
	return events


## Fights the armies at [param target] with [param attackers] (one player's armies, already standing next to
## it). Returns the events; when the attackers win, the survivors have moved onto the tile and taken any site
## there. With nobody hostile left on the tile, they just move in. [param ahead]: this battle when it was already
## fought beside others ([ParallelBattles]).
static func attack(content: ContentDB, state: GameState, attackers: Array[ArmyState], target: WorldPos,
		ahead: ParallelBattles.Ahead = null) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var owner: int = attackers[0].owner
	var defenders: Array[ArmyState] = hostile_armies_at(content, state, target, owner)
	var garrison: ArmyState = garrison_army(content, state, state.site_at(target), owner)
	if defenders.is_empty() and garrison == null:
		for army: ArmyState in attackers:
			events.append_array(_move_in(content, state, army, target))
		return events
	var fighting: Array[ArmyState] = defenders.duplicate()
	if garrison != null:
		fighting.append(garrison)
	for defender: ArmyState in defenders:
		Vengeance.wronged(content, state, owner, defender.owner, target, defender)
	# A battle is a hostile act toward every player whose armies or garrison fight it.
	var struck: Array[int] = []
	for defender: ArmyState in fighting:
		if not struck.has(defender.owner):
			struck.append(defender.owner)
			var turned: GameEvent = Relations.hostile_act(content, state, owner, defender.owner, content.relation_battle)
			if turned != null:
				events.append(turned)
	var report: Battle.Report = null
	var data: Dictionary = {}
	if ahead != null and ParallelBattles.take(ahead, attackers, fighting):
		report = ahead.report
		data = ahead.data
	else:
		report = Battle.fight(content, battle_rng(state, target, attackers[0].id), attackers, fighting,
			Battle.Setting.at(content, state, target, attackers))
		data = report.to_dict()
	data["pos"] = target.to_dict()
	data["attacker"] = attackers[0].id
	var attacker_ids: Array[int] = []
	var leaders: Array[int] = []
	for army: ArmyState in attackers:
		attacker_ids.append(army.id)
		leaders.append(army.leader_id)
	for army: ArmyState in defenders:
		if army.leader_id != 0:
			leaders.append(army.leader_id)
	data["attackers"] = attacker_ids
	data["leaders"] = leaders
	var spoils: Array[String] = []
	data["spoils"] = spoils
	events.append(GameEvent.make(GameEvent.BATTLE, data))
	if report.winner == Battle.ATTACKER:
		events.append_array(_learn_secrets(content, state, owner, defenders))
	Madness.keep_turned(content, attackers + fighting, report.turned)
	for turned: GameEvent in Offering.recognised(state, report.joined, attackers + fighting, report.dead, report.turned.keys()):
		events.append(turned)
	# Only those who fought can have fallen, been wounded or learned something.
	var fought: Array[ArmyState] = []
	for army: ArmyState in attackers + defenders:
		if state.get_army(army.id) == army and not fought.has(army):
			fought.append(army)
	fought.sort_custom(func(a: ArmyState, b: ArmyState) -> bool: return a.id < b.id)
	var won: bool = report.winner == Battle.ATTACKER
	events.append_array(Horde.after_battle(content, state, attackers if won else defenders, defenders if won else attackers, report.dead))
	for army: ArmyState in fought:
		for unit: UnitState in army.units:
			if Ships.is_ship(content, unit.def_id) and report.dead.has(unit.id):
				events.append(Ships.sink(content, state, army.owner, army.pos, unit.def_id))
	events.append_array(Cult.after_battle(content, state, attackers if won else defenders, defenders if won else attackers, report.dead))
	_remove_dead(fought, report)
	for army: ArmyState in fought:
		Veil.lift(content, state, army)
	Wounds.apply(content, fought, report.wounds)
	Experience.apply(content, state, fought, report.experience)
	events.append_array(_regroup(content, state, attackers))
	if report.winner == Battle.DEFENDER:
		events.append_array(_regroup(content, state, defenders))
	if report.winner == Battle.ATTACKER:
		var taker: ArmyState = _first_standing(state, attackers)
		for defender: ArmyState in defenders:
			events.append_array(Ships.take_over(content, state, defender, owner))
			if taker != null:
				events.append_array(_loot(content, state, defender, taker, spoils))
			events.append_array(Rebellions.scatter(content, state, defender, owner))
			events.append(_destroy(state, defender, "defeated"))
	else:
		for defender: ArmyState in defenders:
			if state.get_army(defender.id) != null and _lost_commander(defender) and (defender.leader_id != 0 or defender.is_empty()):
				events.append(leave_behind(state, defender))
	for army: ArmyState in attackers:
		if state.get_army(army.id) == null or not _lost_commander(army):
			continue
		if army.is_empty() and report.winner == Battle.DEFENDER:
			# Wiped out: the defenders take what the army carried.
			var holder: ArmyState = _first_standing(state, defenders)
			if holder != null:
				events.append_array(_loot(content, state, army, holder, spoils))
		var left: GameEvent = leave_behind(state, army)
		if report.winner == Battle.ATTACKER and left.type == GameEvent.ARMY_LEADERLESS:
			left.data["pos"] = target.to_dict()
		events.append(left)
	if report.winner == Battle.ATTACKER:
		# Those with a commander first: they take the site and what is found there.
		for led: bool in [true, false]:
			for army: ArmyState in attackers:
				if state.get_army(army.id) != null and army.leaderless() != led:
					events.append_array(_move_in(content, state, army, target))
	Offering.settle(content, state, report.joined)
	return events


## What becomes of those of [param armies] (one side of a battle) whose commander died in it: the best other commander
## in the army takes over, else its survivors join the living commanders of their player among [param armies], as many
## as those can lead, with the army's baggage. An army all of whose survivors joined is gone.
static func _regroup(content: ContentDB, state: GameState, armies: Array[ArmyState]) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for army: ArmyState in armies:
		if army.owner < 0 or army.leader_id == 0 or army.is_empty() or not _lost_commander(army):
			continue
		var told: Dictionary = {"army": army.id, "owner": army.owner, "pos": army.pos.to_dict(), "joined": 0, "leader": ""}
		var next: UnitDef = null
		for unit: UnitState in army.units:
			var def: UnitDef = content.get_unit(unit.def_id)
			if def != null and def.commander and (next == null or def.leadership > next.leadership):
				next = def
				army.leader_id = unit.id
		if next != null:
			told["leader"] = next.id
			events.append(GameEvent.make(GameEvent.ARMY_REGROUPED, told))
			continue
		var joined: int = 0
		var first: ArmyState = null
		for friend: ArmyState in armies:
			if friend == army or friend.owner != army.owner or friend.leaderless() or army.is_empty():
				continue
			var room: int = Leadership.room(content, friend)
			var staying: Array[UnitState] = []
			var moved: Dictionary[int, bool] = {}
			for unit: UnitState in army.units:
				var points: int = Leadership.points_of(content.get_unit(unit.def_id))
				if points > room or Ships.is_ship(content, unit.def_id):
					staying.append(unit)
					continue
				room -= points
				moved[unit.id] = true
				friend.units.append(unit)
			if moved.is_empty():
				continue
			first = friend if first == null else first
			joined += moved.size()
			army.units = staying
			var kept: Array[ItemState] = []
			for item: ItemState in army.items:
				(friend.items if moved.has(item.bearer) else kept).append(item)
			army.items = kept
		if joined == 0:
			continue
		var worn: Array[ItemState] = army.items.filter(func(item: ItemState) -> bool: return item.bearer != ItemState.BAGGAGE)
		army.items = army.items.filter(func(item: ItemState) -> bool: return item.bearer == ItemState.BAGGAGE)
		Items.loot(content, army, first)
		army.items = worn
		told["joined"] = joined
		events.append(GameEvent.make(GameEvent.ARMY_REGROUPED, told))
		if army.is_empty():
			state.remove_army(army.id)
	return events


## [param army] steps onto [param target] (next to it, or through its gate) and takes any site there.
static func _move_in(content: ContentDB, state: GameState, army: ArmyState, target: WorldPos) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	if Ships.on_water(content, state, target):
		# Nobody walks on the water: they stay on the shore, or where their ship went down.
		if Ships.needs(content, army) > Ships.places(content, army):
			return events
	elif army.leaderless() and Ships.places(content, army) > 0 and not Pirates.are(content, army):
		return events
	else:
		Ships.leave(content, state, army)
	var from: WorldPos = army.pos.duplicate_pos()
	army.pos = target.duplicate_pos()
	events.append(GameEvent.make(GameEvent.ARMY_MOVED, {"army": army.id, "from": from.to_dict(), "to": target.to_dict(), "path": [[target.cell.x, target.cell.y, target.world]]}))
	if from.world != target.world:
		events.append(gate_crossed(army, from.world))
	events.append_array(Ships.board(content, state, army))
	events.append_array(enter(content, state, army))
	return events


## Whether [param site] has a garrison that would fight a player [param attacker] (one that may attack its owner).
static func garrisoned_against(content: ContentDB, state: GameState, site: SiteState, attacker: int) -> bool:
	if site == null or site.owner < 0 or site.unseen_by(attacker) or not Relations.can_attack(content, state, attacker, site.owner):
		return false
	var def: SiteDef = content.get_site(site.def_id)
	return def != null and not def.garrison.is_empty()


## A stand-in army for [param site]'s garrison against [param attacker], for one battle; null when there is none.
## It is not added to the state. With [param preview] its units get made-up negative ids and the state is not
## touched at all (for showing it, not fighting).
static func garrison_army(content: ContentDB, state: GameState, site: SiteState, attacker: int, preview: bool = false) -> ArmyState:
	if not garrisoned_against(content, state, site, attacker):
		return null
	var army: ArmyState = ArmyState.new()
	army.id = -site.id
	army.owner = site.owner
	army.pos = site.pos.duplicate_pos()
	var def: SiteDef = content.get_site(site.def_id)
	for unit_id: String in def.garrison:
		for _i: int in def.garrison[unit_id]:
			army.units.append(UnitState.create(-1000 - army.size() if preview else state.new_id(), content.get_unit(unit_id)))
	return army


## Fighting value of [param site]'s garrison against [param attacker] (0 when none), without creating it.
static func garrison_power(content: ContentDB, state: GameState, site: SiteState, attacker: int) -> float:
	if not garrisoned_against(content, state, site, attacker):
		return 0.0
	var total: float = 0.0
	var def: SiteDef = content.get_site(site.def_id)
	for unit_id: String in def.garrison:
		var unit: UnitDef = content.get_unit(unit_id)
		if unit != null:
			total += unit.power() * def.garrison[unit_id]
	return total


## How much stronger the defenders of [param site] are behind its walls ([member BattleLayoutDef.worth]): 1 for no wall or site.
static func wall_factor(content: ContentDB, site: SiteState) -> float:
	var def: SiteDef = content.get_site(site.def_id) if site != null else null
	var layout: BattleLayoutDef = content.get_battle_layout(def.battle_layout) if def != null and site.building == 0 else null
	return layout.worth / 100.0 if layout != null else 1.0


## Takes the site under [param army], if any and not already its owner's. Clears lairs, destroys the camps of rebels. For independents: what a band does
## there ([Bands]). Builders take nothing.
static func enter(content: ContentDB, state: GameState, army: ArmyState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	if army.owner < 0:
		return Bands.arrive(content, state, army)
	if Builders.leads(content, army):
		return events
	var site: SiteState = state.site_at(army.pos)
	if site == null or site.unseen_by(army.owner) or site.owner == army.owner or not Relations.can_attack(content, state, army.owner, site.owner):
		return events
	var def: SiteDef = content.get_site(site.def_id)
	if def != null and not def.capturable:
		return events
	if Pirates.are(content, army):
		return Pirates.plunder(content, state, army, site)
	if def != null and def.plunder != null and not def.buried:
		return Treasures.take(content, state, army, site, def)
	var previous: int = site.owner
	if Vengeance.raids(content, state, army):
		return Vengeance.plunder(content, state, army, site)
	Vengeance.wronged(content, state, army.owner, previous, site.pos)
	var turned: GameEvent = Relations.hostile_act(content, state, army.owner, previous, content.relation_site_taken)
	if turned != null:
		events.append(turned)
	if def != null and def.id == content.rebellions.camp and state.players[army.owner].faction_id != content.rebellions.faction:
		state.remove_site(site.id)
		events.append(GameEvent.make(GameEvent.REBEL_CAMP_DESTROYED, {"player": army.owner, "by": previous, "pos": army.pos.to_dict()}))
		return events
	var loot_event: GameEvent = null
	if def != null and (previous == GameState.NOBODY or Pirates.is_seat(content, state, previous)) and not def.loot.is_empty() and not site.looted:
		site.looted = true
		if state.rng.range_int(1, 100) <= def.loot_chance + (Director.luck_of(content, state, army.owner) if def.loot_chance > 0 else 0):
			loot_event = Items.find(content, state, army, def.loot, "site")
	if def != null and def.is_lair and not (site.cleared or previous >= 0):
		var player: PlayerState = state.players[army.owner]
		Economy.add(player, def.bounty)
		events.append(GameEvent.make(GameEvent.LAIR_CLEARED, {"site": site.id, "player": army.owner, "bounty": def.bounty.duplicate()}))
		if loot_event != null:
			events.append(loot_event)
		if def.is_camp():
			site.cleared = true
		elif def.cleared_into.is_empty():
			state.remove_site(site.id)
			return events
		else:
			site.def_id = def.cleared_into
	site.lair_age = 0
	var eggs: GameEvent = Hive.take_eggs(state, site, army)
	Broods.forget(site)
	var freed: GameEvent = Horde.set_free(state, site.captives, site.pos, previous, army.owner) if not site.captives.is_empty() else null
	var fled: GameEvent = Settlers.flee(content, state, site, army)
	site.owner = army.owner
	events.append(GameEvent.make(GameEvent.SITE_CAPTURED, {"site": site.id, "player": army.owner, "from": previous}))
	var ban: GameEvent = Merchants.taken(content, state, site, previous, army.owner)
	if ban != null:
		events.append(ban)
	events.append_array(Cult.after_conquest(content, state, army, site))
	if eggs != null:
		events.append(eggs)
	if fled != null:
		events.append(fled)
	if freed != null:
		events.append(freed)
	var hidden: GameEvent = Relics.found(content, state, army, site)
	if hidden != null:
		events.append(hidden)
	if loot_event != null and not events.has(loot_event):
		events.append(loot_event)
	return events


## [param player_id] learns the secrets held by any unit of the beaten [param armies]. Returns the events.
static func _learn_secrets(content: ContentDB, state: GameState, player_id: int, armies: Array[ArmyState]) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	if player_id < 0:
		return events
	var player: PlayerState = state.players[player_id]
	for beaten: ArmyState in armies:
		for unit: UnitState in beaten.units:
			var def: UnitDef = content.get_unit(unit.def_id)
			if def == null or def.secret.is_empty() or player.secrets.has(def.secret):
				continue
			player.secrets.append(def.secret)
			events.append(GameEvent.make(GameEvent.SECRET_LEARNED, {"player": player_id, "secret": def.secret, "unit": def.id}))
	return events


## The event for [param army] having come through a gate from world [param from_world].
static func gate_crossed(army: ArmyState, from_world: int) -> GameEvent:
	return GameEvent.make(GameEvent.GATE_CROSSED, {"army": army.id, "owner": army.owner, "from": from_world, "to": army.pos.world})


## Armies on [param pos] that [param owner] may attack ([method Relations.can_attack]: not its own, not its
## friends' or allies'; independents always). Ships with nobody aboard are no enemies ([Ships]).
static func hostile_armies_at(content: ContentDB, state: GameState, pos: WorldPos, owner: int) -> Array[ArmyState]:
	var found: Array[ArmyState] = []
	for army: ArmyState in state.armies_at(pos):
		if Relations.can_attack(content, state, owner, army.owner) and not Ships.adrift(content, army):
			found.append(army)
	return found


## Wild things left on every world together.
static func wild_left_everywhere(content: ContentDB, state: GameState) -> int:
	var total: int = 0
	for world: int in state.worlds.size():
		total += wild_left(content, state, world)
	return total


## A WORLD_TAMED event when [param player] just cleared the last wild thing on [param world], the first time only.
static func tame(content: ContentDB, state: GameState, world: int, player: int) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	if not state.worlds[world].tamed and wild_left(content, state, world) == 0:
		state.worlds[world].tamed = true
		events.append(GameEvent.make(GameEvent.WORLD_TAMED, {"world": world, "player": player}))
	return events


## Neutral armies plus lairs nobody holds on a world. Zero means the world is tamed. Wild animals do not count. Lairs that can never be
## cleared (not capturable, like the Pit of the First Sinner) and whoever stands on them do not count.
static func wild_left(content: ContentDB, state: GameState, world: int) -> int:
	var total: int = 0
	var eternal: Dictionary[Vector2i, bool] = {}
	for site: SiteState in state.sites_on(world):
		var def: SiteDef = content.get_site(site.def_id)
		if def != null and def.is_lair:
			if def.capturable:
				total += 1 if site.owner < 0 else 0
			else:
				eternal[site.pos.cell] = true
	for army: ArmyState in state.armies_on(world):
		if army.owner == GameState.NEUTRAL and not Bands.is_animals(content, army) and (eternal.is_empty() or not eternal.has(army.pos.cell)):
			total += 1
	return total


## [param to] takes what [param from] carried; an ITEM_FOUND event per item. The items' def ids are added to
## [param spoils].
static func _loot(content: ContentDB, state: GameState, from: ArmyState, to: ArmyState, spoils: Array[String]) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	if from.band != null and to.owner >= 0 and not from.band.goods.is_empty():
		# What gatherers, caravans and settlers carried.
		if Pirates.are(content, to):
			# They bring it home first: who beats them on the way has it.
			Pirates.carry(to, from.band.goods)
		else:
			Economy.add(state.players[to.owner], from.band.goods)
		events.append(GameEvent.make(GameEvent.BAND_ROBBED, {"player": to.owner, "band": from.band.def_id, "goods": from.band.goods.duplicate(),
			"home": from.band.home}))
		from.band.goods.clear()
	var taken: Array[ItemState] = from.items.duplicate()
	Items.loot(content, from, to)
	for item: ItemState in taken:
		if item.bound:
			continue
		spoils.append(item.def_id)
		if to.owner >= 0:
			events.append(Items.found_event(to, item, "loot"))
	return events


## The random stream of the battle [param attacker_id] starts at [param target] this month: its own, seeded
## from the game's seed, the month, the place and the attacker, so a battle comes out the same however many
## battles were fought before it or beside it ([ParallelBattles]).
static func battle_rng(state: GameState, target: WorldPos, attacker_id: int) -> GameRng:
	return state.rng.derived(["battle", state.turn, target.world, target.cell.x, target.cell.y, attacker_id])


static func _first_standing(state: GameState, armies: Array[ArmyState]) -> ArmyState:
	for candidate: ArmyState in armies:
		if state.get_army(candidate.id) != null and not _lost_commander(candidate):
			return candidate
	for candidate: ArmyState in armies:
		if state.get_army(candidate.id) != null and not candidate.is_empty():
			return candidate
	return null


static func _remove_dead(fought: Array[ArmyState], report: Battle.Report) -> void:
	var dead: Dictionary[int, bool] = {}
	for unit_id: int in report.dead:
		dead[unit_id] = true
	for army: ArmyState in fought:
		var survivors: Array[UnitState] = []
		for unit: UnitState in army.units:
			if not dead.has(unit.id):
				survivors.append(unit)
		army.units = survivors
		Items.drop_from_dead(army)


## A player army is lost when its leading commander is gone; neutral armies only when nobody is left.
static func _lost_commander(army: ArmyState) -> bool:
	if army.is_empty():
		return true
	if army.owner == GameState.NEUTRAL:
		return false
	for unit: UnitState in army.units:
		if unit.id == army.leader_id:
			return false
	return true


## An army whose commander fell: gone if nobody is left, otherwise its survivors stay on its tile as
## leaderless troops (they keep what they carry).
static func leave_behind(state: GameState, army: ArmyState) -> GameEvent:
	if army.is_empty() or army.owner < 0:
		return _destroy(state, army, "leaderless")
	army.leader_id = 0
	army.spend_all()
	army.attack_target = null
	army.attack_order = 0
	return GameEvent.make(GameEvent.ARMY_LEADERLESS, {"army": army.id, "owner": army.owner, "pos": army.pos.to_dict(),
		"count": army.size()})


static func _destroy(state: GameState, army: ArmyState, reason: String) -> GameEvent:
	state.remove_army(army.id)
	return GameEvent.make(GameEvent.ARMY_DESTROYED, {"army": army.id, "owner": army.owner, "reason": reason, "pos": army.pos.to_dict()})
