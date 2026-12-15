class_name CastRitualCommand
extends Command
## Casts a ritual (data/rituals.json) with an army whose commander is a caster. The player pays its cost and
## the army spends its action points. Summons join the casting army; the Rite of Ascension starts the countdown
## to an ascension victory (see [VictoryRules]).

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
	if ritual == null or not ritual.open_to(owner.faction_id):
		return CommandResult.refused("Your faction does not know that ritual.")
	var leader: UnitState = army.commander()
	var leader_def: UnitDef = content.get_unit(leader.def_id) if leader != null else null
	if leader_def == null or not leader_def.caster:
		return CommandResult.refused("This army's commander cannot cast rituals.")
	if army.ap < ritual.ap:
		return CommandResult.refused("The army needs %d movement points to cast that." % ritual.ap)
	if not Economy.can_afford(owner, ritual.cost):
		return CommandResult.refused("Not enough resources (%s)." % Economy.describe(ritual.cost))
	if ritual.kind == RitualDef.ASCENSION:
		if owner.ascension_left > 0:
			return CommandResult.refused("Your Rite of Ascension is already under way.")
		var site: SiteState = state.site_at(army.pos)
		var site_def: SiteDef = content.get_site(site.def_id) if site != null else null
		if site_def == null or site.owner != player or not site_def.recruit:
			return CommandResult.refused("The rite must be cast in a citadel you hold.")
		if VictoryRules.holy_sites_of(content, state, player) < ritual.shrines:
			return CommandResult.refused("The rite needs %d holy sites held." % ritual.shrines)
	return CommandResult.accepted()


func apply(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var army: ArmyState = state.get_army(army_id)
	var ritual: RitualDef = content.get_ritual(ritual_id)
	var owner: PlayerState = state.players[player]
	Economy.pay(owner, ritual.cost)
	army.ap -= ritual.ap
	var data: Dictionary = {"player": player, "army": army_id, "ritual": ritual_id}
	var events: Array[GameEvent] = []
	match ritual.kind:
		RitualDef.SUMMON:
			var unit: UnitDef = content.get_unit(ritual.unit)
			for _i: int in ritual.count:
				army.units.append(UnitState.create(state.new_id(), unit))
			data["unit"] = ritual.unit
			data["count"] = ritual.count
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
		RitualDef.ASCENSION:
			owner.ascension_left = ritual.months
			owner.ascension_shrines = ritual.shrines
			events.append(GameEvent.make(GameEvent.ASCENSION_BEGUN, {"player": player, "months": ritual.months, "shrines": ritual.shrines}))
	WorldEvents.add_chaos(content, state, ritual.chaos)
	events.push_front(GameEvent.make(GameEvent.RITUAL_CAST, data))
	return events


func _fields() -> Dictionary:
	return {"army": army_id, "ritual": ritual_id}


static func from_fields(data: Dictionary) -> CastRitualCommand:
	return CastRitualCommand.create(DictRead.get_int(data, "player"), DictRead.get_int(data, "army"), DictRead.get_string(data, "ritual"))
