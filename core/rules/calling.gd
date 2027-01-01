class_name Calling
extends RefCounted
## The Call of the Depths ([constant RitualDef.CALL], [CallingDef]): somebody calls into the water, and something answers. What it is depends on how the
## stars stand ([Stars]): for the most part a swarm of fish or some lesser creature of the sea when they stand badly, Deep Ones and even ancient ones when
## they stand perfectly. Whoever comes joins the army, always several together and never one of the great ones.
##
## It works only on water: at sea, or beneath it. Creatures who live in the water alone get a trait that lets them come ashore
## ([member CallingDef.lent]), else the army could never land again. Whom the commanders cannot lead stays on the tile as a guard.


## Why [param army] cannot call where it stands; "" when it can.
static func refusal(content: ContentDB, state: GameState, army: ArmyState) -> String:
	if Ships.on_water(content, state, army.pos) or Depths.sea_of(content, state, army.pos.world) != null:
		return ""
	return Lang.t("The army must be on the water, or beneath it.")


## [param army] calls. Returns the news.
static func call_out(content: ContentDB, state: GameState, army: ArmyState, def: CallingDef) -> GameEvent:
	var answer: String = _draw(def.shares_of(Stars.phase(content, state).kind), state.rng)
	var told: Dictionary = {"player": army.owner, "army": army.id, "answer": answer, "pos": army.pos.to_dict()}
	if answer == CallingDef.FISH:
		var food: int = state.rng.range_int(def.food.x, def.food.y)
		Economy.add(state.players[army.owner], {"food": food} as Dictionary[String, int])
		told["food"] = food
		return GameEvent.make(GameEvent.DEEP_ANSWERED, told)
	var weights: Dictionary[String, int] = {}
	for index: int in def.answers[answer].size():
		var one: CallingDef.Shoal = def.answers[answer][index]
		weights[str(index)] = one.weight
	var shoal: CallingDef.Shoal = def.answers[answer][_draw(weights, state.rng).to_int()]
	var kind: UnitDef = content.get_unit(shoal.unit)
	var count: int = state.rng.range_int(shoal.count.x, shoal.count.y)
	var came: Dictionary[int, int] = {}
	for _one: int in count:
		var unit: UnitState = UnitState.create(state.new_id(), kind)
		if not def.lent.is_empty() and kind.has_rule(TraitDef.MARINE) and not kind.has_rule(TraitDef.DRIES_OUT):
			unit.traits[def.lent] = Traits.FOREVER
		army.units.append(unit)
		came[unit.id] = army.id
	Offering.settle(content, state, came)
	told["unit"] = kind.id
	told["count"] = count
	told["left"] = came.keys().filter(func(unit_id: int) -> bool: return not army.has_unit(unit_id)).size()
	return GameEvent.make(GameEvent.DEEP_ANSWERED, told)


## A key of [param shares], the likelier the larger its share.
static func _draw(shares: Dictionary[String, int], rng: GameRng) -> String:
	var total: int = 0
	for name: String in shares:
		total += shares[name]
	var roll: int = rng.range_int(1, maxi(total, 1))
	for name: String in shares:
		roll -= shares[name]
		if roll <= 0:
			return name
	return shares.keys()[0]


## How likely each answer is while the stars stand like [param phase], in percent.
static func percents(def: CallingDef, phase: String) -> Dictionary[String, int]:
	var shares: Dictionary[String, int] = def.shares_of(phase)
	var total: int = 0
	for name: String in shares:
		total += shares[name]
	var found: Dictionary[String, int] = {}
	for name: String in shares:
		if shares[name] > 0:
			found[name] = roundi(shares[name] * 100.0 / total)
	return found
