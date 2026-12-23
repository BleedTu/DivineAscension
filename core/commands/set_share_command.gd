class_name SetShareCommand
extends Command
## Sets how much of the player's stores an army, a region, a kind of building or all of them get each month, and who comes
## first when there is too little ([Provision]).

const TYPE: String = "set_share"

## [constant Provision.ARMIES], [constant Provision.REGIONS], [constant Provision.UPKEEP], or one of them
## ([method Provision.army_key] ...).
var key: String = ""
## Percent of what it needs, and [constant Provision.FIRST], EQUAL or LAST; [constant Provision.AS_ALL]: as set for all.
var percent: int = 100
var rank: int = Provision.EQUAL


static func create(player_id: int, of_key: String, to_percent: int, to_rank: int) -> SetShareCommand:
	var command: SetShareCommand = SetShareCommand.new()
	command.player = player_id
	command.key = of_key
	command.percent = to_percent
	command.rank = to_rank
	return command


func type_name() -> String:
	return TYPE


func validate(content: ContentDB, state: GameState) -> CommandResult:
	var all: String = Provision.all_of(key)
	var lowest: int = 0 if key == all else Provision.AS_ALL
	if not state.regions or all.is_empty() or not _exists(content, state):
		return CommandResult.refused(Lang.t("There is nothing to give that to."))
	if percent < lowest or percent > Provision.most_of(content, key) or rank < lowest or rank > Provision.LAST:
		return CommandResult.refused(Lang.t("That cannot be set."))
	return CommandResult.accepted()


func _exists(content: ContentDB, state: GameState) -> bool:
	var parts: PackedStringArray = key.split(":")
	match parts[0]:
		"army":
			var army: ArmyState = state.get_army(parts[1].to_int()) if parts.size() == 2 else null
			return army != null and army.owner == player
		"region":
			var world: int = parts[1].to_int() if parts.size() == 3 else -1
			var map: RegionMap = Population.on(state, world) if world >= 0 and world < state.worlds.size() else null
			return map != null and parts[2].to_int() >= 0 and parts[2].to_int() < map.list.size()
		"upkeep":
			var def: SiteDef = content.get_site(parts[1]) if parts.size() == 2 else null
			return parts.size() == 1 or (def != null and not def.upkeep.is_empty())
	return parts.size() == 1


func apply(_content: ContentDB, state: GameState) -> Array[GameEvent]:
	var shares: Dictionary[String, Vector2i] = state.players[player].shares
	if percent == Provision.AS_ALL and rank == Provision.AS_ALL:
		shares.erase(key)
	else:
		shares[key] = Vector2i(percent, rank)
	return [GameEvent.make(GameEvent.SHARE_SET, {"player": player, "key": key})]


func _fields() -> Dictionary:
	return {"key": key, "percent": percent, "rank": rank}


static func from_fields(data: Dictionary) -> SetShareCommand:
	return SetShareCommand.create(DictRead.get_int(data, "player"), DictRead.get_string(data, "key"), DictRead.get_int(data, "percent", 100),
		DictRead.get_int(data, "rank", Provision.EQUAL))
