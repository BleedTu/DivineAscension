class_name TurnResolver
extends RefCounted
## The turn order: players act one after another (eliminated players and NPC factions are skipped); after the
## last one, the month is resolved for every world.
##
## Responsible for: passing the turn on and running the end-of-month steps in a fixed order: the battles
## ordered this month ([method ConquestRules.resolve_attacks]), income, healing, the NPC factions' and the independents'
## and rebels' moves ([NpcFactions], [Bands], [RebelMoves]), the land's dangers ([Perils]),
## lair growth, Chaos and random events, control of regions ([RegionControl]), their people and what they build
## ([Population]), what they, the armies and the buildings take from the stores ([Provision]), how its classes feel ([Classes]) and who rises up ([Rebellions]), months counted toward the ways to
## win, then fresh action points and the new month's mercenary offers. Every step covers ALL worlds, including
## ones no player is looking at, and applies each world's own rules there ([WorldRules]).


## How long each step of the last month's end took, in microseconds, in order (for tools/month_benchmark.gd).
static var step_usec: Dictionary[String, int] = {}


static func end_player_turn(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = [GameEvent.make(GameEvent.TURN_ENDED, {"player": state.current().id})]
	for _seat: int in state.players.size():
		state.current_player += 1
		if state.current_player >= state.players.size():
			state.current_player = 0
			events.append_array(resolve_month(content, state))
		if not (state.current().eliminated or state.current().npc) or state.is_over():
			break
	events.append(GameEvent.make(GameEvent.PLAYER_TURN_STARTED, {"player": state.current().id}))
	return events


static func resolve_month(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	step_usec.clear()
	var clock: int = Time.get_ticks_usec()
	events.append_array(Infiltration.rise(content, state))
	var fought: Array[GameEvent] = ConquestRules.resolve_attacks(content, state)
	events.append_array(fought)
	Infiltration.risen(state)
	Imperium.record_damage(content, state, fought)
	events.append_array(Decrees.record(content, state, fought))
	events.append_array(Coalitions.record(content, state, fought))
	clock = _lap("battles", clock)
	var income: Array[GameEvent] = Economy.collect_income(content, state)
	events.append_array(income)
	events.append_array(Imperium.collect_taxes(content, state, income))
	events.append_array(Coalitions.collect_tribute(content, state, income))
	events.append_array(Perils.work_sites(content, state))
	Economy.heal_units(content, state)
	clock = _lap("income and healing", clock)
	events.append_array(Dynasty.month_passed(content, state))
	events.append_array(NpcSenators.month_passed(content, state))
	events.append_array(Heartland.month_passed(content, state))
	events.append_array(Alarm.month_passed(content, state, fought))
	# Bread before swords: what feeds their places is paid first.
	events.append_array(Caravans.month_passed(content, state))
	events.append_array(NpcFactions.month_passed(content, state))
	events.append_array(Gatherers.month_passed(content, state))
	events.append_array(Merchants.month_passed(content, state))
	events.append_array(Pirates.month_passed(content, state))
	events.append_array(Warbands.month_passed(content, state))
	events.append_array(Vengeance.month_passed(content, state))
	events.append_array(Horde.month_passed(content, state))
	events.append_array(Hunger.month_passed(content, state))
	events.append_array(Cult.month_passed(content, state))
	events.append_array(Infiltration.month_passed(content, state))
	events.append_array(Changing.month_passed(content, state))
	events.append_array(Settlers.month_passed(content, state))
	events.append_array(RoyalJourney.month_passed(content, state))
	clock = _lap("NPC factions", clock)
	events.append_array(Bands.month_passed(content, state))
	events.append_array(Swarm.month_passed(content, state, fought))
	events.append_array(Hive.month_passed(content, state))
	for army: ArmyState in state.roaming_armies():
		if army.band.errand == BandState.LURED:
			events.append_array(Madness.wander(content, state, army))
	events.append_array(RebelMoves.month_passed(content, state))
	clock = _lap("bands", clock)
	events.append_array(Imperium.month_passed(content, state))
	events.append_array(Decrees.month_passed(content, state))
	events.append_array(Senate.month_passed(content, state))
	Coalitions.month_passed(content, state)
	clock = _lap("the Empire", clock)
	events.append_array(WorldRules.burn(content, state))
	events.append_array(Perils.wear_down(content, state))
	events.append_array(Offering.wither(content, state))
	events.append_array(Ships.month_passed(content, state))
	events.append_array(Perils.erupt(content, state))
	events.append_array(Perils.frost(content, state))
	events.append_array(Independents.grow_lairs(content, state))
	events.append_array(CloudDrift.drift(content, state))
	events.append_array(Depths.flow(content, state))
	events.append_array(Lures.month_passed(content, state))
	events.append_array(Depths.breathe(content, state))
	clock = _lap("world rules, lairs, clouds", clock)
	events.append_array(WorldEvents.resolve_month(content, state))
	clock = _lap("events", clock)
	events.append_array(RegionControl.month_passed(content, state))
	events.append_array(Veil.month_passed(content, state))
	var meals: Array[Provision.Plan] = Provision.plans(content, state)
	events.append_array(Population.month_passed(content, state))
	events.append_array(Provision.apply(content, state, meals))
	events.append_array(Classes.starve(content, state))
	events.append_array(Classes.month_passed(content, state, fought))
	Migration.month_passed(content, state)
	events.append_array(Rebellions.month_passed(content, state, events))
	TownNames.fill(content, state)
	clock = _lap("regions", clock)
	events.append_array(Madness.month_passed(content, state, events))
	events.append_array(Items.month_passed(content, state))
	events.append_array(VictoryRules.advance_goals(content, state))
	events.append_array(Offering.starve(content, state, Traits.month_passed(content, state)))
	Traits.grant_at_sites(content, state)
	events.append_array(Relations.month_passed(content, state))
	clock = _lap("goals and traits", clock)
	Director.month_passed(content, state, events)
	SeaLife.remember(content, state, events)
	events.append_array(Abyss.month_passed(content, state))
	events.append_array(Leviathan.month_passed(content, state))
	state.turn += 1
	Offering.turn_tides(content, state)
	Sight.wake(state)
	for army: ArmyState in Crew.sift(state.all_armies(), ArmyState.rest_ordinary.bind(content)):
		army.rest(content)
	Ships.hold_back(content, state)
	Cult.hold_ships(content, state)
	events.append_array(Rites.month_begins(content, state))
	events.append_array(Mercenaries.roll_offers(content, state))
	events.append_array(Cult.stars_moved(content, state))
	events.append_array(Stars.month_begins(content, state))
	_lap("movement and mercenaries", clock)
	events.append(GameEvent.make(GameEvent.MONTH_STARTED, {"turn": state.turn}))
	return events


static func _lap(step: String, since: int) -> int:
	var now: int = Time.get_ticks_usec()
	step_usec[step] = now - since
	return now
