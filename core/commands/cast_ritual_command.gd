class_name CastRitualCommand
extends Command
## Casts a ritual (data/rituals.json) with an army whose commander is a caster (some rituals, like raising
## levies, any commander can cast, and some only on certain sites the player holds). The player pays its cost and
## the army spends its action points, those it cannot walk with first ([method ArmyState.act]). Summons join the casting army. Some rituals are hidden until a secret is
## learned, need conditions met ([RequirementDef]) or can be cast only once. Opening the way places a passage
## from the caster's tile (or the nearest free tile) to another world ([Passages]). Travel takes the army to
## another world ([member target] when the ritual lets the caster choose): to the same spot, or the nearest
## passable tile with no hostile army and no site that is not the player's.

const TYPE: String = "cast_ritual"

var army_id: int = 0
var ritual_id: String = ""
## Travel rituals open to any world: the world id chosen.
var target: String = ""
## Dreaming rituals: a tile of the region to see.
var place: WorldPos = null
## Waking rituals: how many people are sacrificed.
var victims: int = 0
## Not cast yet: whether it could be, wherever the place is (the ritual menu asks before the player picks one; never sent).
var asking: bool = false


static func create(player_id: int, army: int, ritual: String, target_world: String = "") -> CastRitualCommand:
	var command: CastRitualCommand = CastRitualCommand.new()
	command.player = player_id
	command.army_id = army
	command.ritual_id = ritual
	command.target = target_world
	return command


func type_name() -> String:
	return TYPE


func validate(content: ContentDB, state: GameState) -> CommandResult:
	var army: ArmyState = state.get_army(army_id)
	if army == null or army.owner != player:
		return CommandResult.refused(Lang.t("That army is not yours."))
	var ritual: RitualDef = content.get_ritual(ritual_id)
	var owner: PlayerState = state.players[player]
	if ritual == null or not ritual.known_by(owner):
		return CommandResult.refused(Lang.t("You do not know that ritual."))
	if ritual.once and owner.rituals_done.has(ritual.id):
		return CommandResult.refused(Lang.t("That ritual can be cast only once."))
	if army.leaderless():
		return CommandResult.refused(Lang.t("These troops have no commander."))
	var leader: UnitState = army.commander()
	var leader_def: UnitDef = content.get_unit(leader.def_id) if leader != null else null
	if leader_def == null or leader_def.builder or not (leader_def.caster or ritual.any_commander):
		return CommandResult.refused(Lang.t("Only a caster can perform this ritual."))
	if not ritual.commanders.is_empty() and not ritual.commanders.has(leader_def.id):
		return CommandResult.refused(Lang.t("Your commander cannot perform this ritual."))
	if not ritual.sites.is_empty():
		var site: SiteState = state.site_at(army.pos)
		if site == null or site.owner != player or not ritual.sites.has(site.def_id):
			return CommandResult.refused(Lang.t("The army must stand on a %s of yours.") % _site_names(content, ritual.sites))
	if ritual.kind == RitualDef.WAKE:
		var not_now: String = Rites.refusal(content, state, army, ritual, victims)
		if not_now.is_empty() and victims <= 0 and not asking:
			not_now = Lang.t("Choose how many are sacrificed.")
		if not not_now.is_empty():
			return CommandResult.refused(not_now)
	elif army.points_left() < ritual.ap:
		return CommandResult.refused(Lang.t("The army needs %d movement points to cast that.") % ritual.ap)
	if ritual.whole_month and (army.points_left() < army.own_ap(content) or army.attack_target != null):
		return CommandResult.refused(Lang.t("That takes a whole month: the army must not have done anything this month."))
	if ritual.kind == RitualDef.RAZE:
		var camp: SiteState = state.site_at(army.pos)
		var camp_def: SiteDef = content.get_site(camp.def_id) if camp != null else null
		if camp_def == null or not camp_def.is_camp() or camp.owner != player:
			return CommandResult.refused(Lang.t("The army must stand on a camp or nest you hold."))
	if ritual.kind == RitualDef.SACRIFICE or ritual.kind == RitualDef.CHANGE:
		var why: String = Cult.refusal(content, state, army, ritual)
		if not why.is_empty():
			return CommandResult.refused(why)
	if ritual.kind == RitualDef.CALL:
		var ashore: String = Calling.refusal(content, state, army)
		if not ashore.is_empty():
			return CommandResult.refused(ashore)
	if ritual.kind == RitualDef.READ:
		var hidden: String = Stars.refusal(content, state, army, ritual)
		if not hidden.is_empty():
			return CommandResult.refused(hidden)
	if ritual.kind == RitualDef.BESTOW and content.get_trait(ritual.trait_id).rules.has(TraitDef.VEILED):
		var veil: String = Veil.refusal(content, army, content.get_trait(ritual.trait_id))
		if not veil.is_empty():
			return CommandResult.refused(veil)
	if ritual.kind == RitualDef.CLOAK:
		var seen: String = Veil.dock_refusal(state, army)
		if not seen.is_empty():
			return CommandResult.refused(seen)
	if ritual.kind == RitualDef.TRAIN and ritual.trainees(army).size() < ritual.at_least:
		var raw: UnitDef = content.get_unit(ritual.from)
		return CommandResult.refused(Lang.t("The army needs at least %d %s.") % [ritual.at_least, raw.name if raw != null else ritual.from])
	var price: Dictionary[String, int] = ritual.cost_with(army)
	if not Economy.can_afford(owner, price):
		return CommandResult.refused(Lang.t("Not enough resources (%s).") % Economy.describe(price))
	for requirement: RequirementDef in ritual.requires:
		if not VictoryRules.meets(content, state, player, requirement):
			return CommandResult.refused(Lang.t("The ritual needs you to %s.") % requirement.describe(content))
	if ritual.kind == RitualDef.SUMMON:
		var site_here: SiteState = state.site_at(army.pos)
		var points: int = Leadership.points_of(content.get_unit(ritual.unit)) * ritual.count_at(site_here.def_id if site_here != null else "")
		if points > Leadership.room(content, army):
			return CommandResult.refused(Lang.t("Your commanders cannot lead %d more command points.") % points)
		if not Imperium.can_take(content, state, owner, ritual.count_at(site_here.def_id if site_here != null else "")):
			return CommandResult.refused(Lang.t("A noble may have at most %d troops.") % Imperium.subject_def(content, owner).noble_army_cap)
		if ritual.from_people:
			var refusal: String = Population.refusal(content, state, player, army.pos, content.get_unit(ritual.unit),
				ritual.count_at(site_here.def_id if site_here != null else ""))
			if not refusal.is_empty():
				return CommandResult.refused(refusal)
	if ritual.kind == RitualDef.OPEN_WAY:
		var world_index: int = state.world_index_of(ritual.world)
		if world_index < 0 or world_index == army.pos.world:
			return CommandResult.refused(Lang.t("The way cannot be opened from here."))
		if Passages.near_end(content, state, army.pos) == null:
			return CommandResult.refused(Lang.t("There is no free ground here to open the way on."))
	if ritual.kind == RitualDef.TRAVEL:
		if army.attack_target != null:
			return CommandResult.refused(Lang.t("An army waiting to attack cannot leave."))
		var world_index: int = state.world_index_of(destination(ritual))
		if world_index < 0 or world_index == army.pos.world:
			return CommandResult.refused(Lang.t("Choose another world to go to."))
		if landing(content, state, army, world_index) == Vector2i(-1, -1):
			return CommandResult.refused(Lang.t("There is no open ground to arrive on there."))
	if ritual.kind == RitualDef.DREAM and not asking:
		var why_not: String = Sight.dream_refusal(content, state, player, place)
		if not why_not.is_empty():
			return CommandResult.refused(why_not)
	return CommandResult.accepted()


func apply(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var army: ArmyState = state.get_army(army_id)
	var ritual: RitualDef = content.get_ritual(ritual_id)
	var owner: PlayerState = state.players[player]
	Economy.pay(owner, ritual.cost_with(army))
	if ritual.whole_month:
		army.spend_all()
	elif ritual.kind != RitualDef.WAKE:
		army.act(ritual.ap)
	if ritual.once:
		owner.rituals_done.append(ritual.id)
	var data: Dictionary = {"player": player, "army": army_id, "ritual": ritual_id}
	var events: Array[GameEvent] = []
	match ritual.kind:
		RitualDef.SUMMON:
			var unit: UnitDef = content.get_unit(ritual.unit)
			var site: SiteState = state.site_at(army.pos)
			var count: int = ritual.count_at(site.def_id if site != null else "")
			if ritual.from_people:
				Population.enlist(content, state, army.pos, unit, count)
			var summoned: Array[int] = []
			for _i: int in count:
				var fresh: UnitState = UnitState.create(state.new_id(), unit)
				army.units.append(fresh)
				summoned.append(fresh.id)
			data["unit"] = ritual.unit
			data["count"] = count
			data["units"] = summoned
		RitualDef.HEAL:
			var treated: int = Wounds.treat(content, army, ritual.cures) + Madness.treat(content, army, ritual.cures)
			if treated > 0:
				data["treated"] = treated
			for unit_state: UnitState in army.units:
				var def: UnitDef = Traits.fighting_def(content, army, unit_state)
				if def != null:
					unit_state.hp = def.hp
		RitualDef.GAIN:
			Economy.add(owner, ritual.gain)
		RitualDef.BESTOW:
			Traits.grant_army(content, army, ritual.trait_id, ritual.months)
			data["trait"] = ritual.trait_id
			data["months"] = ritual.months
		RitualDef.ITEM:
			var item: ItemState = Items.give(content, state, army, ritual.item)
			if item != null:
				events.append(Items.found_event(army, item, "ritual"))
		RitualDef.TRAVEL:
			var world_index: int = state.world_index_of(destination(ritual))
			var from: WorldPos = army.pos.duplicate_pos()
			Ships.leave(content, state, army)
			army.pos = WorldPos.at(world_index, landing(content, state, army, world_index))
			data["from"] = from.to_dict()
			data["to"] = army.pos.to_dict()
		RitualDef.SACRIFICE:
			events.append_array(Cult.offer(content, state, army, ritual, data))
		RitualDef.CALL:
			events.append(Calling.call_out(content, state, army, ritual.calling))
		RitualDef.WAKE:
			data["count"] = victims
			events.append_array(Rites.begin(content, state, army, ritual, victims))
		RitualDef.DREAM:
			Sight.dream_of(state, owner, place)
			data["seen"] = place.to_dict()
		RitualDef.READ:
			Cult.spend_captives(content, state, army, ritual.count)
			events.append(Stars.read(content, state, player))
		RitualDef.CHANGE:
			Cult.change_water(content, state, army, ritual.months)
		RitualDef.CLOAK:
			state.site_at(army.pos).cloaked = true
			Veil.mask(content, state, events)
		RitualDef.RAZE:
			var camp: SiteState = state.site_at(army.pos)
			data["site"] = camp.def_id
			data["pos"] = camp.pos.to_dict()
			state.remove_site(camp.id)
		RitualDef.TRAIN:
			var trained: Array[int] = Training.train(content, state, army, ritual)
			data["unit"] = ritual.unit
			data["count"] = trained[0]
			data["died"] = trained[1]
		RitualDef.OPEN_WAY:
			var ends: Array[SiteState] = Passages.open(content, state, ritual, army.pos)
			if not ends.is_empty():
				events.append(GameEvent.make(GameEvent.WAY_OPENED, {"player": player, "world": ends[1].pos.world,
					"from": ends[0].pos.to_dict(), "to": ends[1].pos.to_dict()}))
	WorldEvents.add_chaos(content, state, ritual.chaos)
	events.push_front(GameEvent.make(GameEvent.RITUAL_CAST, data))
	return events


## The world a travel ritual goes to: its own, or the one chosen when it lets the caster choose.
func destination(ritual: RitualDef) -> String:
	return target if ritual.world == RitualDef.ANY_WORLD else ritual.world


## Where [param army] arrives on [param world_index]: its own spot there when that is open ground, otherwise
## the nearest (then the topmost, leftmost) passable tile with no hostile army and no site that is not its
## player's; (-1, -1) when there is none.
static func landing(content: ContentDB, state: GameState, army: ArmyState, world_index: int) -> Vector2i:
	var map: WorldMap = state.worlds[world_index]
	var aim: Vector2i = army.pos.cell.clamp(Vector2i.ZERO, Vector2i(map.width - 1, map.height - 1))
	for ring: int in maxi(map.width, map.height):
		for dy: int in range(-ring, ring + 1):
			for dx: int in range(-ring, ring + 1):
				if maxi(absi(dx), absi(dy)) != ring:
					continue
				var cell: Vector2i = aim + Vector2i(dx, dy)
				if map.in_bounds(cell) and _open_ground(content, state, army.owner, WorldPos.at(world_index, cell)):
					return cell
	return Vector2i(-1, -1)


static func _open_ground(content: ContentDB, state: GameState, owner: int, pos: WorldPos) -> bool:
	var terrain: TerrainDef = content.get_terrain(state.worlds[pos.world].terrain_at(pos.cell))
	if terrain == null or not terrain.passable:
		return false
	var site: SiteState = state.site_at(pos)
	if site != null and site.owner != owner:
		return false
	return ConquestRules.hostile_armies_at(content, state, pos, owner).is_empty()


## "village, town or farm".
static func _site_names(content: ContentDB, site_ids: PackedStringArray) -> String:
	var names: PackedStringArray = PackedStringArray()
	for site_id: String in site_ids:
		var def: SiteDef = content.get_site(site_id)
		names.append((def.name if def != null else site_id).to_lower())
	if names.size() == 1:
		return names[0]
	return Lang.t("%s or %s") % [", ".join(names.slice(0, names.size() - 1)), names[names.size() - 1]]


func _fields() -> Dictionary:
	var fields: Dictionary = {"army": army_id, "ritual": ritual_id}
	if not target.is_empty():
		fields["target"] = target
	if victims > 0:
		fields["victims"] = victims
	if place != null:
		fields["place"] = place.to_dict()
	return fields


static func from_fields(data: Dictionary) -> CastRitualCommand:
	var command: CastRitualCommand = CastRitualCommand.create(DictRead.get_int(data, "player"), DictRead.get_int(data, "army"), DictRead.get_string(data, "ritual"),
		DictRead.get_string(data, "target"))
	command.victims = maxi(DictRead.get_int(data, "victims"), 0)
	if data.has("place"):
		command.place = WorldPos.from_dict(DictRead.get_dict(data, "place"))
	return command
