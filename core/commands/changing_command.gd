class_name ChangingCommand
extends Command
## An order of a cult to those who are changing in a region, or what the ruler of the region does with those they discovered ([Changing]).

const TYPE: String = "changing"
const HIDE: String = "hide"
const COME: String = "come"
const RISE: String = "rise"
const SABOTAGE: String = "sabotage"
## For the ruler; [member whose] cult it is about.
const DRIVE_OUT: String = "drive_out"
const KILL: String = "kill"

var action: String = HIDE
var place: Vector2i = Vector2i(-1, -1)
## What they wreck.
var site_id: int = -1
var whose: int = -1


static func create(player_id: int, what: String, where: Vector2i, site: int = -1, of_cult: int = -1) -> ChangingCommand:
	var command: ChangingCommand = ChangingCommand.new()
	command.player = player_id
	command.action = what
	command.place = where
	command.site_id = site
	command.whose = of_cult
	return command


func type_name() -> String:
	return TYPE


func validate(content: ContentDB, state: GameState) -> CommandResult:
	var region: RegionMap.Region = Changing.region_of(state, place)
	if region == null:
		return CommandResult.refused(Lang.t("No such order."))
	var why: String = ""
	if [DRIVE_OUT, KILL].has(action):
		if Population.commander_of(content, state, place.x, place.y) != player:
			why = Lang.t("The people here do not obey you.")
		elif whose < 0 or whose >= state.players.size() or Changing.known_count(state, whose, place) <= 0:
			why = Lang.t("You know of nobody here.")
		return CommandResult.accepted() if why.is_empty() else CommandResult.refused(why)
	if Infiltration.rules_of(content, state, player) == null:
		return CommandResult.refused(Lang.t("No such order."))
	if not region.corruption.has(player):
		return CommandResult.refused(Lang.t("Nobody here is changing."))
	match action:
		HIDE:
			pass
		COME:
			why = "" if Changing.haven(content, state, player, place) != null else Lang.t("You have no dock or pens they could go to.")
		RISE:
			why = Changing.rise_refusal(content, state, player, place)
		SABOTAGE:
			why = Changing.sabotage_refusal(content, state, player, place, state.get_site(site_id))
		_:
			why = Lang.t("No such order.")
	return CommandResult.accepted() if why.is_empty() else CommandResult.refused(why)


func apply(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var region: RegionMap.Region = Changing.region_of(state, place)
	match action:
		HIDE:
			region.comes.erase(player)
		COME:
			region.comes[player] = 1
		RISE:
			return Changing.rise(content, state, player, place)
		SABOTAGE:
			return Changing.sabotage(content, state, player, place, state.get_site(site_id))
		DRIVE_OUT, KILL:
			return Changing.purge(content, state, player, whose, place, action == DRIVE_OUT)
	return []


func _fields() -> Dictionary:
	return {"action": action, "world": place.x, "region": place.y, "site": site_id, "whose": whose}


static func from_fields(data: Dictionary) -> ChangingCommand:
	return ChangingCommand.create(DictRead.get_int(data, "player"), DictRead.get_string(data, "action"),
		Vector2i(DictRead.get_int(data, "world", -1), DictRead.get_int(data, "region", -1)), DictRead.get_int(data, "site", -1), DictRead.get_int(data, "whose", -1))
