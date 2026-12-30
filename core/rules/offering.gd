class_name Offering
extends RefCounted
## The Offering to the Cube ([member CultDef.offering], a ritual with [member RitualDef.boon]) and what the god of the depths answers.
##
## - The Herald sacrifices captives at a dock of his, or in the Drowned Ruins. When the stars stand perfectly he is blessed, when they stand
##   badly he is cursed, and when nobody can read them chance decides ([Stars]). Each blessing and each curse is a trait he keeps ([TraitDef]) and
##   gets only once. They end with him: the next Herald has none.
## - Blessings: the Voice of the Sleeper, a spell by which ancient Deep Ones know him in battle and change sides ([method recognised]),
##   spared for some rounds by those they left ([member Battle.Fighter.spared]); he sees far
##   in the dark of the deep ([constant TraitDef.DEEP_SIGHT]); his army is faster beneath the sea ([constant TraitDef.SEA_PACE]); and the water
##   he changes works faster ([constant TraitDef.QUICK_CHANGE]).
## - Curses: away from water he withers ([constant TraitDef.SALT_BLOOD]); rest does not heal him ([constant TraitDef.RESTLESS]); the god hungers for
##   another Offering, and takes a blessing back when he has waited too long; and the Naga feel him from far away, veiled or not
##   ([constant TraitDef.SENSED]).

## Water this near keeps salt blood from drying.
const BY_WATER: int = 1


## The strongest [param rule] among the traits [param army] and its units have been given; 0 for none.
static func gift(content: ContentDB, army: ArmyState, rule: String) -> int:
	var most: int = 0
	for trait_def: TraitDef in content.traits_of(PackedStringArray(army.traits.keys())):
		most = maxi(most, trait_def.rules[rule] if trait_def.rules.has(rule) else 0)
	if army.asleep():
		return most
	for unit: UnitState in army.units:
		if unit.traits.is_empty():
			continue
		for trait_id: String in unit.traits:
			var own: TraitDef = content.get_trait(trait_id)
			if own != null and own.rules.has(rule):
				most = maxi(most, own.rules[rule])
	return most


# --- The ritual ---

## Whether the Offering can be held where [param army] stands.
static func holy_here(content: ContentDB, state: GameState, army: ArmyState) -> bool:
	if Cult.home_at(content, state, army.pos, army.owner) != null:
		return true
	var biome: SeaDef.Biome = Depths.biome_at(content, state, army.pos)
	return biome != null and Cult.of_army(content, state, army).offering.biomes.has(biome.id)


## The god answers the Herald who leads [param army].
static func answer(content: ContentDB, state: GameState, army: ArmyState) -> GameEvent:
	var rules: CultDef.Gifts = Cult.of_army(content, state, army).offering
	var herald: UnitState = army.commander()
	var fed: bool = herald.traits.erase(rules.hunger)
	var kind: String = Stars.phase(content, state).kind
	var good: bool = kind == Stars.PERFECT or (kind == Stars.UNREADABLE and state.rng.range_int(1, 100) <= 50)
	var left: Array[String] = []
	for trait_id: String in rules.blessings if good else rules.curses:
		if not herald.traits.has(trait_id):
			left.append(trait_id)
	var given: String = left[state.rng.range_int(0, left.size() - 1)] if not left.is_empty() else ""
	if not given.is_empty():
		Traits.grant_unit(content, army, herald, given, rules.patience if given == rules.hunger else Traits.FOREVER)
		if herald.chose_spells:
			herald.spells.append_array(content.get_trait(given).spells)
		# He may see farther now.
		ArmyState.moves += 1
	return GameEvent.make(GameEvent.OFFERING_ANSWERED, {"player": army.owner, "army": army.id, "good": good, "trait": given, "fed": fed})


# --- Month by month ---

## Of what wore off this month ([param ended], [constant GameEvent.TRAIT_ENDED]): the hunger of a god who got nothing ends with the loss of a blessing.
static func starve(content: ContentDB, state: GameState, ended: Array[GameEvent]) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for event: GameEvent in ended:
		var army: ArmyState = state.get_army(DictRead.get_int(event.data, "army"))
		var cult: CultDef = Cult.of_army(content, state, army)
		if cult == null or cult.offering == null or DictRead.get_string(event.data, "trait") != cult.offering.hunger:
			events.append(event)
			continue
		var herald: UnitState = null
		for unit: UnitState in army.units:
			herald = unit if unit.id == DictRead.get_int(event.data, "unit") else herald
		var held: Array[String] = []
		for trait_id: String in cult.offering.blessings:
			if herald != null and herald.traits.has(trait_id):
				held.append(trait_id)
		var lost: String = held[state.rng.range_int(0, held.size() - 1)] if not held.is_empty() else ""
		if not lost.is_empty():
			herald.traits.erase(lost)
			ArmyState.moves += 1
		events.append(GameEvent.make(GameEvent.GOD_TOOK_BACK, {"player": army.owner, "army": army.id, "trait": lost}))
	return events


## Whether [param pos] is in the sea or beside water.
static func by_water(content: ContentDB, state: GameState, pos: WorldPos) -> bool:
	if Depths.sea_of(content, state, pos.world) != null or (state.leviathan != null and pos.world == state.leviathan.world):
		return true
	for dy: int in range(-BY_WATER, BY_WATER + 1):
		for dx: int in range(-BY_WATER, BY_WATER + 1):
			var at: WorldPos = WorldPos.at(pos.world, pos.cell + Vector2i(dx, dy))
			if state.worlds[pos.world].in_bounds(at.cell) and Ships.on_water(content, state, at):
				return true
	return false


## The month of those with salt blood who are away from water.
static func wither(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for army: ArmyState in _armies(content, state):
		if gift(content, army, TraitDef.SALT_BLOOD) == 0 or by_water(content, state, army.pos):
			continue
		var losses: Dictionary[int, int] = {}
		for unit: UnitState in army.units:
			var def: UnitDef = Traits.fighting_def(content, army, unit)
			if def.has_rule(TraitDef.SALT_BLOOD):
				losses[unit.id] = Perils.month_share(state, unit, def.hp * def.rule(TraitDef.SALT_BLOOD) / 100.0)
		Perils.hurt(content, state, army, losses, {"why": "salt"}, events)
	return events


## Before a new month begins: who is carried by the tide in it ([member ArmyState.tide]).
static func turn_tides(content: ContentDB, state: GameState) -> void:
	for army: ArmyState in _armies(content, state):
		army.tide = gift(content, army, TraitDef.SEA_PACE) if Depths.sea_of(content, state, army.pos.world) != null else 0


## All armies of players who serve such a god.
static func _armies(content: ContentDB, state: GameState) -> Array[ArmyState]:
	var found: Array[ArmyState] = []
	for player: PlayerState in state.players:
		if not player.eliminated and Cult.of(content, player) != null:
			found.append_array(state.armies_of(player.id, true))
	return found


## Whom [param hunter], an army of a [param faction] that hates the Deep Ones, feels from far away and is sure to beat: the nearest; null for nobody.
static func felt_by(content: ContentDB, state: GameState, faction: FactionDef, hunter: ArmyState) -> ArmyState:
	if not faction.hates.has(content.madness_tag):
		return null
	var nearest: ArmyState = null
	for army: ArmyState in _armies(content, state):
		if army.pos.world != hunter.pos.world or army.owner == hunter.owner:
			continue
		var gap: int = Bands._gap(army.pos, hunter.pos)
		if gap > gift(content, army, TraitDef.SENSED) or (nearest != null and gap >= Bands._gap(nearest.pos, hunter.pos)):
			continue
		if NpcFactions.power_of(content, [hunter]) >= NpcFactions.PATROL_ODDS * NpcFactions.power_of(content, [army]):
			nearest = army
	return nearest


# --- The Voice of the Sleeper ---

## The ancient Deep Ones among [param armies] (their ids): those who can know the Herald.
static func ancients(content: ContentDB, state: GameState, armies: Array[ArmyState]) -> Dictionary[int, bool]:
	var found: Dictionary[int, bool] = {}
	for army: ArmyState in armies:
		if army.owner >= 0 and content.get_faction(state.players[army.owner].faction_id).horde != null:
			found[army.id] = true
	return found


## Those who changed sides in a battle ([param joined], [member Battle.Report.joined]) belong to the army they fought for from now on, the fallen
## ([param dead]) too. [param turned]: those among them who lost their minds ([Madness]). Returns the news.
static func recognised(state: GameState, joined: Dictionary[int, int], armies: Array[ArmyState], dead: Array[int], turned: Array[int] = []) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	if joined.is_empty():
		return events
	var came: Dictionary[int, int] = {}
	# The Lost by the player they came from and the army they came to.
	var lost: Dictionary[Vector2i, int] = {}
	for army: ArmyState in armies:
		var stay: Array[UnitState] = []
		for unit: UnitState in army.units:
			var to: ArmyState = state.get_army(joined[unit.id]) if joined.has(unit.id) else null
			if to == null or to == army:
				stay.append(unit)
				continue
			to.units.append(unit)
			if turned.has(unit.id):
				var way: Vector2i = Vector2i(army.owner, to.id)
				lost[way] = (lost[way] if lost.has(way) else 0) + 1
			else:
				came[to.id] = (came[to.id] if came.has(to.id) else 0) + (0 if dead.has(unit.id) else 1)
		if stay.size() < army.units.size():
			army.units = stay
	for army_id: int in came:
		if came[army_id] > 0:
			events.append(GameEvent.make(GameEvent.ANCIENTS_JOINED, {"player": state.get_army(army_id).owner, "army": army_id, "count": came[army_id]}))
	for way: Vector2i in lost:
		events.append(GameEvent.make(GameEvent.LOST_JOINED, {"player": state.get_army(way.y).owner, "army": way.y, "from": way.x, "count": lost[way]}))
	return events


## After the battle: those of [param joined] whom the commanders of their new army cannot lead stand guard where it is.
static func settle(content: ContentDB, state: GameState, joined: Dictionary[int, int]) -> void:
	for army_id: int in joined.values():
		var army: ArmyState = state.get_army(army_id)
		if army == null or not Leadership.limited(army):
			continue
		var over: int = Leadership.used(content, army) - Leadership.of(content, army)
		if over <= 0:
			continue
		var left: Array[UnitState] = []
		for unit: UnitState in army.units.duplicate():
			if over > 0 and joined.has(unit.id):
				over -= Leadership.points_of(content.get_unit(unit.def_id))
				left.append(unit)
		if left.is_empty():
			continue
		army.units = army.units.filter(func(unit: UnitState) -> bool: return not left.has(unit))
		Leadership.guard_on(state, army.pos, army.owner).units.append_array(left)
