class_name Rites
extends RefCounted
## The ritual that makes ghouls of captives ([constant RitualDef.WAKE]). Its caster chooses how many are sacrificed. A few percent only die
## ([member RitualDef.deaths]), all others stand up again as [member RitualDef.unit].
##
## - It costs nothing but **blood**, one hit point of the caster for every [member RitualDef.blood] people, taken when it begins, and
##   **movement**: more than he has in a month. He gives all of it, month after month, until it is paid ([member ArmyState.rite]).
## - The captives die when it is done. When he leaves, falls, stops it ([StopRiteCommand]) or nobody is left to sacrifice, it is over, and the blood is lost.


## The most people [param army] can sacrifice: as many as are here, and as many as its commander has blood for.
static func most(content: ContentDB, state: GameState, army: ArmyState, ritual: RitualDef) -> int:
	var leader: UnitState = army.commander()
	if leader == null:
		return 0
	return mini(Cult.captives_at(content, state, army), maxi(leader.hp - 1, 0) * maxi(ritual.blood, 1))


## The hit points it costs to sacrifice [param count] people.
static func blood_for(ritual: RitualDef, count: int) -> int:
	return ceili(count / float(maxi(ritual.blood, 1)))


## Why [param army] cannot begin [param ritual] with [param count] people (0: with any number); "" when it can.
static func refusal(content: ContentDB, state: GameState, army: ArmyState, ritual: RitualDef, count: int) -> String:
	if army.rite != null:
		return Lang.t("This ritual is going on already.")
	if army.attack_target != null:
		return Lang.t("An army waiting to attack cannot do that.")
	if army.points_left() <= 0:
		return Lang.t("The army has no movement left this month.")
	if Cult.captives_at(content, state, army) == 0:
		return Lang.t("There are no captives here.")
	var able: int = most(content, state, army, ritual)
	if able <= 0:
		return Lang.t("He has no blood left to give.")
	return "" if count <= able else Lang.t("He can sacrifice %d at most.") % able


## [param army] begins [param ritual]: its commander bleeds, and gives what movement he has left this month.
static func begin(content: ContentDB, state: GameState, army: ArmyState, ritual: RitualDef, count: int) -> Array[GameEvent]:
	var leader: UnitState = army.commander()
	leader.hp -= blood_for(ritual, count)
	army.rite = RiteState.new()
	army.rite.ritual = ritual.id
	army.rite.count = count
	army.rite.left = ritual.ap
	army.rite.unit = leader.id
	army.rite.pos = army.pos.duplicate_pos()
	return _go_on(content, state, army)


## A new month: whoever is in the middle of it gives his movement again. Run after the armies have rested.
static func month_begins(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for army: ArmyState in state.owned_armies():
		if army.rite == null:
			continue
		if army.leaderless() or army.leader_id != army.rite.unit or not army.pos.equals(army.rite.pos) or Cult.captives_at(content, state, army) == 0:
			army.rite = null
			events.append(GameEvent.make(GameEvent.RITE_BROKEN, {"player": army.owner, "army": army.id, "pos": army.pos.to_dict()}))
			continue
		events.append_array(_go_on(content, state, army))
	return events


static func _go_on(content: ContentDB, state: GameState, army: ArmyState) -> Array[GameEvent]:
	army.rite.left -= army.points_left()
	army.spend_all()
	if army.rite.left > 0:
		return []
	var ritual: RitualDef = content.get_ritual(army.rite.ritual)
	var given: int = Cult.spend_captives(content, state, army, army.rite.count)
	army.rite = null
	var died: int = mini(roundi(given * state.rng.range_int(ritual.deaths.x, ritual.deaths.y) / 100.0), given)
	if given > died:
		Cult._rise(content, state, state.players[army.owner], army.pos, {ritual.unit: given - died} as Dictionary[String, int])
	return [GameEvent.make(GameEvent.GHOULS_ROSE, {"player": army.owner, "army": army.id, "count": given - died, "died": died, "unit": ritual.unit, "pos": army.pos.to_dict()})]


## Of [param given] people who were sacrificed in another ritual some stand up again, by chance ([member CultDef.remains]). Null when nobody does.
static func by_chance(content: ContentDB, state: GameState, army: ArmyState, given: int) -> GameEvent:
	var cult: CultDef = Cult.of_army(content, state, army)
	var some: int = 0
	for _one: int in given if cult != null and not cult.remains.is_empty() else 0:
		some += 1 if state.rng.range_int(1, 100) <= cult.remains_percent else 0
	if some == 0:
		return null
	Cult._rise(content, state, state.players[army.owner], army.pos, {cult.remains: some} as Dictionary[String, int])
	return GameEvent.make(GameEvent.GHOULS_ROSE, {"player": army.owner, "army": army.id, "count": some, "died": -1, "unit": cult.remains, "pos": army.pos.to_dict()})
