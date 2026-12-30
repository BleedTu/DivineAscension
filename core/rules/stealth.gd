class_name Stealth
extends RefCounted
## Armies hidden by the land they stand on ([member TerrainDef.conceals], the Old Weald) and the ambushes they lay.
##
## - An army on such terrain, not on a site, is seen only by its owner, by players it may not be attacked by
##   (friends and allies), and by anyone with an army or a site next to it.
## - Units that lurk ([constant TraitDef.LURKS], the Sirens) hide anywhere, also on a site, as long as nobody else is in their army. They lay no
##   ambush by that.
## - Rebelling elites ([EliteRaids]) hide anywhere: those they fight see them only from near by ([member RebellionsDef.Kind.seen]), or from a
##   site that sees far, such as a Guard Tower with its soldiers ([method Sight.far_of]). They lay no ambush by that.
## - The veiled are seen by nobody but their player, wherever they are, but for True Sight ([Veil]). They lay no ambush by that.
## - Nobody knows of an army they cannot see: it does not block the way shown to them. An army walking into one
##   stops in front of it ([MoveCommand]).
## - A hidden army fighting one that stands (or comes from) outside such terrain ambushes it: the battle starts at
##   close quarters and the surprised side does nothing in the first rounds ([member Battle.Setting.ambusher]).
##   Whoever holds a site keeps watch and is never surprised.

## An army or site this near (tiles) sees who hides.
const SPOTTING_RANGE: int = 1


## Whether the land hides [param army] where it stands, or it hides itself.
static func concealed(content: ContentDB, state: GameState, army: ArmyState) -> bool:
	return _concealing(content, state, army.pos) or lurks(content, army) or Veil.hides(content, state, army)


## Whether all units of [param army] lurk by their nature.
static func lurks(content: ContentDB, army: ArmyState) -> bool:
	if army.asleep():
		return army.squads().all(func(squad: ArmyState.Squad) -> bool:
			return content.get_unit(squad.def_id) != null and content.get_unit(squad.def_id).has_rule(TraitDef.LURKS))
	for unit: UnitState in army.units:
		var def: UnitDef = content.get_unit(unit.def_id)
		if def == null or not def.has_rule(TraitDef.LURKS):
			return false
	return not army.is_empty()


static func _concealing(content: ContentDB, state: GameState, pos: WorldPos) -> bool:
	var terrain: TerrainDef = content.get_terrain(state.worlds[pos.world].terrain_at(pos.cell))
	return terrain != null and terrain.conceals and state.site_at(pos) == null


## Whether player [param viewer] does not see [param army]: out of sight in the fog of war ([Sight]) or hidden by the land.
static func hidden_from(content: ContentDB, state: GameState, viewer: int, army: ArmyState) -> bool:
	if army.owner == viewer:
		return false
	if state.fog and not Sight.sees(content, state, viewer, army.pos):
		return true
	if Veil.hides(content, state, army):
		return not Veil.seen_through(content, state, viewer, army)
	var lurking: bool = army.owner >= 0 and EliteRaids.runs(state.players[army.owner])
	if not (lurking or concealed(content, state, army)) or not Relations.can_attack(content, state, viewer, army.owner):
		return false
	if lurking:
		return not _finds(content, state, viewer, army)
	for dy: int in range(-SPOTTING_RANGE, SPOTTING_RANGE + 1):
		for dx: int in range(-SPOTTING_RANGE, SPOTTING_RANGE + 1):
			var near: WorldPos = WorldPos.at(army.pos.world, army.pos.cell + Vector2i(dx, dy))
			var site: SiteState = state.site_at(near)
			if site != null and site.owner == viewer:
				return false
			for other: ArmyState in state.armies_at(near):
				if other.owner == viewer:
					return false
	return true


## Whether player [param viewer] finds [param army] of elites who hide.
static func _finds(content: ContentDB, state: GameState, viewer: int, army: ArmyState) -> bool:
	var near: int = content.rebellions.kinds[ClassesDef.ELITES].seen
	var around: Rect2i = Rect2i(army.pos.cell - Vector2i.ONE * near, Vector2i.ONE * (near * 2 + 1))
	for other: ArmyState in state.armies_within(army.pos.world, around):
		if other.owner == viewer:
			return true
	for site: SiteState in state.sites_of(viewer):
		if site.pos.world != army.pos.world:
			continue
		var away: Vector2i = army.pos.cell - site.pos.cell
		if around.has_point(site.pos.cell):
			return true
		var far: int = Sight.far_of(content, site.def_id)
		if far > content.sight_site and Sight.reaches(far, away) and Garrisons.mans(content, state, site):
			return true
	return false


## Which side ambushes the other when [param attackers] attack [param target]: [constant Battle.ATTACKER],
## [constant Battle.DEFENDER], or -1 for neither.
static func ambusher(content: ContentDB, state: GameState, attackers: Array[ArmyState], target: WorldPos) -> int:
	if attackers.is_empty() or state.site_at(target) != null:
		return -1
	var attackers_hide: bool = true
	for army: ArmyState in attackers:
		attackers_hide = attackers_hide and _concealing(content, state, army.pos)
	var defenders_hide: bool = _concealing(content, state, target)
	if attackers_hide == defenders_hide:
		return -1
	return Battle.ATTACKER if attackers_hide else Battle.DEFENDER
