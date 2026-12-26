class_name Broods
extends RefCounted
## Camps that grow by what their raiders bring home ([BandDef.Brood], data/bands.json), as the nests of the Carapace Legion do: besides what
## comes to them as to every lair ([Independents]), they eat the food and the people their raiders carried off, and raise one unit a month from
## it. The more a camp has eaten in all, the greater what it can raise. Whoever takes the camp ends all that: it starts anew.


## The raiders in [param army] are home at the camp [param site] with what they carried.
static func bring(army: ArmyState, site: SiteState) -> void:
	if army.band == null or army.band.food <= 0:
		return
	site.store += army.band.food
	site.eaten += army.band.food
	army.band.food = 0


## The month at the camp [param site]: its guard raises what it saved for, or saves on. Returns the events.
static func month_passed(content: ContentDB, state: GameState, site: SiteState, def: SiteDef) -> Array[GameEvent]:
	var band: BandDef = content.bands[def.band] if content.bands.has(def.band) else null
	if band == null or band.brood == null or site.store <= 0:
		return []
	var guard: ArmyState = Bands.guard_of(state, site)
	if guard == null or guard.units.size() >= band.brood.most:
		return []
	var kind: BandDef.Kind = _raising(state, site, guard, band.brood)
	if kind == null or site.store < kind.food:
		return []
	site.store -= kind.food
	site.raising = ""
	guard.units.append(UnitState.create(state.new_id(), content.get_unit(kind.unit)))
	return [GameEvent.make(GameEvent.LAIR_GREW, {"site": site.id, "units": guard.units.size()})]


## Forgets all that the camp [param site] ate and saved.
static func forget(site: SiteState) -> void:
	site.store = 0
	site.eaten = 0
	site.raising = ""
	site.eggs = 0
	site.royal = 0


## What the camp saves its food for: once chosen, at random among what it can raise by now, it stays with it.
static func _raising(state: GameState, site: SiteState, guard: ArmyState, brood: BandDef.Brood) -> BandDef.Kind:
	var kinds: Array[BandDef.Kind] = []
	var total: int = 0
	for kind: BandDef.Kind in brood.kinds:
		if kind.from > site.eaten or (kind.most > 0 and _count(guard, kind.unit) >= kind.most):
			continue
		if kind.unit == site.raising:
			return kind
		kinds.append(kind)
		total += kind.weight
	if kinds.is_empty():
		return null
	var roll: int = state.rng.range_int(1, total)
	for kind: BandDef.Kind in kinds:
		roll -= kind.weight
		if roll <= 0:
			site.raising = kind.unit
			return kind
	return null


static func _count(army: ArmyState, unit_id: String) -> int:
	var count: int = 0
	for unit: UnitState in army.units:
		if unit.def_id == unit_id:
			count += 1
	return count
