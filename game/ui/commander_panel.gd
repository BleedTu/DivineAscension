class_name CommanderPanel
extends PanelContainer
## The top-right panel for the selected army: its commander's name and what it can do: open the ritual menu
## (Q), see and swap its troops (T) and see the commander's stats (I). For leaderless troops only the troops.

signal rituals_requested(army_id: int)
signal troops_requested(army_id: int)
signal stats_requested(army_id: int)

var army_id: int = -1
var _title: Label
var _rituals: Button
var _troops: Button
var _stats: Button


func _ready() -> void:
	var column: VBoxContainer = VBoxContainer.new()
	column.custom_minimum_size = Vector2(220, 0)
	add_child(column)
	_title = Label.new()
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_color_override("font_color", Color(0.93, 0.86, 0.68))
	column.add_child(_title)
	column.add_child(HSeparator.new())
	_rituals = _button("Rituals (Q)", func() -> void: rituals_requested.emit(army_id))
	column.add_child(_rituals)
	_troops = _button("Transfer units (T)", func() -> void: troops_requested.emit(army_id))
	column.add_child(_troops)
	_stats = _button("Stats (I)", func() -> void: stats_requested.emit(army_id))
	column.add_child(_stats)
	visible = false


## Shows the panel for [param army] of the player in turn, or hides it.
func show_for(army: int) -> void:
	army_id = army
	var state: GameState = Game.core.state if Game.core != null else null
	var shown: ArmyState = state.get_army(army) if state != null else null
	if shown == null or shown.owner != state.current().id or state.is_over():
		visible = false
		return
	visible = true
	var leader: UnitState = shown.commander()
	var def: UnitDef = Game.content.get_unit(leader.def_id) if leader != null else null
	var led: bool = not shown.leaderless()
	_title.text = def.name if led and def != null else "Leaderless troops (%d)" % shown.units.size()
	_rituals.visible = led
	_stats.visible = led
	_rituals.disabled = not led or not has_rituals(state, shown)
	_rituals.tooltip_text = "" if not _rituals.disabled else "This commander knows no rituals."


## Whether the shown army's commander has rituals to open (for the Q key).
func has_rituals_now() -> bool:
	return visible and not _rituals.disabled and _rituals.visible


## Whether the shown army has a commander (for the I key).
func has_leader_now() -> bool:
	return visible and _stats.visible


## Whether the commander of [param army] knows any ritual it may cast.
static func has_rituals(state: GameState, army: ArmyState) -> bool:
	var leader: UnitState = army.commander()
	var def: UnitDef = Game.content.get_unit(leader.def_id) if leader != null else null
	if def == null or army.leaderless():
		return false
	var player: PlayerState = state.players[army.owner]
	for ritual: RitualDef in Game.content.rituals_for(player.faction_id):
		if ritual.known_by(player) and (def.caster or ritual.any_commander):
			return true
	return false


func _button(text: String, action: Callable) -> Button:
	var made: Button = Button.new()
	made.text = text
	made.alignment = HORIZONTAL_ALIGNMENT_LEFT
	made.focus_mode = Control.FOCUS_NONE
	made.pressed.connect(action)
	return made
