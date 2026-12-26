class_name MindsLayer
extends Node2D
## A cheat of the debug panel (F12, Map): what the bands that roam the map know and want ([Bands]), over the armies. The round patch is what
## each sees; a solid line leads to a goal it knows, a green one home; a dashed one to where the [Director] whispered there is something, with
## the area it may be in; a question mark stands over those who know of nothing.

const SEES: Color = Color(1, 1, 1, 0.1)
const WANTS: Color = Color(1.0, 0.72, 0.25, 0.95)
const HOME: Color = Color(0.5, 0.9, 0.45, 0.9)
const HEARS: Color = Color(0.8, 0.6, 1.0, 0.95)
const WIDE: float = 4.0
const TILE: float = float(PlaceholderArt.MAP_TILE)

var world_index: int = 0


func _draw() -> void:
	if Game.core == null:
		return
	var state: GameState = Game.core.state
	for army: ArmyState in state.armies_on(world_index):
		if army.band == null or (Bands.is_animals(Game.content, army) and Game.content.bands[army.band.def_id].hunts == null):
			continue
		var band: BandState = army.band
		var here: Vector2 = _middle(army.pos)
		var def: BandDef = Game.content.bands[band.def_id]
		var far: int = Eyes.of_army(Game.content, state, army, def.sight).far()
		for y: int in range(-far, far + 1):
			for x: int in range(-far, far + 1):
				if Sight.reaches(far, Vector2i(x, y)):
					draw_rect(Rect2(Vector2(army.pos.cell + Vector2i(x, y)) * TILE, Vector2(TILE, TILE)), SEES)
		if band.goal != null:
			var color: Color = HOME if band.errand == BandState.HOME else WANTS
			draw_line(here, _middle(band.goal), color, WIDE, true)
			draw_arc(_middle(band.goal), TILE * 0.42, 0.0, TAU, 32, color, WIDE, true)
		elif band.whisper != null:
			draw_dashed_line(here, _middle(band.whisper), HEARS, WIDE, 14.0, true, true)
			var around: float = (Game.content.minds.blur.y + 0.5) * TILE
			draw_circle(_middle(band.whisper), around, Color(HEARS, 0.14))
			draw_arc(_middle(band.whisper), around, 0.0, TAU, 48, HEARS, 2.0, true)
		else:
			draw_string_outline(ThemeDB.fallback_font, here + Vector2(-9, -20), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 34, 8, Color.BLACK)
			draw_string(ThemeDB.fallback_font, here + Vector2(-9, -20), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 34, HEARS)


static func _middle(pos: WorldPos) -> Vector2:
	return (Vector2(pos.cell) + Vector2(0.5, 0.5)) * TILE
