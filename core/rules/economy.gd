class_name Economy
extends RefCounted
## Income from sites, healing, and paying for things. Income and healing follow each world's rules
## ([WorldRules]); each faction also gathers its own resources from the sites it holds.


## What [param player_id] earns per month, by resource id: of what their sites and other players' sites make, what their
## control of the tile brings them ([RegionControl]; without regions all of their own) less the gold their classes keep
## ([Classes]), and the items they wear.
static func income_of(content: ContentDB, state: GameState, player_id: int) -> Dictionary[String, int]:
	var total: Dictionary[String, int] = {}
	# Amounts times their percent times ten thousandths, rounded down once added up.
	var shares: Dictionary[String, int] = {}
	var player: PlayerState = state.players[player_id]
	var led: bool = Provision.active(state, player) and not Classes.leaders_of(content, state, player_id).is_empty()
	for site: SiteState in state.sites_of(player_id):
		_add_share(shares, made_for_owner(content, state, site), RegionControl.goods_of(content, state, player_id, site), Classes.gold_left(content, state, player, site, led))
	for site: SiteState in RegionControl.tapped_by(content, state, player_id):
		_add_share(shares, WorldRules.site_income(content, state, site), RegionControl.goods_of(content, state, player_id, site), Classes.gold_left(content, state, player, site, led))
	_add_whole(total, shares)
	var worn: Dictionary[String, int] = Items.income_of(content, state, player_id)
	for resource_id: String in worn:
		total[resource_id] = (total[resource_id] if total.has(resource_id) else 0) + worn[resource_id]
	return total


## What [param player_id]'s own sites make each month that does not reach them: others get it, or it is lost.
static func missed_of(content: ContentDB, state: GameState, player_id: int) -> Dictionary[String, int]:
	var shares: Dictionary[String, int] = {}
	for site: SiteState in state.sites_of(player_id):
		_add_share(shares, made_for_owner(content, state, site), 100 - RegionControl.goods_of(content, state, player_id, site))
	var missed: Dictionary[String, int] = {}
	_add_whole(missed, shares)
	return missed


## What [param player_id] gets each month from sites other players hold.
static func tapped_of(content: ContentDB, state: GameState, player_id: int) -> Dictionary[String, int]:
	var shares: Dictionary[String, int] = {}
	for site: SiteState in RegionControl.tapped_by(content, state, player_id):
		_add_share(shares, WorldRules.site_income(content, state, site), RegionControl.goods_of(content, state, player_id, site))
	var tapped: Dictionary[String, int] = {}
	_add_whole(tapped, shares)
	return tapped


## What [param site] makes, with what its owner's faction gathers there: only the owner knows how to.
static func made_for_owner(content: ContentDB, state: GameState, site: SiteState) -> Dictionary[String, int]:
	var known: bool = site.owner >= 0 and site.owner < state.players.size()
	return WorldRules.site_income(content, state, site, content.get_faction(state.players[site.owner].faction_id) if known else null)


static func _add_share(shares: Dictionary[String, int], made: Dictionary[String, int], percent: int, of_gold: int = Classes.WHOLE) -> void:
	for resource_id: String in made:
		shares[resource_id] = (shares[resource_id] if shares.has(resource_id) else 0) \
			+ made[resource_id] * percent * (of_gold if resource_id == Classes.GOLD else Classes.WHOLE)


static func _add_whole(total: Dictionary[String, int], shares: Dictionary[String, int]) -> void:
	for resource_id: String in shares:
		total[resource_id] = (total[resource_id] if total.has(resource_id) else 0) + floori(shares[resource_id] / (100.0 * Classes.WHOLE))


## Pays every player their monthly income.
static func collect_income(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for player: PlayerState in state.players:
		var earned: Dictionary[String, int] = income_of(content, state, player.id)
		add(player, earned)
		if not earned.is_empty():
			events.append(GameEvent.make(GameEvent.INCOME, {"player": player.id, "income": earned.duplicate()}))
	return events


## Adds to [param found] those of [param armies] in which somebody may be wounded: not those of ordinary soldiers in full health, as most are.
static func _maybe_wounded(armies: Array[ArmyState], found: Array[ArmyState], content: ContentDB) -> void:
	for army: ArmyState in armies:
		if not army.items.is_empty() or not army.traits.is_empty():
			found.append(army)
			continue
		if army.asleep():
			for squad: ArmyState.Squad in army.squads():
				if squad.whole:
					continue
				var its: UnitDef = content.get_unit(squad.def_id)
				if its != null and squad.hp < its.hp:
					found.append(army)
					break
				squad.whole = true
			continue
		var kind: String = ""
		var full: int = 0
		for unit: UnitState in army.units:
			if unit.xp > 0 or not unit.traits.is_empty():
				found.append(army)
				break
			if unit.def_id != kind:
				var def: UnitDef = content.get_unit(unit.def_id)
				if def == null:
					continue
				kind = unit.def_id
				full = def.hp
			if unit.hp < full:
				found.append(army)
				break


## Every wounded unit regains its world's healing share of its maximum hit points (at least 1, none at 0%). Units
## the land wears down with cold or heat do not heal there ([method Perils.exposed_to]), nor do hungry ones ([Provision]).
static func heal_units(content: ContentDB, state: GameState) -> void:
	var by_world: PackedInt32Array = PackedInt32Array()
	for world: int in state.worlds.size():
		by_world.append(WorldRules.heal_percent(content, state, world))
	for army: ArmyState in Crew.sift(state.all_armies(), _maybe_wounded.bind(content)):
		var percent: int = by_world[army.pos.world]
		var site: SiteState = state.site_at(army.pos)
		if site != null and site.owner == army.owner and army.owner >= 0:
			for site_trait: SiteTraitDef in content.traits_of_site(site.def_id):
				percent = maxi(percent, site_trait.heal)
		if percent <= 0:
			continue
		# Most units are ordinary and unhurt: those are looked at only briefly, and the land only for the wounded.
		var plain: bool = army.items.is_empty() and army.traits.is_empty()
		var ordinary: UnitDef = null
		var harsh: TerrainDef = null
		var looked: bool = false
		# The kind just looked at, and its full health.
		var kind: String = ""
		var full: int = 0
		for unit: UnitState in army.units:
			if unit.def_id == kind and unit.hp >= full and unit.xp <= 0 and unit.traits.is_empty():
				continue
			if unit.fed < 100:
				continue
			var def: UnitDef = ordinary
			if plain and unit.xp <= 0 and unit.traits.is_empty():
				# Fights as its kind says, nothing added.
				def = content.get_unit(unit.def_id)
				ordinary = def
				if def != null:
					kind = def.id
					full = def.hp
			elif not plain or ordinary == null or unit.def_id != ordinary.id or unit.xp > 0 or not unit.traits.is_empty():
				def = Traits.fighting_def(content, army, unit)
				if plain and unit.xp <= 0 and unit.traits.is_empty():
					ordinary = def
					if def != null:
						kind = def.id
						full = def.hp
			if def == null or unit.hp >= def.hp:
				continue
			if not looked:
				looked = true
				harsh = Perils.exposed_to(content, state, army)
			if def.has_rule(TraitDef.DRIES_OUT) and Perils.dries(content, state, army):
				continue
			if def.has_rule(TraitDef.RESTLESS) or (def.has_rule(TraitDef.SALT_BLOOD) and not Offering.by_water(content, state, army.pos)):
				continue
			if harsh != null and Perils.share_for(def, harsh.harm_type, harsh.harm_percent) > 0.0:
				continue
			var healed: float = def.hp * percent / (100.0 if not def.has_rule(TraitDef.HALF_HEALING) else 200.0)
			unit.hp = mini(def.hp, unit.hp + maxi(ceili(healed), 1))


## A new player's stock: what their faction starts with, and none yet of every other shared resource.
static func starting_stock(content: ContentDB, faction: FactionDef) -> Dictionary[String, int]:
	var stock: Dictionary[String, int] = {}
	for resource_id: String in content.resource_order:
		if faction.start_resources.has(resource_id):
			stock[resource_id] = faction.start_resources[resource_id]
		elif content.resources[resource_id].shared:
			stock[resource_id] = 0
	return stock


## The resources to show for [param player], in order: the shared ones, and those the player has of others.
static func shown_to(content: ContentDB, player: PlayerState) -> PackedStringArray:
	var shown: PackedStringArray = PackedStringArray()
	for resource_id: String in content.resource_order:
		if content.resources[resource_id].shared or player.resources.has(resource_id):
			shown.append(resource_id)
	return shown


static func can_afford(player: PlayerState, cost: Dictionary[String, int]) -> bool:
	for resource_id: String in cost:
		if (player.resources[resource_id] if player.resources.has(resource_id) else 0) < cost[resource_id]:
			return false
	return true


static func add(player: PlayerState, amounts: Dictionary[String, int]) -> void:
	for resource_id: String in amounts:
		player.resources[resource_id] = (player.resources[resource_id] if player.resources.has(resource_id) else 0) + amounts[resource_id]


static func pay(player: PlayerState, cost: Dictionary[String, int]) -> void:
	for resource_id: String in cost:
		player.resources[resource_id] = (player.resources[resource_id] if player.resources.has(resource_id) else 0) - cost[resource_id]


## "35 gold, 4 iron" for messages and buttons.
static func describe(amounts: Dictionary[String, int]) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for resource_id: String in amounts:
		if amounts[resource_id] != 0:
			parts.append(Lang.t("%d %s") % [amounts[resource_id], resource_name(resource_id)])
	return ", ".join(parts) if not parts.is_empty() else Lang.t("free")


## The name of a resource in the player's language ("gold", "soul shards").
static func resource_name(resource_id: String) -> String:
	return Lang.t(resource_id.replace("_", " "))
