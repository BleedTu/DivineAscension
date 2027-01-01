class_name DebugCommand
extends Command
## A cheat from the debug panel (F12), for testing. Allowed only for human players while debug tools are on
## (data/rules.json debug_tools). Like any command it is logged, so saves and replays stay true, and
## [member GameState.cheats] counts it so a save shows it was cheated.
##
## Actions ([member action]) and the fields each uses:
## - resources: [member amount] more of every resource the player has (and gold).
## - add_units: [member count] units of [member def_id] join army [member army_id]; commanders get an army of their own beside it.
## - spawn_units: [member count] units of [member def_id] appear at [member pos] as a new army of the player, ready to
##   move; units that are no commanders get one to lead them ([method _leader_for]), commanders each an army of their own.
## - heal: every unit of army [member army_id] back to full health.
## - kill: army [member army_id] (anyone's) is removed with all it carries.
## - refill: army [member army_id] gets all its movement back.
## - teleport: army [member army_id] stands at [member pos] (any world), its attack order dropped.
## - give_item: army [member army_id] gets a new item [member def_id].
## - give_trait: every unit of army [member army_id] gets trait [member def_id] for good (a wound: as its own
##   wound, healing with rest as from battle).
## - level_up: every unit of army [member army_id] gets the experience for its next level ([Experience]).
## - take_site: the site at [member pos] goes to player [member owner] (its neutral guards leave).
## - spawn_group: an independent group [member def_id] (data/independents.json) appears at [member pos].
## - refill_slots: every site of the player can recruit its full number again this month.
## - set_relation: the player's relation to player [member owner] becomes level [member def_id] ([Relations]).
## - add_favor: the player gains [member amount] favor with its overlord ([Imperium]; less when negative).
## - add_damage: [member amount] goes into the player's damage ledger ([Imperium]).
## - decree: the player's overlord issues a decree now ([Decrees]).
## - fog: the fog of war goes off, or on again ([Sight]); what was explored is kept.
## - regions: regions and control go off, or on ([RegionControl]); a game without regions is divided into them now.
## - madden: every unit of the army gets [member amount] points of madness ([Madness]).
## - feed_nests: every nest that grows by food ([Broods]) gets [member amount] food; send_nests: each sends raiders now ([Bands]).
## - send_pirates: every fleet of the pirates goes for the nearest place of the player it can get to and beat ([Pirates]).
## - send_horde: from every home of a horde ([Horde]) one circle sets out when this month ends.
## - sink_whale: a dead giant sinks into the deep of every sea ([Abyss]).
## - take_region: the region at [member pos] goes to player [member owner] with all its sites and full control; whoever guards them is gone.
## - anger: every people that pays back who harasses it ([Vengeance]) is as angry with the player as for a raid on the land, and has the means.
## - captives: [member amount] captives for the army. sacrifices: the Cube it carries has counted so many more ([Cult]).
## - corrupt: the region where army [member army_id] stands is [member amount] percent more corrupted by its player ([Infiltration]).
## - stars: they stand as [member def_id] says ([constant Stars.PHASES]) from this month on.
## - marry: the first queen who still reigns marries into the player's faction ([Marriage]).
## - people: [member amount] more free people in the region where army [member army_id] stands ([Population]).
## - rebellion: the commoners of the region where army [member army_id] stands rise up when this month ends ([Rebellions]);
##   with [member def_id] "slaves" or "soldiers" all the player's slaves, or soldiers; with "leaders" the commander of the army, or a
##   new one with 30 militia beside the ruler; with
##   "older" every rebellion against the player has lasted 12 months more.
## - finish_buildings: everything the player builds is finished when this month ends.
## - frost: the fjords of every world with frost freeze over now, or thaw when they are frozen ([Perils]).

const TYPE: String = "debug"
const ACTIONS: PackedStringArray = ["resources", "add_units", "spawn_units", "heal", "kill", "refill", "teleport", "give_item", "take_site",
	"spawn_group", "refill_slots", "give_trait", "level_up", "madden", "set_relation", "add_favor", "add_damage", "decree", "frost", "fog", "regions",
	"people", "finish_buildings", "rebellion", "feed_nests", "send_nests", "send_pirates", "send_horde", "sink_whale", "take_region", "marry", "anger", "captives", "sacrifices", "corrupt", "stars"]
## Actions that act on an army.
const ON_ARMY: PackedStringArray = ["add_units", "heal", "kill", "refill", "teleport", "give_item", "give_trait", "level_up", "madden", "people", "rebellion", "captives", "sacrifices", "corrupt"]
## Actions that act on a place.
const ON_PLACE: PackedStringArray = ["teleport", "take_site", "take_region", "spawn_group", "spawn_units"]

var action: String = ""
var army_id: int = 0
var def_id: String = ""
var count: int = 1
var amount: int = 0
var owner: int = 0
var pos: WorldPos = null


static func create(player_id: int, what: String) -> DebugCommand:
	var command: DebugCommand = DebugCommand.new()
	command.player = player_id
	command.action = what
	command.owner = player_id
	return command


func type_name() -> String:
	return TYPE


func validate(content: ContentDB, state: GameState) -> CommandResult:
	if not content.debug_tools:
		return CommandResult.refused(Lang.t("Debug tools are off (data/rules.json debug_tools)."))
	if state.players[player].is_ai:
		return CommandResult.refused(Lang.t("Only human players can cheat."))
	if not ACTIONS.has(action):
		return CommandResult.refused(Lang.t("Unknown cheat '%s'.") % action)
	var army: ArmyState = state.get_army(army_id)
	if action == "sacrifices" and army != null and Cult.cube_of(content, state, army) == null:
		return CommandResult.refused(Lang.t("Only whoever carries the Cube can do that."))
	if ON_ARMY.has(action) and army == null:
		return CommandResult.refused(Lang.t("Select an army first."))
	if ON_PLACE.has(action) and (pos == null or pos.world < 0 or pos.world >= state.worlds.size()
			or not state.worlds[pos.world].in_bounds(pos.cell)):
		return CommandResult.refused(Lang.t("Pick a tile on the map first."))
	match action:
		"add_units":
			if content.get_unit(def_id) == null:
				return CommandResult.refused(Lang.t("No unit '%s'.") % def_id)
			if army.leaderless() and not content.get_unit(def_id).commander and army.owner != GameState.NEUTRAL:
				return CommandResult.refused(Lang.t("That army has no commander."))
		"spawn_units":
			if content.get_unit(def_id) == null:
				return CommandResult.refused(Lang.t("No unit '%s'.") % def_id)
			if not ConquestRules.hostile_armies_at(content, state, pos, player).is_empty():
				return CommandResult.refused(Lang.t("Enemies stand on that tile."))
		"give_item":
			if content.get_item(def_id) == null:
				return CommandResult.refused(Lang.t("No item '%s'.") % def_id)
		"give_trait":
			if content.get_trait(def_id) == null:
				return CommandResult.refused(Lang.t("No trait '%s'.") % def_id)
		"stars":
			if not Stars.PHASES.has(def_id):
				return CommandResult.refused(Lang.t("Unknown cheat '%s'.") % def_id)
		"take_site":
			if state.site_at(pos) == null:
				return CommandResult.refused(Lang.t("There is no site on that tile."))
			if owner < 0 or owner >= state.players.size():
				return CommandResult.refused(Lang.t("No such player."))
		"marry":
			if _bride(content, state) == null:
				return CommandResult.refused(Lang.t("No queen reigns there."))
		"take_region":
			if RegionControl.on(state, pos.world) == null:
				return CommandResult.refused(Lang.t("There are no regions there."))
			if owner < 0 or owner >= state.players.size():
				return CommandResult.refused(Lang.t("No such player."))
		"spawn_group":
			if content.get_group(def_id) == null:
				return CommandResult.refused(Lang.t("No group '%s'.") % def_id)
		"set_relation":
			if not Relations.is_pair(state, player, owner):
				return CommandResult.refused(Lang.t("Pick another player."))
			if not Relations.LEVELS.has(def_id):
				return CommandResult.refused(Lang.t("No relation '%s'.") % def_id)
	return CommandResult.accepted()


## The NPC faction whose queen the player can marry; null for none.
func _bride(content: ContentDB, state: GameState) -> PlayerState:
	for seat: PlayerState in state.players:
		if Marriage.refusal(content, state, state.players[player], seat).is_empty():
			return seat
	return null


func apply(content: ContentDB, state: GameState) -> Array[GameEvent]:
	state.cheats += 1
	var army: ArmyState = state.get_army(army_id)
	match action:
		"resources":
			var resources: Dictionary[String, int] = state.players[player].resources
			if not resources.has("gold"):
				resources["gold"] = 0
			for resource_id: String in resources:
				resources[resource_id] += amount
		"add_units":
			var def: UnitDef = content.get_unit(def_id)
			for _i: int in maxi(count, 1):
				# A commander of yours comes with an army of their own.
				if def.commander and army.owner != GameState.NEUTRAL:
					Builders.raise(content, state, army.pos, army.owner, def)
				else:
					army.units.append(UnitState.create(state.new_id(), def))
		"spawn_units" when content.get_unit(def_id).commander:
			for _i: int in maxi(count, 1):
				Builders.raise(content, state, pos, player, content.get_unit(def_id))
		"spawn_units":
			var spawned: ArmyState = ArmyState.new()
			spawned.id = state.new_id()
			spawned.owner = player
			spawned.pos = pos.duplicate_pos()
			var kind: UnitDef = content.get_unit(def_id)
			var leader: UnitDef = _leader_for(content, state)
			if leader != null:
				spawned.units.append(UnitState.create(state.new_id(), leader))
			for _i: int in maxi(count, 1):
				spawned.units.append(UnitState.create(state.new_id(), kind))
			spawned.leader_id = spawned.units[0].id
			spawned.rest(content)
			state.armies[spawned.id] = spawned
		"heal":
			for unit: UnitState in army.units:
				var def: UnitDef = Traits.fighting_def(content, army, unit)
				if def != null:
					unit.hp = maxi(unit.hp, def.hp)
		"kill":
			state.remove_army(army.id)
		"refill":
			army.rest(content)
		"teleport":
			if not Ships.on_water(content, state, pos):
				Ships.leave(content, state, army)
			army.pos = pos.duplicate_pos()
			army.attack_target = null
		"give_item":
			Items.give(content, state, army, def_id)
		"give_trait":
			var given: TraitDef = content.get_trait(def_id)
			if given.wound:
				# Wounds are the units' own, healing with rest like those from battle.
				for unit: UnitState in army.units:
					Traits.grant_unit(content, army, unit, def_id, given.rest if given.rest > 0 else Traits.FOREVER)
			else:
				Traits.grant_army(content, army, def_id, Traits.FOREVER)
		"madden":
			for unit: UnitState in army.units:
				if not Madness.immune(Traits.fighting_def(content, army, unit)):
					unit.madness += amount
					Madness.show_level(content, army, unit)
		"level_up":
			var gains: Array[Dictionary] = []
			for unit: UnitState in army.units:
				var next: int = Experience.needed(content, content.get_unit(unit.def_id), Experience.level_of(content, unit) + 1)
				if next > unit.xp:
					gains.append({"unit": unit.id, "xp": next - unit.xp})
			Experience.apply(content, state, [army] as Array[ArmyState], gains)
		"take_site":
			var site: SiteState = state.site_at(pos)
			site.owner = owner
			for guard: ArmyState in state.armies_at(pos):
				if guard.owner == GameState.NEUTRAL:
					state.remove_army(guard.id)
		"anger":
			for seat: PlayerState in state.players:
				var rules: VengeanceDef = Vengeance.of(content, seat) if seat.npc else null
				if rules == null or state.sites_of(seat.id).is_empty():
					continue
				Relations.set_level(content, state, player, seat.id, Relations.IRREDEEMABLE)
				seat.wrongs[player] = rules.land_from + rules.hunt_from
				seat.wronged_when[player] = state.turn
				seat.wronged_at[player] = state.sites_of(seat.id)[0].pos.duplicate_pos()
				seat.resources["gold"] = maxi(seat.resources["gold"], 1500)
				seat.resources["food"] = maxi(seat.resources["food"], 500)
		"corrupt":
			var region: RegionMap.Region = Population.region_at(state, army.pos)
			if region != null:
				region.corruption[army.owner] = clampi((region.corruption[army.owner] if region.corruption.has(army.owner) else 0) + amount * 10, 1, Infiltration.ALL)
		"stars":
			while Stars.phase(content, state).kind != def_id:
				state.sky += 1
			state.players[player].stars_until = Stars.phase(content, state).until
		"captives":
			army.captives[content.regions.people_race] = (army.captives[content.regions.people_race] if army.captives.has(content.regions.people_race) else 0) + amount
		"sacrifices":
			return Cult._feed(content, state, army, amount)
		"marry":
			return Marriage.wed(content, state, state.players[player], _bride(content, state))
		"take_region":
			var map: RegionMap = RegionControl.on(state, pos.world)
			if map == null:
				return []
			for held: SiteState in RegionControl.sites_in(content, state, pos.world, map.region_at(pos.cell)):
				for guard: ArmyState in state.armies_at(held.pos):
					if guard.owner != owner:
						state.remove_army(guard.id)
				if content.get_site(held.def_id).capturable:
					held.owner = owner
			for player_id: int in state.players.size():
				var strength: PackedByteArray = map.strength[player_id].duplicate()
				for tile: int in map.tiles_of(map.region_at(pos.cell)):
					strength[tile] = 100 if player_id == owner else 0
				map.set_strength(player_id, strength)
		"spawn_group":
			if state.site_at(pos) == null:
				Independents.spawn_band(content, state, def_id, pos)
			else:
				Independents.spawn_group(content, state, def_id, pos)
		"send_horde":
			for circle: ArmyState in state.owned_armies():
				var horde: HordeDef = Horde.of(content, state.players[circle.owner])
				if horde != null and circle.band != null and circle.band.def_id == horde.circle and circle.band.errand == BandState.REST:
					circle.band.idle = 0
		"sink_whale":
			for world: int in state.worlds.size():
				if state.worlds[world].above >= 0:
					Abyss.sink(content, state, world)
		"feed_nests", "send_nests":
			for site_id: int in state.site_ids_sorted():
				var site: SiteState = state.sites[site_id]
				var kind: SiteDef = content.get_site(site.def_id)
				if site.owner >= 0 or kind == null or not content.bands.has(kind.band) or content.bands[kind.band].brood == null:
					continue
				if action == "send_nests":
					Bands.send_raid(content, state, site)
				else:
					site.store += amount
					site.eaten += amount
		"send_pirates":
			Pirates.send_against(content, state, player)
		"fog":
			state.fog = not state.fog
		"regions":
			state.regions = not state.regions
			if state.regions:
				RegionControl.start(content, state)
				Population.start(content, state)
				Classes.start(content, state)
		"people":
			var region: RegionMap.Region = Population.region_at(state, army.pos)
			if region != null:
				region.free[content.regions.people_race] = maxi((region.free[content.regions.people_race] if region.free.has(content.regions.people_race) else 0) + amount, 0)
		"rebellion" when def_id == "older":
			for seat: PlayerState in Rebellions.all_against(state, player):
				seat.rebellion.began -= 12
		"rebellion" when def_id == ClassesDef.SLAVES or def_id == ClassesDef.SOLDIERS:
			state.players[player].moods[def_id] = Classes.mood_of(content, state, state.players[player], def_id, Classes.ALL)
			state.players[player].moods[def_id].rebellion = Classes.FULL_REBELLION
			if def_id == ClassesDef.SOLDIERS:
				state.players[player].moods[def_id].happiness = 10
			state.players[player].calm_until = 0
		"rebellion" when def_id == ClassesDef.LEADERS:
			var known: Array[UnitState] = Classes.leaders_of(content, state, player)
			var chief: UnitState = known.back() if not known.is_empty() else null
			for leader: UnitState in known:
				chief = leader if army.has_unit(leader.id) else chief
			if chief == null:
				var led: ArmyState = Builders.raise(content, state, army.pos, player, _leader_for(content, state))
				chief = led.commander()
				for _i: int in 30:
					led.units.append(UnitState.create(state.new_id(), content.get_unit("militia")))
			chief.loyalty = 0
			chief.traits.clear()
			var felt: ClassMood = Classes.mood_of(content, state, state.players[player], def_id, Classes.ALL)
			felt.happiness = 0
			felt.rebellion = Classes.FULL_REBELLION
			state.players[player].moods[def_id] = felt
			state.players[player].calm_until = 0
		"rebellion":
			var place: RegionMap.Region = Population.region_at(state, army.pos)
			if place != null:
				var class_id: String = ClassesDef.ELITES if def_id == ClassesDef.ELITES else ClassesDef.COMMONERS
				if class_id == ClassesDef.ELITES and place.elite_people() < 8:
					place.elites[content.regions.people_race] = 8
				if not place.moods.has(class_id):
					place.moods[class_id] = Classes.fresh(content, state.players[player].faction_id, class_id)
				var mood: ClassMood = place.moods[class_id]
				mood.happiness = 5
				mood.loyalty = 0
				mood.rebellion = Classes.FULL_REBELLION
				state.players[player].calm_until = 0
		"finish_buildings":
			for site: SiteState in state.sites_of(player):
				site.building = mini(site.building, 1)
		"refill_slots":
			for site: SiteState in state.sites_of(player):
				site.recruited_count = 0
				site.ship_turn = -1
	var events: Array[GameEvent] = [GameEvent.make(GameEvent.CHEATED, {"player": player, "action": action})]
	if action == "add_favor":
		events.append_array(Imperium.gain_favor(content, state, state.players[player], amount, "debug"))
	if action == "add_damage":
		state.players[player].damage[state.turn] = (state.players[player].damage[state.turn] if state.players[player].damage.has(state.turn) else 0) + amount
	if action == "decree":
		var lord: PlayerState = Imperium.overlord(content, state, state.players[player])
		var rules: DecreesDef = content.get_faction(lord.faction_id).decrees if lord != null else null
		var issued: DecreeState = Decrees.issue(content, state, lord, rules) if rules != null else null
		if issued != null:
			events.append(GameEvent.make(GameEvent.DECREE_ISSUED, {"by": lord.id, "decree": issued.to_dict()}))
	if action == "frost":
		for world: int in state.worlds.size():
			var world_def: WorldDef = content.get_world(state.worlds[world].def_id)
			var climate: ClimateDef = world_def.climate if world_def != null else null
			if climate == null or climate.freeze_into.is_empty():
				continue
			var frozen: Array[GameEvent] = Perils.freeze(state, world, climate)
			events.append_array(frozen if not frozen.is_empty() else Perils.thaw(content, state, world, climate))
	if action == "set_relation":
		var before: String = Relations.level(content, state, player, owner)
		Relations.set_level(content, state, player, owner, def_id)
		var turned: GameEvent = Relations.changed(content, state, player, owner, before, "debug")
		if turned != null:
			events.append(turned)
	return events


## Who leads spawned units: the first ordinary commander the player's faction recruits, else the first there is.
func _leader_for(content: ContentDB, state: GameState) -> UnitDef:
	var faction: FactionDef = content.get_faction(state.players[player].faction_id)
	var ids: PackedStringArray = faction.recruits.duplicate() if faction != null else PackedStringArray()
	for unit_id: String in content.units:
		ids.append(unit_id)
	for unit_id: String in ids:
		var def: UnitDef = content.get_unit(unit_id)
		if def != null and def.commander and def.tags.has("mercenary"):
			return def
	return null


func _fields() -> Dictionary:
	var fields: Dictionary = {"action": action}
	if army_id != 0:
		fields["army"] = army_id
	if not def_id.is_empty():
		fields["def"] = def_id
	if count != 1:
		fields["count"] = count
	if amount != 0:
		fields["amount"] = amount
	if owner != player:
		fields["owner"] = owner
	if pos != null:
		fields["pos"] = pos.to_dict()
	return fields


static func from_fields(data: Dictionary) -> DebugCommand:
	var command: DebugCommand = DebugCommand.create(DictRead.get_int(data, "player"), DictRead.get_string(data, "action"))
	command.army_id = DictRead.get_int(data, "army")
	command.def_id = DictRead.get_string(data, "def")
	command.count = DictRead.get_int(data, "count", 1)
	command.amount = DictRead.get_int(data, "amount")
	command.owner = DictRead.get_int(data, "owner", command.player)
	if data.has("pos"):
		command.pos = WorldPos.from_dict(DictRead.get_dict(data, "pos"))
	return command
