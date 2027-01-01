class_name Depths
extends RefCounted
## The world beneath the sea ([SeaDef]): who can go there and stay, how far one sees, and the currents.
##
## - Down and up ([DiveCommand]): from any tile of the sea to the one beneath it and back, the whole month's movement each way. Every unit
##   of the army must be able to: Amphibian ones, or those that have both Water Breathing and Diving. Marine ones live there and never
##   come up, but for those who only dry out on land ([constant TraitDef.DRIES_OUT]).
## - Air: who has only Water Breathing and Diving can stay [constant AIR_MONTHS] months, then loses half its hit points at the end of every
##   month until it comes up. Who can breathe no more (a pill wears off) loses them at once.
## - Pressure: terrain with harm "pressure" ([Perils]) wears down everyone but those born to the deep.
## - Light: how far an army sees depends on the biome ([member SeaDef.Biome.sight]), not for units that glow.
## - Currents: whoever stands in one when the month ends is carried along it.
## Independents live there: none of it touches them but the currents.

## How many months a diver can stay down, and how much of its hit points one without air loses each month, in percent.
const AIR_MONTHS: int = 6
const DROWNING: int = 50


## The settings of world [param world] when it lies beneath a sea; null for every other.
static func sea_of(content: ContentDB, state: GameState, world: int) -> SeaDef:
	if world < 0 or world >= state.worlds.size() or state.worlds[world].above < 0:
		return null
	var def: WorldDef = content.get_world(state.worlds[world].def_id)
	return def.sea if def != null else null


## The world beneath the sea of [param world]; -1 for none.
static func beneath(state: GameState, world: int) -> int:
	for index: int in state.worlds.size():
		if state.worlds[index].above == world:
			return index
	return -1


## Where diving from [param pos], or coming up, leads: the same tile of the other world; null where no sea joins the two.
static func other_side(content: ContentDB, state: GameState, pos: WorldPos) -> WorldPos:
	var down: bool = state.worlds[pos.world].above < 0
	var other: int = beneath(state, pos.world) if down else state.worlds[pos.world].above
	if other < 0:
		return null
	var sea: SeaDef = sea_of(content, state, other if down else pos.world)
	var surface: WorldMap = state.worlds[pos.world if down else other]
	if sea == null or not surface.in_bounds(pos.cell):
		return null
	var water: String = surface.terrain_at(pos.cell)
	return WorldPos.at(other, pos.cell) if sea.is_sea(water) or sea.closed.has(water) else null


## Why [param army] cannot dive or come up where it stands; "" when it can.
static func refusal(content: ContentDB, state: GameState, army: ArmyState) -> String:
	var to: WorldPos = other_side(content, state, army.pos)
	if to == null:
		return Lang.t("There is no sea here to dive into.")
	var down: bool = state.worlds[to.world].above >= 0
	var sea: SeaDef = sea_of(content, state, to.world if down else army.pos.world)
	if sea.closed.has(state.worlds[army.pos.world if down else to.world].terrain_at(army.pos.cell)):
		return Lang.t("Ice covers the sea here.")
	var ground: TerrainDef = content.get_terrain(state.worlds[to.world].terrain_at(to.cell))
	if down and (ground == null or not ground.passable):
		return Lang.t("There is no ground to stand on below.")
	for unit: UnitState in army.units:
		var def: UnitDef = Traits.fighting_def(content, army, unit)
		if def == null or def.carries > 0:
			continue
		if not down and def.has_rule(TraitDef.MARINE) and not def.has_rule(TraitDef.DRIES_OUT):
			return Lang.t("%s cannot live out of the water.") % def.name
		if down and not can_dive(def):
			return Lang.t("%s cannot dive: only the Amphibian can, or who has both Water Breathing and Diving.") % def.name
	if not ConquestRules.hostile_armies_at(content, state, to, army.owner).is_empty():
		return Lang.t("Enemies wait right below.") if down else Lang.t("Enemies wait right above.")
	if army.ap < army.max_ap(content):
		return Lang.t("It takes the whole month's movement.")
	return ""


static func can_dive(def: UnitDef) -> bool:
	return def.has_rule(TraitDef.AMPHIBIAN) or def.has_rule(TraitDef.MARINE) or (def.has_rule(TraitDef.WATER_BREATHING) and def.has_rule(TraitDef.DIVING))


## How many more months [param unit] can stay beneath the sea; -1 for as long as it likes, 0 when it drowns when this month ends.
static func air_left(def: UnitDef, unit: UnitState) -> int:
	if def.has_rule(TraitDef.AMPHIBIAN) or def.has_rule(TraitDef.MARINE):
		return -1
	return maxi(AIR_MONTHS - unit.under, 0) if def.has_rule(TraitDef.WATER_BREATHING) else 0


## The month of all armies beneath the sea is over: those who breathe there only for a time are a month nearer to drowning, and those
## without air lose hit points. Whoever is up again has all their air.
static func breathe(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	# Kinds of units that live beneath the sea as long as they like.
	var at_home: Dictionary[String, bool] = {}
	for army: ArmyState in state.owned_armies():
		if army.asleep() and army.items.is_empty() and army.traits.is_empty():
			var easy: bool = sea_of(content, state, army.pos.world) == null
			for squad: ArmyState.Squad in army.squads() if not easy else ([] as Array[ArmyState.Squad]):
				if not at_home.has(squad.def_id):
					var kind: UnitDef = content.get_unit(squad.def_id)
					at_home[squad.def_id] = kind == null or kind.has_rule(TraitDef.AMPHIBIAN) or kind.has_rule(TraitDef.MARINE)
			if easy or army.squads().all(func(squad: ArmyState.Squad) -> bool: return at_home[squad.def_id]):
				continue
		if sea_of(content, state, army.pos.world) == null:
			for unit: UnitState in army.units:
				unit.under = 0
			continue
		var losses: Dictionary[int, int] = {}
		for unit: UnitState in army.units:
			var def: UnitDef = Traits.fighting_def(content, army, unit)
			if def == null:
				continue
			var left: int = air_left(def, unit)
			if left == 0:
				losses[unit.id] = ceili(def.hp * DROWNING / 100.0)
			unit.under = 0 if left < 0 else unit.under + 1
		if not losses.is_empty():
			Perils.hurt(content, state, army, losses, {"why": "drowning"}, events)
	return events


## How many tiles [param army] sees where it stands.
static func sight_of(content: ContentDB, state: GameState, army: ArmyState) -> int:
	var biome: SeaDef.Biome = biome_at(content, state, army.pos)
	if biome == null:
		return content.sight_army
	if army.asleep() and army.items.is_empty() and army.traits.is_empty():
		var glows: bool = army.squads().any(func(squad: ArmyState.Squad) -> bool:
			return content.get_unit(squad.def_id) != null and content.get_unit(squad.def_id).has_rule(TraitDef.GLOWING))
		return maxi(content.sight_army, biome.sight) if glows else biome.sight
	for unit: UnitState in army.units:
		var def: UnitDef = Traits.fighting_def(content, army, unit)
		if def != null and def.has_rule(TraitDef.GLOWING):
			return maxi(maxi(content.sight_army, biome.sight), Offering.gift(content, army, TraitDef.DEEP_SIGHT))
	return maxi(biome.sight, Offering.gift(content, army, TraitDef.DEEP_SIGHT))


## The biome of [param pos]; null when it is not beneath a sea, or rock.
static func biome_at(content: ContentDB, state: GameState, pos: WorldPos) -> SeaDef.Biome:
	var sea: SeaDef = sea_of(content, state, pos.world)
	return sea.biome_of(state.worlds[pos.world].terrain_at(pos.cell)) if sea != null else null


## The current flowing over [param pos] and how far along it that tile is: (which of [member WorldMap.currents], which of its tiles);
## (-1, -1) for none.
static func current_at(state: GameState, pos: WorldPos) -> Vector2i:
	var lanes: Array[WorldMap.Current] = state.worlds[pos.world].currents
	for index: int in lanes.size():
		var along: int = lanes[index].along(pos.cell)
		if along >= 0:
			return Vector2i(index, along)
	return Vector2i(-1, -1)


## The currents carry every army in them along, unless it waits to attack: as far as they flow in a month, up to their end or to a tile
## where enemies stand. Bands on their way to a goal ([BandState]) live here and hold their course; only those that drift about are carried.
## An army beside the middle of a broad one stays beside it as long as it is that broad.
static func flow(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for world: int in state.worlds.size():
		var map: WorldMap = state.worlds[world]
		var sea: SeaDef = sea_of(content, state, world)
		if sea == null or map.currents.is_empty():
			continue
		for army: ArmyState in state.armies_on(world):
			var at: Vector2i = current_at(state, army.pos)
			if at.x < 0 or army.attack_target != null or (army.band != null and army.band.goal != null) or Swarm.leads(content, army):
				continue
			var lane: WorldMap.Current = map.currents[at.x]
			var path: Array[Array] = []
			var to: WorldPos = army.pos
			for along: int in range(at.y + 1, mini(at.y + sea.current_speed, lane.cells.size() - 1) + 1):
				var ahead: Vector2i = to.cell + lane.cells[along] - lane.cells[along - 1]
				var next: WorldPos = WorldPos.at(world, ahead if lane.along(ahead) == along else lane.cells[along])
				if not ConquestRules.hostile_armies_at(content, state, next, army.owner).is_empty():
					break
				path.append([next.cell.x, next.cell.y, world])
				to = next
			if path.is_empty():
				continue
			var from: WorldPos = army.pos.duplicate_pos()
			army.pos = to
			events.append(GameEvent.make(GameEvent.ARMY_MOVED, {"army": army.id, "from": from.to_dict(), "to": army.pos.to_dict(), "path": path}))
	return events
