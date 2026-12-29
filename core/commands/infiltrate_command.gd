class_name InfiltrateCommand
extends Command
## A cultist goes into a town of others, leaves it, or calls it to arms ([Infiltration]).

const TYPE: String = "infiltrate"
const ENTER: String = "enter"
const LEAVE: String = "leave"
const CALL: String = "call"

var action: String = ""
var site_id: int = -1
## Going in: his army.
var army_id: int = -1


static func create(player_id: int, what: String, site: int, army: int = -1) -> InfiltrateCommand:
	var command: InfiltrateCommand = InfiltrateCommand.new()
	command.player = player_id
	command.action = what
	command.site_id = site
	command.army_id = army
	return command


func type_name() -> String:
	return TYPE


func validate(content: ContentDB, state: GameState) -> CommandResult:
	var site: SiteState = state.get_site(site_id)
	if site == null or Infiltration.rules_of(content, state, player) == null:
		return CommandResult.refused(Lang.t("No such order."))
	var why: String = ""
	match action:
		ENTER:
			var army: ArmyState = state.get_army(army_id)
			if army == null or army.owner != player:
				return CommandResult.refused(Lang.t("That army is not yours."))
			why = Infiltration.refusal(content, state, army, site if Infiltration.town_for(content, state, army) == site else null)
		LEAVE:
			var agent: AgentState = Infiltration.agent_in(site, player)
			if agent == null:
				why = Lang.t("Nobody of yours is in there.")
			elif Infiltration.beside(content, state, site.pos, agent.army) == null:
				why = Lang.t("There is no way out unseen.")
		CALL:
			why = Infiltration.call_refusal(content, state, site, player)
		_:
			why = Lang.t("No such order.")
	return CommandResult.accepted() if why.is_empty() else CommandResult.refused(why)


func apply(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var site: SiteState = state.get_site(site_id)
	match action:
		ENTER:
			return Infiltration.enter(state, state.get_army(army_id), site)
		LEAVE:
			Infiltration.leave(content, state, site, Infiltration.agent_in(site, player)).spend_all()
		CALL:
			Infiltration.agent_in(site, player).rises = true
	return []


func _fields() -> Dictionary:
	return {"action": action, "site": site_id, "army": army_id}


static func from_fields(data: Dictionary) -> InfiltrateCommand:
	return InfiltrateCommand.create(DictRead.get_int(data, "player"), DictRead.get_string(data, "action"), DictRead.get_int(data, "site", -1), DictRead.get_int(data, "army", -1))
