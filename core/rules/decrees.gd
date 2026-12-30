class_name Decrees
extends RefCounted
## The Kaiser's decrees ([DecreesDef] on the overlord's faction): now and then the ruler of an NPC overlord names a
## target at random (a logic behind it comes later), and its subjects earn favor by carrying it out:
## - conquer: take a site from whoever holds it;
## - destroy: beat an army in battle (one that attacks it, or that it attacks, and loses);
## - peace: attack nothing of a faction until the decree ends (the design's "befriend", until diplomacy).
## While the overlord hunts rebels, its decrees name them. A conquer or destroy decree nobody fulfils lapses and
## costs every subject favor; one whose target is gone otherwise is void. Only issued while it has subjects.


## The month passes for every overlord with decrees: open ones end when their time is out or their target is
## gone, and a new one may be issued.
static func month_passed(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for lord: PlayerState in state.players:
		var faction: FactionDef = content.get_faction(lord.faction_id) if lord.npc and not lord.eliminated else null
		if faction == null or faction.decrees == null:
			continue
		var subjects: Array[PlayerState] = Imperium.subjects_of(content, state, lord)
		for decree: DecreeState in lord.decrees.duplicate():
			var outcome: String = ""
			if decree.kind == DecreesDef.CONQUER and (not state.sites.has(decree.site) or _serves(content, state, lord, state.sites[decree.site].owner)):
				outcome = "void"
			elif decree.kind == DecreesDef.DESTROY and state.get_army(decree.army) == null:
				outcome = "void"
			elif decree.kind == DecreesDef.PEACE and state.players[decree.target].eliminated:
				outcome = "void"
			elif state.turn >= decree.until:
				outcome = "kept" if decree.kind == DecreesDef.PEACE else "lapsed"
			if outcome.is_empty():
				continue
			lord.decrees.erase(decree)
			events.append(_ended(lord, decree, outcome, -1))
			for subject: PlayerState in subjects:
				if outcome == "kept" and not decree.broken.has(subject.id):
					events.append_array(Imperium.gain_favor(content, state, subject, faction.decrees.reward[decree.kind], "decree"))
				elif outcome == "lapsed":
					events.append_array(Imperium.gain_favor(content, state, subject, -faction.decrees.penalty, "decree"))
		if subjects.is_empty() or state.turn < lord.next_decree or lord.decrees.size() >= faction.decrees.active:
			continue
		var decree_made: DecreeState = issue(content, state, lord, faction.decrees)
		lord.next_decree = state.turn + faction.decrees.every
		if decree_made != null:
			events.append(GameEvent.make(GameEvent.DECREE_ISSUED, {"by": lord.id, "decree": decree_made.to_dict()}))
	return events


## A new decree of [param lord]'s at random among the kinds with a target; null when there is none.
static func issue(content: ContentDB, state: GameState, lord: PlayerState, def: DecreesDef) -> DecreeState:
	var options: Dictionary[String, Array] = {}
	var rebels: Array[PlayerState] = Imperium.rebels_of(content, state, lord)
	for kind: String in DecreesDef.KINDS:
		if not def.reward.has(kind):
			continue
		var found: Array = _targets(content, state, lord, kind, rebels)
		if not found.is_empty():
			options[kind] = found
	if options.is_empty():
		return null
	var kinds: Array[String] = options.keys()
	var kind_picked: String = kinds[state.rng.range_int(0, kinds.size() - 1)]
	var found_targets: Array = options[kind_picked]
	var picked: int = roundi(DictRead.to_float(found_targets[state.rng.range_int(0, found_targets.size() - 1)]))
	var decree: DecreeState = DecreeState.new()
	decree.id = state.new_id()
	decree.kind = kind_picked
	decree.issued = state.turn
	decree.until = state.turn + def.months
	match kind_picked:
		DecreesDef.CONQUER:
			decree.site = picked
		DecreesDef.DESTROY:
			decree.army = picked
		DecreesDef.PEACE:
			decree.target = picked
	lord.decrees.append(decree)
	return decree


## The ids a [param kind] decree could name: sites, armies or players on the overlord's worlds that are neither
## its own nor its subjects', and not named already; only the rebels' while there are any.
static func _targets(content: ContentDB, state: GameState, lord: PlayerState, kind: String, rebels: Array[PlayerState]) -> Array:
	var worlds: Dictionary[int, bool] = {}
	for site: SiteState in state.sites_of(lord.id):
		worlds[site.pos.world] = true
	var named: Dictionary[int, bool] = {}
	for decree: DecreeState in lord.decrees:
		named[decree.site if decree.kind == DecreesDef.CONQUER else decree.army if decree.kind == DecreesDef.DESTROY else decree.target] = true
	var rebel_ids: Array[int] = []
	for rebel: PlayerState in rebels:
		rebel_ids.append(rebel.id)
	var found: Array[int] = []
	match kind:
		DecreesDef.CONQUER:
			for site_id: int in state.site_ids_sorted():
				var site: SiteState = state.sites[site_id]
				if worlds.has(site.pos.world) and not site.hidden and not site.cloaked and not named.has(site_id) and not _serves(content, state, lord, site.owner) \
						and (rebel_ids.is_empty() or rebel_ids.has(site.owner)):
					found.append(site_id)
		DecreesDef.DESTROY:
			for army_id: int in state.army_ids_sorted():
				var army: ArmyState = state.armies[army_id]
				if worlds.has(army.pos.world) and not named.has(army_id) and not army.is_empty() \
						and not _serves(content, state, lord, army.owner) and (rebel_ids.is_empty() or rebel_ids.has(army.owner)):
					found.append(army_id)
		DecreesDef.PEACE:
			if rebel_ids.is_empty():
				for player: PlayerState in state.players:
					if not player.npc and not player.eliminated and not named.has(player.id) and not player.rebel \
							and not _serves(content, state, lord, player.id):
						found.append(player.id)
	return found


## Whether [param owner_id] is [param lord] itself or one of its subjects.
static func _serves(content: ContentDB, state: GameState, lord: PlayerState, owner_id: int) -> bool:
	if owner_id == lord.id:
		return true
	if owner_id < 0:
		return false
	var serving: PlayerState = Imperium.overlord(content, state, state.players[owner_id])
	return serving != null and serving.id == lord.id


## Credits this month's battles and captures (the events of [method ConquestRules.resolve_attacks]) to the
## decrees: a conquest or a destruction done by a subject, or a peace it broke.
static func record(content: ContentDB, state: GameState, events: Array[GameEvent]) -> Array[GameEvent]:
	var made: Array[GameEvent] = []
	var winner: int = -1
	var loser: int = -1
	for event: GameEvent in events:
		if event.type == GameEvent.BATTLE:
			var owners: Array = DictRead.get_array(event.data, "owners")
			if owners.size() < 2:
				continue
			var side: int = DictRead.get_int(event.data, "winner")
			winner = roundi(DictRead.to_float(owners[side]))
			loser = roundi(DictRead.to_float(owners[1 - side]))
			made.append_array(_breach(content, state, roundi(DictRead.to_float(owners[Battle.ATTACKER])), roundi(DictRead.to_float(owners[Battle.DEFENDER]))))
		elif event.type == GameEvent.ARMY_DESTROYED and DictRead.get_string(event.data, "reason") == "defeated":
			if DictRead.get_int(event.data, "owner", -99) == loser:
				made.append_array(_fulfil(content, state, DecreesDef.DESTROY, DictRead.get_int(event.data, "army"), winner))
		elif event.type == GameEvent.SITE_CAPTURED:
			made.append_array(_breach(content, state, DictRead.get_int(event.data, "player", -1), DictRead.get_int(event.data, "from", -1)))
			made.append_array(_fulfil(content, state, DecreesDef.CONQUER, DictRead.get_int(event.data, "site"), DictRead.get_int(event.data, "player", -1)))
	return made


## [param player] carried out a [param kind] decree on [param target_id], if one names it and [param player]
## serves its issuer.
static func _fulfil(content: ContentDB, state: GameState, kind: String, target_id: int, player_id: int) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	if player_id < 0:
		return events
	var player: PlayerState = state.players[player_id]
	var lord: PlayerState = Imperium.overlord(content, state, player)
	if lord == null:
		return events
	for decree: DecreeState in lord.decrees.duplicate():
		var named: int = decree.site if kind == DecreesDef.CONQUER else decree.army
		if decree.kind == kind and named == target_id:
			lord.decrees.erase(decree)
			events.append(_ended(lord, decree, "done", player_id))
			var faction: FactionDef = content.get_faction(lord.faction_id)
			events.append_array(Imperium.gain_favor(content, state, player, faction.decrees.reward[kind], "decree"))
	return events


## A subject [param actor_id] struck [param target_id] against a peace decree: favor lost, once per decree.
static func _breach(content: ContentDB, state: GameState, actor_id: int, target_id: int) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	if actor_id < 0 or target_id < 0:
		return events
	var actor: PlayerState = state.players[actor_id]
	var lord: PlayerState = Imperium.overlord(content, state, actor)
	if lord == null:
		return events
	for decree: DecreeState in lord.decrees:
		if decree.kind == DecreesDef.PEACE and decree.target == target_id and not decree.broken.has(actor_id):
			decree.broken.append(actor_id)
			events.append(_ended(lord, decree, "broken", actor_id))
			events.append_array(Imperium.gain_favor(content, state, actor, -content.get_faction(lord.faction_id).decrees.breach, "decree"))
	return events


## Whether [param player] must not attack [param target_id] now (a peace decree of its overlord names it).
static func at_peace_with(content: ContentDB, state: GameState, player: PlayerState, target_id: int) -> bool:
	var lord: PlayerState = Imperium.overlord(content, state, player)
	if lord == null:
		return false
	for decree: DecreeState in lord.decrees:
		if decree.kind == DecreesDef.PEACE and decree.target == target_id:
			return true
	return false


static func _ended(lord: PlayerState, decree: DecreeState, outcome: String, player_id: int) -> GameEvent:
	return GameEvent.make(GameEvent.DECREE_ENDED, {"by": lord.id, "decree": decree.to_dict(), "outcome": outcome, "player": player_id})


## What [param decree] orders, for the player.
static func describe(content: ContentDB, state: GameState, decree: DecreeState) -> String:
	match decree.kind:
		DecreesDef.CONQUER:
			var site: SiteState = state.sites[decree.site] if state.sites.has(decree.site) else null
			if site != null:
				var def: SiteDef = content.get_site(site.def_id)
				return Lang.t("Conquer %s at (%d, %d)") % [def.name if def != null else site.def_id, site.pos.cell.x, site.pos.cell.y]
		DecreesDef.DESTROY:
			var army: ArmyState = state.get_army(decree.army)
			if army != null:
				var owner: String = state.players[army.owner].name if army.owner >= 0 else Lang.t("independents")
				return Lang.t("Destroy an army of %s, now at (%d, %d)") % [owner, army.pos.cell.x, army.pos.cell.y]
		DecreesDef.PEACE:
			return Lang.t("Keep the peace with %s") % state.players[decree.target].name
	return Lang.t("A decree whose target is gone")
