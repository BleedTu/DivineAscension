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
			ban.tooltip_text = Lang.t("You took one of their trading islands. Their merchants do not come to you any more.")
			ban.mouse_filter = Control.MOUSE_FILTER_PASS
			row.add_child(ban)
			if not state.players[me].is_ai:
				var gold: int = Game.content.guild.trade.atone["gold"] if Game.content.guild.trade.atone.has("gold") else 0
				_order(row, Lang.t("Make up (%d)") % gold, "", AtoneCommand.create(me),
					Lang.t("Pay %s and give back the trading islands you took: the merchants come to you again.") % Economy.describe(Game.content.guild.trade.atone))
		if not other.eliminated and not Relations.at_war(Game.content, state, me, other.id) and not state.players[me].is_ai:
			var war: Button = ModalPanel.button(Lang.t("Declare war"), func() -> void:
				Game.submit(DeclareWarCommand.create(me, other.id))
				refresh())
			row.add_child(war)
		if Pirates.is_seat(Game.content, state, other.id) and not other.eliminated and not state.players[me].is_ai:
			_list_deals(state, me, other)


## What the pirates can be paid for ([PirateDealCommand]), beneath their row.
func _list_deals(state: GameState, me: int, seat: PlayerState) -> void:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var indent: Control = Control.new()
	indent.custom_minimum_size = Vector2(18, 0)
	row.add_child(indent)
	_rows.add_child(row)
	var rules: PiracyDef = Game.content.pirates.piracy
	if seat.tributes.has(me):
		var peace: Label = Label.new()
		peace.text = Lang.t("peace until %s, Year %d") % [Game.content.month_for_turn(seat.tributes[me]).name, Game.content.year_for_turn(seat.tributes[me])]
		peace.add_theme_color_override("font_color", LEVEL_COLORS[Relations.FRIENDLY])
		peace.tooltip_text = Lang.t("They do not attack you, unless you attack them. Then they come back, if you do not pay again.")
		peace.mouse_filter = Control.MOUSE_FILTER_PASS
		row.add_child(peace)
	else:
		var tribute: PirateDealCommand = PirateDealCommand.create(me, PirateDealCommand.TRIBUTE)
		_order(row, Lang.t("Pay (%d)") % tribute.price(Game.content, state), "", tribute,
			Lang.n("They leave you alone for %d month. The more places you hold, the more they want.", "They leave you alone for %d months. The more places you hold, the more they want.", rules.peace) % rules.peace)
	if seat.hired_by == me and Pirates.at_work(state, seat):
		var job: Label = Label.new()
		job.text = Lang.t("hired against %s") % state.players[seat.hired_against].name
		job.tooltip_text = Lang.t("Until %s, Year %d. They choose for themselves when and where.") % [Game.content.month_for_turn(seat.hired_until).name, Game.content.year_for_turn(seat.hired_until)]
		job.mouse_filter = Control.MOUSE_FILTER_PASS
		row.add_child(job)
	else:
		row.add_child(_hire_button(state, me, rules))
	var slaves: PirateDealCommand = PirateDealCommand.create(me, PirateDealCommand.SLAVES)
	var held: int = Pirates.for_sale(Game.content, state, seat)
	if held > 0 and Pirates.buys(Game.content, state.players[me]):
		_order(row, "%d (%d)" % [maxi(slaves.count(Game.content, state), 1), maxi(slaves.price(Game.content, state), rules.price)], "slave", slaves,
			(Lang.t("They have %d captives for sale, %d gold each. You buy as many as you can pay for: they are held at your dock.") if Cult.of(Game.content, state.players[me]) != null
				else Lang.t("They have %d captives for sale, %d gold each. You buy as many as you can pay for: slaves for the region of your home.")) % [held, rules.price])


## Opens a list of those they can be sent against.
func _hire_button(state: GameState, me: int, rules: PiracyDef) -> MenuButton:
	var pick: MenuButton = MenuButton.new()
	pick.text = Lang.t("Hire")
	pick.flat = false
	pick.focus_mode = Control.FOCUS_NONE
	pick.tooltip_text = Lang.n("Send them against somebody for %d month. The stronger that enemy is, the more it costs, and they take on nobody stronger than they are. You do not lead them.",
		"Send them against somebody for %d months. The stronger that enemy is, the more it costs, and they take on nobody stronger than they are. You do not lead them.", rules.job) % rules.job
	var list: PopupMenu = pick.get_popup()
	for enemy: PlayerState in state.players:
		if enemy.id == me or enemy.eliminated or Pirates.is_seat(Game.content, state, enemy.id):
			continue
		var order: PirateDealCommand = PirateDealCommand.create(me, PirateDealCommand.HIRE, enemy.id)
		var check: CommandResult = order.validate(Game.content, state)
		list.add_item(Lang.t("%s: %d gold") % [enemy.name, order.price(Game.content, state)], enemy.id)
		list.set_item_disabled(list.item_count - 1, not check.ok)
		list.set_item_tooltip(list.item_count - 1, check.reason)
	list.id_pressed.connect(func(enemy: int) -> void:
		Game.submit(PirateDealCommand.create(me, PirateDealCommand.HIRE, enemy))
		refresh())
	return pick


## A button that gives [param command]; grey with the reason when it cannot be given.
func _order(row: HBoxContainer, text: String, picture: String, command: Command, explained: String) -> void:
	var check: CommandResult = command.validate(Game.content, Game.core.state)
	var made: Button = ModalPanel.button(text, func() -> void:
		Game.submit(command)
		refresh())
	if not picture.is_empty():
		made.icon = PlaceholderArt.smooth_texture("ui", picture)
		made.expand_icon = true
		made.custom_minimum_size = Vector2(96, 0)
	made.disabled = not check.ok
	made.tooltip_text = explained if check.ok else explained + "\n" + check.reason
	row.add_child(made)
