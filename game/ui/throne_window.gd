class_name ThroneWindow
extends ModalPanel
## What the player must decide after a rebellion of their leaders ([Usurpers]): when a usurper took the throne, whether they go on as them
## or end the game ([EndReignCommand]); and for each leader who gave up, execution or mercy ([JudgeCommand]). Closed, the prisoners wait:
## the leaders' part of the [PopulationPage] opens it again.

const WIDE: float = 560.0

## The usurper (a unit's kind) and the ruler they overthrew, until the player has decided; "" for none.
var usurper: String = ""
var overthrown: String = ""


## Opens it when there is something to decide.
func open() -> void:
	refresh()


func refresh() -> void:
	clear_body()
	var state: GameState = Game.core.state
	var player: PlayerState = state.current()
	visible = not state.is_over() and (not usurper.is_empty() or not player.prisoners.is_empty())
	if not visible:
		return
	if not usurper.is_empty():
		_show_usurper(player)
	else:
		_show_prisoner(player, player.prisoners[0])
	move_to_front()


static func called(def_id: String) -> String:
	var def: UnitDef = Game.content.get_unit(def_id)
	return def.name.trim_suffix(" (placeholder)") if def != null else def_id


func _show_usurper(player: PlayerState) -> void:
	set_title(Lang.t("The throne has fallen"))
	var column: VBoxContainer = _about(usurper)
	column.add_child(_told(Lang.t("%s holds your home and your people bow to the new ruler.") % called(usurper) if overthrown.is_empty()
		else Lang.t("%s holds your home. %s is dead, and your people bow to the new ruler.") % [called(usurper), called(overthrown)]))
	column.add_child(TileWindow.told("crown", Lang.t("Go on as the usurper: you keep all that is left of the faction, and the armies of the rebels are yours. The rituals of the old hero are lost")))
	column.add_child(TileWindow.told("flag", Lang.t("Or your story ends here")))
	body.add_child(Parchment.box(column))
	var buttons: HBoxContainer = _buttons()
	buttons.add_child(ModalPanel.button(Lang.t("Go on as %s") % called(usurper), _go_on))
	buttons.add_child(ModalPanel.button(Lang.t("End the game"), func() -> void:
		usurper = ""
		visible = false
		Game.submit(EndReignCommand.create(player.id))))


func _go_on() -> void:
	usurper = ""
	refresh()


## Closing it without a decision means going on.
func close() -> void:
	usurper = ""
	super()


func _show_prisoner(player: PlayerState, prisoner: UnitState) -> void:
	var kind: RebellionsDef.Kind = Game.content.rebellions.kinds[ClassesDef.LEADERS]
	set_title(Lang.t("A rebel leader is your prisoner"))
	var column: VBoxContainer = _about(prisoner.def_id, Lang.t("Level %d") % Experience.level_of(Game.content, prisoner))
	column.add_child(TileWindow.told("swords", Lang.t("Execute: they are gone for good, and all your other leaders lose %d loyalty") % kind.fear))
	column.add_child(TileWindow.told("loyal", Lang.t("Show mercy: they serve you again. It may change their heart, and they are loyal to the end, or they only wait for the next chance to betray you")))
	if player.prisoners.size() > 1:
		column.add_child(TileWindow.told("leader", Lang.n("%d more prisoner waits", "%d more prisoners wait", player.prisoners.size() - 1) % (player.prisoners.size() - 1)))
	body.add_child(Parchment.box(column))
	var buttons: HBoxContainer = _buttons()
	buttons.add_child(_verdict(Lang.t("Execute"), JudgeCommand.create(player.id, prisoner.id, false)))
	buttons.add_child(_verdict(Lang.t("Show mercy"), JudgeCommand.create(player.id, prisoner.id, true)))
	buttons.add_child(ModalPanel.button(Lang.t("Decide later (Esc)"), close))


func _verdict(text: String, command: JudgeCommand) -> Button:
	var made: Button = ModalPanel.button(text, func() -> void:
		if Game.submit(command):
			refresh())
	var allowed: CommandResult = command.validate(Game.content, Game.core.state)
	made.disabled = not allowed.ok
	made.tooltip_text = allowed.reason
	return made


## A column headed by the portrait and name of a unit of kind [param def_id].
func _about(def_id: String, more: String = "") -> VBoxContainer:
	var column: VBoxContainer = VBoxContainer.new()
	column.custom_minimum_size = Vector2(WIDE, 0)
	column.add_theme_constant_override("separation", 8)
	var line: HBoxContainer = HBoxContainer.new()
	line.add_theme_constant_override("separation", 12)
	line.add_child(Parchment.portrait(def_id))
	var words: VBoxContainer = VBoxContainer.new()
	words.add_child(Parchment.label(called(def_id)))
	if not more.is_empty():
		words.add_child(Parchment.label(more, Parchment.FADED_INK))
	line.add_child(words)
	column.add_child(line)
	return column


func _told(text: String) -> Label:
	var label: Label = Parchment.label(text)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


func _buttons() -> HBoxContainer:
	var buttons: HBoxContainer = HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 12)
	body.add_child(buttons)
	return buttons
