class_name RecruitCommand
extends Command
## Recruits one group of a unit at a site the player holds. Each site has a few recruitment slots a month.
## Troops join the player's first army on the site whose commanders can lead them ([Leadership]); a recruited
## commander leads a new army there, which cannot move until next month. A unit tagged "unique" (a deity) is recruited only while the player has none.

const TYPE: String = "recruit"
const UNIQUE_TAG: String = "unique"

var site_id: int = 0
var unit_id: String = ""


static func create(player_id: int, site: int, unit: String) -> RecruitCommand:
	var command: RecruitCommand = RecruitCommand.new()
	command.player = player_id
	command.site_id = site
	command.unit_id = unit
	return command


func type_name() -> String:
	return TYPE


func validate(content: ContentDB, state: GameState) -> CommandResult:
	var site: SiteState = state.get_site(site_id)
	if site == null or site.owner != player:
		return CommandResult.refused(Lang.t("You do not hold that site."))
	var site_def: SiteDef = content.get_site(site.def_id)
	if site_def == null or not site_def.recruit:
		return CommandResult.refused(Lang.t("Nobody can be recruited here."))
	if site.slots_left(site_def.recruit_slots, state.turn) <= 0:
		return CommandResult.refused(Lang.t("This site has recruited all it can this month."))
	var faction: FactionDef = content.get_faction(state.players[player].faction_id)
	var unit: UnitDef = content.get_unit(unit_id)
	if unit == null or faction == null or not (faction.recruits.has(unit_id) or debug_recruit(content, state, player, unit)):
		return CommandResult.refused(Lang.t("Your faction cannot recruit that."))
	if unique_taken(state, player, unit):
		return CommandResult.refused(Lang.t("There is only one %s, and it already serves you.") % unit.name)
	if not Economy.can_afford(state.players[player], unit.cost):
		return CommandResult.refused(Lang.t("Not enough resources (%s).") % Economy.describe(unit.cost))
	if not unit.commander and army_here(state, site, player) == null:
		return CommandResult.refused(Lang.t("Troops need a commander on the site to lead them."))
	if not Imperium.can_take(content, state, state.players[player], unit.recruit_count):
		return CommandResult.refused(Lang.t("A noble may have at most %d troops.") % Imperium.subject_def(content, state.players[player]).noble_army_cap)
	var points: int = Leadership.points_of(unit) * unit.recruit_count
	if not unit.commander and Leadership.army_with_room(content, state, site.pos, player, points) == null:
		return CommandResult.refused(Lang.t("Your commanders here cannot lead %d more command points.") % points)
	return CommandResult.accepted()


## Whether [param unit] is unique and [param player_id] already has it in one of their armies.
static func unique_taken(state: GameState, player_id: int, unit: UnitDef) -> bool:
	if not unit.tags.has(UNIQUE_TAG):
		return false
	for army: ArmyState in state.armies_of(player_id, true):
		for member: UnitState in army.units:
			if member.def_id == unit.id:
				return true
	return false


## Whether [param player_id] may recruit the testing unit [param unit] (the Debug Hero): only humans, only
## while data/rules.json debug_units is on.
static func debug_recruit(content: ContentDB, state: GameState, player_id: int, unit: UnitDef) -> bool:
	return unit.debug and content.debug_units and not state.players[player_id].is_ai


func apply(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var site: SiteState = state.get_site(site_id)
	var unit: UnitDef = content.get_unit(unit_id)
	Economy.pay(state.players[player], unit.cost)
	site.recruited_count = (site.recruited_count if site.recruited_turn == state.turn else 0) + 1
	site.recruited_turn = state.turn
	var army: ArmyState
	if unit.commander:
		army = ArmyState.new()
		army.id = state.new_id()
		army.owner = player
		army.pos = site.pos.duplicate_pos()
		var leader: UnitState = UnitState.create(state.new_id(), unit)
		army.units.append(leader)
		army.leader_id = leader.id
		army.ap = 0
		state.armies[army.id] = army
	else:
		army = Leadership.army_with_room(content, state, site.pos, player, Leadership.points_of(unit) * unit.recruit_count)
		for _i: int in unit.recruit_count:
			army.units.append(UnitState.create(state.new_id(), unit))
	return [GameEvent.make(GameEvent.RECRUITED, {"player": player, "site": site_id, "unit": unit_id, "count": unit.recruit_count, "army": army.id})]


## The player's first army on the site led by a commander, or null.
static func army_here(state: GameState, site: SiteState, player_id: int) -> ArmyState:
	for army: ArmyState in state.armies_at(site.pos):
		if army.owner == player_id and not army.leaderless():
			return army
	return null


func _fields() -> Dictionary:
	return {"site": site_id, "unit": unit_id}


static func from_fields(data: Dictionary) -> RecruitCommand:
	return RecruitCommand.create(DictRead.get_int(data, "player"), DictRead.get_int(data, "site"), DictRead.get_string(data, "unit"))
