class_name RebellionWindow
extends ModalPanel
## The rebellion the player fights ([Rebellions]): how strong the rebels are and what makes them stronger or weaker, how it
## ends, what they want, and the button to give in ([GiveInCommand]). Opened from the [RebellionBar].

signal goto_requested(pos: WorldPos)

const WIDE: float = 560.0


func open() -> void:
	refresh()


## Shows the rebellion as it is now; closes when it is over.
func refresh() -> void:
	clear_body()
	var state: GameState = Game.core.state
	var seat: PlayerState = Rebellions.against(state, state.current().id)
	visible = seat != null
	if seat == null:
		return
	set_title(RebellionBar.title_of(seat))
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	column.add_child(ModalPanel.header(Lang.t("Their strength")))
	column.add_child(Parchment.box(_strength(state, seat)))
	column.add_child(ModalPanel.header(Lang.t("How it ends")))
	column.add_child(Parchment.box(_ends(seat)))
	column.add_child(ModalPanel.header(Lang.t("What they want")))
	column.add_child(Parchment.box(_wants(state, seat)))
	add_scrolled(column, WIDE)
	var buttons: HBoxContainer = HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 12)
	var order: GiveInCommand = GiveInCommand.create(state.current().id, seat.id)
	var allowed: CommandResult = order.validate(Game.content, state)
	var give: Button = ModalPanel.button(Lang.t("Give in"), func() -> void: Game.submit(order))
	give.disabled = not allowed.ok
	give.tooltip_text = allowed.reason
	buttons.add_child(give)
	var heart: WorldPos = RebellionBar.heart_of(seat)
	if heart != null:
		buttons.add_child(ModalPanel.button(Lang.t("Show on the map"), func() -> void: goto_requested.emit(heart)))
	buttons.add_child(ModalPanel.button(Lang.t("Exit (Esc)"), close))
	body.add_child(buttons)
	move_to_front()


func _strength(state: GameState, seat: PlayerState) -> VBoxContainer:
	var rules: RebellionsDef = Game.content.rebellions
	var rebellion: RebellionState = seat.rebellion
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	var bar: RebellionBar.Strength = RebellionBar.Strength.new()
	bar.strength = Rebellions.percent_of(Game.content, state, seat)
	bar.most = rules.most
	bar.custom_minimum_size = Vector2(0, 20)
	column.add_child(bar)
	var fighters: int = Rebellions.fighters_of(state, seat.id)
	column.add_child(TileWindow.told("soldier", Lang.t("%d fighters in %d bands") % [fighters, state.armies_of(seat.id, true).size()]))
	var camp: SiteState = state.get_site(rebellion.camp)
	var has_camp: bool = camp != null and camp.owner == seat.id
	column.add_child(TileWindow.told("flag", Lang.t("They hold %d sites and control %d%% of the region") % [
		state.sites_of(seat.id).size() - (1 if has_camp else 0), RegionControl.control_of(Game.content, state, seat.id, rebellion.place.x, rebellion.place.y)]))
	column.add_child(TileWindow.told("rebellion", Lang.t("Their camp is at (%d, %d)") % [camp.pos.cell.x, camp.pos.cell.y] if has_camp else Lang.t("Their camp is destroyed")))
	var more: int = Rebellions.joining(Game.content, state, seat)
	column.add_child(TileWindow.told("growth", Lang.n("%d more joins them this month: more, the more land they control and the unhappier the people are",
		"%d more join them this month: more, the more land they control and the unhappier the people are", more) % more if more > 0
		else Lang.t("Nobody joins them now: they can grow only while they hold their camp or a site, to %d%% at most") % rules.most))
	return column


func _ends(seat: PlayerState) -> VBoxContainer:
	var rules: RebellionsDef = Game.content.rebellions
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	column.add_child(TileWindow.told("swords", Lang.t("Beaten down to %d%% they give up: %d calm months follow. Survivors of a lost battle flee to the others, or go home when nobody is left") % [rules.give_up, rules.calm]))
	column.add_child(TileWindow.told("crown", Lang.t("If they control %d%% of the region for %d months, it is theirs (so far: %d)") % [rules.win_control, rules.win_months, seat.rebellion.holding]))
	return column


func _wants(state: GameState, seat: PlayerState) -> VBoxContainer:
	var rules: RebellionsDef = Game.content.rebellions
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	var line: HBoxContainer = HBoxContainer.new()
	line.add_theme_constant_override("separation", 6)
	var price: Dictionary[String, int] = Rebellions.price_of(Game.content, state, seat)
	for good: String in price:
		line.add_child(ResourceIcon.make(good, 20.0))
		var had: int = state.current().resources[good] if state.current().resources.has(good) else 0
		line.add_child(Parchment.label("%d" % price[good], Parchment.INK if had >= price[good] else PopulationPage.BAD))
	line.add_child(Parchment.label(Lang.t("the stronger they are, the more"), Parchment.FADED_INK, 14))
	column.add_child(line)
	match Rebellions.wish_of(Game.content, state, seat.rebellion.place):
		Rebellions.ROOM:
			column.add_child(TileWindow.told("house", Lang.t("A promise: a settlement there grows, or a hamlet is founded, within %d months") % rules.promise_months))
		Rebellions.BUILDING:
			column.add_child(TileWindow.told("hammer", Lang.t("A promise: a building or settlement there is enlarged within %d months") % rules.promise_months))
	column.add_child(TileWindow.told("loyal", Lang.t("Then they go home and give back what they took. But no calm months follow, and all rebellion among your people grows %d%% faster for %d months") % [rules.bold, rules.bold_months]))
	return column
