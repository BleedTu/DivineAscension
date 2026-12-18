class_name GoalsPanel
extends PanelContainer
## The ways to win, seen by the player whose turn it is: conquest, every global way to win and the faction's
## own (data/victory.json), each with what is met already and how many months are counted. Rivals counting
## months toward a win are listed too. Toggled from the top bar or with G.

var _text: RichTextLabel


func _ready() -> void:
	visible = false
	var column: VBoxContainer = VBoxContainer.new()
	add_child(column)
	var title: Label = Label.new()
	title.text = Lang.t("Ways to win")
	column.add_child(title)
	_text = RichTextLabel.new()
	_text.bbcode_enabled = true
	_text.custom_minimum_size = Vector2(460, 260)
	_text.fit_content = false
	column.add_child(_text)


func toggle() -> void:
	visible = not visible
	refresh()


## Rebuilds the text from the running game.
func refresh() -> void:
	if not visible or Game.core == null:
		return
	var state: GameState = Game.core.state
	var player: PlayerState = state.current()
	var lines: PackedStringArray = PackedStringArray()
	var rivals: int = state.players_alive().size() - 1
	lines.append(Lang.n("[b]Conquest[/b]: be the last god standing. %d rival left.",
			"[b]Conquest[/b]: be the last god standing. %d rivals left.", rivals) % rivals)
	for victory: VictoryDef in Game.content.victories_for(player.faction_id):
		lines.append("")
		var whose: String = "" if victory.faction.is_empty() else Lang.t(" (your faction's own)")
		lines.append("[b]%s[/b]%s: %s" % [victory.name, whose, describe(victory)])
		for requirement: RequirementDef in victory.requires:
			var met: bool = VictoryRules.meets(Game.content, state, player.id, requirement)
			lines.append("   [color=%s]%s %s[/color]" % ["#8fdc7a" if met else "#c8c8c8", "[x]" if met else "[ ]",
				requirement.describe(Game.content)])
		var held: int = player.goal_months.get(victory.id, 0)
		if held > 0:
			lines.append(Lang.t("   Held for %d of %d months.") % [held, victory.months])
		for other: PlayerState in state.players:
			var other_held: int = other.goal_months.get(victory.id, 0)
			if other.id != player.id and not other.eliminated and other_held > 0:
				lines.append(Lang.t("   [color=#ff9a7a]%s has held it for %d of %d months![/color]") % [other.name, other_held, victory.months])
	_text.text = "\n".join(lines)


## The way to win in a sentence: its own description, or one built from its requirements.
static func describe(victory: VictoryDef) -> String:
	if not victory.description.is_empty():
		return victory.description
	var parts: PackedStringArray = PackedStringArray()
	for requirement: RequirementDef in victory.requires:
		parts.append(requirement.describe(Game.content))
	var text: String = ", ".join(parts)
	text = text.left(1).to_upper() + text.substr(1)
	return Lang.t("%s, for %d months in a row.") % [text, victory.months] if victory.months > 0 else text + "."
