class_name CastRitualCommand
extends Command
## Casts a ritual (data/rituals.json) with an army whose commander is a caster (some rituals, like raising
## levies, any commander can cast, and some only on certain sites the player holds). The player pays its cost and
## the army spends its action points. Summons join the casting army. Some rituals are hidden until a secret is
## learned, need conditions met ([RequirementDef]) or can be cast only once. Opening the way places a passage
## from the caster's tile (or the nearest free tile) to another world ([Passages]).

const TYPE: String = "cast_ritual"

var army_id: int = 0
var ritual_id: String = ""


static func create(player_id: int, army: int, ritual: String) -> CastRitualCommand:
	var command: CastRitualCommand = CastRitualCommand.new()
	command.player = player_id
	command.army_id = army
	command.ritual_id = ritual
	return command


func type_name() -> String:
	return TYPE


func validate(content: ContentDB, state: GameState) -> CommandResult:
	var army: ArmyState = state.get_army(army_id)
	if army == null or army.owner != player:
		return CommandResult.refused("That army is not yours.")
	var ritual: RitualDef = content.get_ritual(ritual_id)
	var owner: PlayerState = state.players[player]
	if ritual == null or not ritual.known_by(owner):
		return CommandResult.refused("You do not know that ritual.")
	if ritual.once and owner.rituals_done.has(ritual.id):
		return CommandResult.refused("That ritual can be cast only once.")
	var leader: UnitState = army.commander()
	var leader_def: UnitDef = content.get_unit(leader.def_id) if leader != null else null
	if leader_def == null or not (leader_def.caster or ritual.any_commander):
		return CommandResult.refused("This army's commander cannot cast rituals.")
	if not ritual.sites.is_empty():
		var site: SiteState = state.site_at(army.pos)
		if site == null or site.owner != player or not ritual.sites.has(site.def_id):
			return CommandResult.refused("The army must stand on a %s of yours." % _site_names(content, ritual.sites))
	if army.ap < ritual.ap:
		return CommandResult.refused("The army needs %d movement points to cast that." % ritual.ap)
	if not Economy.can_afford(owner, ritual.cost):
		return CommandResult.refused("Not enough resources (%s)." % Economy.describe(ritual.cost))
	for requirement: RequirementDef in ritual.requires:
		if not VictoryRules.meets(content, state, player, requirement):
			return CommandResult.refused("The ritual needs you to %s." % requirement.describe(content))
	if ritual.kind == RitualDef.OPEN_WAY:
		var world_index: int = state.world_index_of(ritual.world)
		if world_index < 0 or world_index == army.pos.world:
			return CommandResult.refused("The way cannot be opened from here.")
		if Passages.near_end(content, state, army.pos) == null:
			return CommandResult.refused("There is no free ground here to open the way on.")
	return CommandResult.accepted()


func apply(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var army: ArmyState = state.get_army(army_id)
	var ritual: RitualDef = content.get_ritual(ritual_id)
	var owner: PlayerState = state.players[player]
	Economy.pay(owner, ritual.cost)
	army.ap -= ritual.ap
	if ritual.once:
		owner.rituals_done.append(ritual.id)
	var data: Dictionary = {"player": player, "army": army_id, "ritual": ritual_id}
	var events: Array[GameEvent] = []
	match ritual.kind:
		RitualDef.SUMMON:
			var unit: UnitDef = content.get_unit(ritual.unit)
			for _i: int in ritual.count:
				army.units.append(UnitState.create(state.new_id(), unit))
			data["unit"] = ritual.unit
			data["count"] = ritual.count
		RitualDef.RAISE:
			var raised: UnitDef = content.get_unit(ritual.unit)
			var site: SiteState = state.site_at(army.pos)
			var count: int = ritual.counts.get(site.def_id, ritual.count) if site != null else ritual.count
			for _i: int in count:
				army.units.append(UnitState.create(state.new_id(), raised))
			data["unit"] = ritual.unit
			data["count"] = count
		RitualDef.HEAL:
			for unit_state: UnitState in army.units:
				var def: UnitDef = content.get_unit(unit_state.def_id)
				if def != null:
					unit_state.hp = def.hp
		RitualDef.GAIN:
			Economy.add(owner, ritual.gain)
		RitualDef.ITEM:
			var item: ItemState = Items.give(content, state, army, ritual.item)
			if item != null:
				events.append(Items.found_event(army, item, "ritual"))
		RitualDef.OPEN_WAY:
			var ends: Array[SiteState] = Passages.open(content, state, ritual, army.pos)
			if not ends.is_empty():
				events.append(GameEvent.make(GameEvent.WAY_OPENED, {"player": player, "world": ends[1].pos.world,
					"from": ends[0].pos.to_dict(), "to": ends[1].pos.to_dict()}))
	WorldEvents.add_chaos(content, state, ritual.chaos)
	events.push_front(GameEvent.make(GameEvent.RITUAL_CAST, data))
	return events


## "village, town or farm".
static func _site_names(content: ContentDB, site_ids: PackedStringArray) -> String:
	var names: PackedStringArray = PackedStringArray()
	for site_id: String in site_ids:
		var def: SiteDef = content.get_site(site_id)
		names.append((def.name if def != null else site_id).to_lower())
	if names.size() == 1:
		return names[0]
	return "%s or %s" % [", ".join(names.slice(0, names.size() - 1)), names[names.size() - 1]]


func _fields() -> Dictionary:
	return {"army": army_id, "ritual": ritual_id}


static func from_fields(data: Dictionary) -> CastRitualCommand:
	return CastRitualCommand.create(DictRead.get_int(data, "player"), DictRead.get_int(data, "army"), DictRead.get_string(data, "ritual"))
