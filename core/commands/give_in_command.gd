class_name GiveInCommand
extends Command
## The player gives the rebels who fight them what they want ([Rebellions]): goods, more the stronger they are, and a promise
## to enlarge something in their region. The rebels go home and hand back what they took; but no calm months follow, and all
## rebellion among the player's people grows faster for a while.

const TYPE: String = "give_in"

## The seat of the rebels.
var rebels: int = -1


static func create(player_id: int, seat: int) -> GiveInCommand:
	var command: GiveInCommand = GiveInCommand.new()
	command.player = player_id
	command.rebels = seat
	return command


func type_name() -> String:
	return TYPE


func validate(content: ContentDB, state: GameState) -> CommandResult:
	var seat: PlayerState = state.players[rebels] if rebels >= 0 and rebels < state.players.size() else null
	if seat == null or not Rebellions.all_against(state, player).has(seat):
		return CommandResult.refused(Lang.t("Nobody there rebels against you."))
	if content.rebellions.kinds[seat.rebellion.class_id].price.is_empty():
		return CommandResult.refused(Lang.t("They do not negotiate."))
	var price: Dictionary[String, int] = Rebellions.price_of(content, state, seat)
	if not Economy.can_afford(state.players[player], price):
		return CommandResult.refused(Lang.t("Not enough resources (%s).") % Economy.describe(price))
	return CommandResult.accepted()


func apply(content: ContentDB, state: GameState) -> Array[GameEvent]:
	return [Rebellions.appease(content, state, state.players[rebels])]


func _fields() -> Dictionary:
	return {"rebels": rebels}


static func from_fields(data: Dictionary) -> GiveInCommand:
	return GiveInCommand.create(DictRead.get_int(data, "player"), DictRead.get_int(data, "rebels", -1))
