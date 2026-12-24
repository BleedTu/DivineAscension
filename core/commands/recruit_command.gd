class_name RecruitCommand
extends Command
## Recruits one group of a unit at a site the player holds. Each site has a few recruitment slots a month: homes
## recruit everyone, towns and manned towers ([Garrisons]) troops only, and only in regions with a population ([method slots_at]). There the recruits
## come from the region's free people ([Population]).
## Troops join the army [member army_id] when it stands there and has room, else the player's first army on the site
## whose commanders can lead them ([method Leadership.takes]); without one they
## stand guard on the site until a commander takes them in; a recruited
## commander leads a new army there, which can move at once. A unit tagged "unique" (a deity) is recruited only while the player has none.

const TYPE: String = "recruit"
const UNIQUE_TAG: String = "unique"

var site_id: int = 0
var unit_id: String = ""
## The army meant to take the troops in (-1: any).
var army_id: int = -1


static func create(player_id: int, site: int, unit: String, army: int = -1) -> RecruitCommand:
	var command: RecruitCommand = RecruitCommand.new()
	command.player = player_id
	command.site_id = site
	command.unit_id = unit
	command.army_id = army
	return command


func type_name() -> String:
	return TYPE


func validate(content: ContentDB, state: GameState) -> CommandResult:
	var site: SiteState = state.get_site(site_id)
	if site == null or site.owner != player:
		return CommandResult.refused(Lang.t("You do not hold that site."))
	var slots: int = slots_at(content, state, site)
	if slots <= 0:
		return CommandResult.refused(Lang.t("Nobody can be recruited here."))
	if not Garrisons.mans(content, state, site):
		return CommandResult.refused(Lang.t("%d of your soldiers must stand here before you can recruit; there are %d.") % [content.get_site(site.def_id).crew, Garrisons.at(content, state, site)])
	if site.slots_left(slots, state.turn) <= 0:
		return CommandResult.refused(Lang.t("This site has recruited all it can this month."))
	var faction: FactionDef = content.get_faction(state.players[player].faction_id)
	var unit: UnitDef = content.get_unit(unit_id)
	if unit == null or faction == null or not (faction.recruits.has(unit_id) or debug_recruit(content, state, player, unit)):
		return CommandResult.refused(Lang.t("Your faction cannot recruit that."))
	if unit.commander and not content.get_site(site.def_id).recruit:
		return CommandResult.refused(Lang.t("Commanders are recruited at your home only."))
	if unit.builder and Population.on(state, site.pos.world) == null:
		return CommandResult.refused(Lang.t("Nobody lives here who could build."))
	if unique_taken(state, player, unit):
		return CommandResult.refused(Lang.t("There is only one %s, and it already serves you.") % unit.name)
	if not Economy.can_afford(state.players[player], unit.cost):
		return CommandResult.refused(Lang.t("Not enough resources (%s).") % Economy.describe(unit.cost))
	if not Imperium.can_take(content, state, state.players[player], unit.recruit_count):
		return CommandResult.refused(Lang.t("A noble may have at most %d troops.") % Imperium.subject_def(content, state.players[player]).noble_army_cap)
	var refusal: String = Population.refusal(content, state, player, site.pos, unit, unit.recruit_count * unit.people)
	return CommandResult.accepted() if refusal.is_empty() else CommandResult.refused(refusal)


## How many groups can be recruited at [param site] each month; 0 where nobody can.
static func slots_at(content: ContentDB, state: GameState, site: SiteState) -> int:
	var def: SiteDef = content.get_site(site.def_id)
	if def == null:
		return 0
	if def.recruit:
		return def.recruit_slots
	return def.levy_slots if site.building == 0 and Population.on(state, site.pos.world) != null else 0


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
	Population.enlist(content, state, site.pos, unit, unit.recruit_count * unit.people)
	site.recruited_count = (site.recruited_count if site.recruited_turn == state.turn else 0) + 1
	site.recruited_turn = state.turn
	var army: ArmyState
	if unit.commander:
		army = Builders.raise(content, state, site.pos, player, unit)
	else:
		army = Leadership.station(content, state, site.pos, player, unit, unit.recruit_count, army_id)
		ArmyState.moves += 1
	return [GameEvent.make(GameEvent.RECRUITED, {"player": player, "site": site_id, "unit": unit_id, "count": unit.recruit_count, "army": army.id})]


## The player's first army on the site led by a commander, or null; with [param content] none of their [Builders].
static func army_here(state: GameState, site: SiteState, player_id: int, content: ContentDB = null) -> ArmyState:
	for army: ArmyState in state.armies_at(site.pos):
		if army.owner == player_id and not army.leaderless() and (content == null or not Builders.leads(content, army)):
			return army
	return null


func _fields() -> Dictionary:
	return {"site": site_id, "unit": unit_id, "army": army_id}


static func from_fields(data: Dictionary) -> RecruitCommand:
	return RecruitCommand.create(DictRead.get_int(data, "player"), DictRead.get_int(data, "site"), DictRead.get_string(data, "unit"),
		DictRead.get_int(data, "army", -1))
