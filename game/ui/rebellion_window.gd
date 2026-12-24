class_name RebellionWindow
extends ModalPanel
## One rebellion the player fights ([Rebellions]): how strong the rebels are and what makes them stronger or weaker, how it
## ends, what they want, and the button to give in ([GiveInCommand]). Opened from the [RebellionBar].

signal goto_requested(pos: WorldPos)

const WIDE: float = 560.0


## The seat of the rebels shown ([member RebellionBar.seat]).
var rebels: int = RebellionBar.OLDEST


func open(seat: int = RebellionBar.OLDEST) -> void:
	rebels = seat
	refresh()


## Shows the rebellion as it is now; closes when it is over.
func refresh() -> void:
	clear_body()
	var state: GameState = Game.core.state
	var seat: PlayerState = RebellionBar.rebels(rebels)
	visible = seat != null
	if seat == null:
		return
	rebels = seat.id
	set_title(RebellionBar.title_of(seat))
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	column.add_child(ModalPanel.header(Lang.t("Their strength")))
	column.add_child(Parchment.box(_strength(state, seat)))
	column.add_child(ModalPanel.header(Lang.t("The longer it lasts")))
	column.add_child(Parchment.box(_lasting(state, seat)))
	column.add_child(ModalPanel.header(Lang.t("How it ends")))
	var ends: VBoxContainer = _ends(seat)
	if Rebellions.all_against(state, state.current().id).size() > 1:
		ends.add_child(TileWindow.told("happy", Lang.t("The calm months begin only when your last rebellion is over")))
	column.add_child(Parchment.box(ends))
	column.add_child(ModalPanel.header(Lang.t("What they want")))
	column.add_child(Parchment.box(_wants(state, seat)))
	add_scrolled(column, WIDE)
	var buttons: HBoxContainer = HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 12)
	var order: GiveInCommand = GiveInCommand.create(state.current().id, seat.id)
	var allowed: CommandResult = order.validate(Game.content, state)
	if not Game.content.rebellions.kinds[seat.rebellion.class_id].price.is_empty():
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
	var rebellion: RebellionState = seat.rebellion
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	var bar: RebellionBar.Strength = RebellionBar.Strength.new()
	bar.strength = Rebellions.percent_of(Game.content, state, seat)
	var most: int = Rebellions.most_of(Game.content, state, seat)
	bar.most = most
	bar.custom_minimum_size = Vector2(0, 20)
	column.add_child(bar)
	var fighters: int = Rebellions.fighters_of(state, seat.id)
	if Usurpers.runs(seat):
		_add_leaders(column, state, seat)
	column.add_child(TileWindow.told("soldier", Lang.n("%d fighters in %d band", "%d fighters in %d bands", state.armies_of(seat.id, true).size()) % [fighters, state.armies_of(seat.id, true).size()]))
	if EliteRaids.runs(seat):
		_add_elites(column, seat)
		return column
	var camp: SiteState = state.get_site(rebellion.camp)
	var has_camp: bool = camp != null and camp.owner == seat.id
	column.add_child(TileWindow.told("flag", Lang.t("They hold %d sites and control %d%% of the region") % [
		state.sites_of(seat.id).size() - (1 if has_camp else 0), RegionControl.control_of(Game.content, state, seat.id, rebellion.place.x, rebellion.place.y)]))
	if rebellion.camp >= 0:
		column.add_child(TileWindow.told("rebellion", Lang.t("Their camp is at (%d, %d)") % [camp.pos.cell.x, camp.pos.cell.y] if has_camp else Lang.t("Their camp is destroyed")))
	else:
		column.add_child(TileWindow.told("rebellion", Lang.t("They have no camp")))
	var more: int = Rebellions.joining(Game.content, state, seat)
	var slaves: bool = rebellion.class_id == ClassesDef.SLAVES
	if slaves:
		column.add_child(TileWindow.told("growth", Lang.n("%d more slave joins them this month: more, the more land they control", "%d more slaves join them this month: more, the more land they control", more) % more if more > 0
			else Lang.t("Nobody joins them now: they can grow only while they hold a site and slaves are left in the region, to %d%% at most") % most))
		return column
	if rebellion.class_id == ClassesDef.SOLDIERS:
		column.add_child(TileWindow.told("growth", Lang.n("%d soldier of yours in the region deserts to them this month. Happy soldiers (50 or more) stay: pay them", "%d soldiers of yours in the region desert to them this month. Happy soldiers (50 or more) stay: pay them", more) % more if more > 0
			else Lang.t("Nobody deserts to them now: only while they hold their camp or a site and unhappy soldiers of yours stand in the region")))
		return column
	column.add_child(TileWindow.told("growth", Lang.n("%d more joins them this month: more, the more land they control and the unhappier the people are",
		"%d more join them this month: more, the more land they control and the unhappier the people are", more) % more if more > 0
		else Lang.t("Nobody joins them now: they can grow only while they hold their camp or a site, to %d%% at most") % most))
	return column


## Who leads the rebels, and how near they are to the throne.
static func _add_leaders(column: VBoxContainer, state: GameState, seat: PlayerState) -> void:
	var kind: RebellionsDef.Kind = Game.content.rebellions.kinds[ClassesDef.LEADERS]
	var names: PackedStringArray = PackedStringArray()
	for leader: UnitState in Usurpers.alive(state, seat):
		names.append(ThroneWindow.called(leader.def_id))
	column.add_child(TileWindow.told("leader", Lang.t("Led by: %s") % ", ".join(names)))
	var throne: SiteState = state.get_site(seat.rebellion.throne)
	if throne != null and throne.owner == seat.id:
		var left: int = maxi(kind.throne_months - seat.rebellion.holding, 1)
		column.add_child(TileWindow.told("crown", Lang.n("They hold your home and take the throne in %d month. Take it back!", "They hold your home and take the throne in %d months. Take it back!", left) % left))
	elif seat.rebellion.marching:
		column.add_child(TileWindow.told("crown", Lang.t("They march on your home")))
	elif throne != null:
		var own: float = NpcFactions.power_of(Game.content, state.armies_of(seat.id))
		var need: float = Usurpers.guard_of(Game.content, state, seat, throne) * Game.content.rebellions.odds
		column.add_child(TileWindow.told("crown", Lang.t("They are strong enough to march on your home, and gather at their camp") if own >= need
			else Lang.t("They dare not march on your home yet: they have %d%% of the strength they need") % floori(own * 100.0 / maxf(need, 1.0))))


## What is known of rebelling elites: that they hide, whom and what they carry, and how they grow.
static func _add_elites(column: VBoxContainer, seat: PlayerState) -> void:
	var kind: RebellionsDef.Kind = Game.content.rebellions.kinds[ClassesDef.ELITES]
	column.add_child(TileWindow.told("hidden", Lang.t("They hide in the regions beside theirs. Armies and sites see them only from %d tiles away, a Guard Tower with its soldiers as far as it sees") % kind.seen))
	column.add_child(TileWindow.told("slave", Lang.t("They hold %d of your people, and have sold %d so far. All they take are sold within %d months") % [
		EliteRaids.captives_of(Game.content, seat), seat.rebellion.sold, kind.sale_months]))
	var goods: Dictionary[String, int] = EliteRaids.goods_of(seat)
	column.add_child(TileWindow.told("moving", Lang.t("They carry %s") % Economy.describe(goods) if not goods.is_empty() else Lang.t("They carry no goods of yours")))
	column.add_child(TileWindow.told("growth", Lang.t("They hire men with their gold, to %d%% at most") % Rebellions.most_of(Game.content, Game.core.state, seat)))


## What gets worse with time, and when.
func _lasting(state: GameState, seat: PlayerState) -> VBoxContainer:
	var rules: RebellionsDef = Game.content.rebellions
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	var spreads: int = Rebellions.spreading(Game.content, state, state.current().id)
	if spreads >= rules.unrest_most:
		column.add_child(TileWindow.told("unhappy", Lang.t("Unrest has spread: all your other people rebel %d%% faster") % spreads))
	elif spreads > 0:
		column.add_child(TileWindow.told("unhappy", Lang.t("Unrest spreads: all your other people rebel %d%% faster, more every month, up to %d%%") % [spreads, rules.unrest_most]))
	else:
		var left: int = maxi(rules.unrest_from - 1 - Rebellions.age_of(state, seat), 1)
		column.add_child(TileWindow.told("unhappy", Lang.n("In %d month unrest starts to spread to all your other people", "In %d months unrest starts to spread to all your other people", left) % left))
	if EliteRaids.runs(seat):
		var months: int = maxi(rules.raids_from - Rebellions.age_of(state, seat), 1)
		column.add_child(TileWindow.told("swords", Lang.t("They raid up to two regions away, and can grow to %d%%") % rules.lasting_most if Rebellions.lasts(Game.content, state, seat)
			else Lang.n("They raid their region and those beside it. In %d month they ride farther, and others may rise up too", "They raid their region and those beside it. In %d months they ride farther, and others may rise up too", months) % months))
	elif Rebellions.lasts(Game.content, state, seat):
		column.add_child(TileWindow.told("swords", Lang.t("They raid your sites without troops in the regions beside theirs, and can grow to %d%%") % rules.lasting_most))
	else:
		var wait: int = maxi(rules.raids_from - Rebellions.age_of(state, seat), 1)
		column.add_child(TileWindow.told("swords", Lang.n("In %d month they start to raid the regions beside theirs, and others may rise up too", "In %d months they start to raid the regions beside theirs, and others may rise up too", wait) % wait))
	return column


func _ends(seat: PlayerState) -> VBoxContainer:
	var rules: RebellionsDef = Game.content.rebellions
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	if EliteRaids.runs(seat):
		column.add_child(TileWindow.told("swords", Lang.t("Beaten down to %d%% they give up: %d calm months follow. The elites live in their region again, their hired men leave") % [rules.give_up, rules.calm]))
		column.add_child(TileWindow.told("people", Lang.t("A band you beat loses all it carries: people not sold yet go home, and you get the goods")))
		column.add_child(TileWindow.told("crown", Lang.t("They want no land and cannot win, but they never stop by themselves")))
		return column
	if Usurpers.runs(seat):
		var kind: RebellionsDef.Kind = rules.kinds[ClassesDef.LEADERS]
		column.add_child(TileWindow.told("swords", Lang.t("Beaten down to %d%%, or without their leaders, they give up: %d calm months follow. Leaders who give up are your prisoners, the soldiers settle in the region") % [rules.give_up, rules.calm]))
		column.add_child(TileWindow.told("crown", Lang.t("If they hold your home for %d months, or your ruler dies while they do, the throne is theirs: the game is over, or you go on as the usurper") % kind.throne_months))
		return column
	if seat.rebellion.class_id == ClassesDef.SLAVES:
		column.add_child(TileWindow.told("swords", Lang.t("Beaten down to %d%% they give up and are slaves again: %d calm months follow. Survivors of a lost battle flee to the others") % [rules.give_up, rules.calm]))
		column.add_child(TileWindow.told("crown", Lang.t("If they control %d%% of the region for %d months, they are free and it is theirs (so far: %d)") % [rules.win_control, rules.win_months, seat.rebellion.holding]))
		return column
	if seat.rebellion.class_id == ClassesDef.SOLDIERS:
		column.add_child(TileWindow.told("swords", Lang.t("Beaten down to %d%% they give up: %d calm months follow. Soldiers settle in the region, mercenaries leave for good") % [rules.give_up, rules.calm]))
		column.add_child(TileWindow.told("crown", Lang.t("If they control %d%% of the region for %d months, it is theirs (so far: %d). They would make no peace and raid your regions beside it") % [rules.win_control, rules.win_months, seat.rebellion.holding]))
		return column
	column.add_child(TileWindow.told("swords", Lang.t("Beaten down to %d%% they give up: %d calm months follow. Survivors of a lost battle flee to the others, or go home when nobody is left") % [rules.give_up, rules.calm]))
	column.add_child(TileWindow.told("crown", Lang.t("If they control %d%% of the region for %d months, it is theirs (so far: %d)") % [rules.win_control, rules.win_months, seat.rebellion.holding]))
	return column


func _wants(state: GameState, seat: PlayerState) -> VBoxContainer:
	var rules: RebellionsDef = Game.content.rebellions
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	if seat.rebellion.class_id == ClassesDef.SOLDIERS:
		column.add_child(TileWindow.told("soldier", Lang.t("They do not negotiate: destroy them, or make them give up")))
		column.add_child(TileWindow.told("flag", Lang.t("On the way to their camp they plunder your sites without troops")))
		return column
	if Usurpers.runs(seat) and not Usurpers.bare(state, seat):
		column.add_child(TileWindow.told("flag", Lang.t("%s, with all its people and your sites there") % RegionInfo.name_of(seat.rebellion.place.x, seat.rebellion.place.y)))
		column.add_child(TileWindow.told("happy", Lang.t("Then they rule it as free lords and keep peace with you for %d months. They may take land nobody holds beside it") % rules.kinds[ClassesDef.LEADERS].peace))
		column.add_child(TileWindow.told("loyal", Lang.t("No calm months follow, and all rebellion among your people grows %d%% faster for %d months") % [rules.bold, rules.bold_months]))
		return column
	var line: HBoxContainer = HBoxContainer.new()
	line.add_theme_constant_override("separation", 6)
	var price: Dictionary[String, int] = Rebellions.price_of(Game.content, state, seat)
	for good: String in price:
		line.add_child(ResourceIcon.make(good, 20.0))
		var had: int = state.current().resources[good] if state.current().resources.has(good) else 0
		line.add_child(Parchment.label("%d" % price[good], Parchment.INK if had >= price[good] else PopulationPage.BAD))
	line.add_child(Parchment.label(Lang.t("the stronger they are, the more"), Parchment.FADED_INK, 14))
	column.add_child(line)
	if Usurpers.runs(seat):
		column.add_child(TileWindow.told("leader", Lang.t("Gold, for you have no other region they could rule. Then they serve you again with their armies. But no calm months follow, and all rebellion among your people grows %d%% faster for %d months") % [rules.bold, rules.bold_months]))
		return column
	if seat.rebellion.class_id == ClassesDef.SLAVES:
		column.add_child(TileWindow.told("people", Lang.t("Freedom: they and all slaves in your regions become commoners. About %d%% of them move away. Slaves still in your armies stay") % rules.kinds[ClassesDef.SLAVES].leaves))
		column.add_child(TileWindow.told("loyal", Lang.t("They give back what they took. But no calm months follow, and all rebellion among your people grows %d%% faster for %d months") % [rules.bold, rules.bold_months]))
		return column
	if EliteRaids.runs(seat):
		column.add_child(TileWindow.told("loyal", Lang.t("Then they go home and free the people not sold yet, but keep the goods. No calm months follow, and all rebellion among your people grows %d%% faster for %d months") % [rules.bold, rules.bold_months]))
		return column
	match Rebellions.wish_of(Game.content, state, seat.rebellion.place):
		Rebellions.ROOM:
			column.add_child(TileWindow.told("house", Lang.t("A promise: a settlement there grows, or a hamlet is founded, within %d months") % rules.promise_months))
		Rebellions.BUILDING:
			column.add_child(TileWindow.told("hammer", Lang.t("A promise: a building or settlement there is enlarged within %d months") % rules.promise_months))
	column.add_child(TileWindow.told("loyal", Lang.t("Then they go home and give back what they took. But no calm months follow, and all rebellion among your people grows %d%% faster for %d months") % [rules.bold, rules.bold_months]))
	return column
