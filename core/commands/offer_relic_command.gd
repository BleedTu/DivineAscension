class_name OfferRelicCommand
extends Command
## An army beside the temple of an NPC faction gives back the treasure it lost ([Relics]): the Trident to the Naga. Costs nothing but the
## treasure.

const TYPE: String = "offer_relic"

var army_id: int = 0


static func create(player_id: int, army: int) -> OfferRelicCommand:
	var command: OfferRelicCommand = OfferRelicCommand.new()
	command.player = player_id
	command.army_id = army
	return command


func type_name() -> String:
	return TYPE


func validate(content: ContentDB, state: GameState) -> CommandResult:
	var army: ArmyState = state.get_army(army_id)
	if army == null or army.owner != player:
		return CommandResult.refused(Lang.t("That army is not yours."))
	if army.leaderless():
		return CommandResult.refused(Lang.t("These troops have no commander to lead them."))
	if Relics.taker(content, state, army) == null:
		return CommandResult.refused(Lang.t("Nobody here has lost anything this army carries."))
	return CommandResult.accepted()


func apply(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var army: ArmyState = state.get_army(army_id)
	return Relics.offer(content, state, army, Relics.taker(content, state, army))


func _fields() -> Dictionary:
	return {"army": army_id}


static func from_fields(data: Dictionary) -> OfferRelicCommand:
	return OfferRelicCommand.create(DictRead.get_int(data, "player"), DictRead.get_int(data, "army"))
