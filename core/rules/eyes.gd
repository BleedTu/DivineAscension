class_name Eyes
extends RefCounted
## What a group that no player leads sees with its own eyes: so many tiles around it, like the players' armies ([Sight]). Rebels and NPC
## factions see what any of their armies and sites sees. What they do not see only the [Director] knows.

## From where: x, y, world, and how far.
var _spots: Array[Vector4i] = []
## Whose eyes they are, for True Sight ([Veil]).
var _lookers: Array[ArmyState] = []


## What [param army] sees: [param own] tiles (0: as far as any army), beneath the sea no farther than the light reaches.
static func of_army(content: ContentDB, state: GameState, army: ArmyState, own: int = 0) -> Eyes:
	var eyes: Eyes = Eyes.new()
	var tiles: int = Depths.sight_of(content, state, army)
	if own > 0:
		tiles = own if Depths.biome_at(content, state, army.pos) == null else mini(own, tiles)
	eyes._spots.append(Vector4i(army.pos.cell.x, army.pos.cell.y, army.pos.world, tiles))
	eyes._lookers.append(army)
	return eyes


## What all armies and sites of [param player] see.
static func of_player(content: ContentDB, state: GameState, player: PlayerState) -> Eyes:
	var eyes: Eyes = Eyes.new()
	eyes._spots = Sight._spots(content, state, player)
	eyes._lookers = state.armies_of(player.id, true)
	return eyes


func sees(pos: WorldPos) -> bool:
	for spot: Vector4i in _spots:
		if spot.z == pos.world and Sight.reaches(spot.w, pos.cell - Vector2i(spot.x, spot.y)):
			return true
	return false


## Whether they see [param army]: where the land hides it only from beside it ([Stealth]), the veiled only with True Sight.
func sees_army(content: ContentDB, state: GameState, army: ArmyState) -> bool:
	if not sees(army.pos):
		return false
	if Veil.hides(content, state, army):
		return _lookers.any(func(looker: ArmyState) -> bool: return Veil.pierces(content, state, looker, army))
	if not Stealth.concealed(content, state, army):
		return true
	return _spots.any(func(spot: Vector4i) -> bool:
		return spot.z == army.pos.world and maxi(absi(spot.x - army.pos.cell.x), absi(spot.y - army.pos.cell.y)) <= Stealth.SPOTTING_RANGE)


## The farthest any of them sees.
func far() -> int:
	var most: int = 0
	for spot: Vector4i in _spots:
		most = maxi(most, spot.w)
	return most
