class_name Coalitions
extends RefCounted
## Political coalitions of an NPC overlord's subjects ([CoalitionsDef] on the overlord's faction):
## - two stand at the start, among the NPC senators, their heads higher in rank;
## - a senator whose home (its villa) another senator takes submits: it joins the taker's coalition, which the
##   taker founds if it has none, and gets its home back; a beaten head brings its whole coalition along;
## - members are allied, so they never fight each other; each pays its head a tribute on its gold income, and the
##   head gains a share of the favor its members earn by decrees.


## The coalition [param player_id] belongs to, or null.
static func of(state: GameState, player_id: int) -> CoalitionState:
	for coalition: CoalitionState in state.coalitions:
		if coalition.has(player_id):
			return coalition
	return null


static func def_of(content: ContentDB, state: GameState, coalition: CoalitionState) -> CoalitionsDef:
	if coalition.lord < 0 or coalition.lord >= state.players.size():
		return null
	var faction: FactionDef = content.get_faction(state.players[coalition.lord].faction_id)
	return faction.coalitions if faction != null else null


static func banner_of(content: ContentDB, state: GameState, coalition: CoalitionState) -> CoalitionsDef.Banner:
	var def: CoalitionsDef = def_of(content, state, coalition)
	return def.banners[coalition.banner % def.banners.size()] if def != null and not def.banners.is_empty() else null


static func name_of(content: ContentDB, state: GameState, coalition: CoalitionState) -> String:
	var banner: CoalitionsDef.Banner = banner_of(content, state, coalition)
	return banner.name if banner != null else Lang.t("A coalition")


## The coalitions standing when a game starts, with their senators' starting favor, and the first Senate called.
static func start(content: ContentDB, state: GameState) -> void:
	for lord: PlayerState in state.players:
		var faction: FactionDef = content.get_faction(lord.faction_id) if lord.npc else null
		if faction == null:
			continue
		if faction.senate != null and not faction.senate.proposals.is_empty():
			lord.senate_at = faction.senate.every
			lord.proposal = faction.senate.proposals[state.rng.range_int(0, faction.senate.proposals.size() - 1)].id
		if faction.coalitions == null:
			continue
		var def: CoalitionsDef = faction.coalitions
		var npcs: Array[PlayerState] = []
		for subject: PlayerState in Imperium.subjects_of(content, state, lord):
			if subject.npc:
				npcs.append(subject)
		for index: int in range(npcs.size() - 1, 0, -1):
			var other: int = state.rng.range_int(0, index)
			var held: PlayerState = npcs[index]
			npcs[index] = npcs[other]
			npcs[other] = held
		for subject: PlayerState in npcs:
			subject.favor = def.other_favor
		var next: int = 0
		for _n: int in def.start:
			if next >= npcs.size():
				break
			var head: PlayerState = npcs[next]
			next += 1
			head.favor = def.head_favor
			var coalition: CoalitionState = found(content, state, lord, head)
			for _m: int in def.start_members:
				if next >= npcs.size():
					break
				npcs[next].favor = def.member_favor
				join(content, state, coalition, npcs[next])
				next += 1


## A new coalition of [param lord]'s subjects with [param head] at its head, under the next banner not flown.
static func found(content: ContentDB, state: GameState, lord: PlayerState, head: PlayerState) -> CoalitionState:
	var coalition: CoalitionState = CoalitionState.new()
	coalition.id = state.new_id()
	coalition.lord = lord.id
	var flown: Dictionary[int, bool] = {}
	for other: CoalitionState in state.coalitions:
		flown[other.banner] = true
	var banners: int = maxi(content.get_faction(lord.faction_id).coalitions.banners.size(), 1)
	coalition.banner = state.coalitions.size() % banners
	for index: int in banners:
		if not flown.has(index):
			coalition.banner = index
			break
	coalition.head = head.id
	state.coalitions.append(coalition)
	return coalition


## [param player] joins [param coalition], leaving its own (a head brings all its members along); everyone in it
## is allied with everyone else.
static func join(content: ContentDB, state: GameState, coalition: CoalitionState, player: PlayerState) -> void:
	var joining: Array[int] = [player.id]
	var old: CoalitionState = of(state, player.id)
	if old == coalition:
		return
	if old != null:
		if old.head == player.id:
			joining = old.everyone()
			state.coalitions.erase(old)
		else:
			old.members.erase(player.id)
			for left: int in old.everyone():
				_relate(content, state, player.id, left, Relations.NEUTRAL)
	for joiner: int in joining:
		if not coalition.has(joiner):
			coalition.members.append(joiner)
	var everyone: Array[int] = coalition.everyone()
	for a: int in everyone:
		for b: int in everyone:
			if a < b:
				_relate(content, state, a, b, Relations.ALLIED)


static func _relate(content: ContentDB, state: GameState, a: int, b: int, level: String) -> void:
	if state.locked_relations.has(Relations.key(a, b)):
		return
	Relations.set_level(content, state, a, b, level)


## [param loser] submits to [param winner], who took its home: it joins the winner's coalition and gets its home
## back; their feuds end.
static func submit(content: ContentDB, state: GameState, loser: PlayerState, winner: PlayerState, home: SiteState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var coalition: CoalitionState = of(state, winner.id)
	if coalition == null:
		coalition = found(content, state, Imperium.overlord(content, state, winner), winner)
		events.append(GameEvent.make(GameEvent.COALITION_FOUNDED, {"coalition": coalition.id, "head": winner.id}))
	join(content, state, coalition, loser)
	home.owner = loser.id
	for feuding: PlayerState in [loser, winner]:
		feuding.feud = -1
	events.append(GameEvent.make(GameEvent.SENATOR_SUBMITTED, {"player": loser.id, "to": winner.id, "coalition": coalition.id}))
	return events


## A senator's home taken this month by a fellow senator (the events of [method ConquestRules.resolve_attacks])
## makes it submit.
static func record(content: ContentDB, state: GameState, events: Array[GameEvent]) -> Array[GameEvent]:
	var made: Array[GameEvent] = []
	for event: GameEvent in events:
		if event.type != GameEvent.SITE_CAPTURED:
			continue
		var taker_id: int = DictRead.get_int(event.data, "player", -1)
		var loser_id: int = DictRead.get_int(event.data, "from", -1)
		var site_id: int = DictRead.get_int(event.data, "site")
		if taker_id < 0 or loser_id < 0 or taker_id == loser_id or not state.sites.has(site_id):
			continue
		var taker: PlayerState = state.players[taker_id]
		var loser: PlayerState = state.players[loser_id]
		var lord: PlayerState = Imperium.overlord(content, state, taker)
		var loser_lord: PlayerState = Imperium.overlord(content, state, loser)
		if lord == null or loser_lord != lord or loser.home_site != site_id or not lord.npc:
			continue
		if content.get_faction(lord.faction_id).coalitions == null:
			continue
		made.append_array(submit(content, state, loser, taker, state.sites[site_id]))
	return made


## Each member pays its head the tribute on the gold of [param income] (the month's
## [constant GameEvent.INCOME] events).
static func collect_tribute(content: ContentDB, state: GameState, income: Array[GameEvent]) -> Array[GameEvent]:
	var made: Array[GameEvent] = []
	for event: GameEvent in income:
		if event.type != GameEvent.INCOME:
			continue
		var player_id: int = DictRead.get_int(event.data, "player")
		var coalition: CoalitionState = of(state, player_id)
		if coalition == null or coalition.head == player_id:
			continue
		var def: CoalitionsDef = def_of(content, state, coalition)
		if def == null:
			continue
		var player: PlayerState = state.players[player_id]
		var gold: int = DictRead.get_int(DictRead.get_dict(event.data, "income"), "gold")
		var tribute: int = mini(floori(gold * def.tribute / 100.0), player.resources["gold"] if player.resources.has("gold") else 0)
		if tribute <= 0:
			continue
		var paid: Dictionary[String, int] = {"gold": tribute}
		Economy.pay(player, paid)
		Economy.add(state.players[coalition.head], paid)
		made.append(GameEvent.make(GameEvent.TRIBUTE_PAID, {"player": player_id, "to": coalition.head, "gold": tribute}))
	return made


## The head's share of [param amount] favor a member of its coalition gained by decree.
static func share_favor(content: ContentDB, state: GameState, player: PlayerState, amount: int) -> Array[GameEvent]:
	var coalition: CoalitionState = of(state, player.id)
	if coalition == null or coalition.head == player.id or amount <= 0:
		return []
	var share: int = floori(amount * def_of(content, state, coalition).favor_share / 100.0)
	if share <= 0:
		return []
	return Imperium.gain_favor(content, state, state.players[coalition.head], share, "coalition")


## Drops eliminated senators and rebels from their coalitions; a coalition without its head follows its first
## member, and one left alone is dissolved.
static func month_passed(content: ContentDB, state: GameState) -> void:
	for coalition: CoalitionState in state.coalitions.duplicate():
		for player_id: int in coalition.everyone():
			var player: PlayerState = state.players[player_id] if player_id >= 0 and player_id < state.players.size() else null
			if player == null or player.eliminated or Imperium.overlord(content, state, player) == null:
				if coalition.head == player_id:
					coalition.head = -1
					if not coalition.members.is_empty():
						coalition.head = coalition.members[0]
						coalition.members.remove_at(0)
				else:
					coalition.members.erase(player_id)
		if coalition.head < 0 or coalition.members.is_empty():
			state.coalitions.erase(coalition)
