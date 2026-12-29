class_name RelationsPanel
extends PanelContainer
## How the player whose turn it is stands with every other player ([Relations]): each one's level and standing,
## with a button to declare war on those it is not at war with. Independents are always hostile and not listed.
## Toggled from the top bar or with O.

const LEVEL_COLORS: Dictionary[String, Color] = {
	Relations.IRREDEEMABLE: Color(0.85, 0.25, 0.25), Relations.HOSTILE: Color(0.95, 0.5, 0.4),
	Relations.NEUTRAL: Color(0.82, 0.8, 0.74), Relations.FRIENDLY: Color(0.6, 0.85, 0.55),
	Relations.ALLIED: Color(0.45, 0.8, 0.95)}

var _rows: VBoxContainer


func _ready() -> void:
	visible = false
	var look: StyleBoxFlat = StyleBoxFlat.new()
	look.bg_color = Color(0.1, 0.09, 0.08, 0.94)
	look.set_border_width_all(1)
	look.border_color = Color(0.45, 0.38, 0.26)
	look.set_corner_radius_all(3)
	look.set_content_margin_all(12)
	add_theme_stylebox_override("panel", look)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	add_child(column)
	var title: Label = Label.new()
	title.text = Lang.t("Relations")
	column.add_child(title)
	_rows = VBoxContainer.new()
	_rows.custom_minimum_size = Vector2(460, 0)
	column.add_child(_rows)
	var note: Label = Label.new()
	note.text = Lang.t("Friends and allies cannot attack each other. Monsters and bandits are hostile to everyone.")
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size = Vector2(460, 0)
	note.add_theme_color_override("font_color", Color(0.7, 0.68, 0.62))
	column.add_child(note)


func toggle() -> void:
	visible = not visible
	refresh()


## The level's name in the player's language.
static func level_name(level_id: String) -> String:
	match level_id:
		Relations.IRREDEEMABLE:
			return Lang.t("irredeemable")
		Relations.HOSTILE:
			return Lang.t("hostile")
		Relations.FRIENDLY:
			return Lang.t("friendly")
		Relations.ALLIED:
			return Lang.t("allied")
	return Lang.t("neutral")


## Rebuilds the rows from the running game.
func refresh() -> void:
	if not visible or Game.core == null:
		return
	for old: Node in _rows.get_children():
		_rows.remove_child(old)
		old.queue_free()
	var state: GameState = Game.core.state
	var me: int = state.current().id
	for other: PlayerState in state.players:
		if other.id == me or (other.eliminated and other.faction_id == Game.content.rebellions.faction):
			continue
		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		_rows.add_child(row)
		var swatch: ColorRect = ColorRect.new()
		swatch.color = MapView.owner_color(other.id)
		swatch.custom_minimum_size = Vector2(14, 14)
		swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(swatch)
		var faction: FactionDef = Game.content.get_faction(other.faction_id)
		var who: Label = Label.new()
		who.text = "%s (%s)" % [other.name, faction.name if faction != null else other.faction_id]
		if other.npc:
			who.text = Lang.t("%s (not a player)") % other.name
		if other.eliminated:
			who.text = Lang.t("%s, out of the game") % who.text
		who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(who)
		var level_id: String = Relations.level(Game.content, state, me, other.id)
		var shown: Label = Label.new()
		shown.text = "%s (%d)" % [level_name(level_id), Relations.standing(state, me, other.id)]
		shown.add_theme_color_override("font_color", LEVEL_COLORS[level_id])
		shown.tooltip_text = Lang.t("Standing from -100 to 100. Battles and sites taken lower it; it rises slowly toward 0 in months without fighting.")
		shown.mouse_filter = Control.MOUSE_FILTER_PASS
		row.add_child(shown)
		if Merchants.banned(Game.content, state, me) and Merchants.seat_of(Game.content, state) == other:
			var ban: Label = Label.new()
			ban.text = Lang.t("no trade")
			ban.add_theme_color_override("font_color", LEVEL_COLORS[Relations.HOSTILE])
			ban.tooltip_text = Lang.t("You took one of their trading islands. Their merchants never come to you again.")
			ban.mouse_filter = Control.MOUSE_FILTER_PASS
			row.add_child(ban)
		if not other.eliminated and not Relations.at_war(Game.content, state, me, other.id) and not state.players[me].is_ai:
			var war: Button = ModalPanel.button(Lang.t("Declare war"), func() -> void:
				Game.submit(DeclareWarCommand.create(me, other.id))
				refresh())
			row.add_child(war)
