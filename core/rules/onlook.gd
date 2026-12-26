class_name Onlook
extends RefCounted
## Looking at troops that are not yours, as on a battlefield, without attacking them: who can be looked at, and what of a unit stays secret.
##
## - Everyone in sight can be looked at: independents, enemies and friends, but nobody out of sight or hidden ([method Stealth.hidden_from]).
## - A site's own guards ([method ConquestRules.garrison_army]) can be looked at while the site is in sight.
## - What a unit wears stays secret, and so does what that adds to it: its numbers and traits are shown without it
##   ([method Traits.fighting_def]), with a sign that it wears something.


## The armies on [param pos] that are not [param viewer]'s and that they can see, in id order, the guards of the site there last.
## An army that waits to attack is where its battle will be.
static func at(content: ContentDB, state: GameState, viewer: int, pos: WorldPos) -> Array[ArmyState]:
	var found: Array[ArmyState] = armies_at(content, state, viewer, pos)
	var site: SiteState = state.site_at(pos)
	if site != null and site.owner != viewer and Sight.sees(content, state, viewer, pos):
		var guards: ArmyState = ConquestRules.garrison_army(content, state, site, viewer, true)
		if guards != null:
			found.append(guards)
	return found


## [method at] without the guards of a site, who have no card on the map.
static func armies_at(content: ContentDB, state: GameState, viewer: int, pos: WorldPos) -> Array[ArmyState]:
	var found: Array[ArmyState] = []
	for army_id: int in state.army_ids_sorted():
		var army: ArmyState = state.armies[army_id]
		var where: WorldPos = army.attack_target if army.attack_target != null else army.pos
		if army.owner != viewer and where.equals(pos) and not army.units.is_empty() and not Stealth.hidden_from(content, state, viewer, army):
			found.append(army)
	return found


## Whether [param unit] of [param army] wears anything.
static func wears(army: ArmyState, unit: UnitState) -> bool:
	return army != null and army.items.any(func(item: ItemState) -> bool: return item.bearer == unit.id)


## The traits [param unit] of [param army] has only from what it wears.
static func lent_traits(content: ContentDB, army: ArmyState, unit: UnitState) -> PackedStringArray:
	var plain: PackedStringArray = Traits.fighting_def(content, army, unit, false).traits
	var lent: PackedStringArray = PackedStringArray()
	for trait_id: String in Traits.fighting_def(content, army, unit).traits:
		if not plain.has(trait_id):
			lent.append(trait_id)
	return lent
