class_name TroopCard
extends IconButton
## A card in the bar under your troops ([ArmyBar]): a commander, with a bar showing how much of its leadership is used and the
## number of its troops, a commander serving under them, or one kind of soldier in an army and how many of them there are. Gold: the commander the bar is about;
## white: these units are chosen.

const LEAD_SIZE: Vector2 = Vector2(48, 48)
const KIND_SIZE: Vector2 = Vector2(40, 40)
const CARD: Color = Color(0.2, 0.41, 0.62)
const LEAD_USED: Color = Color(0.5, 0.84, 0.44)
const LEAD_FULL: Color = Color(0.95, 0.6, 0.3)

var def_id: String = ""
## Below 0: no number.
var count: int = 0
var chosen: int = 0
## A commander's card: the number is of its troops, whoever is chosen.
var whole: bool = false
## How much of its leadership a commander uses (0 to 1, more when over it); below 0: no bar.
var used: float = -1.0
var double_action: Callable = Callable()
## Troop mode: a click brings these units into the gold army.
var joins: bool = false
## A commander's number key (0: none) and its colour, a group's own.
var number: int = 0
var number_color: Color = Color(0.95, 0.92, 0.85)
## The army stands as one with others ([member ArmyState.merged]).
var merged: bool = false


## A card for [param count_of] units of [param unit_id] ("": troops without a commander), [param picked] of them chosen.
static func of(unit_id: String, count_of: int, picked: int, at_size: Vector2, action: Callable) -> TroopCard:
	var card: TroopCard = TroopCard.new()
	card.def_id = unit_id
	card.count = count_of
	card.chosen = picked
	card.setup(at_size, action)
	return card


func _gui_input(event: InputEvent) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click != null and click.double_click and click.button_index == MOUSE_BUTTON_LEFT and double_action.is_valid():
		accept_event()
		double_action.call()


func _draw() -> void:
	var box: Rect2 = Rect2(Vector2.ZERO, size)
	draw_rect(box, CARD if not def_id.is_empty() else BACKDROP)
	var art: Texture2D = PlaceholderArt.texture("units", def_id) if not def_id.is_empty() else null
	if art != null:
		PlaceholderArt.draw_in_card(self, art, box)
	elif def_id.is_empty():
		icon_id = "people"
		_draw_picture(box.grow(-7.0), 0.8)
	else:
		var def: UnitDef = Game.content.get_unit(def_id)
		draw_string(get_theme_default_font(), Vector2(0, size.y * 0.65), def.symbol if def != null else "?", HORIZONTAL_ALIGNMENT_CENTER, size.x, 20)
	if is_hovered():
		draw_rect(box, Color(1, 1, 1, 0.12))
	if used >= 0.0:
		var bar: Rect2 = Rect2(3, 3, size.x - 6.0, 4.0)
		draw_rect(bar.grow(1.0), Color(0, 0, 0, 0.7))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * minf(used, 1.0), bar.size.y)), LEAD_USED if used < 0.999 else LEAD_FULL)
	var font: Font = get_theme_default_font()
	var words: String = "" if count < 0 else str(count) if whole or chosen == 0 or chosen == count else "%d/%d" % [chosen, count]
	var at: Vector2 = Vector2(0, size.y - 4.0)
	draw_string_outline(font, at, words, HORIZONTAL_ALIGNMENT_RIGHT, size.x - 3.0, 13, 5, Color(0, 0, 0, 0.9))
	draw_string(font, at, words, HORIZONTAL_ALIGNMENT_RIGHT, size.x - 3.0, 13, Color.WHITE)
	if number > 0:
		var badge: Rect2 = Rect2(1.0, size.y - 18.0, 15.0, 17.0)
		draw_rect(badge, Color(0.05, 0.05, 0.06, 0.92))
		draw_rect(badge, Color(number_color, 0.8), false, 1.0)
		draw_string(font, badge.position + Vector2(0.0, 13.5), str(number), HORIZONTAL_ALIGNMENT_CENTER, badge.size.x, 13, number_color)
	if merged:
		var mark_art: Texture2D = PlaceholderArt.texture("ui", "merge")
		if mark_art != null:
			draw_texture_rect(mark_art, Rect2(size.x - 17.0, 9.0, 14.0, 14.0), false)
	if joins:
		draw_plus(self, Vector2(size.x - 7.5, 8.5), 10.0)
	var edge: Color = GOLD if lit else (Color.WHITE if chosen > 0 else CARD.lightened(0.35))
	draw_rect(box.grow(-1.0), edge, false, 2.5 if lit or chosen > 0 else 1.0)
