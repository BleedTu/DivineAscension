class_name SetStandingCommand
extends Command
## Decides how the people of another race live in the player's regions ([Governance]).

const TYPE: String = "set_standing"

var race: String = ""
## One of data/classes.json "standings".
var standing: String = ""


static func create(player_id: int, of_race: String, to: String) -> SetStandingCommand:
	var command: SetStandingCommand = SetStandingCommand.new()
	command.player = player_id
	command.race = of_race
	command.standing = to
	return command


func type_name() -> String:
	return TYPE


func validate(content: ContentDB, state: GameState) -> CommandResult:
	var who: PlayerState = state.players[player]
	if not Provision.active(state, who) or not content.races.has(race) or not Governance.foreign(content, who, race):
		return CommandResult.refused(Lang.t("You have nothing to decide about them."))
	if not content.classes.has_standing(standing):
		return CommandResult.refused(Lang.t("That cannot be set."))
	if not Governance.strangers_of(content, state, who).has(race):
		return CommandResult.refused(Lang.t("None of them obey you."))
	if Governance.standing_of(content, who, race).id == standing:
		return CommandResult.refused(Lang.t("Nothing to change."))
	var wait: int = Governance.months_until(content, state, who, race)
	if wait > 0:
		return CommandResult.refused(Lang.n("People have to get used to the last change: %d more month.", "People have to get used to the last change: %d more months.", wait) % wait)
	return CommandResult.accepted()


func apply(content: ContentDB, state: GameState) -> Array[GameEvent]:
	Governance.change(content, state, state.players[player], race, standing)
	return [GameEvent.make(GameEvent.STANDING_SET, {"player": player, "race": race, "standing": standing})]


func _fields() -> Dictionary:
	return {"race": race, "standing": standing}


static func from_fields(data: Dictionary) -> SetStandingCommand:
	return SetStandingCommand.create(DictRead.get_int(data, "player"), DictRead.get_string(data, "race"), DictRead.get_string(data, "standing"))
