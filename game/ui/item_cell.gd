class_name ItemCell
extends Control
## One place for an item: a unit's slot, a place in the baggage or one on the ground. Its frame has the colour of the item's tier
## ([member ItemDef.tier]); an empty slot shows faintly what belongs there. Items are dragged from cell to cell; a double click or a right
## click sends one where it most likely should go. The tooltip tells what it does, and how it compares to what would come off for it.

## The item in it was double clicked or right clicked.
signal sent(cell: ItemCell)
## Item [param item_id] from cell [param from] was dropped here.
signal dropped(from: ItemCell, onto: ItemCell)

enum Where { WORN, BAGGAGE, GROUND, SHOWN }

const TIER_COLORS: Dictionary[String, Color] = {
	"common": Color("c9c4b4"), "rare": Color("5aa0ec"), "special": Color("b684f0"), "legendary": Color("f59a2e"), "unique": Color("ffe25a"),
}
const BACK: Color = Color("2c2620")
const BACK_LIT: Color = Color("463b2a")
const EMPTY_EDGE: Color = Color("6b5d45")
const GHOST: Color = Color(0.78, 0.7, 0.54, 0.2)
## Whose picture stands faintly in an empty slot.
const GHOSTS: Dictionary[String, String] = {
	"weapon": "sunsteel_blade", "shield": "oak_shield", "head": "iron_helm", "necklace": "jade_amulet", "body": "scale_mail",
	"hands": "warding_gauntlets", "feet": "boots_of_striding", "relic": "gilded_idol", "ring": "silver_ring",
}
const BETTER: Color = Color(0.48, 0.82, 0.42)
const WORSE: Color = Color(0.94, 0.48, 0.42)

var where: Where = Where.SHOWN
var slot: String = ""
var place: int = 0
var item: ItemState
var def: ItemDef
## What would come off for this item; null for nothing (then the tooltip compares nothing).
var rival: ItemDef
## Whether an item may be dropped here: takes (from: ItemCell), returns a bool.
var accepts: Callable
var _over: bool = false


static func create(at: Where, side: float, what: ItemState = null, kind: String = "", which: int = 0) -> ItemCell:
	var cell: ItemCell = ItemCell.new()
	cell.where = at
	cell.item = what
	cell.def = Game.content.get_item(what.def_id) if what != null else null
	cell.slot = kind
	cell.place = which
	cell.custom_minimum_size = Vector2(side, side)
	if cell.def != null:
		cell.tooltip_text = "%s\n%s" % [cell.def.name, cell.def.describe()]
		cell.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	elif not kind.is_empty():
		cell.tooltip_text = Lang.t(kind.capitalize())
	return cell


func _ready() -> void:
	mouse_entered.connect(_light.bind(true))
	mouse_exited.connect(_light.bind(false))


func _light(on: bool) -> void:
	_over = on
	queue_redraw()


func _draw() -> void:
	var box: Rect2 = Rect2(Vector2.ZERO, size)
	var look: StyleBoxFlat = StyleBoxFlat.new()
	look.bg_color = BACK_LIT if _over and def != null else BACK
	look.border_color = TIER_COLORS[def.tier] if def != null else EMPTY_EDGE
	look.set_border_width_all(maxi(roundi(size.x / 24.0), 1) if def != null else 1)
	look.set_corner_radius_all(maxi(roundi(size.x / 13.0), 2))
	draw_style_box(look, box)
	var inside: Rect2 = box.grow(-size.x * 0.13)
	if def != null:
		var art: Texture2D = PlaceholderArt.smooth_texture("items", def.id)
		if art != null:
			draw_texture_rect(art, inside, false)
		else:
			var font: Font = get_theme_default_font()
			draw_string(font, Vector2(0, size.y * 0.66), def.symbol, HORIZONTAL_ALIGNMENT_CENTER, size.x, roundi(size.y * 0.45), Color(0.9, 0.86, 0.75))
	elif GHOSTS.has(slot):
		draw_texture_rect(PlaceholderArt.smooth_texture("items", GHOSTS[slot]), inside, false, GHOST)


func _gui_input(event: InputEvent) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click == null or not click.pressed or item == null or where == Where.SHOWN:
		return
	if click.button_index == MOUSE_BUTTON_RIGHT or (click.button_index == MOUSE_BUTTON_LEFT and click.double_click):
		accept_event()
		sent.emit(self)


func _get_drag_data(_at: Vector2) -> Variant:
	if item == null or item.bound or where == Where.SHOWN:
		return null
	var ghost: Control = Control.new()
	var picture: ItemCell = ItemCell.create(Where.SHOWN, size.x, item)
	picture.size = size
	picture.position = -size * 0.5
	picture.modulate = Color(1, 1, 1, 0.85)
	ghost.add_child(picture)
	set_drag_preview(ghost)
	return self


func _can_drop_data(_at: Vector2, data: Variant) -> bool:
	if not data is ItemCell or not accepts.is_valid():
		return false
	var from: ItemCell = data
	return from != self and accepts.call(from) == true


func _drop_data(_at: Vector2, data: Variant) -> void:
	var from: ItemCell = data
	dropped.emit(from, self)


## Name in its tier's colour, what it is and does, the traits it gives, and the difference to what it would replace. Short.
func _make_custom_tooltip(_for_text: String) -> Object:
	if def == null:
		return null
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 2)
	var panel: PanelContainer = tooltip_panel(column, TIER_COLORS[def.tier])
	column.add_child(Parchment.label(def.name, TIER_COLORS[def.tier], 18))
	column.add_child(Parchment.label(def.kind_name(), Color(0.66, 0.61, 0.5), 13))
	var does: PackedStringArray = def.effects()
	for trait_def: TraitDef in Game.content.traits_of(def.traits):
		does.append(trait_def.name)
	if not does.is_empty():
		column.add_child(Parchment.label("   ".join(does), Color(0.94, 0.9, 0.8), 15))
	if not def.description.is_empty():
		var words: Label = Parchment.label(def.description, Color(0.85, 0.8, 0.68), 14)
		words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		words.custom_minimum_size = Vector2(320, 0)
		column.add_child(words)
	if item != null and item.def_id != "" and Game.core != null:
		var cult: CultDef = Cult.of(Game.content, Game.core.state.current())
		if cult != null and cult.cube == item.def_id:
			var next: int = Cult.next_level(cult, item.count)
			column.add_child(Parchment.label(Lang.t("Sacrifices: %d of %d") % [item.count, next] if next > 0 else Lang.t("Sacrifices: %d") % item.count, Color(0.55, 0.95, 0.82), 15))
			var level: CultDef.Level = Cult.sought(Game.content, Game.core.state, Game.core.state.current())
			if level != null:
				var hint: Label = Parchment.label(TileWindow.search_text(level), Color(0.55, 0.95, 0.82), 14)
				hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				hint.custom_minimum_size = Vector2(320, 0)
				column.add_child(hint)
	var use: String = Lang.t("Double click: this commander becomes the Herald.") if def.makes_hero else Lang.t("Double click: the Herald uses it, and is never the same again.") if def.raises_hero else Lang.t("Double click: this unit swallows it.") if def.makes_commander else Lang.t("Double click: read it.") if not def.shows.is_empty() \
		else Lang.t("Double click: dig here. It takes the rest of the month.") if def.digs else ""
	if where != Where.SHOWN and not use.is_empty():
		column.add_child(Parchment.label(use, Color(0.66, 0.61, 0.5), 13))
	if def.bound:
		column.add_child(Parchment.label(Lang.t("It cannot be put away or given away."), Color(0.66, 0.61, 0.5), 13))
	if rival != null:
		var changes: Array[Label] = differences(def, rival)
		if not changes.is_empty():
			column.add_child(Parchment.label(Lang.t("Instead of %s:") % rival.name, Color(0.66, 0.61, 0.5), 13))
			var row: HBoxContainer = HBoxContainer.new()
			row.add_theme_constant_override("separation", 14)
			for change: Label in changes:
				row.add_child(change)
			column.add_child(row)
	return panel


## [param inside] on a dark plate with an edge of [param color], for tooltips.
static func tooltip_panel(inside: Control, color: Color) -> PanelContainer:
	var panel: PanelContainer = PanelContainer.new()
	var look: StyleBoxFlat = StyleBoxFlat.new()
	look.bg_color = Color(0.1, 0.09, 0.08)
	look.border_color = color
	look.set_border_width_all(2)
	look.set_corner_radius_all(4)
	look.set_content_margin_all(10)
	panel.add_theme_stylebox_override("panel", look)
	panel.add_child(inside)
	return panel


## What changes for a wearer who takes [param now] instead of [param before], better green and worse red.
static func differences(now: ItemDef, before: ItemDef) -> Array[Label]:
	var found: Array[Label] = []
	for stat: String in ItemDef.STATS:
		var change: int = (now.bonus[stat] if now.bonus.has(stat) else 0) - (before.bonus[stat] if before.bonus.has(stat) else 0)
		if change != 0:
			found.append(Parchment.label("%s %+d" % [Lang.t(stat.replace("_", " ")), change], BETTER if change > 0 else WORSE, 15))
	return found
