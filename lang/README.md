# Languages

The game is written in English, and English text is the key to every translation. A translation is one file
here, `<locale>.json` (for example `de.json`), and mods can bring their own in their `lang/` folder:

```json
{
	"language": "Deutsch",
	"texts": {"End turn": "Zug beenden", "%d %s": "%d %s"},
	"plurals": {"%d round": ["%d Runde", "%d Runden"]}
}
```

- Text that a file does not have, or has as "", stays English.
- `%d`, `%s` and the like are filled in by the game: keep them, in the order the English text has them.
- Names, descriptions and texts in `data/*.json` are translated by their English text, like any other.

Make or update a file with every text the game has (translations already there are kept):

    "$GODOT" --headless --path . -s res://tools/text_report.gd -- --write=lang/de.json

`--lang=de` on the game's command line (or the language setting) shows the game in that language.
`--lang=pseudo` marks every translated text on screen, so text that does not go through translation yet stands
out. In code, every text the player sees goes through `Lang.t("...")`, or `Lang.n("%d round", "%d rounds", n)`
for counts.
