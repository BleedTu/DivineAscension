class_name Command
extends RefCounted
## An order a player gives: the only way anything changes the game state.
##
## Responsible for: checking an order against the rules ([method validate]) and carrying it out
## ([method apply]). Humans and the AI submit the same commands, and the core logs every accepted one, so a
## game can be replayed from its setup and log.
## Subclasses must: register their [member type] in [CommandCodec] and round-trip through to_dict/from_dict.

## Which player gives the order.
var player: int = 0


## The type name stored in saves and replays.
func type_name() -> String:
	return ""


## Returns a refusal when the order breaks a rule; accepted (with no events) when it may be applied.
func validate(_content: ContentDB, _state: GameState) -> CommandResult:
	return CommandResult.refused("unknown command")


## Carries the order out. Only called after [method validate] accepted it. Returns what happened.
func apply(_content: ContentDB, _state: GameState) -> Array[GameEvent]:
	return []


func to_dict() -> Dictionary:
	var data: Dictionary = {"type": type_name(), "player": player}
	data.merge(_fields())
	return data


## The command's own fields for [method to_dict].
func _fields() -> Dictionary:
	return {}
