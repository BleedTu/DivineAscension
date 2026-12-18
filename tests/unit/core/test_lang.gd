extends GutTest
## Languages ([Lang]): text from tests/lang/de.json and a mod's lang/ folder, falling back to English, and the
## content's names shown in the language chosen. Every test ends back in English.

const DIR: String = "res://tests/lang"


func after_each() -> void:
	Lang.use(Lang.ENGLISH)


func test_english_needs_no_file() -> void:
	assert_eq(Lang.use(Lang.ENGLISH), PackedStringArray())
	assert_eq(Lang.t("End turn"), "End turn")
	assert_eq(Lang.n("%d round", "%d rounds", 2) % 2, "2 rounds")


func test_a_language_file_translates_and_falls_back_to_english() -> void:
	assert_eq(Lang.use("de", [], DIR), PackedStringArray())
	assert_eq(Lang.t("End turn"), "Zug beenden")
	assert_eq(Lang.t("Something new"), "Something new", "missing text stays English")
	assert_eq(Lang.t("Not translated yet"), "Not translated yet", "an empty translation counts as missing")
	assert_eq([Lang.n("%d round", "%d rounds", 1) % 1, Lang.n("%d round", "%d rounds", 3) % 3], ["1 Runde", "3 Runden"])
	Lang.use(Lang.ENGLISH)
	assert_eq(Lang.t("End turn"), "End turn", "and back")


func test_text_made_by_core_and_content_is_translated() -> void:
	Lang.use("de", [], DIR)
	var core: GameCore = TestFixtures.new_core(4)
	var other: int = core.state.players[1].id
	assert_eq(core.submit(EndTurnCommand.create(other)).reason, "Du bist nicht am Zug.")
	assert_eq(Economy.describe({"gold": 5} as Dictionary[String, int]), "5 Gold")
	assert_eq(ContentDB.load_from_dir().get_unit("militia").name, "Miliz (Platzhalter)", "names, when content loads")


func test_mods_bring_and_change_translations() -> void:
	var mods: Array[ModList.Mod] = ModList.find("res://tests/mods")
	assert_eq(Lang.use("de", mods, DIR), PackedStringArray())
	assert_eq(Lang.t("Militia (placeholder)"), "Bauernwehr", "a mod's text replaces the game's")
	assert_eq(Lang.t("End turn"), "Zug beenden", "the game's own stays")
	assert_eq(ContentDB.load_from_dir(ContentDB.DEFAULT_DIR, mods).get_unit("mod_pikeman").name, "Pikeman",
			"the later mod replaced the pikeman with a name the translation does not know")
	assert_eq(Lang.languages(mods, DIR), {"en": "English", "de": "Deutsch"} as Dictionary[String, String])


func test_unknown_language_and_the_marking_language() -> void:
	assert_string_contains("\n".join(Lang.use("xx", [], DIR)), "no text for the language 'xx'")
	assert_eq(Lang.t("End turn"), "End turn", "stays English")
	Lang.use(Lang.PSEUDO)
	assert_ne(Lang.t("End turn"), "End turn", "marked")
	assert_true(Lang.t("End turn").begins_with("["))
	assert_true((Lang.n("%d round", "%d rounds", 2) % 2).begins_with("["), "counted text too")
