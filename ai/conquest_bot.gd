class_name ConquestBot
extends RefCounted
## The AI player. It casts rituals, recruits at its citadels and sends armies after the most worthwhile target
## they can beat, on any world it can reach through gates: guarded sites, lairs, gate guards, and (against
## rivals) their sites and armies. It defends its citadels from rival armies nearby. Against rivals it also
## plays for the ways to win (data/victory.json): it hunts units that hold secrets (the First Sinner), casts
## the ritual that opens the way to the Heavenly Origin once it knows it, goes for the sites a way to win needs,
## and takes such sites from a rival who is counting months toward winning. Weak armies wait at home for recruits.
##
## It never targets the armies or sites of a player it is friendly or allied with ([Relations]), and only armies
## of players who may attack it threaten its citadels; it does not declare war yet.
##
## Where a way over the sea is better it sails ([SeaPlanner]).
## In games with regions it also puts their people to work and has builders put up buildings ([LandPlanner]).
##
## Responsible for: playing a whole turn for one player through ordinary commands (no special access).
## It is the rival in a game against a human, and drives the tame and match balance checks.

## An army attacks only when it is this many times stronger than the target (by [method army_power]).
const SAFETY: float = 1.6
## Big enough to search the whole map in one pathfinding pass.
const WHOLE_MAP: int = 100000
## How many months of marching an army looks ahead for targets; only when nothing is worth going for in that
## range does it search the whole map (slow on big maps).
const SEARCH_MONTHS: int = 10
## Armies the bot aims for: a base number plus one per this many sites held, up to a cap. It recruits a
## commander when below that and rich enough; new commanders gather troops at home until they can win.
const BASE_ARMIES: int = 2
const SITES_PER_ARMY: int = 5
## What control gained at a site not taken yet counts, next to one the bot holds.
const NEXT_SITE: float = 0.25
const MAX_ARMIES: int = 6
## With this many armies full commanders at home are no reason to raise yet another one.
const MOST_ARMIES: int = MAX_ARMIES * 2
## At most this many go up among the drifting clouds: they may not find a way down for years, and what is left on the
## ground needs armies too.
const MAX_ALOFT: int = 3
## Once nothing wild is left on the world an army stands on, this many may be up there: the rest would only wait.
const MAX_ALOFT_TAMED: int = 6


## Ritual casts per army per turn, at most.
const CASTS_PER_TURN: int = 2
## A rival army this close (tiles, same world) to one of our citadels is a threat to it.
const THREAT_RANGE: int = 6
## Extra worth of a rival's citadel, of a site guarded by a unit holding a secret the bot does not know, of a
## site a way to win needs, and of such a site held by a rival counting months toward winning.
const CITADEL_VALUE: float = 120.0
const SECRET_VALUE: float = 250.0
const GOAL_VALUE: float = 200.0
const BREAK_GOAL_VALUE: float = 500.0
## Riding drifting clouds: how many months ahead a cloud's course is followed, what each month of riding
## counts against it (in tiles of distance), and no target meant.
const RIDE_MONTHS: int = 12
const RIDE_MONTH_COST: float = 0.7
const NOWHERE: Vector3i = Vector3i(-1, -1, -1)
## The most tiles of an island a ride aims for: the ones nearest the target.
const RIDE_ISLAND_MAX: int = 40
## Ritual scores: opening the way comes before anything else; healing a badly hurt army next.
const OPEN_WAY_SCORE: float = 3000.0
const HEAL_SCORE: float = 1000.0
## Destroying a camp for good, before anything else: left behind, its independents would only come back.
const RAZE_SCORE: float = 1000.0
## What an item that may lie in a place emptied once is worth to it.
const LOOT_VALUE: float = 40.0
## What a site with a trait (an inn, hot springs) is worth besides its income.
const TRAIT_VALUE: float = 8.0
## What taking back a site from rebels who fight the bot is worth besides, and destroying their camp.
const REBEL_VALUE: float = 40.0
const REBEL_CAMP_VALUE: float = 250.0


## Plays [param player_id]'s turn (items, rituals, recruiting and moving) and ends it. Returns everything that
## happened. [param attack_players]: whether rival players' sites and armies count as targets, and whether it
## plays for the ways to win (off when taming a world alone, so the game is not won before it is tamed).
## Commanders take in the player's leaderless troops standing on their tile, as many as they can lead.
static func _gather_leaderless(core: GameCore, player_id: int) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for band: ArmyState in core.state.armies_of(player_id, true):
		if not band.leaderless() or band.band != null:
			continue
		var post: SiteState = core.state.site_at(band.pos)
		if post != null and post.owner == player_id and post.building == 0 and core.content.get_site(post.def_id).crew >= band.size():
			# The soldiers of a tower stay ([Garrisons]).
			continue
		for army: ArmyState in core.state.armies_at(band.pos):
			if army.owner != player_id or army.leaderless() or army.attack_target != null:
				continue
			var room: int = Leadership.room(core.content, army)
			var units: Array[int] = []
			for unit: UnitState in band.units:
				var points: int = Leadership.points_of(core.content.get_unit(unit.def_id))
				if points <= room:
					room -= points
					units.append(unit.id)
			if not units.is_empty():
				events.append_array(core.submit(TransferUnitsCommand.create(player_id, band.id, army.id, units)).events)
			if core.state.get_army(band.id) == null:
				break
	return events


static func play_turn(core: GameCore, player_id: int, attack_players: bool = false) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	if core.state.is_over():
		return events
	events.append_array(_gather_leaderless(core, player_id))
	if core.state.regions:
		events.append_array(LandPlanner.open_sites(core, player_id, _threatened_home(core, player_id, _strongest_home(core, player_id))))
		events.append_array(LandPlanner.feed_armies_first(core, player_id))
		events.append_array(LandPlanner.rule_people(core, player_id))
		events.append_array(LandPlanner.make_room(core, player_id))
		_wanted = LandPlanner.spots(core, player_id)
		events.append_array(LandPlanner.direct_builders(core, player_id, _wanted))
		events.append_array(TradePlanner.outfit(core, player_id))
		events.append_array(PiratePlanner.deal(core, player_id))
	events.append_array(_equip_items(core, player_id))
	events.append_array(_cast_rituals(core, player_id, attack_players))
	events.append_array(_equip_items(core, player_id))
	events.append_array(_recruit(core, player_id))
	events.append_array(_serve_overlord(core, player_id))
	_remembering = true
	for army: ArmyState in _fighting(core, player_id):
		if core.state.get_army(army.id) != null:
			events.append_array(_leave_crew(core, player_id, army))
			events.append_array(_move_army(core, player_id, army, attack_players))
			events.append_array(_leave_crew(core, player_id, army))
	events.append_array(_man_walls(core, player_id))
	_forget()
	events.append_array(_recruit(core, player_id))
	_wanted.clear()
	events.append_array(core.submit(EndTurnCommand.create(player_id)).events)
	return events


## How near (tiles) an enemy army makes the bot think about its walls, and the share of an army's power that must be melee
## troops for a sortie, and of the enemy's that must be archers.
const WALL_WATCH: int = 6
const SORTIE_MELEE: float = 0.5
const SORTIE_ARCHERS: float = 0.5


## Armies behind their own walls charge out of the gate ([constant ArmyState.ORDER_SORTIE]) when they have the melee troops for it
## and the strongest enemy near is not stronger and mostly shoots; against others holding the wall is better.
static func _man_walls(core: GameCore, player_id: int) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for army: ArmyState in core.state.armies_of(player_id, true):
		var site: SiteState = core.state.site_at(army.pos)
		var order: String = ArmyState.ORDER_AUTO
		if site != null and site.owner == player_id and ConquestRules.wall_factor(core.content, site) > 1.0:
			var threat: float = 0.0
			var shooting: float = 0.0
			for foe: ArmyState in core.state.armies_within(army.pos.world, Rect2i(army.pos.cell - Vector2i.ONE * WALL_WATCH, Vector2i.ONE * (WALL_WATCH * 2 + 1))):
				if foe.owner != player_id and Relations.can_attack(core.content, core.state, foe.owner, player_id) \
						and not Veil.hides(core.content, core.state, foe):
					if _power_of(core, foe) > threat:
						threat = _power_of(core, foe)
						shooting = _part(core, foe, true)
			var own: float = _power_of(core, army)
			if _part(core, army, false) >= SORTIE_MELEE and shooting >= SORTIE_ARCHERS and threat <= own:
				order = ArmyState.ORDER_SORTIE
		if army.battle_order != order and (army.battle_order == ArmyState.ORDER_SORTIE or order == ArmyState.ORDER_SORTIE):
			var command: SetBattleOrderCommand = SetBattleOrderCommand.create(player_id, army.id, order, army.battle_focus)
			if command.validate(core.content, core.state).ok:
				events.append_array(core.submit(command).events)
	return events


## The share of [param army]'s troops, by power and without its commanders, who shoot, or ([param archers] false) who do not.
static func _part(core: GameCore, army: ArmyState, archers: bool) -> float:
	var all: float = 0.0
	var counted: float = 0.0
	for unit: UnitState in army.units:
		var def: UnitDef = core.content.get_unit(unit.def_id)
		if def == null or def.commander:
			continue
		all += def.power()
		counted += def.power() if def.shoots() == archers else 0.0
	return counted / maxf(all, 0.001)


# What could be built this turn ([LandPlanner]).
static var _wanted: Array[LandPlanner.Spot] = []


## An army leaves soldiers in a tower ([Garrisons]) only when this many troops stay with it, and walks at most this many months to
## one.
const CREW_SPARE: int = 15
const TOWER_MONTHS: int = 3


## How many soldiers [param site] still needs to stay there for good; 0 where none do.
static func _crew_missing(core: GameCore, player_id: int, site: SiteState) -> int:
	var def: SiteDef = core.content.get_site(site.def_id)
	if site.owner != player_id or site.building > 0 or def == null or def.crew <= 0:
		return 0
	return maxi(def.crew - Garrisons.staying(core.state, site), 0)


## The troops of [param army] who could stay in a tower, the weakest first.
static func _spare_troops(core: GameCore, army: ArmyState) -> Array[UnitState]:
	var found: Array[UnitState] = army.units.filter(func(unit: UnitState) -> bool: return not core.content.get_unit(unit.def_id).commander)
	found.sort_custom(func(a: UnitState, b: UnitState) -> bool:
		var of_a: float = core.content.get_unit(a.def_id).power()
		var of_b: float = core.content.get_unit(b.def_id).power()
		return of_a < of_b or (of_a == of_b and a.id < b.id))
	return found


## The nearest tower without its soldiers that [param army] can spare them for; [constant NOWHERE] for none.
static func _tower_goal(core: GameCore, player_id: int, army: ArmyState, far: Pathfinder.Reach) -> Vector3i:
	var best: Vector3i = NOWHERE
	var least: int = maxi(army.max_ap(core.content), 1) * TOWER_MONTHS + 1
	var spare: int = _spare_troops(core, army).size() - CREW_SPARE
	for site: SiteState in core.state.sites_of(player_id):
		var missing: int = _crew_missing(core, player_id, site)
		var cost: int = far.cost_to(Pathfinder.node(site.pos)) if missing > 0 and missing <= spare else -1
		if cost > 0 and cost < least:
			least = cost
			best = Pathfinder.node(site.pos)
	return best


## [param army] leaves the tower it stands at the soldiers it needs, when it can spare them.
static func _leave_crew(core: GameCore, player_id: int, army: ArmyState) -> Array[GameEvent]:
	if core.state.get_army(army.id) == null or army.leaderless():
		return []
	var site: SiteState = core.state.site_at(army.pos)
	var missing: int = _crew_missing(core, player_id, site) if site != null else 0
	var spare: Array[UnitState] = _spare_troops(core, army) if missing > 0 else ([] as Array[UnitState])
	if missing == 0 or spare.size() < missing + CREW_SPARE:
		return []
	var ids: Array[int] = []
	for index: int in missing:
		ids.append(spare[index].id)
	_powers.erase(army)
	return core.submit(TransferUnitsCommand.create(player_id, army.id, TransferUnitsCommand.LEAVE, ids)).events


## The armies of [param player_id] that can fight: all but its [Builders].
static func _fighting(core: GameCore, player_id: int) -> Array[ArmyState]:
	var found: Array[ArmyState] = []
	for army: ArmyState in core.state.armies_of(player_id):
		if not Builders.leads(core.content, army):
			found.append(army)
	return found


## The power of the player's strongest army at its home.
static func _strongest_home(core: GameCore, player_id: int) -> float:
	var home: SiteState = core.state.get_site(core.state.players[player_id].home_site)
	var most: float = 0.0
	if home != null:
		for army: ArmyState in core.state.armies_at(home.pos):
			if army.owner == player_id:
				most = maxf(most, army_power(core.content, army))
	return most


## Months of slack an AI senator leaves on its way to the Senate.
const SENATE_SLACK: int = 1


## Where an AI senator's leader goes when the Senate meets soon: the nearest free tile next to the Senate's
## sites it can reach in time, or where it stands when it is there already; [constant NOWHERE] otherwise.
static func _senate_goal(core: GameCore, player_id: int, army: ArmyState, far: Pathfinder.Reach) -> Vector3i:
	var player: PlayerState = core.state.players[player_id]
	var lord: PlayerState = Imperium.overlord(core.content, core.state, player)
	var faction: FactionDef = core.content.get_faction(player.faction_id)
	if lord == null or lord.senate_at <= core.state.turn:
		return NOWHERE
	var def: SenateDef = core.content.get_faction(lord.faction_id).senate
	var envoys: Array[ArmyState] = Senate.envoys(core.content, core.state, player)
	if def == null or envoys.is_empty() or envoys[0] != army or faction == null:
		return NOWHERE
	var here: Vector3i = Pathfinder.node(army.pos)
	if Senate.leader_at_senate(core.content, core.state, lord, def, player):
		return here
	var best: Vector3i = NOWHERE
	var best_cost: int = 0
	for pos: WorldPos in Senate.places_of(core.state, lord, def):
		for dx: int in [-1, 0, 1]:
			for dy: int in [-1, 0, 1]:
				var node: Vector3i = Vector3i(pos.cell.x + dx, pos.cell.y + dy, pos.world)
				var cost: int = far.cost_to(node)
				if cost >= 0 and core.state.site_at(Pathfinder.pos_of(node)) == null and (best == NOWHERE or cost < best_cost):
					best = node
					best_cost = cost
	if best == NOWHERE:
		return NOWHERE
	var months: int = ceili(best_cost / float(maxi(army.max_ap(core.content), 1))) + SENATE_SLACK
	return best if lord.senate_at - core.state.turn <= months else NOWHERE


## What a site the overlord's decree names is worth on top of its own value (doubled).
const DECREE_BONUS: float = 40.0
## How many of an army's strongest units get what its leader has no use for.
const ARMED: int = 8


## Whether a conquer decree of [param player_id]'s overlord names site [param site_id].
static func _decreed(core: GameCore, player_id: int, site_id: int) -> bool:
	var lord: PlayerState = Imperium.overlord(core.content, core.state, core.state.players[player_id])
	if lord == null:
		return false
	for decree: DecreeState in lord.decrees:
		if decree.kind == DecreesDef.CONQUER and decree.site == site_id:
			return true
	return false


## Gold an AI subject keeps back before it gives to or buys from its overlord.
const SERVICE_RESERVE: int = 300


## A subject of an NPC faction (the Senator) serves it: it buys an Imperial army when it is rich enough, asks
## for one when it may (both spend favor), and gives half of its gold above [constant SERVICE_RESERVE] for favor.
static func _serve_overlord(core: GameCore, player_id: int) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var player: PlayerState = core.state.players[player_id]
	var def: SubjectDef = Imperium.subject_def(core.content, player)
	if def == null or not Imperium.is_subject(core.content, core.state, player):
		return events
	var paying: ImperialCommand = ImperialCommand.create(player_id, Imperium.PAY)
	if paying.validate(core.content, core.state).ok:
		events.append_array(core.submit(paying).events)
	var gold: int = player.resources["gold"] if player.resources.has("gold") else 0
	var wanted: Array[ImperialCommand] = []
	if gold >= (def.buy_price["gold"] if def.buy_price.has("gold") else 0) + SERVICE_RESERVE:
		wanted.append(ImperialCommand.create(player_id, Imperium.BUY_ARMY))
	wanted.append(ImperialCommand.create(player_id, Imperium.ASK_ARMY))
	for command: ImperialCommand in wanted:
		if command.validate(core.content, core.state).ok:
			events.append_array(core.submit(command).events)
	gold = player.resources["gold"] if player.resources.has("gold") else 0
	var gift: int = floori((gold - SERVICE_RESERVE) / 200.0) * 100
	var giving: ImperialCommand = ImperialCommand.create(player_id, Imperium.GIVE_GOLD, gift)
	if giving.validate(core.content, core.state).ok:
		events.append_array(core.submit(giving).events)
	return events


## Plays every AI turn that is due, stopping at the next human player.
## Stops after one full round when every player is an AI, so an all-AI game cannot loop forever.
static func run_ai_turns(core: GameCore) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var turns_left: int = 0
	for seat: PlayerState in core.state.players:
		turns_left += 0 if seat.npc else 1
	var rivals: bool = core.state.contestants() > 1
	while core.state.current().is_ai and turns_left > 0 and not core.state.is_over():
		turns_left -= 1
		events.append_array(play_turn(core, core.state.current().id, rivals))
	return events


## Fighting value of an army: each unit's [method UnitDef.power], scaled by its remaining health.
static func army_power(content: ContentDB, army: ArmyState) -> float:
	var total: float = 0.0
	if army.asleep() and army.items.is_empty() and army.traits.is_empty():
		for squad: ArmyState.Squad in army.squads():
			var kind: UnitDef = content.get_unit(squad.def_id)
			var each: float = kind.power() * float(squad.hp) / float(kind.hp) * Provision.damage_percent(100) / 100.0 if kind != null else 0.0
			# One by one, as below: many small numbers added up are not quite their product.
			for _unit: int in squad.count if kind != null else 0:
				total += each
		return total
	for unit: UnitState in army.units:
		var def: UnitDef = Items.fighting_def(content, army, unit)
		if def != null:
			total += def.power() * float(unit.hp) / float(def.hp) * Provision.damage_percent(unit.fed) / 100.0
	return total


# What the bot worked out while moving its armies, which only its own orders change then: every army's power and
# whom it goes after. Each army it moves asks for the same ones again.
static var _remembering: bool = false
static var _powers: Dictionary[ArmyState, float] = {}
static var _willing_to: Dictionary[int, bool] = {}


static func _forget() -> void:
	_remembering = false
	_powers.clear()
	_willing_to.clear()


## Gives an order to move [param marching], forgetting what it can change: those armies (a site they take may
## hold something to wear) and the player's relations.
static func _march(core: GameCore, order: Command, marching: Array[ArmyState]) -> Array[GameEvent]:
	var events: Array[GameEvent] = core.submit(order).events
	for army: ArmyState in marching:
		_powers.erase(army)
	_willing_to.clear()
	return events


## [method army_power], remembered while the bot moves its armies.
static func _power_of(core: GameCore, army: ArmyState) -> float:
	if not _remembering:
		return army_power(core.content, army)
	if not _powers.has(army):
		_powers[army] = army_power(core.content, army)
	return _powers[army]


## Each army's leader puts on whatever in the baggage beats what it wears for that; what it leaves goes to the first of its strongest
## units with a free place.
static func _equip_items(core: GameCore, player_id: int) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for army: ArmyState in core.state.armies_of(player_id):
		var leader: UnitState = army.commander()
		if leader == null or army.items.is_empty():
			continue
		for item: ItemState in army.items.duplicate():
			var def: ItemDef = core.content.get_item(item.def_id)
			if item.bearer != ItemState.BAGGAGE or def == null:
				continue
			var wearer: UnitState = leader
			var place: int = _better_place(core.content, army, leader, def)
			if place < 0:
				for unit: UnitState in _strongest(core.content, army):
					place = Items.free_place(core.content, army, unit, def)
					wearer = unit
					if place >= 0:
						break
			if place < 0:
				continue
			var result: CommandResult = core.submit(EquipItemCommand.create(player_id, army.id, item.id, wearer.id, place))
			if result.ok:
				events.append_array(result.events)
	return events


## Where [param unit] would wear an item of kind [param def]: a free place, or that of the least worth there when this one is worth more;
## -1 for nowhere.
static func _better_place(content: ContentDB, army: ArmyState, unit: UnitState, def: ItemDef) -> int:
	var free: int = Items.free_place(content, army, unit, def)
	if free >= 0:
		return free
	var least: ItemState = null
	if Items.in_the_way(content, army, unit.id, def) == null:
		for worn: ItemState in Items.worn(content, army, unit.id, def.slot):
			if not worn.bound and (least == null or content.get_item(worn.def_id).value() < content.get_item(least.def_id).value()):
				least = worn
	return least.place if least != null and content.get_item(least.def_id).value() < def.value() else -1


## The [constant ARMED] strongest units of [param army] beside its leader.
static func _strongest(content: ContentDB, army: ArmyState) -> Array[UnitState]:
	var others: Array[UnitState] = army.units.filter(func(unit: UnitState) -> bool: return unit.id != army.leader_id)
	others.sort_custom(func(a: UnitState, b: UnitState) -> bool:
		var a_power: float = content.get_unit(a.def_id).power()
		var b_power: float = content.get_unit(b.def_id).power()
		return a_power > b_power or (a_power == b_power and a.id < b.id))
	return others.slice(0, ARMED)


## Casts rituals with every caster army: opening the way to another world when it knows how (and plays for
## the ways to win), healing when badly hurt, otherwise the best summon or item it can afford.
static func _cast_rituals(core: GameCore, player_id: int, ambitious: bool) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var state: GameState = core.state
	var player: PlayerState = state.players[player_id]
	var rituals: Array[RitualDef] = core.content.rituals_for(player.faction_id)
	for army: ArmyState in state.armies_of(player_id):
		for _cast: int in CASTS_PER_TURN:
			var choice: String = _ritual_choice(core, army, rituals, ambitious)
			if choice.is_empty():
				break
			var result: CommandResult = core.submit(CastRitualCommand.create(player_id, army.id, choice))
			if not result.ok:
				break
			events.append_array(result.events)
	return events


static func _ritual_choice(core: GameCore, army: ArmyState, rituals: Array[RitualDef], ambitious: bool) -> String:
	var best: String = ""
	var best_score: float = 0.0
	for ritual: RitualDef in rituals:
		# (Roadmap) the AI does not raise levies or cast other site-bound rituals yet.
		if not ritual.sites.is_empty() or ritual.kind == RitualDef.TRAVEL:
			continue
		if not CastRitualCommand.create(army.owner, army.id, ritual.id).validate(core.content, core.state).ok:
			continue
		var score: float = 0.0
		match ritual.kind:
			RitualDef.RAZE:
				score = RAZE_SCORE
			RitualDef.OPEN_WAY:
				score = OPEN_WAY_SCORE if ambitious else 0.0
			RitualDef.HEAL:
				score = HEAL_SCORE if _health_share(core.content, army) < 0.6 else 0.0
				# Treating lasting wounds is worth it once several units are crippled.
				if ritual.cures == "all" and Wounds.wounded_units(army, core.content, true).size() >= 3:
					score = maxf(score, HEAL_SCORE * 1.5)
			RitualDef.ITEM:
				score = _item_gain(core, army, ritual.item) * 15.0
			RitualDef.BESTOW:
				score = _trait_gain(core.content, army, ritual.trait_id)
			RitualDef.SUMMON:
				var unit: UnitDef = core.content.get_unit(ritual.unit)
				score = unit.power() * ritual.count if unit != null else 0.0
			RitualDef.CHANGE:
				score = 500.0
			RitualDef.SACRIFICE:
				# Only what costs no captives: those it turns into soldiers.
				score = 400.0 if ritual.others > 0 or not ritual.unit.is_empty() else 0.0
			RitualDef.TRAIN:
				var raw: UnitDef = core.content.get_unit(ritual.from)
				var trained: UnitDef = core.content.get_unit(ritual.unit)
				if raw != null and trained != null:
					score = (trained.power() - raw.power()) * ritual.trainees(army).size()
		if score > best_score:
			best_score = score
			best = ritual.id
	return best


## How much stronger [param army] gets with [param trait_id] (0 when it has it already or it does not help),
## in the same terms as a summoning's power.
static func _trait_gain(content: ContentDB, army: ArmyState, trait_id: String) -> float:
	if army.traits.has(trait_id) or content.get_trait(trait_id) == null:
		return 0.0
	var before: float = army_power(content, army)
	var trial: ArmyState = ArmyState.from_dict(army.to_dict())
	trial.traits[trait_id] = Traits.FOREVER
	return maxf(army_power(content, trial) - before, 0.0)


## How much better the leader of [param army] gets wearing a new [param item_id] (0 when it would not).
static func _item_gain(core: GameCore, army: ArmyState, item_id: String) -> float:
	var def: ItemDef = core.content.get_item(item_id)
	var leader: UnitState = army.commander()
	if def == null or leader == null:
		return 0.0
	var place: int = _better_place(core.content, army, leader, def)
	if place < 0:
		return 0.0
	var worn: ItemState = Items.worn_in(core.content, army, leader.id, def.slot, place)
	var worn_def: ItemDef = core.content.get_item(worn.def_id) if worn != null else null
	return maxf(def.value() - (worn_def.value() if worn_def != null else 0.0), 0.0)


static func _health_share(content: ContentDB, army: ArmyState) -> float:
	var hp: int = 0
	var full: int = 0
	for unit: UnitState in army.units:
		var def: UnitDef = content.get_unit(unit.def_id)
		if def != null:
			hp += unit.hp
			full += def.hp
	return float(hp) / float(maxi(full, 1))


static func _recruit(core: GameCore, player_id: int) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var state: GameState = core.state
	var player: PlayerState = state.players[player_id]
	var faction: FactionDef = core.content.get_faction(player.faction_id)
	for site: SiteState in state.sites_of(player_id):
		var site_def: SiteDef = core.content.get_site(site.def_id)
		var slots: int = RecruitCommand.slots_at(core.content, state, site)
		if slots <= 0:
			continue
		if not site_def.recruit:
			events.append_array(_recruit_in_town(core, faction, player, site, slots))
			continue
		if site.slots_left(slots, state.turn) > 0 and not _threatened_home(core, player_id, _strongest_home(core, player_id)):
			events.append_array(LandPlanner.raise_builder(core, player_id, site, _wanted))
		events.append_array(_hire_commander(core, player, site, _full_here(core, faction, player, site)))
		while site.slots_left(slots, state.turn) > 0:
			var leaderless: bool = _fighting(core, player_id).is_empty()
			var choice: String = _commander_choice(core, faction, player, leaderless)
			if choice.is_empty() and RecruitCommand.army_here(state, site, player_id, core.content) != null:
				# Commanders here full: a new commander first, who then leads the next troops.
				var full: bool = _full_here(core, faction, player, site)
				choice = _commander_choice(core, faction, player, true) if full else _best_troop(core, faction, player)
				var troop: UnitDef = core.content.get_unit(choice)
				if troop != null and not troop.commander \
						and Leadership.army_with_room(core.content, state, site.pos, player_id, Leadership.points_of(troop) * troop.recruit_count) == null:
					# It keeps its money rather than raise guards nobody leads.
					break
			if choice.is_empty() or not _people_for(core, player, site, core.content.get_unit(choice)):
				break
			var result: CommandResult = core.submit(RecruitCommand.create(player_id, site.id, choice))
			if not result.ok:
				break
			events.append_array(result.events)
	return events


## Troops from a town, for a commander there who can lead them.
static func _recruit_in_town(core: GameCore, faction: FactionDef, player: PlayerState, site: SiteState, slots: int) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	while site.slots_left(slots, core.state.turn) > 0:
		var troop: UnitDef = core.content.get_unit(_best_troop(core, faction, player))
		if troop == null or not _people_for(core, player, site, troop) \
				or Leadership.army_with_room(core.content, core.state, site.pos, player.id, Leadership.points_of(troop) * troop.recruit_count) == null:
			break
		var result: CommandResult = core.submit(RecruitCommand.create(player.id, site.id, troop.id))
		if not result.ok:
			break
		events.append_array(result.events)
	return events


## Whether the region of [param site] can spare the people for a group of [param unit]; in danger all of them.
static func _people_for(core: GameCore, player: PlayerState, site: SiteState, unit: UnitDef) -> bool:
	return Population.race_of(core.content, unit).is_empty() or LandPlanner.can_spare(core, site.pos, unit.recruit_count) \
		or _threatened_home(core, player.id, _strongest_home(core, player.id))


## Whether the player's commanders on [param site] have no room left for the troops it would recruit next, and
## another may be raised for them ([constant MOST_ARMIES]).
static func _full_here(core: GameCore, faction: FactionDef, player: PlayerState, site: SiteState) -> bool:
	if RecruitCommand.army_here(core.state, site, player.id, core.content) == null \
			or _fighting(core, player.id).size() >= MOST_ARMIES:
		return false
	var troop: UnitDef = core.content.get_unit(_best_troop(core, faction, player))
	var points: int = Leadership.points_of(troop) * troop.recruit_count if troop != null else 1
	return Leadership.army_with_room(core.content, core.state, site.pos, player.id, maxi(points, 1)) == null


## Hires a commander from this month's mercenary offers at [param site] when short of armies (always when it has
## none, or when the commanders there are [param full]) and it can afford it, as it would recruit one
## ([method _commander_choice]). At most one a month.
static func _hire_commander(core: GameCore, player: PlayerState, site: SiteState, full: bool = false) -> Array[GameEvent]:
	var needed: bool = _fighting(core, player.id).is_empty() or full
	if not needed and _fighting(core, player.id).size() >= wanted_armies(core.state, player.id):
		return []
	for offer_id: String in player.offers:
		var offer: MercenaryDef = core.content.get_mercenary(offer_id)
		var def: UnitDef = core.content.get_unit(offer.unit) if offer != null else null
		if def == null or not def.commander or not offer.race.is_empty():
			continue
		var reserve: Dictionary[String, int] = {}
		var price: Dictionary[String, int] = Mercenaries.terms(core.content, core.state, player.id, offer).cost()
		for resource_id: String in price:
			reserve[resource_id] = price[resource_id] * (1 if needed else 3)
		if not Economy.can_afford(player, reserve):
			continue
		var result: CommandResult = core.submit(HireMercenaryCommand.create(player.id, offer_id, site.id))
		if result.ok:
			return result.events
	return []


## A commander to recruit: always when [param needed] and affordable, otherwise only when rich and short of armies.
static func _commander_choice(core: GameCore, faction: FactionDef, player: PlayerState, needed: bool) -> String:
	if not needed and _fighting(core, player.id).size() >= wanted_armies(core.state, player.id):
		return ""
	for unit_id: String in faction.recruits:
		var def: UnitDef = core.content.get_unit(unit_id)
		if def == null or not def.commander or def.builder or RecruitCommand.unique_taken(core.state, player.id, def):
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
	var saved: Dictionary[String, int] = LandPlanner.saving(core, player.id, _wanted)
	for unit_id: String in faction.recruits:
		var def: UnitDef = core.content.get_unit(unit_id)
		if def == null or def.commander or not _affords(player, def.cost, saved):
			continue
		var group_power: float = def.power() * def.recruit_count
		if group_power > best_power:
			best_power = group_power
			best = unit_id
	return best


## Whether [param player] can pay [param cost] and still have [param saved].
static func _affords(player: PlayerState, cost: Dictionary[String, int], saved: Dictionary[String, int]) -> bool:
	for resource_id: String in cost:
		if (player.resources[resource_id] if player.resources.has(resource_id) else 0) \
				< cost[resource_id] + (saved[resource_id] if saved.has(resource_id) else 0):
			return false
	return true


## What a site is worth to an army that could take it ([method prospect]).
class Prospect:
	var value: float = 0.0
	var guard_power: float = 0.0
	## A player's garrison or army stands there.
	var by_player: bool = false
	## The power of the armies already ordered against it.
	var joining: float = 0.0

	## Its value for the way there of [param distance] action points.
	func score(distance: float) -> float:
		return (value + 5.0) / (1.0 + distance) / (1.0 + guard_power / 200.0)


## What [param site] is worth to armies of [param power] of [param player_id]; null when it is too strong for them or nothing is to be had there.
static func prospect(core: GameCore, player_id: int, site: SiteState, power: float, attack_players: bool) -> Prospect:
	var state: GameState = core.state
	var found: Prospect = Prospect.new()
	var defenders: Array[ArmyState] = ConquestRules.hostile_armies_at(core.content, state, site.pos, player_id)
	found.guard_power = ConquestRules.garrison_power(core.content, state, site, player_id)
	found.by_player = found.guard_power > 0.0
	for defender: ArmyState in defenders:
		found.guard_power += _power_of(core, defender)
		found.by_player = found.by_player or defender.owner >= 0
	found.guard_power *= ConquestRules.wall_factor(core.content, site)
	if (found.by_player or site.owner >= 0) and not attack_players and not _our_rebels(state, player_id, site.owner):
		return null
	found.joining = _joining_power(core, player_id, site.pos)
	if found.guard_power * SAFETY > power + found.joining:
		return null
	found.value = _site_value(core.content, state, site, player_id, defenders, attack_players)
	if _decreed(core, player_id, site.id):
		found.value = found.value * 2.0 + DECREE_BONUS
	return null if found.value <= 0.0 and defenders.is_empty() else found


## Moves [param army] toward the target it picks. Its stack (the player's other armies on its tile that can still
## move) counts toward what it can beat: when the target is too strong for it alone, the strongest of the stack
## march with it until together they are strong enough, in one group move, as a player would (each commander
## leads only so many troops, see [Leadership]).
static func _move_army(core: GameCore, player_id: int, army: ArmyState, attack_players: bool) -> Array[GameEvent]:
	if army.ap <= 0:
		return []
	if SeaPlanner.at_sea(core, army):
		var course: Command = SeaPlanner.sail(core, player_id, army, attack_players)
		return _march(core, course, [army] as Array[ArmyState]) if course != null else ([] as Array[GameEvent])
	var state: GameState = core.state
	var here: Vector3i = Pathfinder.node(army.pos)
	var graph: Pathfinder.Graph = MovementRules.graph_of(core.content, state)
	graph.costs = Traits.walk_costs(core.content, army)
	var horizon: int = maxi(army.max_ap(core.content), 1) * SEARCH_MONTHS
	var far: Pathfinder.Reach = Pathfinder.reachable(graph, here, horizon,
		MovementRules.blocked_for(core.content, state, player_id, MovementRules.around(graph, here, horizon)))
	var stack: Array[ArmyState] = _stack(core, player_id, army)
	var stack_power: float = 0.0
	for member: ArmyState in stack:
		stack_power += _power_of(core, member)
	var target: Vector3i = _senate_goal(core, player_id, army, far)
	if target == NOWHERE:
		target = _tower_goal(core, player_id, army, far)
	if target == NOWHERE:
		target = _pick_target(core, player_id, army, far, attack_players, stack_power)
	if target == here or (target == _home(core, player_id, army, far) and _home_site(core, player_id, Pathfinder.pos_of(target))):
		# Nothing in range: look over the whole map before settling for going home (an army halfway to a far
		# target would otherwise turn back every time).
		far = Pathfinder.reachable(graph, here, WHOLE_MAP, MovementRules.blocked_for(core.content, state, player_id))
		target = _pick_target(core, player_id, army, far, attack_players, stack_power)
	if SeaPlanner.ships_wait(core, player_id) and SeaPlanner.can_embark(core, army):
		var aboard: Command = SeaPlanner.embark(core, player_id, army, far, target, attack_players)
		if aboard != null:
			var ashore: Array[GameEvent] = SeaPlanner.lighten(core, army, aboard)
			ashore.append_array(_march(core, aboard, [army] as Array[ArmyState]))
			return ashore
	if target == here:
		return []
	var marching: Array[ArmyState] = [army]
	var needed: float = _needed_power(core, player_id, Pathfinder.pos_of(target))
	var power: float = _power_of(core, army)
	for member: ArmyState in stack:
		if power >= needed:
			break
		if member != army:
			marching.append(member)
			power += _power_of(core, member)
	var reaches: Array[Pathfinder.Reach] = []
	for member: ArmyState in marching:
		reaches.append(core.reach_of(member.id))
	var goal: Vector3i = target
	if not _all_get_there(reaches, target):
		# Walk as far along the long path as this month allows (through gates too), all of them together.
		goal = here
		for step: Vector3i in far.path_to(target):
			if _all_get_there(reaches, step, false):
				goal = step
			else:
				break
	if goal == here:
		return []
	if marching.size() == 1:
		return _march(core, MoveCommand.create(player_id, army.id, Pathfinder.pos_of(goal)), marching)
	var ids: Array[int] = []
	for member: ArmyState in marching:
		ids.append(member.id)
	return _march(core, GroupMoveCommand.create(player_id, ids, Pathfinder.pos_of(goal)), marching)


## [param army] and the player's other armies on its tile that can still move this month and have no attack
## ordered, strongest first ([param army] among them).
static func _stack(core: GameCore, player_id: int, army: ArmyState) -> Array[ArmyState]:
	var found: Array[ArmyState] = []
	for other: ArmyState in core.state.armies_at(army.pos):
		if other.owner == player_id and not other.leaderless() and other.ap > 0 and other.attack_target == null and not Builders.leads(core.content, other):
			found.append(other)
	found.sort_custom(func(a: ArmyState, b: ArmyState) -> bool:
		var power_a: float = _power_of(core, a)
		var power_b: float = _power_of(core, b)
		return power_a > power_b or (power_a == power_b and a.id < b.id))
	return found


## The power an attack on [param pos] needs with the bot's margin, less what is already ordered to attack it
## (0 when nobody hostile holds it).
static func _needed_power(core: GameCore, player_id: int, pos: WorldPos) -> float:
	var guard_power: float = 0.0
	var site: SiteState = core.state.site_at(pos)
	if site != null:
		guard_power += ConquestRules.garrison_power(core.content, core.state, site, player_id)
	for defender: ArmyState in ConquestRules.hostile_armies_at(core.content, core.state, pos, player_id):
		guard_power += _power_of(core, defender)
	guard_power *= ConquestRules.wall_factor(core.content, site)
	return maxf(guard_power * SAFETY - _joining_power(core, player_id, pos), 0.0)


## Whether every one of [param reaches] gets to [param node] this month (or, with [param attack], can attack it).
static func _all_get_there(reaches: Array[Pathfinder.Reach], node: Vector3i, attack: bool = true) -> bool:
	for reach: Pathfinder.Reach in reaches:
		if not reach.can_reach(node) and not (attack and reach.can_attack(node)):
			return false
	return true


## The best place to head for, on any world: the most valuable beatable target per action point of distance,
## or home to regroup or to defend a threatened citadel. [param stack_power]: what the army and the armies that
## can march with it are worth together (default: the army alone).
static func _pick_target(core: GameCore, player_id: int, army: ArmyState, far: Pathfinder.Reach, attack_players: bool,
		stack_power: float = -1.0) -> Vector3i:
	var state: GameState = core.state
	var power: float = stack_power if stack_power >= 0.0 else _power_of(core, army)
	var here: Vector3i = Pathfinder.node(army.pos)
	var home: Vector3i = _home(core, player_id, army, far)
	var best: Vector3i = here
	var best_score: float = 0.0
	var grounded: bool = stays_grounded(core.content, state, player_id, army)
	for site_id: int in state.site_ids_sorted():
		var site: SiteState = state.sites[site_id]
		if site.hidden:
			continue
		if grounded and not state.worlds[site.pos.world].drifts.is_empty():
			continue
		if far.cost_to(Pathfinder.node(site.pos)) < 0 or not _willing(core, player_id, site.owner):
			continue
		var chance: Prospect = prospect(core, player_id, site, power, attack_players)
		if chance == null:
			continue
		var goal: Vector3i = Pathfinder.node(site.pos)
		if chance.guard_power > 0.0 and chance.joining >= chance.guard_power * SAFETY:
			# Enough armies are already ordered against it. Against monsters and garrisons the others go elsewhere;
			# a rival's army could still slip away before the attack lands, so they stand on its ways out.
			if not chance.by_player:
				continue
			goal = _way_out(core, far, goal)
			if goal == NOWHERE:
				continue
		var distance: int = far.cost_to(goal)
		if distance < 0:
			continue
		var score: float = chance.score(distance)
		if score > best_score:
			best_score = score
			best = goal
	var prey: Vector3i = _hunt(core, player_id, far, power, attack_players)
	if prey != here:
		var prey_score: float = _hunt_score(core, player_id, far, prey)
		if prey_score > best_score:
			best_score = prey_score
			best = prey
	if attack_players:
		if best_score < 10.0 and _threatened_home(core, player_id, power) and far.cost_to(home) >= 0 and far.cost_to(home) <= 10:
			return home
	if best == here and best_score > 0.0:
		return here
	if best == here and not grounded:
		# Stranded where home cannot be reached on foot (on an island in the sky): ride toward a way back too.
		var stranded: bool = home == here and not _home_site(core, player_id, army.pos)
		var ride: Vector3i = _ride(core, player_id, far, power, stranded)
		if ride != NOWHERE:
			return ride
	return home if best == here else best


## The square next to [param target] the army should stand on to cut off its escape: where it stands when that
## is next to it already, else the nearest free one it can reach; [constant NOWHERE] when none is left.
static func _way_out(core: GameCore, far: Pathfinder.Reach, target: Vector3i) -> Vector3i:
	var directions: Array[Vector2i] = Pathfinder.STRAIGHT.duplicate()
	if core.content.diagonal_movement:
		directions.append_array(Pathfinder.DIAGONAL)
	var best: Vector3i = NOWHERE
	var best_cost: int = WHOLE_MAP
	for direction: Vector2i in directions:
		var beside: Vector3i = target + Vector3i(direction.x, direction.y, 0)
		if beside == far.start:
			return beside
		var cost: int = far.cost_to(beside)
		if cost < 0 or cost >= best_cost or not core.state.armies_at(Pathfinder.pos_of(beside)).is_empty():
			continue
		best = beside
		best_cost = cost
	return best


## With nothing to reach on foot: a drifting cloud to board (or keep riding) whose wind carries it toward a
## beatable site out of reach on its cloud world, aiming for any firm ground the site stands on (or, when
## [param stranded] and no such site is left there, toward a way to another world), as a
## player would; [constant NOWHERE] when none helps.
static func _ride(core: GameCore, player_id: int, far: Pathfinder.Reach, power: float, stranded: bool) -> Vector3i:
	var state: GameState = core.state
	var best: Vector3i = NOWHERE
	var best_score: float = INF
	for world: int in state.worlds.size():
		var map: WorldMap = state.worlds[world]
		if map.drifts.is_empty():
			continue
		# Beatable sites first; a way to another world only when none is left. Any firm ground a site stands on
		# will do: from there the rest is walked.
		var wanted: Array[Vector2i] = []
		var ways: Array[Vector2i] = []
		for site: SiteState in state.sites.values():
			if site.unseen_by(player_id) or site.pos.world != world or far.cost_to(Pathfinder.node(site.pos)) >= 0:
				continue
			if _willing(core, player_id, site.owner) and _beatable(core, player_id, site, power):
				wanted.append_array(_firm_ground(core.content, map, site.pos.cell))
			elif stranded and site.link != null:
				ways.append_array(_firm_ground(core.content, map, site.pos.cell))
		if wanted.is_empty():
			wanted = ways
		if wanted.is_empty():
			continue
		var def: WorldDef = core.content.get_world(map.def_id)
		var speed: int = def.clouds.speed if def != null and def.clouds != null else 1
		for cloud: WorldMap.Drift in map.drifts:
			for cell: Vector2i in cloud.cells:
				var cost: int = far.cost_to(Vector3i(cell.x, cell.y, world))
				if cost < 0:
					continue
				var score: float = _ride_score(map, cell, cloud.heading, speed, wanted) + cost / 3.0
				if score < best_score:
					best_score = score
					best = Vector3i(cell.x, cell.y, world)
	return best


## The tiles of firm ground (passable, not a drifting cloud) joined to [param start] by firm ground: the island
## it stands on, [param start] first.
static func _firm_ground(content: ContentDB, map: WorldMap, start: Vector2i) -> Array[Vector2i]:
	var drifting: Dictionary[Vector2i, bool] = {}
	for cloud: WorldMap.Drift in map.drifts:
		for cell: Vector2i in cloud.cells:
			drifting[cell] = true
	var found: Array[Vector2i] = [start]
	var seen: Dictionary[Vector2i, bool] = {start: true}
	var index: int = 0
	while index < found.size() and found.size() < RIDE_ISLAND_MAX:
		var at: Vector2i = found[index]
		index += 1
		for direction: Vector2i in Pathfinder.STRAIGHT:
			var next: Vector2i = at + direction
			if seen.has(next) or not map.in_bounds(next) or drifting.has(next):
				continue
			seen[next] = true
			var terrain: TerrainDef = content.get_terrain(map.terrain_at(next))
			if terrain != null and terrain.passable:
				found.append(next)
	return found


## How well riding from [param cell] with a cloud heading [param heading] serves: following its course
## (bouncing off the map's edges, as [CloudDrift] does) for [constant RIDE_MONTHS] months, the least of how near
## it passes to one of [param wanted] plus the months it takes to get there. Lower is better.
static func _ride_score(map: WorldMap, cell: Vector2i, heading: Vector2i, speed: int, wanted: Array[Vector2i]) -> float:
	var at: Vector2i = cell
	var way: Vector2i = heading
	var best: float = INF
	for month: int in range(1, RIDE_MONTHS + 1):
		for _tile: int in speed:
			var next: Vector2i = at + way
			if next.x < 0 or next.x >= map.width:
				way.x = -way.x
			if next.y < 0 or next.y >= map.height:
				way.y = -way.y
			at += way
		for spot: Vector2i in wanted:
			best = minf(best, maxi(absi(at.x - spot.x), absi(at.y - spot.y)) + month * RIDE_MONTH_COST)
	return best


## Whether [param pos] is one of [param player_id]'s sites where troops are recruited (an army's home).
static func _home_site(core: GameCore, player_id: int, pos: WorldPos) -> bool:
	var site: SiteState = core.state.site_at(pos)
	var def: SiteDef = core.content.get_site(site.def_id) if site != null else null
	return site != null and site.owner == player_id and def != null and def.recruit


## Whether [param power] is enough to take [param site] from its guards and garrison, with the bot's margin.
static func _beatable(core: GameCore, player_id: int, site: SiteState, power: float) -> bool:
	var guard_power: float = ConquestRules.garrison_power(core.content, core.state, site, player_id)
	for defender: ArmyState in ConquestRules.hostile_armies_at(core.content, core.state, site.pos, player_id):
		if defender.owner >= 0:
			return false
		guard_power += _power_of(core, defender)
	guard_power *= ConquestRules.wall_factor(core.content, site)
	var def: SiteDef = core.content.get_site(site.def_id)
	return guard_power > 0.0 or (def != null and def.capturable and site.owner < 0) if guard_power * SAFETY <= power else false


## Strength of [param player_id]'s armies already ordered to attack [param pos] this month: an army sent there
## too fights beside them.
static func _joining_power(core: GameCore, player_id: int, pos: WorldPos) -> float:
	var total: float = 0.0
	for army: ArmyState in core.state.armies_of(player_id):
		if army.attack_target != null and army.attack_target.equals(pos):
			total += _power_of(core, army)
	return total


## The place of the rival army most worth attacking that is not on a site, or [member Pathfinder.Reach.start]
## when there is none. Armies near our citadels count far more. Raiding independents ([Bands]) are worth it only when
## they come near our sites; without [param attack_players] they are all it looks for.
static func _hunt(core: GameCore, player_id: int, far: Pathfinder.Reach, power: float, attack_players: bool) -> Vector3i:
	var state: GameState = core.state
	var found: Vector3i = far.start
	var best_score: float = 0.0
	var others: Array[ArmyState] = state.owned_armies() + state.roaming_armies()
	others.sort_custom(func(a: ArmyState, b: ArmyState) -> bool: return a.id < b.id)
	for other: ArmyState in others:
		if other.owner == player_id or (other.owner < 0 and (other.band == null or not _raids_us(core, player_id, other))) \
				or (other.owner >= 0 and not attack_players and not _our_rebels(state, player_id, other.owner)) or far.cost_to(Pathfinder.node(other.pos)) < 0 \
				or (state.site_at(other.pos) != null and state.site_at(other.pos).owner != player_id) or not _willing(core, player_id, other.owner) \
				or Stealth.hidden_from(core.content, state, player_id, other):
			continue
		var other_power: float = _power_of(core, other)
		if other_power * SAFETY > power:
			continue
		var score: float = _hunt_score(core, player_id, far, Pathfinder.node(other.pos))
		if score > best_score:
			best_score = score
			found = Pathfinder.node(other.pos)
	return found


## Whether [param owner] are rebels who fight [param player_id] ([Rebellions]).
static func _our_rebels(state: GameState, player_id: int, owner: int) -> bool:
	return owner >= 0 and state.players[owner].rebellion != null and not state.players[owner].rebellion.free \
		and state.players[owner].rebellion.against == player_id


## Whether the independents in [param army] are raiders within [constant THREAT_RANGE] tiles of one of the player's sites.
static func _raids_us(core: GameCore, player_id: int, army: ArmyState) -> bool:
	if army.band.errand != BandState.RAID:
		return false
	var around: Rect2i = Rect2i(army.pos.cell - Vector2i.ONE * THREAT_RANGE, Vector2i.ONE * (THREAT_RANGE * 2 + 1))
	for site: SiteState in core.state.sites_within(army.pos.world, around):
		if site.owner == player_id:
			return true
	return false


## Whether the AI goes after what [param owner] holds: anyone it may attack, except an NPC faction (the Empire)
## it is not yet hostile to. Provoking one brings its patrols down on it.
static func _willing(core: GameCore, player_id: int, owner_id: int) -> bool:
	if not _remembering:
		return _goes_after(core, player_id, owner_id)
	if not _willing_to.has(owner_id):
		_willing_to[owner_id] = _goes_after(core, player_id, owner_id)
	return _willing_to[owner_id]


static func _goes_after(core: GameCore, player_id: int, owner_id: int) -> bool:
	if not Relations.can_attack(core.content, core.state, player_id, owner_id):
		return false
	if owner_id >= 0 and Decrees.at_peace_with(core.content, core.state, core.state.players[player_id], owner_id):
		return false
	if owner_id < 0 or not core.state.players[owner_id].npc:
		return true
	return Relations.LEVELS.find(Relations.level(core.content, core.state, player_id, owner_id)) <= Relations.LEVELS.find(Relations.HOSTILE)


## How much attacking the rival army at [param place] is worth per action point; 0 when out of reach.
static func _hunt_score(core: GameCore, player_id: int, far: Pathfinder.Reach, place: Vector3i) -> float:
	var distance: int = far.cost_to(place)
	if distance < 0:
		return 0.0
	var power: float = 0.0
	for other: ArmyState in core.state.armies_at(Pathfinder.pos_of(place)):
		if _willing(core, player_id, other.owner):
			power += _power_of(core, other)
	var value: float = 20.0 + power / 10.0
	if _near_own_citadel(core, player_id, Pathfinder.pos_of(place)):
		value *= 4.0
	return value / (1.0 + distance)


## Whether a rival army stronger than [param power] stands near one of our citadels.
static func _threatened_home(core: GameCore, player_id: int, power: float) -> bool:
	for other: ArmyState in core.state.owned_armies():
		if Relations.can_attack(core.content, core.state, other.owner, player_id) \
				and _near_own_citadel(core, player_id, other.pos) \
				and not Stealth.hidden_from(core.content, core.state, player_id, other) \
				and _power_of(core, other) * SAFETY > power:
			return true
	return false


static func _near_own_citadel(core: GameCore, player_id: int, pos: WorldPos) -> bool:
	for site: SiteState in core.state.sites_of(player_id):
		var def: SiteDef = core.content.get_site(site.def_id)
		if def == null or not def.recruit or site.pos.world != pos.world:
			continue
		var gap: Vector2i = (site.pos.cell - pos.cell).abs()
		if maxi(gap.x, gap.y) <= THREAT_RANGE:
			return true
	return false


## Whether [param army] keeps off worlds of drifting clouds: it is not on one, and [constant MAX_ALOFT] of the
## player's armies already are ([constant MAX_ALOFT_TAMED] when its own world is tamed).
static func stays_grounded(content: ContentDB, state: GameState, player_id: int, army: ArmyState) -> bool:
	if not state.worlds[army.pos.world].drifts.is_empty():
		return false
	var aloft: int = 0
	for other: ArmyState in state.armies_of(player_id):
		if not state.worlds[other.pos.world].drifts.is_empty():
			aloft += 1
	if aloft < MAX_ALOFT:
		return false
	return aloft >= MAX_ALOFT_TAMED or ConquestRules.wild_left(content, state, army.pos.world) > 0


## How many armies the bot wants with the sites it holds now.
static func wanted_armies(state: GameState, player_id: int) -> int:
	return mini(BASE_ARMIES + floori(float(state.sites_of(player_id).size()) / SITES_PER_ARMY), MAX_ARMIES)


## What taking [param site] is worth to [param player_id]: its income (after its world's rules), any bounty, a
## secret its [param defenders] hold that the player does not know, and, when [param ambitious], its part in a
## way to win (more when a rival holding it is counting months toward winning).
static func _site_value(content: ContentDB, state: GameState, site: SiteState, player_id: int,
		defenders: Array[ArmyState], ambitious: bool) -> float:
	var def: SiteDef = content.get_site(site.def_id)
	if def == null:
		return 0.0
	var value: float = 0.0
	# A closed site can be opened: worth half.
	var paid: Dictionary[String, int] = WorldRules.full_income(content, state, site)
	for resource_id: String in paid:
		value += paid[resource_id] * 3.0 * content.resource_value(resource_id)
	if not Population.works(content, state, site):
		value *= 0.5
	value = _value_in_region(content, state, site, player_id, value)
	if def.recruit and site.owner >= 0:
		value += CITADEL_VALUE
	var player: PlayerState = state.players[player_id]
	for defender: ArmyState in defenders:
		for squad: ArmyState.Squad in defender.squads():
			var unit_def: UnitDef = content.get_unit(squad.def_id)
			if unit_def != null and not unit_def.secret.is_empty() and not player.secrets.has(unit_def.secret):
				for _unit: int in squad.count:
					value += SECRET_VALUE
	if ambitious:
		for victory: VictoryDef in content.victories_for(player.faction_id):
			if not _needs_site(victory, def.id):
				continue
			value += GOAL_VALUE
			if site.owner >= 0 and site.owner != player_id and state.players[site.owner].goal_months.get(victory.id, 0) > 0:
				value += BREAK_GOAL_VALUE
	for resource_id: String in def.bounty:
		value += def.bounty[resource_id] if not site.cleared else 0
	if def.plunder != null:
		# Taken once, by whoever comes first.
		for resource_id: String in def.plunder.goods:
			value += (def.plunder.goods[resource_id].x + def.plunder.goods[resource_id].y) * 0.5 * content.resource_value(resource_id)
		value += LOOT_VALUE * def.loot_chance / 100.0
	if not def.traits.is_empty() and not def.is_camp():
		value += TRAIT_VALUE
	if _our_rebels(state, player_id, site.owner):
		# The longer they have fought, the more it hurts to let them go on.
		value += (REBEL_CAMP_VALUE if def.id == content.rebellions.camp else REBEL_VALUE) * (1.0 + Rebellions.age_of(state, state.players[site.owner]) / 12.0)
	return value


## What an income worth [param value] at [param site] is worth to [param player_id] where control decides who gets the
## goods ([RegionControl]): the share of it they would get there, and, when the site is a region's main tile or a fort,
## what it adds at the sites around it: all of it at their own, a little at those they may take next.
static func _value_in_region(content: ContentDB, state: GameState, site: SiteState, player_id: int, value: float) -> float:
	var world: int = site.pos.world
	var map: RegionMap = RegionControl.on(state, world)
	if map == null:
		return value
	var worth: float = value * _control_worth(RegionControl.share_with(content, state, player_id, world, site.pos.cell, site))
	var here: int = map.region_at(site.pos.cell)
	var is_centre: bool = map.list[here].centre == site.pos.cell
	if not is_centre and content.regions.force_of(site.def_id).x == 0:
		return worth
	for near: SiteState in RegionControl.paying_sites(content, state, world, here):
		if near == site:
			continue
		var more: float = RegionControl.share_with(content, state, player_id, world, near.pos.cell, site) \
			- RegionControl.share_with(content, state, player_id, world, near.pos.cell)
		if more <= 0.0:
			continue
		var paid: Dictionary[String, int] = WorldRules.site_income(content, state, near)
		for resource_id: String in paid:
			worth += paid[resource_id] * 3.0 * content.resource_value(resource_id) * more / 100.0 * (1.0 if near.owner == player_id else NEXT_SITE)
	return worth


## How much of an income a share of [param percent] is worth to the bot: even land out of its control is worth a
## little, since a main tile, a fort or an army may bring more.
static func _control_worth(percent: float) -> float:
	return 0.3 + 0.7 * percent / 100.0


## Whether holding a site of [param site_id] is one of [param victory]'s requirements.
static func _needs_site(victory: VictoryDef, site_id: String) -> bool:
	for requirement: RequirementDef in victory.requires:
		if requirement.kind == RequirementDef.HOLD and requirement.target == site_id:
			return true
	return false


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
