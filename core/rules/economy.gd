class_name Economy
extends RefCounted
## Income from sites, healing, and paying for things.


## What [param player_id] earns per month from the sites they hold, by resource id.
static func income_of(content: ContentDB, state: GameState, player_id: int) -> Dictionary[String, int]:
	var total: Dictionary[String, int] = {}
	for site: SiteState in state.sites_of(player_id):
		var def: SiteDef = content.get_site(site.def_id)
		if def == null:
			continue
		for resource_id: String in def.income:
			total[resource_id] = (total[resource_id] if total.has(resource_id) else 0) + def.income[resource_id]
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


## Every wounded unit regains [member ContentDB.heal_percent] of its maximum hit points (at least 1).
static func heal_units(content: ContentDB, state: GameState) -> void:
	for army_id: int in state.army_ids_sorted():
		for unit: UnitState in state.armies[army_id].units:
			var def: UnitDef = content.get_unit(unit.def_id)
			if def != null and unit.hp < def.hp:
				unit.hp = mini(def.hp, unit.hp + maxi(ceili(def.hp * content.heal_percent / 100.0), 1))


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
			parts.append("%d %s" % [amounts[resource_id], resource_id])
	return ", ".join(parts) if not parts.is_empty() else "free"
