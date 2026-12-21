class_name ImperialPanel
extends PanelContainer
## The Senator's standing in the Empire ([Imperium]): rank, favor, the tax it pays, and its services: gold or an
## army given for favor, an Imperial army asked for or bought, the Imperial armies serving it now. Toggled with
## the Empire button in the world row or with P; the button shows only for a subject.

## The gold gifts offered as buttons.
const GIFTS: Array[int] = [100, 500, 2000]

## The army a gift of troops would give (the selected one); set by the HUD.
var selected_army: int = -1
var _rows: VBoxContainer
var _scroll: ScrollContainer


func _ready() -> void:
	visible = false
	var look: StyleBoxFlat = StyleBoxFlat.new()
	look.bg_color = Color(0.1, 0.09, 0.08, 0.94)
	look.set_border_width_all(1)
	look.border_color = Color(0.55, 0.22, 0.22)
	look.set_corner_radius_all(3)
	look.set_content_margin_all(12)
	add_theme_stylebox_override("panel", look)
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 6)
	_rows.custom_minimum_size = Vector2(480, 0)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.add_child(_rows)
	add_child(_scroll)


func toggle() -> void:
	visible = not visible
	refresh()


## Rebuilds the window from the running game.
func refresh() -> void:
	if not visible or Game.core == null:
		return
	_fill()
	_fit.call_deferred()


## As tall as its rows, but no taller than the screen below it allows (it scrolls then).
func _fit() -> void:
	var room: float = get_viewport_rect().size.y - offset_top - 70.0
	_scroll.custom_minimum_size = Vector2(500, minf(_rows.get_combined_minimum_size().y, maxf(room, 120.0)))
	reset_size()


func _fill() -> void:
	for old: Node in _rows.get_children():
		_rows.remove_child(old)
		old.queue_free()
	var content: ContentDB = Game.content
	var state: GameState = Game.core.state
	var me: PlayerState = state.current()
	var def: SubjectDef = Imperium.subject_def(content, me)
	var lord: PlayerState = Imperium.lord_seat(content, state, me)
	if def == null or lord == null:
		_line(Lang.t("You serve no overlord in this game."))
		return
	if me.rebel:
		_line(Lang.t("You are a rebel: %s has ordered your termination, and its armies hunt you.") % lord.name, Color(1.0, 0.45, 0.4))
		return
	_line(Lang.t("Standing in %s") % lord.name, Color(1.0, 0.85, 0.6))
	var rank: int = Imperium.rank_of(content, state, me)
	if me.noble:
		_line(Lang.t("You lost your title: a noble pays %d%% tax and may have at most %d troops.") % [def.noble_tax, def.noble_army_cap])
	else:
		var next: String = Lang.t("next rank at %d") % def.ranks[rank].favor if rank < def.ranks.size() else Lang.t("the highest rank")
		_line(Lang.t("%s (rank %d of %d), favor %d, %s") % [Imperium.rank_name(content, state, me), rank, def.ranks.size(), me.favor, next])
		_line(Lang.t("Favor fades by %s%% a month (%d next month). Below %d favor you lose your title.") % [
			str(roundi(def.fade_percent)) if is_equal_approx(def.fade_percent, roundf(def.fade_percent)) else String.num(def.fade_percent, 2), Imperium.fading(content, me), def.lose_title_below], Color(0.7, 0.68, 0.62))
	_line(Lang.t("Tax: %d%% of your gold income goes to the Empire's treasury (last month %d gold).") % [
		Imperium.tax_percent(content, state, me), me.taxed])
	_line(Lang.t("Damage ledger: %d in the last %d months; %d is tolerated.") % [Imperium.ledger_total(content, state, me),
		def.ledger_months, def.tolerated], Color(0.7, 0.68, 0.62))
	if me.owed > 0:
		_line(Lang.t("The Empire demands %d gold in compensation by month %d, or you are a rebel.") % [me.owed, me.owed_by], Color(1.0, 0.55, 0.45))
		_rows.add_child(_service(Lang.t("Pay %d gold") % me.owed, ImperialCommand.create(me.id, Imperium.PAY)))
	var faction: FactionDef = content.get_faction(lord.faction_id)
	_senate(state, me, lord, faction)
	_coalitions(content, state, me, lord)
	if faction.decrees != null:
		_header(Lang.t("The Kaiser's decrees"))
		if lord.decrees.is_empty():
			_line(Lang.t("No decree stands now."))
		for decree: DecreeState in lord.decrees:
			var reward: int = faction.decrees.reward[decree.kind] if faction.decrees.reward.has(decree.kind) else 0
			var broken: String = Lang.t(" (you broke it)") if decree.broken.has(me.id) else ""
			_line(Lang.n("%s: %d favor, %d month left%s", "%s: %d favor, %d months left%s", decree.until - state.turn) % [
				Decrees.describe(content, state, decree), reward, decree.until - state.turn, broken])
	_header(Lang.t("Give gold (%d favor for every %d gold)") % [1, def.gold_per_favor])
	var gifts: HBoxContainer = HBoxContainer.new()
	_rows.add_child(gifts)
	for gold: int in GIFTS:
		gifts.add_child(_service(Lang.t("%d gold") % gold, ImperialCommand.create(me.id, Imperium.GIVE_GOLD, gold)))
	_header(Lang.t("Give an army to the Empire's forces"))
	var army: ArmyState = state.get_army(selected_army)
	var worth: String = Lang.t("(favor %d)") % Imperium.army_favor(content, me, army) if army != null and army.owner == me.id else ""
	_rows.add_child(_service(Lang.t("Give the selected army %s") % worth, ImperialCommand.create(me.id, Imperium.GIVE_ARMY, 0, selected_army)))
	_header(Lang.t("Imperial armies"))
	_rows.add_child(_service(Lang.t("Ask for an army for %d favor (rank %d; it serves %d months)") % [def.ask_favor, def.ask_from_rank, def.lend_months],
		ImperialCommand.create(me.id, Imperium.ASK_ARMY)))
	_rows.add_child(_service(Lang.t("Buy an army for %s and %d favor (rank %d; it serves %d months)") % [Economy.describe(def.buy_price),
		def.buy_favor, def.buy_from_rank, def.buy_months], ImperialCommand.create(me.id, Imperium.BUY_ARMY)))
	_line(Lang.t("Spent favor may cost you your rank."), Color(0.7, 0.68, 0.62))
	var ids: Array[int] = me.loans.keys()
	ids.sort()
	for army_id: int in ids:
		var serving: ArmyState = state.get_army(army_id)
		if serving != null:
			_line(Lang.n("An Imperial army at (%d, %d) serves you %d more month.", "An Imperial army at (%d, %d) serves you %d more months.",
				me.loans[army_id] - state.turn) % [serving.pos.cell.x, serving.pos.cell.y, me.loans[army_id] - state.turn])


func _senate(state: GameState, me: PlayerState, lord: PlayerState, faction: FactionDef) -> void:
	var def: SenateDef = faction.senate
	if def == null or lord.senate_at <= 0:
		return
	_header(Lang.t("The Senate"))
	var places: Array[WorldPos] = Senate.places_of(state, lord, def)
	var where: String = Lang.t("at the Capitolum (%d, %d)") % [places[0].cell.x, places[0].cell.y] if not places.is_empty() else ""
	_line(Lang.n("It meets in month %d, in %d month, %s. Your senator must stand on or next to it then.",
		"It meets in month %d, in %d months, %s. Your senator must stand on or next to it then.", lord.senate_at - state.turn) % [
		lord.senate_at, lord.senate_at - state.turn, where])
	if me.missed_senate > 0:
		_line(Lang.t("You missed the last %d in a row: %d costs a rank, %d your title.") % [me.missed_senate, def.rank_after,
			def.title_after], Color(1.0, 0.55, 0.45))
	var proposal: SenateDef.Proposal = def.proposal(lord.proposal)
	if proposal == null:
		return
	_line(Lang.t("The proposal: %s.") % Senate.describe(proposal))
	var votes: HBoxContainer = HBoxContainer.new()
	_rows.add_child(votes)
	var choice: String = Lang.t("not yet")
	if me.vote == "for":
		choice = Lang.t("for")
	elif me.vote == "against":
		choice = Lang.t("against")
	var your_vote: Label = Label.new()
	your_vote.text = Lang.t("Your vote: %s") % choice
	votes.add_child(your_vote)
	votes.add_child(_service(Lang.t("For"), ImperialCommand.create(me.id, Imperium.VOTE, 1)))
	votes.add_child(_service(Lang.t("Against"), ImperialCommand.create(me.id, Imperium.VOTE, 0)))


func _coalitions(content: ContentDB, state: GameState, me: PlayerState, lord: PlayerState) -> void:
	_header(Lang.t("The senators and their coalitions"))
	var mine: CoalitionState = Coalitions.of(state, me.id)
	if mine == null:
		_line(Lang.t("You belong to no coalition."))
	elif mine.head == me.id:
		_line(Lang.t("You lead %s: your members pay you tribute and share their favor.") % Coalitions.name_of(content, state, mine))
	else:
		_line(Lang.t("You belong to %s, led by %s: you pay it tribute.") % [Coalitions.name_of(content, state, mine),
			state.players[mine.head].name])
	for senator: PlayerState in Imperium.subjects_of(content, state, lord):
		var row: HBoxContainer = HBoxContainer.new()
		_rows.add_child(row)
		var coalition: CoalitionState = Coalitions.of(state, senator.id)
		var swatch: ColorRect = ColorRect.new()
		swatch.custom_minimum_size = Vector2(12, 12)
		swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var banner: CoalitionsDef.Banner = Coalitions.banner_of(content, state, coalition) if coalition != null else null
		swatch.color = banner.color if banner != null else Color(0, 0, 0, 0)
		row.add_child(swatch)
		var label: Label = Label.new()
		var part: String = ""
		if coalition != null:
			part = Lang.t(", head of %s") % banner.name if coalition.head == senator.id else Lang.t(", in %s") % banner.name
		label.text = Lang.t("%s: %s, favor %d%s") % [senator.name, Imperium.rank_name(content, state, senator), senator.favor, part]
		label.add_theme_color_override("font_color", Color(0.86, 0.84, 0.78))
		row.add_child(label)


func _line(text: String, color: Color = Color(0.86, 0.84, 0.78)) -> void:
	var label: Label = Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(480, 0)
	label.add_theme_color_override("font_color", color)
	_rows.add_child(label)


func _header(text: String) -> void:
	_line(text, Color(0.95, 0.75, 0.45))


## A button for [param command], greyed out with the reason as its tooltip when it cannot be done now.
func _service(text: String, command: ImperialCommand) -> Button:
	var check: CommandResult = command.validate(Game.content, Game.core.state)
	var button: Button = ModalPanel.button(text, func() -> void:
		Game.submit(command)
		refresh())
	button.disabled = not check.ok or Game.core.state.current().is_ai
	button.tooltip_text = "" if check.ok else check.reason
	button.mouse_filter = Control.MOUSE_FILTER_PASS
	return button
