# Divine Ascension: roadmap

Last updated 2026-12-26. This is the plan from here to the full game. The creative lead owns the lore, the factions, the beings and the art, and is designing the building, control, crafting, alchemy and magic systems. The engine side builds the systems. Each step below is one or a few branches, each playable and tested on its own.

**Status marks:** ✅ done · 🔶 started (what is left is said) · no mark: not started.

## To try next

✅ *Everything up to pull request 131 was tried and merged by the creative lead: the Game Director, the battles beneath the sea, the Legion's units and raids, the sea creatures, the Naga, the Deep Ones, madness, the new sea floor, the Naga people and how they live.*

1. **The Legion's spires.** *Try:* a new game; F12, give your commander the trait Amphibian and strong soldiers, and teleport into the corals 3 or 4 tiles from a Coral Spire. Fight there and stay, then try again and run after the first battle.
   - Is it a good fright when the shell sounds and the swarm comes? Do you have a fair chance to run?
   - 100 to 230 Carapace in a spire: too many, too few? Do you ever want to attack one?
   - Do the patrols look alive on the map?
2. **The Legion grows.** *Try:* a new game with the fog off and let some years pass; look into a nest (eggs, food) and at the Coral Farms around it. Then take the farms of a nest and watch it starve.
   - Do they spread at a good pace? In test games 3 nests became 8 in about 6 years on a normal map.
   - Is starving a nest a good way to fight them?
   - Are raids on the coast rarer now, and does it feel right when they come?
3. **Drowned cities in the Abyss, and bigger maps.** New games are 256 x 256 now (New game still offers 64, 128 and 512).
   - The pressure of the Abyss wears down armies not born to it, 8% a month. Is the way to a Sunken City now a good challenge, or too much?
   - A month's end takes about half a second on 256 x 256, and the rivals' turns a little more. Does that bother you?

## What the game is to become

- **A living sandbox you learn by playing.** Items, rituals, events and secrets change the rules of the game. Descriptions tell only part of the story. Players find things out by searching, combining and reading the lore.
- **Lore places things by rules, not on fixed squares.** "The golden branch grows where an old tree stands beside a portal", not "at 30,20". Hints stay true in every game, while every game still has to be searched anew.
- **Factions with their own rulebooks:** 20 to 23 in all, each with its own playstyle, rules, units, hero, rituals, ways to win and endings. Ways to win are hard to reach, and some are hidden until found.
- **Single player against AI factions, NPC factions and gods with their own agendas.** Multiplayer may come later; commands and deterministic battles already allow it.
- **Released on Steam:** Windows first, macOS and Linux too. Moddable. English first, translations later. Sound and music by the creative lead.
- **Many worlds:** the Mortal Realm with the Underworld, the Cloud Realm and the Underwater world joined to it; Hell; the Heavenly Realm; the Primal World; the Aztec world; Mount Olympus; the Realm of the Dead; the Dreamrealm; the Void.

## Rules for every system

1. **Data first.** New content (a trait, an item, an event, a law, a recipe) is a JSON entry, not code. Code adds only new *kinds* of effect.
2. **Everything the player can do, the AI and NPCs can do too.** A system is done when the AI uses it. Otherwise the world feels dead and players exploit it.
3. **Rewarding, not tedious.** Every system gives the player a choice that matters. Bookkeeping is automated or summarised ("12 spearmen wounded"), never clicked through unit by unit.
4. **Many ways to play.** Each system must stand as a strategy of its own (a trader, a builder, an alchemist, a conqueror), not as a chore every faction must do.
5. **Fast and deterministic.** Benchmarks and AI games guard each step. Battles and games stay the same for the same seed.
6. ✅ **Saves survive updates.** Every save carries a version, and old saves are upgraded when loaded. Content ids never change once released.
7. ✅ **Moddable.** The game's own content loads the same way a mod does, so anything the game can do, a mod can do.
8. ✅ **Every word on screen can be translated.** Text goes through translation keys, with English as the first language.

## ✅ Done

- **Phases 0–4:** saving, loading and replays; the core loop; many worlds; two rival factions with AI; items, random events, Chaos.
- **Phase 5 so far:**
  - **Winning:** conquest, and the Heavenly Throne found through secrets.
  - **Recruits:** levies and mercenaries.
  - **Battles:** battles at the end of the month; weapons, damage types and lasting effects; battle spells; commanders, leadership, command rank and morale per army.
  - **Before a battle:** battle line and attack preview; fixed fields with zones; placing units by hand; battle orders (Auto, Advance, Hit and run, Hold) and focus.
- **Foundations:** saves with versions and upgrade steps (4c); mods (data, pictures, translations) and every text through translation (4e); traits for units, items and armies (1); wounds and their treatment (2).

## Milestones

The roadmap grows the game in playable stages, each tested by players before the next:

1. **Slice:** the Mortal set of worlds (Mortal Realm, Underworld, Cloud Realm, Underwater), 4 factions, traits, wounds, the item world, population and markets. Fully playable and fun from start to end, with sound.
2. **Early access on Steam:** about 8 factions and 2 more realms, mods, difficulty levels and a gentle first game.
3. **Full release:** all factions and worlds, diplomacy and the Empire, the great storylines, translations.

The exact contents of each milestone are the creative lead's call; the steps below say what each needs.

## Now: the Underwater World

Five parts, each one or a few branches. The sprites named here are ready: the creative lead drew them. Their stats, weapons and spells are designed when their step starts.

### ✅ Part 1. The world itself

The sea floor beneath the Mortal Realm's sea, tile under tile, with five biomes and their sites; diving, air, pressure, light and currents; regions shared with the sea above. With it came six world types to choose from in a new game, and the map art in the lit style (corals, kelp, Naga halls, drowned cities, vents).

### Part 2. Life in it

**✅ 2a. Battles underwater and the Carapace Legion**

- ✅ Battles underwater: ordinary bows and slings do 10% of their damage, harpoons and spells work, Marine units move over obstacles. The trait Aquatic Adapted gives full damage and a 7% chance of 25% more, at most 6. The battlefield shows the water of its biome.
- ✅ Reasons to go into the Abyss: sunken treasures with four items of their own, ancient wrecks, treasure maps, whale falls and one great beast. *Waits for the library:* learning Mass Teleportation from its scroll.
- ✅ Sunken Cities, one in every drowned city, can be captured and work like towns; their battle map is open, without walls.
- ✅ The Legion nests in the Coral Gardens, climbs out of the sea and raids the coasts for food and people. Its raids start small in year 2 and grow with the food they steal.
- ✅ **9 units,** with their pictures, animations and abilities: Scavenger, Centurion, Skitterer, Impaler, Spitter, Broodmother, Bulwark, Juggernaut, Herald. Skitterers also come as weak ordinary fighters, whose shells sometimes throw back a little of the damage.
- *WIP, with Events 2.0 (step 14):* the Legion as a small catastrophe. It happens when the Legion is left alone for too long and no other NPC faction happens to hinder it or destroys it quickly enough.

**✅ 2b. Sea creatures**

- ✅ Sirens, giant sea serpents and giant lightning eels.
- ✅ The six proposed ones, with placeholder drawings (Hollow Whale, Glass Swarm, Mimic Octopus, Hippocampus Herd, Hermit Titan, Thunder Shrimp).
- Sprites so far: a Siren and a Sea Serpent. The eel has a placeholder.

**✅ 2c. The Naga, the Drowned Dynasty**

- ✅ They live in the Jewel Terraces, gather in the Kelp Pastures, attack every army with a Deep One in it, and never forget an attack.
- ✅ **10 units:** Naga Gatherer, Guard, Bladedancer, Tidehunter (bow), Venomseer (venom), Constrictor, Shellbreaker; and three commanders: Naga Queen, Spearmaster, Elder.
- ✅ They raid the ancient Deep Ones in the Drowned Ruins now and then.
- *WIP, with the religion system:* a follower of Neptune can be offered a marriage with the Naga Queen.

**✅ 2d. The ancient Deep Ones**

- ✅ They hold the Drowned Ruins, are hostile to everything and hunt what wanders in. The Naga raid them now and then.
- ✅ **10 units:** Ravager, Spearfisher, Reefguard, Lurker, Tidecaller, Devourer, Abyssal Behemoth, Deep One Queen, Ancient Sentinel, Ancient Dreamseer. The cultists and the Undead Servant come with the cult (part 5).
- ✅ Some join the Dream-Touched Herald when he speaks with the Voice of the Sleeper.

**🔶 2e. A sea floor with room, and its peoples** (decided on 2026-12-26; each step is a branch)

- ✅ A wider shelf, regions of its own, three times as many animals, and nine more sites with their inhabitants. More water in two world types: Continent 42%, Great Ocean 60%.
- ✅ The Naga people: gatherers, guardians, elders, the Queen and her three princesses, with settlements; the Temple of Neptune, the lost Trident, the search for it and the gift; the last great city, bastions, outposts and their watches, with stinging anemones instead of walls. *Waits for sprites:* the princess, the anemones, the city, bastion and outpost. *Waits for religion:* the marriage.
- ✅ The Naga alive: warnings around the heart of their realm, an alarm that gathers them before they strike, caravans and starving places, refugees, settlers who rebuild, the Queen's journey every two years.
- ✅ The Legion at home: coral spires with hundreds of Carapace, patrols from spire to spire, pursuit and the alarm. *Waits for sprites:* the spire.
- ✅ The Legion's growth: Broodmothers, eggs and food, coral farms and hunts, new nests and spires, abandoned nests and lone squads; raids on the coasts only when a nest is hungry. *Waits for sprites:* the farm and the abandoned nest.
- ✅ The ancient Deep Ones: 300 to 400 around each Sunken City, circles around the few sane Dreamseers, packs of the lost, how they carry off Naga, eat of them and turn them, and the Herald's call.
- ✅ Ruling over other races: whoever takes the Naga's land decides whether they live as equals, subjects, workers only or slaves; they hate every stranger, serve as soldiers and rise up as Naga. What a marriage with their Queen brings is ready too: all Naga as kin, rare Elders, new princesses. The Naga live on their kelp farms and the caravans that go there, under a player too. Robbed, they send bigger ones, then hunters, and at last warriors onto your land, who dry out there. *Later:* laws. *Waits for religion:* the proposal, and the Deep Ones who come onto the land for it.
- Ruling over other races.

### ✅ Part 3. Madness

One system with the Void's corruption: places and battles wear down the minds of those without protection, in five levels. Who can command the corrupted makes use of it: their Lost become Deep Ones who serve on. *Waits:* the cult's spells and the other gods of the Void as sources, the Fanatic Believers, a god of Healing.

### Part 4. Docks, ships and wrecks

✅ Dock, Harbour and Port; ships that carry armies over the sea and can be stolen; battles at sea on their decks, over planks, with the water between them; lost ships sink and become wreck sites below. ✅ Computer players sail: they build a dock and ships and send their strongest army over the water where that is much shorter than the way on foot. *Waits:* something at sea worth sailing to (every world is one single land so far); fleets of NPCs that live at sea; sailing into the Void.

*WIP, asked for by the creative lead on 2026-12-27, for later:* polish how ships look on the battle map and how one sails to the next enemy in battles of several ships. Each kind of ship gets a set speed there, which can be changed when different ship types come.

### Part 5. The Children of the Sunken City

A playable cult that starts at the docks, turns the people who drink its water into Deep Ones, and works Void magic by the stars.

✅ *First part:* the faction at its dock, the Herald with the Perfect Cube, captives, the changed water, his levels 1 and 2, his return after death, the three cultists and the Undead Servant. ✅ *Second part:* eating the dead and the living, and taking people where Deep Ones control a region. ✅ *Third part:* the people changed in secret, with orders for them (hide, come, rise, wreck) and rulers who discover them. ✅ *Fourth part:* the veil of the Herald and his cultists, his secret control in regions of others, and the ritual that hides a dock. ✅ *Fifth part:* the stars that go round, Deep Ones who read them, the Offering with four blessings and four curses, and the Voice of the Sleeper, by which ancient Deep Ones change sides. ✅ *Sixth part:* the other Void spells: five for battle, and the rituals Gift of Gills and Sleeper's Dream. ✅ *Seventh part:* the Herald's level 3, by an item he finds in the Sunken Cities, with 1% for every month he searches inside one.

*Buildings of the cult, decided on 2026-12-27:* the four basics (Black Nets, Drowned Pens, Spawning Pool, Tide Altar), which are built ✅ (computer players do not build them yet); for the secret cult the Fishermen's Chapel and the Smugglers' Cove ✅; for the lords of the deep the Bone Reef and the Deep Gate ✅; for raiders the Flesh Loom and the Slave Hulk ✅; for dreamers the Dream Cradle ✅; and as bold ones the Living City in the Abyss (perhaps inside a leviathan that swims), the False Light ✅, and towns infiltrated by a hidden cultist ✅. *Also decided that day and built* ✅: the Pool as a gamble with the stars, random corruption with very rare commanders, cultists made of 50 captives, who rise by sacrifices of their own. The Living City is the Leviathan itself, with 3 x 3 tiles inside; its rules are in `design/SUNKEN_CITY.md`, and it is built ✅.

*WIP, creative lead, for later:* perhaps an item that turns aquatic creatures into a levitating form that flies, which would make the Leviathan worth even more.

- **Its hero, the Dream-Touched Herald,** and the **Perfect Cube:** an item he carries that cannot be put away or sold. He can raise the Cube's level, and each level changes him:
  - **Level 1:** hooded. So he starts the game. Amphibian, but the pressure of the deep harms him.
  - **Level 2:** by about 2,000 sacrifices; the Cube counts them and shows the count in its tooltip. From now on the pressure does not harm him, and a ritual protects his whole army from it for 3 months.
  - **Level 3:** by an item hidden in a Sunken City, found with a chance of 1%. He has to go into the depths for it.
  - **Level 4:** only by achieving divinity. *WIP:* waits for divinity and the gods (step 15).
  - When he dies the Cube disappears, and swims up again months later at a port or beside a commander in the depths, who becomes the new Herald. He starts at level 1 again but keeps his veteran level.
- **14 units, the Deep Ones and the cult:**
  - Cultists: Lesser Cultist, Tentacle Cultist, Cultist Abomination; and the Undead Servant.
  - Deep Ones: Ravager, Spearfisher (harpoon), Reefguard, Lurker, Tidecaller, Devourer, Abyssal Behemoth, Deep One Queen.
  - Ancient ones: Ancient Sentinel, Ancient Dreamseer (see 2d).

*WIP, creative lead:* items and pills that give Water Breathing for a time or for good (a Ring of Water Breathing); a Water Mage with Water Breathing and Diving; the cursed item in the Jewel Terraces; the Stone Saints, the Legion's enemies on land; Deep Ones as a race.

## Next segment: the open sea

Chosen by the creative lead on 2026-12-28. Built step by step, each when the creative lead says so. Before step 1 every world was one single land and its sea bare. A pirate faction is planned for later and needs a sea worth living on. The order is a proposal: each step gives the next ones something to stand on.

1. ✅ **Islands,** about 4 to 9, each with a region of its own. Some have a handful of pirates and a port, others are abandoned with old ruins and pirate hideouts, some may hold Deep Ones or other monsters, and one or two are great independent trading islands with a small militia. Those can be conquered, but the merchants then ban whoever did it from trade forever, unless they buy a way out. Nobody starts on one by default.
2. ✅ **The merchant guild:** its members travel all over the world, on land, along the coast and between ports, the Empire's too: to protect, to tax or to rob. Neutral to most, but not to bandits, pirates and monsters. A new building, the **market**, lets its owner recruit merchant caravans for a lot of gold. The Empire has no ports yet, so its towns see caravans only. Who took a trading island can trade again for a very large sum of gold and by giving the island back. *Left:* other fleets for NPCs.
3. ✅ **Independent pirates** in coves on islands. They rob the guild's caravans, at sea best of all, and sell the people they take as slaves. One can pay them to be left alone for two years, or hire them to raid an enemy who is not stronger than they are, the dearer the stronger it is; nobody controls them. The pirate faction may grow out of them later.
4. ✅ **Signs from below** (bubbling water above vents, birds above shoals, a glimmer above pearl beds, a green glow above a Sunken City), and **fishing and pearl grounds** for boats: docks, harbours and ports work those near them with the workers they have. Whoever holds the bottom lowers what the boats get, but never takes all of it.
5. **Lighthouses and sea forts** on capes and islands, and **finds at sea:** drifting wrecks, castaways who join, messages in bottles that lead to treasure.
6. **Attacks from below.** Large creatures show on the surface first, so that ships have a round to respond; small ones come without a warning. The large ones are sea serpents, the great beast and the Leviathan. Sirens lure crews.
7. **Weather** for the whole Mortal Realm, with storms at sea: rain, fog, storm, snow and drought by region, together with the seasons (step 9). **Natural catastrophes** come with it: a divine wind storm over sea and land, living lightning that breaks out of the ground and strikes the Underworld too, and a mistfall that closes in the sight; three more are proposed. Nothing warns of either, unless a trait, a ritual or the like foresees it.
8. **Whirlpools** that one sees forming a month ahead, where strong currents run below. They last 3 to 5 months, break ships, and take armies that can dive down at once, or up again.
9. **The ghost fleet** of the Ghost Pirate King. He sails a very strong ship with a name of its own, lives only inside storms and is not on the map without one. Ships he destroys can become ghost ships, which he sends around the world to hunt. Those make no new ships, but some of the dead join them as restless spirits and wraiths. He carries much gold and a few items, even legendary ones; once destroyed he stays gone.

*Waits for the creative lead:* pictures (placeholders until then) of pirates and of the merchant, pirate and ghost ships.

## Next: foundations (can start now)

These need no further design from the creative lead, and every later step is built on them. Order: 4c and 4e first (small, and cheaper the earlier they come), then 1 to 4 with 4b; the AI framework (4d) starts with traits and grows with every step after.

### 1. ✅ Traits and effects
**Done:** traits from data/traits.json on units (by nature), on items (for the wearer) and on armies or single units (for some months or for good, from a bestowal ritual); a starting set of 17; flying, swimming, ethereal, fearless, regeneration, unhealable, terrain striding; shown in battle, the replay and the stats window (icons); counted by the AI. **Left for the steps that bring them:** traits of sites, regions, factions (4) and worlds; from wounds (2), pills (7) and events (14); floating; adding a ritual or a slot.

One system for every lasting property, good or bad:
- **What carries traits:** units, armies, sites, regions, factions and worlds.
- **What a trait can do:**
  - change stats (attack, hit points, movement);
  - change rules: flying (crosses water and walls), ethereal (most weapons pass through), floating, mechanical, undead (no morale);
  - resist or suffer something (poison, fire, curses);
  - add a weapon, a spell, a ritual or a slot.
- **Where traits come from:** units, items, wounds, pills, rituals, faction rulebooks and events grant or remove them, for a time or for good.
- **Starting set:** about 15 classic traits, used in battle and on the map.
- **Done when:** a trait from data changes battles and movement, the replay and the stats window show it, and the AI counts it when it weighs armies.

### 2. ✅ Wounds and treatment
**Done:** 10 placeholder wounds from heavy blows (by damage type and weight), healing with rest or by rituals, a Rite of Restoration for lasting wounds, prosthesis items, wounds in battle reports and the army panel, dismissing crippled troops. **Left:** aging (with population); resting at home healing faster; showing a wound an item makes up for.

- **Who:** every unit can suffer lasting wounds. Mostly from heavy and critical hits, so a normal battle doesn't maim everyone.
- **Examples:** lost eye (worse aim), lost arm (no shield, or one weapon fewer), lost leg (slower), scars, sickness. Commanders and deities too.
- **Wounds are bad traits**, so they can be treated: rest for small ones; items, rituals and pills for the rest (regrow a limb, a new limb, a prosthesis).
- **Interface:** army summaries ("12 wounded, 3 missing an arm") and a way to dismiss crippled troops.
- **Later:** aging, once population exists.

### 3. The journal (what the player knows)
- **What it records:** items identified, effects found, combinations tried, lore pieces read, secrets, characters met, ways to win discovered (with their progress shown once found).
- **What knowledge changes:** what the interface shows. A new item shows "?" until it is used, studied or identified.
- This is the backbone of the "learn the world" feel.

### 4. Faction rulebooks
- **A faction's own rules are traits and settings in data:** no population (undead), population as food (insects), sacrifices, no diplomacy, its own resource, its own ways to win.
- **Test the system with a third faction.** One that plays very differently shows the system works before the other 20 arrive. **Chosen: the Senator**, a subject of the Empire, with its own rank, taxes and slaves; it brings the Empire (18), relations (17) and unit experience forward. Its design and build order are in [FACTIONS.md](FACTIONS.md).

### 4b. ✅ Measuring a month, and a random stream per battle
**Done:** `tools/month_benchmark.gd` and a stream per battle. **First numbers** (this machine): an ordinary 2-player game ends a month in about 22 ms (66 ms at worst), its AI turns take 61 ms. A crowded one (8 players, 368 armies, 3,355 units) takes 340–660 ms a month end, nearly all of it battles (about 100 ms each), and 3.5 s of AI turns: the first targets for "Performance and simulation".
- **A month benchmark** (`tools/month_benchmark.gd`, like the drawing benchmarks): fills the worlds with many factions, armies and NPCs and measures how long the end of a month takes. Today a month takes about 50 ms; this tool shows when a later step breaks the budget.
- **Each battle gets its own random-number stream**, seeded from the game seed, the month and the tile, instead of one shared stream. Results stay the same, now and later, however battles are run. This is what allows battles in parallel (see "Performance and simulation").

### 4c. ✅ Saves that survive updates
- **A version in every save** and upgrade steps from each older version to the next, tested with saved games from earlier versions.
- **Content ids are fixed** once released; renaming one needs an upgrade step.

### 4d. AI framework
- **Goal-based instead of one script:** the AI weighs its options and picks the best, for any faction.
- **Personalities per faction:** aggressive, careful, a trader, a builder, a mystic.
- **Every system offers its options and their worth to the AI** in one shared way, so each new system plugs in without rewriting the AI.
- **The same framework drives NPC factions and gods** later (step 15).
- **First uses:** battle orders and focus, items, and the third faction.

### 4e. ✅ Mods and translation keys
Workshop and a language menu come with the release (see "Release on Steam").
- **Mods:** the game's content becomes the first "mod". Other mods add or change factions, units, items, traits, events and worlds, in a load order, with a report of conflicts. Steam Workshop comes with the release step.
- **Translation keys:** every word on screen goes through a key, with English in one text file. Translations later are new text files.
- Both are cheap now and very costly once the game is big.

## Then: the item world

### 5. 🔶 Items reworked
- ✅ **Five tiers:** common, rare, special, legendary, unique, each with its colour. *Still to come:* rarity decides where an item can turn up.
- ✅ **Every unit can wear items**, as many as its race's body has places for; the army's baggage holds 24, and some items add room. The equipment window with the unit, the baggage and the ground.
- ✅ **Items lie on the ground** as chests until somebody takes them; bandits come for them. **Bound items** go with their bearer.
- **Items exist in the world:** also on sites, at a market, in a pocket dimension. Enemies and NPCs carry items, and they drop.
- **Items that change the rules:**
  - one-use items that turn a unit into a caster (the golden branch) or a commander;
  - items that turn a commander into a monster, or make a spirit pact;
  - items that grant traits, spells or rituals.
- **Unique items** are actors in the world: gods hold them, some are sealed away, and some trigger events.

### 5b. 🔶 Enemies with eyes of their own
- ✅ **Bands, rebels and NPC factions** see only as far as the players' armies, remember where raids paid, walk at different paces and run from what is much stronger. The Director, who knows everything, whispers to them roughly where to go.
- ✅ **The Game Director, step 1: the rhythm of raids.** It keeps the pressure on each human player in mind, lets trouble build up, gives breathers, limits how many bands come at once and matches the party to the target. Rewards: hardly any, on purpose.
- **The Game Director, later:** the same for rebels and the armies of NPC factions; small, limited weights on events and other chances (with step 14); the difficulty levels.
- **Later:** the AI rivals too, with their own exploring; and habits for the kinds to come, such as the Naga's gatherers in the Kelp Pastures and the Carapace Legion's raids for food.

### 6. Spell books, ritual scrolls and learning
- **Magic schools.** Casters are born with magic. A spell book is learned by a caster of its school, at a cost in time and resources, with a chance to succeed. Higher spells are harder.
- **Better odds:** a master who teaches, or items.
- **Learning a new school** is long and costly.
- **Ritual scrolls** are found or bartered. Global rituals can be learned by anyone; unique rituals stay with their hero.

### 7. Pills and consumables
One-use items that grant traits for a time or for good. They come from finds and markets, and later from alchemy (step 13).

## Now: the land

Designed in the creative lead's design chats on 2026-12-21: biomes, resources, regions, control, population and buildings. **Build order:** 8a resources, 8b biomes, 8c regions and control, 10 buildings, 11 population. Each needs the one before it. Numbers are first proposals; a line marked *open* waits for the creative lead.

**The idea that ties them together:** people are the real currency. The same villagers can work a mine, become spearmen or build a fort, but not all three. People work buildings, buildings make goods, control decides how much of the goods reaches you, goods feed people and raise soldiers, and soldiers and forts make control.

### 8a. 🔶 Resources
**The list (decided):** gold, food, wood, stone, iron and four gems (red, green, blue, white). Radiance, umbra and divinity are gone; a later faction can still have a resource of its own.

| Resource | Job |
| --- | --- |
| Gold | mercenaries, trade, bribes |
| Food | growth, feeding armies |
| Wood | quick buildings, siege weapons |
| Stone | forts, walls, high tiers |
| Iron | good soldiers |
| Red gems | war, fire, blood: weapon upgrades, war and demon rituals |
| Green gems | life, growth: healing, nature magic |
| Blue gems | the arcane: mages, spell books, the Violet Robes |
| White gems | holy, the rarest: angels, holy rituals, top items |

**Done:** the resources in `data/resources.json` with icons; lumber camps, quarries, a ruby vein, an emerald grove and a sapphire grotto on the map; food from farms, villages and hamlets; white gems from holy ground; first costs in recruits, mercenaries and rituals. **Left:** armies eating food (with regions and population, so it can be planned for); building costs (10).

### 8b. 🔶 Three new biomes for the Mortal Realm
**Decided:** they follow a cold to hot climate: Frostfjords always in the north, Ember Badlands in the south with more left to chance, the Old Weald in between, away from the Capitolum.

**Done:** the climate, the terrain with its costs and battle obstacles (recoloured placeholder art), and the sites with their income, guards and loot: Frozen Vault, Starfall Crater, Gold Wash, Fjord Fishing Village, Sapphire Grotto, Deep Ironworks, Outlaw Hold, Wyrm Bones, Ruby Vent, Elder Tree, Druid Circle, Hunters' Lodge. The dangers: cold and heat, ambushes in the weald, the Ruby Vent's eruptions, the Gold Wash running dry, fjords freezing in winter. **Left:** fire and corruption in the weald, over-harvesting, felling the Elder Tree, ash storms, raids from the Outlaw Hold and hiring its survivors, the Ironworks eating food, glaciers closed to cavalry and siege (no such units yet), heavy armour tiring in the heat, a ritual that freezes the fjords; Witch's Hut, Beast Den, Ancient Slag Forge and Salamander Nest; own monsters and art.

Each is rich in one thing and poor in another (0 to 5; plains for comparison):

| | Plains | Old Weald | Ember Badlands | Frostfjords |
| --- | --- | --- | --- | --- |
| Food | 5 | 3 | 0 | 2 |
| Wood | 1 | 5 | 0 | 2 |
| Stone | 1 | 1 | 3 | 4 |
| Iron | 0 | 0 | 5 | 1 |
| Gold | 2 | 1 | 2 | 3, runs dry |
| Gems | none | green 3 | red 4 | blue 3, white 1 to 2 |
| Population | high | medium | very low | low |
| Danger | low | ambushes, beasts | attrition, eruptions | cold, ancient guardians |

- **Old Weald** (ancient forest, blue-green, about `#2c5a34`):
  - *Terrain:* `weald` (move 3; dense trees break charges and block missiles) and `weald_clearing` (move 1; the only place for settlements).
  - *Sites:* Lumber Camp (wood +6; over-harvesting turns weald into plain forest), Elder Tree (green gems +2, guarded; felling it pays once and enrages nearby lairs), Hunters' Lodge (food +3; woodsmen and archers; feeds nearby armies), Druid Circle (faster healing), Witch's Hut (potions and curses for green gems), Beast Den (boars, bears, later worse).
  - *Rules:* armies in the weald are seen only from one tile away and ambush with the first round. Fire burns it to `ash_field`, fertile land that grows back over many months. The Imprisoned Darkness can turn it into Blackwood.
- **Ember Badlands** (volcanic red canyons, about `#8a3e22`):
  - *Terrain:* `badlands` (move 2), `canyon_wall` (impassable, makes passes), `ash_flat` (move 1; ash storms cut sight).
  - *Sites:* Deep Ironworks (iron +8; eats food and the nearest village's people), Ruby Vent (red gems +3; erupts every few months), Outlaw Hold (raids income within 3 tiles; survivors can be hired), Ancient Slag Forge (iron and red gems raise an item's tier), Wyrm Bones (a secret or treasure), Salamander Nest.
  - *Rules:* armies lose a few percent each month, unless beside their own site or used to heat. Hell breaks through here first. In battle, lava cracks and rocks; heavy armour tires.
- **Frostfjords** (cold northern coast, blue-white and black):
  - *Terrain:* `tundra` (move 1), `glacier` (move 3; no cavalry or siege; slippery), `snow_pine` (some wood), `fjord` (a sea inlet that can freeze over).
  - *Sites:* Gold Wash (gold +7, falling until it is dry), Granite Quarry (stone +6), Sapphire Grotto (blue gems +2; the Violet Robes want it), Fjord Fishing Village (food +4, the only good food there), Frozen Vault (white gems and loot behind a brutal guardian), Starfall Crater (white gems +1, holy; angels and demons both want it).
  - *Rules:* armies lose health each month away from settlements, unless used to the cold. A ritual or event freezes the fjords and opens ways across.

**New rules this needs:** monthly harm by terrain, sites that run dry or erupt, terrain that changes, hidden armies.

### ✅ Fog of war
**Done:** armies see 3 tiles and sites 2; unexplored land lies behind stars and nebulae, explored land out of sight in shadow, with sites as last seen. The AI plays without fog. **Later:** better sight for some units, from high ground or in the air; less in ash storms and at night; allies sharing what they see; the nebulae in the player's colour, once players can choose one.

**Later: what the building percentages tell of unexplored land** (small, not urgent). While choosing a place they count only explored tiles, so they do not give away what lies beyond. Three things are left:
- At the edge of explored land they are too low, and nothing says so: about 4 in 10 building tiles at the start of a game, by 10 to 20%. *Proposed:* show them as "90%+", with a tooltip that part of the land around is unexplored.
- The percentage of a site that stands already is the true one, also for a rival's site at the edge of explored land. It should count only what the player knows.
- A site a rival builds on land that is explored but out of sight lowers the percentages beside it by 10%, and its tile is no longer offered. It should stay as the player last saw it.

### 8c. 🔶 Regions and control
**Built as a trial** (new games can turn it off): regions of about 200 land tiles in the Mortal Realm only, control of every tile (everyone gets their share of the goods made there, whoever holds the site), summed up by region; outlines, names, a control bar, map views with control heat maps, and an AI that uses it. The creative lead tries it out and decides whether it stays. **Left if it stays:** what the bands allow to be built and recruited, goods lost to bandits, an AI that stations armies for control, unrest and loyal people (with 11), orders.

**Later: regions for the oceans.** The oceans will become part of the playable area. The deep water is divided into regions of its own already (land regions end at the shallows), but nobody can control them. They will need regions and control rules of their own, and since they also get an underwater world (step with the Underwater world below), how the surface and the deep share a region has to be designed first (*open*, creative lead) and then tuned.

The game stays on tiles. **A region is a named group of neighbouring tiles**, like a county: about 200 tiles, irregular (*open: how big*).
- **Made with the map:** each grows from a centre (a town, a village, an empty spot in the wilds) outward; mountains and water are costly to cross, so borders follow the land. Every tile has one region, and borders never move. Small and rich around the Capitolum, huge and empty in the north.
- **A tile holds** terrain, armies, sites and buildings. **A region holds** its name and main biome, population and happiness, control per faction, one order, and how many buildings it can support.
- **Control, 0 to 100 for each faction on every tile:** the region's main tile, the seat, forts, garrisons, armies and loyal people raise it; distance, unrest and rivals lower it. Sites and buildings that only produce count on their own tile alone, so building more of them does not bring control. A region's control sums up its tiles. Nobody owns a region outright, so a border can stay disputed for years.

| Control | What it means |
| --- | --- |
| 0 to 19 Wild | only outposts can be built |
| 20 to 49 Contested | basic buildings |
| 50 to 79 Held | recruiting and forts |
| 80 and more Core | unique buildings and laws |

- **What you get = a building's yield × its workers × your control of its tile.** What does not reach you goes to whoever else controls the tile, and later what nobody controls to whoever really runs the region: bandits, smugglers, a rival, a later rebel army. Neglected regions arm your enemies with your own iron.
- **Against snowballing:** distance lowers control, conquered people start disloyal, rich regions draw raids and decrees, and a smaller realm has shorter ways.
- **Shown:** thin borders and names, a region summary on a tile, a map mode coloured by control. Unexplored regions stay unnamed.

### 8. Bigger worlds and climate
- **Map generation 2.0:** built like a climate map. Snow in the north, deserts and savanna in the south; mountain ranges as long chains; redwood and magic forests; civilized lands; northern barbarian lands; every biome at least once, grass and forest as the default. ✅ Map sizes up to 512 x 512 are done, and world types to choose from in a new game (Continent, Great Ocean, Inland Sea, Broken Coast, Two Lands, Highlands).
- **Speed:** AI turn time and drawing speed are measured at each size.

### 9. Seasons and winter
The weather of the open sea (see "Next segment") belongs with it. Seasons change the land: in winter snow everywhere except dry lands, affecting movement, supply and some units.

### 10. 🔶 Buildings
**Done, a first version** (games with regions only): a commander has a farm, lumber camp, quarry or mine built on its own ground for its price, 30 of the region's people and three months; sites can be closed and opened; fewer sites at the start; the AI builds; a window, a map view and the status bar show it; windows about a tile, a region (with its people over time) and the economy; upkeep in wood and iron. The rest of this step is open.
- **Two layers:** the seat (citadel, villa, lair, tree) has slots and tiers for recruits, magic, crafting and defence; map buildings stand on tiles, produce or defend; only forts and towers spread control.
- **Buildings are sites**, one entry in data with what they cost, how many months they take, on which terrain, and the control they need. Capturing, garrisons, saves and the AI's site values carry over.
- **Building:** a commander on the tile builds basic ones; Engineers build faster and are needed for forts. A half-built one can be razed or taken over.
- **Taken, damaged, razed or pillaged:** pillaging pays loot but costs relations and counts in the Senator's damage ledger.
- **Upkeep and tiers:** a camp grows into a fort, then a castle, each dearer to keep.
- **They feed other systems:** strong recruits need a building and a resource; infirmaries treat wounds; training grounds give experience; mage towers and ritual circles; forges, labs and markets; granaries for winter; the Senate's great works.
- **How a faction builds is part of its rulebook:** see "How each faction builds" in [FACTIONS.md](FACTIONS.md).
- **First version:** buildable sites; two or three that produce and one tower for control; one recruit that needs a building; the AI builds when rich; the Senator's estate.

## Then: people (after the population design is final)

### 11. 🔶 Population
**Done, a first version** (games with regions only): every region has people, stored by race, who are free, workers or soldiers; only the free ones multiply, without a limit but their food; people and soldiers eat from the stores, and hunger slows births, work, healing and damage; recruits and levies leave them and dismissed soldiers join them; they obey the faction with the most control of the region; towns recruit troops. NPC factions are left out so far. The classes (ruler, leaders, elites, soldiers, commoners, slaves) with taxes, wages, prosperity, happiness and a rebellion percent, the ruler's death and a chosen successor, people dying of hunger, and a Population page in the Economy window. Housing as a soft limit to how many live in a region, hamlets to found, and settlements that grow into villages and towns. Three sizes of farms, mines, quarries, lumber camps and salt works, elites who supervise them, and factions that start with a few elites. Loyalty of commoners and elites, who move by themselves to better regions, and flee a lost one when loyal. Builders, commanders with a crew instead of troops, who alone can build. Rebellion that grows to 100% while a class is unhappy, with warnings. The commoners' rebellion: several bands, a camp, a strength bar, giving in, and a region that can become independent. The slaves' rebellion: all at once, also out of the armies; giving in sets them free. Archers on walls, charges from the gate, and the Guard Tower with its garrison and battle map. The soldiers' rebellion: garrisons first, fights for sites, plunder, deserters, and raids from the region they win. Rebellions left alone get worse: unrest spreads, they raid, and others rise beside them. **Next:** the rebellions of the elites and the leaders. The rest of this step is open.
- **Per region:** a population with a race, size and growth. It grows with food, safety and happiness.
- **People are workers or soldiers:** they staff buildings, and recruits leave the population (*open: recommended by the design chat*). A lost battle leaves empty farms; disbanded soldiers settle where they stand.
- **One order per region** instead of assigning workers: **Grow** (more people, fewer goods), **Work** (more goods, happiness falls), **Levy** (fast recruits, production collapses), **Pacify** (control through terror, happiness falls).
- **More stats** (power, authority) are added where they make a decision different.
- **More choices:** terror.
- **Rebels:** each class that rises up brings its own kind of rebel army. ✅ Done for all five: commoners, slaves, soldiers, elites and leaders.
- **Rebel battles** can be negotiated in the battle preview (pay, a new law, a demanded resource), or fought.
- **Option for later: migration.** People move by themselves, for example from crowded regions to ones with room. A mechanic of its own.
- **Option for later: religion.** Each class could have a faith, shown in the population tab, once the religion design is ready.
- **Faction rulebooks** change all of this: undead, insects, races that accept only their own kind.

### 12. Laws and civics
The Empire's Senate passes laws too (tax relief, sanctions, mandatory soldiers, war, great works): see [FACTIONS.md](FACTIONS.md).
Lasting choices per class that change their stats, with costs and trade-offs.

## Then: trade and making (after the crafting and alchemy design)

### 13. Markets, caravans, crafting and alchemy
- **Markets:** in your capital and free markets in the world. Supply and demand by region come from population needs and what the region makes.
- **Caravans** carry goods between markets, and the AI runs them too.
- **Crafting and alchemy:** recipes are discovered, not listed; workshops are buildings. Items and pills are made from resources and finds.

## Then: a living world

### 14. Events 2.0
- **A framework:** conditions, effects, world flags, global and world events, and events that exclude each other. Anyone can trigger them: players, NPC factions and gods.
- **Today's random events** become one kind among many.
- *WIP:* **a small catastrophe, the Carapace Legion:** when nobody stops the Legion in time, neither the players nor by chance another NPC faction (part 2a of the Underwater World).
- **Rework the random events and the Chaos level.** Both are switched off for now, so that the rest of the game can be tested without them (`"enabled"` under `chaos` in `data/rules.json`). The 13 events and their texts are placeholders. *To decide:* what Chaos does besides events, what raises and lowers it, which events stay, and whether the Revolt event goes, now that unhappy people rebel by themselves (step 11).
- **Reminder: the blood biome.** It is not part of the map from the start: a god brings it into the world, as a kind of event. The creative lead works out the details later. Its trees are ready (`assets/decor/blood_forest_*.png`: groves, dense forest and six single trees).

- *WIP, for later (with events, divinity and the Void):* **what still lurks in the deep.** The echo beneath the sea may have a story and a twist of its own, a god of the Void has more than one way into the world, and nobody knows what else lives in the darkness of the deep ocean. The creative lead works it out.

### 15. NPC factions and gods
- **NPC factions:** cults, kingdoms, noble houses, the Empire.
- **Gods and deities:** each in its own domain, with lore, items and events.
- **All of them follow agendas:** goals they work toward, not scripts. Many agendas together lead to different events in every game.

### 16. The first great storyline
- **The End War:** Satan works through cults and the Antichrist faction to perform the defilement ritual and open the gates of Hell.
- **What follows:** demon portals reach the Underworld, and angels break through the sky into the Cloud Realm and the Mortal Realm.
- **It proves the whole chain:** agendas, conditions, a global event, portals and armies.

## Then: diplomacy

### 17. Relations and treaties
- **Relations** between factions, with offers, demands, acceptance and refusal. *The relations themselves (levels, who may attack whom, war declared, grudges fading) are built, for the Senator; see [FACTIONS.md](FACTIONS.md). Offers, demands and treaties are left.*
- **Treaties:** trade deal, open borders, non-aggression (can be broken at a cost), alliance (allies join battles), attack pact, expansion pact (shared control), migration pact.
- **Some factions cannot or will not** use diplomacy.

### 18. NPC lords and the Empire
The Empire's design is in [FACTIONS.md](FACTIONS.md); its first parts are built with the Senator (step 4).
- **With NPC lords:** become a subject, or swear allegiance.
- **With the Empire:** become a tributary. The senate gives political power and rank, and in the end the chance to control the Empire's armies or replace the mad Kaiser.
- **The Empire's decrees** bind every civilized faction it has met.

## Performance and simulation

How the game stays fast as worlds, factions and NPCs grow. The rules (`core/`) already keep every world as plain data, and only the world on screen is drawn. Unseen worlds cost no graphics power, and every faction and neutral group can already act on them. World data is small (one byte per tile), so all worlds stay in memory. Unloading them to disk would add risk for almost no gain.

The cost that grows is the thinking at the end of each month. The answers, in the order they are needed:

- **Never by what is on screen.** Whatever is simplified is simplified by rule (who takes part, how big it is), never by where the camera is, or looking would change history. Results stay deterministic.
- **Simpler simulation where no player takes part** (with step 15):
  - Battles between NPCs only use a fast deterministic resolver instead of the full battle.
  - Population, markets and control are worked out per region in totals.
  - NPC agendas make big plans every few months and only cheap checks each month.
- **Paths over regions** (with step 8): routes are planned over the map of regions first, then tile by tile only nearby, and kept and reused until the land changes.
- ✅ **Only the world on screen is drawn**, and unseen worlds still take part in every month.
- ✅ **The end of a month and big battles** (December 2026): a fifth to more than a third less time for a month's end on a normal map (about 0.15 to 0.18 s now; the goal is 0.1 s), and big battles from close up drawn almost twice as fast, with exactly the same results. A second round for the maps of 256 x 256: 0.45 s instead of 0.78 s. New worlds take less than half the time (256 x 256: 2.2 s instead of 6.3 s), made on another thread behind a loading screen. Guards are only counted until somebody meets them, so thousands more cost little: smaller saves, faster loading, less memory. How to measure: `tools/month_benchmark.gd` and `--arena=... --benchmark`.
- **Several cores** (after step 4b):
  - Battles on different tiles are fought in parallel in background threads.
  - The AI and NPCs think while the player reads the month report.
  - The rules use no Godot nodes, so they can run off the main thread.
- **Battles in C++** (later, once the battle rules are settled): the battle engine moves from GDScript to a C++ extension, for battles of thousands of units. Not before: until then battles still change, and every change would have to be made in C++. The GDScript battles stay as the reference, and both must give identical reports (same seed, same battle). The extension has to be built for every system the game runs on.
- **A button for the nearest idle builder** (optional): it selects the builder without work who is nearest. For later, when there is a place in the interface for icons that can be switched on and off.
- ✅ **The end of the month in the background** (December 2026): the month and the AI turns are worked out in a background thread. The picture goes on and the map can be moved and zoomed; clicks and orders wait, and an hourglass stands for the End turn button. Battles do not get faster by it. On 256 x 256 maps the picture stands still for about 0.05 s instead of 0.56 s. `tools/crowded_world.gd` is the crowded test world: it tells when new content makes the game slower.
- **Battle inputs instead of logs.** Reports of NPC battles keep what went in (armies, field, seed), not the whole log. Battles are deterministic, so any battle can be re-run exactly when someone wants to watch it. This keeps saves small.
- **Drawing bigger maps** (with step 8):
  - Only the visible parts of a world are drawn.
  - The last one or two worlds stay ready for quick switching.
  - A newly entered world's picture is built in the background.
  - The drawing benchmarks guard each change.
- **Saving:** compressed saves, written in the background, so autosaves never freeze the game.

## All along

- **Worlds:**
  - 🔶 The Underwater World first, joined to the Mortal Realm like the Underworld and the Cloud Realm: a section of its own, "Now: the Underwater World".
  - Then the realms one by one, each a small expansion entered through portals or events: Heavenly Realm, Primal World, Aztec world, Mount Olympus, Realm of the Dead, Dreamrealm, the Void (with The Original Sin).
- **Factions:** added in small batches, each with its rulebook, units, hero, rituals, ways to win and endings, as the creative lead finishes them.
- ✅ **Art tools:** the creative lead's sprites go in through `tools/fit_sprite.gd`, `cut_decor.gd` and `cut_animation.gd`.
- 🔶 **AI:** every step ends with the AI using what was added. Left from earlier steps: the AI choosing battle orders and focus.
- 🔶 **Interface:** (summaries and tooltips exist; the rest is to do) one consistent style for every panel. Clear summaries; nested tooltips (hover a word inside a tooltip for its own tooltip); a searchable encyclopedia tied to the journal; UI scaling. A deep game must stay readable.
- 🔶 **Content tools for the creative lead:** error messages that point to the line, templates per kind of entry (unit, item, trait, event), and maybe later a small in-game content editor. Done: `tools/content_report.gd`, `tools/text_report.gd` (texts to translate), the art tools.
- **Sound and music** (by the creative lead): sound settings and volume channels, and sounds tied to game events in data (a strike, a spell, a month ending, a world's own music). The hooks come with the slice; the creative lead's sounds and music go in as they are ready.
- **Difficulty and the first game:** difficulty levels (AI strength, Chaos speed, how many hints the lore gives) and a gentle first game (a guided start or a tutorial scenario), for early access.
- **Game length and the late game:** a target game length, and ways to keep the late game open: catch-up forces such as Chaos events, coalitions against the leader and the Empire stepping in. AI games measure both.

## Release on Steam

- **Builds for Windows, macOS and Linux** from every milestone. Windows first and most tested; the others checked on each milestone.
- **Steam:** achievements, cloud saves, and the Workshop for mods (mods themselves are done, step 4e).
- **A settings menu:** graphics, sound, interface scale, keys, language (the language setting itself exists, step 4e).
- **Crash logs** the player can send.

## What the creative lead brings, step by step

| Step | Needed from the creative lead |
| --- | --- |
| 1–2 Traits, wounds | the list of traits and wounds wanted, with their flavour (the engine side proposes a first set) |
| 3 Journal | which lore pieces exist and where hints point |
| 4 Rulebooks | the third faction's rules |
| 5–7 Items, learning, pills | items by tier, magic schools, spell and ritual lists |
| 8–10 Land | region size, what each gem buys beyond the first uses, building lists per faction, art for the three biomes and the new sites |
| 11–12 Population | final class stats, laws and civics |
| 13 Trade and making | crafting and alchemy design, recipes |
| 14–16 Living world | NPC factions, gods, agendas, the End War conditions |
| 17–18 Diplomacy | relations, treaties, the Empire's senate and decrees |
| Milestones | what goes into the slice and early access |
| All along | sound and music, the target game length, translations later |
