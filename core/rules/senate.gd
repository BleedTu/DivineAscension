class_name Senate
extends RefCounted
## The Senate of an NPC overlord ([SenateDef] on its faction): every so many months its subjects meet at its
## sites (the Capitolum). Each must travel there: its leader (its faction's commander; once dead, any commander)
## has to stand on or next to one of them that month; an NPC senator comes unless it is unlucky. Coming brings favor, missing costs favor,
## and missing several in a row costs a rank, then the title. Those who came vote on the proposal drawn when the
## last meeting ended: a coalition's head votes for its members, the human players as they chose in the Empire
## window ([ImperialCommand]), the others by a simple rule. What passes takes effect unless the ruler vetoes it.


## The month passes for every overlord with a Senate: a reminder a few months before, then the meeting.
static func month_passed(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for lord: PlayerState in state.players:
		var faction: FactionDef = content.get_faction(lord.faction_id) if lord.npc and not lord.eliminated else null
		if faction == null or faction.senate == null or lord.senate_at <= 0:
			continue
		var def: SenateDef = faction.senate
		if lord.senate_at - state.turn == def.warn:
			events.append(GameEvent.make(GameEvent.SENATE_SOON, {"by": lord.id, "at": lord.senate_at, "proposal": lord.proposal}))
		if state.turn < lord.senate_at:
			continue
		events.append_array(meet(content, state, lord, def))
		lord.senate_at = state.turn + def.every
		if not def.proposals.is_empty():
			lord.proposal = def.proposals[state.rng.range_int(0, def.proposals.size() - 1)].id
		events.append(GameEvent.make(GameEvent.SENATE_CALLED, {"by": lord.id, "at": lord.senate_at, "proposal": lord.proposal}))
	return events


## Whether [param player] attends [param lord]'s Senate this month.
static func attends(content: ContentDB, state: GameState, lord: PlayerState, def: SenateDef, player: PlayerState) -> bool:
	if player.npc:
		return state.rng.range_int(1, 100) > def.npc_miss
	return leader_at_senate(content, state, lord, def, player)


## Whether [param player]'s envoy ([method envoys]) stands on or next to one of the Senate's sites.
static func leader_at_senate(content: ContentDB, state: GameState, lord: PlayerState, def: SenateDef, player: PlayerState) -> bool:
	var places: Array[WorldPos] = places_of(state, lord, def)
	for army: ArmyState in envoys(content, state, player):
		for pos: WorldPos in places:
			if pos.world == army.pos.world and maxi(absi(pos.cell.x - army.pos.cell.x), absi(pos.cell.y - army.pos.cell.y)) <= 1:
				return true
	return false


## The armies that may speak for [param player] in the Senate: the one with its leader (its faction's commander,
## the senator); once the senator is dead, any army led by a commander (an heir, until heirs exist).
static func envoys(content: ContentDB, state: GameState, player: PlayerState) -> Array[ArmyState]:
	var leader: String = content.get_faction(player.faction_id).commander
	var with_leader: Array[ArmyState] = []
	var led: Array[ArmyState] = []
	for army: ArmyState in state.armies_of(player.id):
		for unit: UnitState in army.units:
			if unit.def_id == leader:
				with_leader.append(army)
				break
		if not army.leaderless():
			led.append(army)
	return with_leader if not with_leader.is_empty() else led


## Where [param lord]'s Senate meets: its sites of the kinds in [member SenateDef.at].
static func places_of(state: GameState, lord: PlayerState, def: SenateDef) -> Array[WorldPos]:
	var found: Array[WorldPos] = []
	for site: SiteState in state.sites_of(lord.id):
		if def.at.has(site.def_id):
			found.append(site.pos)
	return found


## The meeting: attendance, favor, the vote and its effect.
static func meet(content: ContentDB, state: GameState, lord: PlayerState, def: SenateDef) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var subjects: Array[PlayerState] = Imperium.subjects_of(content, state, lord)
	var came: Array[int] = []
	var missed: Array[int] = []
	for subject: PlayerState in subjects:
		if attends(content, state, lord, def, subject):
			came.append(subject.id)
			subject.missed_senate = 0
			events.append_array(Imperium.gain_favor(content, state, subject, def.attend_favor, "senate"))
			continue
		missed.append(subject.id)
		subject.missed_senate += 1
		events.append_array(Imperium.gain_favor(content, state, subject, -def.miss_favor, "senate"))
		if subject.missed_senate >= def.title_after and not subject.noble:
			subject.noble = true
			events.append(GameEvent.make(GameEvent.TITLE_LOST, {"player": subject.id}))
		elif subject.missed_senate >= def.rank_after:
			events.append_array(_lose_rank(content, state, subject))
	var proposal: SenateDef.Proposal = def.proposal(lord.proposal)
	var ayes: int = 0
	var noes: int = 0
	if proposal != null:
		for voter_id: int in came:
			var coalition: CoalitionState = Coalitions.of(state, voter_id)
			if coalition != null and coalition.head != voter_id and came.has(coalition.head):
				continue
			var weight: int = 1
			if coalition != null and coalition.head == voter_id:
				weight += coalition.members.size()
			var choice: String = vote_of(state.players[voter_id], proposal)
			if choice == "for":
				ayes += weight
			elif choice == "against":
				noes += weight
	var outcome: String = "passed" if ayes > noes else "rejected"
	if outcome == "passed" and state.rng.range_int(1, 100) <= def.veto:
		outcome = "vetoed"
	if outcome == "passed":
		events.append_array(_take_effect(content, state, lord, proposal, subjects, came))
	for subject: PlayerState in subjects:
		subject.vote = ""
	events.append(GameEvent.make(GameEvent.SENATE_MET, {"by": lord.id, "proposal": lord.proposal, "attended": came, "missed": missed,
		"for": ayes, "against": noes, "outcome": outcome}))
	return events


## How [param player] votes: a human as it chose (or not at all), anyone else by a simple rule: for relief and
## grants, for a levy only when it is rich.
static func vote_of(player: PlayerState, proposal: SenateDef.Proposal) -> String:
	if not player.is_ai and not player.npc:
		return player.vote
	if proposal.kind == SenateDef.LEVY:
		var gold: int = player.resources["gold"] if player.resources.has("gold") else 0
		return "for" if gold >= proposal.amount * 3 else "against"
	return "for"


static func _take_effect(content: ContentDB, state: GameState, lord: PlayerState, proposal: SenateDef.Proposal,
		subjects: Array[PlayerState], came: Array[int]) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	match proposal.kind:
		SenateDef.TAX_RELIEF:
			lord.relief = proposal.amount
			lord.relief_until = state.turn + proposal.months
		SenateDef.LEVY:
			for subject: PlayerState in subjects:
				var levy: Dictionary[String, int] = {"gold": proposal.amount}
				if Economy.can_afford(subject, levy):
					Economy.pay(subject, levy)
					Economy.add(lord, levy)
				else:
					events.append_array(Imperium.gain_favor(content, state, subject, -ceili(proposal.amount / 10.0), "senate"))
		SenateDef.GRANT:
			for subject_id: int in came:
				var given: int = mini(proposal.amount, lord.resources["gold"] if lord.resources.has("gold") else 0)
				if given > 0:
					var grant: Dictionary[String, int] = {"gold": given}
					Economy.pay(lord, grant)
					Economy.add(state.players[subject_id], grant)
	return events


## [param player] falls one rank: its favor drops to just below its rank's threshold.
static func _lose_rank(content: ContentDB, state: GameState, player: PlayerState) -> Array[GameEvent]:
	var rank: int = Imperium.rank_of(content, state, player)
	if rank <= 1:
		return []
	var floor_favor: int = Imperium.subject_def(content, player).ranks[rank - 1].favor
	return Imperium.gain_favor(content, state, player, floor_favor - 1 - player.favor, "senate")


## What [param proposal] would do, for the player.
static func describe(proposal: SenateDef.Proposal) -> String:
	match proposal.kind:
		SenateDef.TAX_RELIEF:
			return Lang.t("%s: every senator's tax %d points lower for %d months") % [proposal.name, proposal.amount, proposal.months]
		SenateDef.LEVY:
			return Lang.t("%s: every senator pays %d gold into the treasury") % [proposal.name, proposal.amount]
		SenateDef.GRANT:
			return Lang.t("%s: the treasury pays every senator who came %d gold") % [proposal.name, proposal.amount]
	return proposal.name
