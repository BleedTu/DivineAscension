class_name Economy
extends RefCounted
## Income from sites, healing, and paying for things. Income and healing follow each world's rules
## ([WorldRules]); each faction also gathers its own resources from the sites it holds.


## What [param player_id] earns per month from the sites they hold (what reaches them of it, [RegionControl]) and the
## items they wear, by resource id. [param all]: as if everything reached them.
static func income_of(content: ContentDB, state: GameState, player_id: int, all: bool = false) -> Dictionary[String, int]:
	var total: Dictionary[String, int] = {}
	# Where only a share arrives: the amounts times their percent, rounded down once added up.
	var shares: Dictionary[String, int] = {}
	var faction: FactionDef = content.get_faction(state.players[player_id].faction_id) if player_id >= 0 and player_id < state.players.size() else null
	for site: SiteState in state.sites_of(player_id):
		var paid: Dictionary[String, int] = WorldRules.site_income(content, state, site, faction)
		var percent: int = 100 if all else RegionControl.goods_of(content, state, player_id, site)
		for resource_id: String in paid:
			if percent < 100:
				shares[resource_id] = (shares[resource_id] if shares.has(resource_id) else 0) + paid[resource_id] * percent
			else:
				total[resource_id] = (total[resource_id] if total.has(resource_id) else 0) + paid[resource_id]
	for resource_id: String in shares:
		total[resource_id] = (total[resource_id] if total.has(resource_id) else 0) + floori(shares[resource_id] / 100.0)
	var worn: Dictionary[String, int] = Items.income_of(content, state, player_id)
	for resource_id: String in worn:
		total[resource_id] = (total[resource_id] if total.has(resource_id) else 0) + worn[resource_id]
	return total


## Pays every player their monthly income.
static func collect_income(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for player: PlayerState in state.players:
		var earned: Dictionary[String, int] = income_of(content, state, player.id)
		add(player, earned)
		if not earned.is_empty():
			events.append(GameEvent.make(GameEvent.INCOME, {"player": player.id, "income": earned.duplicate()}))
	return events


## Every wounded unit regains its world's healing share of its maximum hit points (at least 1, none at 0%). Units
## the land wears down with cold or heat do not heal there ([method Perils.exposed_to]).
static func heal_units(content: ContentDB, state: GameState) -> void:
	for army_id: int in state.army_ids_sorted():
		var army: ArmyState = state.armies[army_id]
		var percent: int = WorldRules.heal_percent(content, state, army.pos.world)
		if percent <= 0:
			continue
		var harsh: TerrainDef = Perils.exposed_to(content, state, army)
		for unit: UnitState in army.units:
			var def: UnitDef = Traits.fighting_def(content, army, unit)
			if harsh != null and Perils.share_for(def, harsh.harm_type, harsh.harm_percent) > 0.0:
				continue
			if def != null and unit.hp < def.hp:
				unit.hp = mini(def.hp, unit.hp + maxi(ceili(def.hp * percent / 100.0), 1))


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
