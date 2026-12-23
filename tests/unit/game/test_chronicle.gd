extends GutTest
## The chronicle ([Chronicle]) shows its dates in colour, not the codes for it.


func before_each() -> void:
	Game.start_new_game(Game.default_setup(7, "", 64))


func test_dates_are_coloured_and_codes_never_shown() -> void:
	var chronicle: Chronicle = Chronicle.new()
	add_child_autofree(chronicle)
	chronicle.add("A [b]line[/b]")
	var state: GameState = Game.core.state
	assert_string_contains(chronicle._text.get_parsed_text(), Game.content.month_for_turn(state.turn).name)
	assert_false(chronicle._text.get_parsed_text().contains("color"))
	assert_string_contains(chronicle._text.get_parsed_text(), "A [b]line[/b]")
