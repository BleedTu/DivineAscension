class_name Chronicle
extends PanelContainer
## A log of what happened to you: random events, items found, sites won and lost, secrets, rifts and the
## months counted toward a win.
## Toggled from the top bar or with L; keeps the newest [constant KEEP] entries.

const KEEP: int = 40

var _text: RichTextLabel
var _entries: PackedStringArray = PackedStringArray()


func _ready() -> void:
	visible = false
	var column: VBoxContainer = VBoxContainer.new()
	add_child(column)
	var title: Label = Label.new()
	title.text = Lang.t("Chronicle")
	column.add_child(title)
	_text = RichTextLabel.new()
	_text.bbcode_enabled = true
	_text.custom_minimum_size = Vector2(440, 300)
	_text.scroll_following = true
	_text.fit_content = false
	column.add_child(_text)


func clear() -> void:
	_entries.clear()
	_text.text = ""


## Adds a line, dated with the current month.
func add(line: String) -> void:
	var state: GameState = Game.core.state
	var date: String = Lang.t("%s, Year %d") % [Game.content.month_for_turn(state.turn).name, Game.content.year_for_turn(state.turn)]
	_entries.append("[color=#c8b98a]%s[/color]  %s" % [date.replace("[", "[lb]"), line.replace("[", "[lb]")])
	while _entries.size() > KEEP:
		_entries.remove_at(0)
	_text.text = "\n".join(_entries)


func toggle() -> void:
	visible = not visible
