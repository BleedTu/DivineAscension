# Divine Ascension: factions

Last updated 2026-12-19. Every faction of the game, playable or not: what makes it different, how it starts, its own rules and how it wins. The creative lead owns the factions; this file records their design as it is decided, and what of it is built. The lore itself stays in the creative lead's own notes. For the order things are built in, see [ROADMAP.md](ROADMAP.md).

**Status marks:** ✅ built · 🔶 partly built (what is left is said) · 📝 designed, not built · 💭 an idea, not designed yet.

Names, numbers and units marked *(placeholder)* are the engine side's stand-ins until the creative lead decides.

## What every faction entry records

1. **Identity:** who they are, in a line.
2. **Start:** where they begin (world, site), with which units and resources.
3. **Resources:** the shared ones it leans on (gold, food, wood, stone, iron, four gems) and its own, if it has one.
4. **Commanders and units:** its one unique hero (generic commanders come only as mercenaries), its recruits, what is special about them.
5. **Magic:** rituals and battle spells.
6. **Its own rules (its rulebook):** what works differently for it: taxes, population, sacrifices, no diplomacy.
7. **Relations:** how it stands with others at the start, and what moves that.
8. **Ways to win:** the shared ones it can use, and its own.
9. **The AI:** how it plays when nobody controls it (its personality).
10. **Status:** what is built, what is left.

## Shared by every faction

### Ways to win (shared)
- ✅ **Conquest:** the last faction standing.
- ✅ **The Heavenly Throne:** hold the Heavenly Throne in the Heavenly Origin and the 4 Heavenly Gates of the Ascended Realm for 7 months in a row (found through secrets).
- 💭 More shared ways to win come with the worlds; hidden ones are learned through lore and items.

### Relations 🔶
- **Every pair of players has a relation:** irredeemable, hostile, neutral, friendly or allied, read from a standing between -100 and 100. It decides who fights whom.
- **Most factions start neutral.** Some start hostile or irredeemable toward each other; some start allied (the Senator with the Empire). Written per faction in `data/factions.json` (placeholder: Dawn and Dusk start hostile).
- **Who fights whom:** neutral, hostile and irredeemable players can attack each other; friends and allies cannot, do not block each other's way and cannot take each other's sites. Monsters and bandits are hostile to everyone.
- **Actions move it:** a battle or a site taken makes a pair hostile and lowers the standing further; a player can declare war on a friend or ally; grudges fade by 1 a month without fighting, back to neutral; irredeemable never changes.
- **Built:** all of the above, a relations window (O) and messages when a relation changes. **Left:** tribute, gifts, treaties and decrees that raise or lower it (diplomacy, roadmap 17); NPC factions' simpler version (with the Empire); the AI never declares war yet, so two allied AIs never fight.

### Unit experience ✅
- **Every unit**, of every faction and the independents too, gains a little experience from surviving a battle, killing enemies and the damage it dealt (each recorded in battle).
- **Three levels:** experienced, battle-hardened, veteran. Each gives a small percentage more to hit points, attack, defense and strength, and a little more morale.
- **Stronger units need more for each level**, by their power; **commanders** need twice as much. Levelling takes time for every unit.
- Numbers *(placeholder)* until tried: survive 2, a kill 1, 1 per 10 damage; levels at 10 / 30 / 60 for a militiaman, +5 / 10 / 15% and +1 / 2 / 3 morale. In AI games today a few units reach the first level by the time a game ends (month 55–75); none go further. Longer games will see more.

### Traits and wounds ✅
- Units carry traits (flying, undead, regeneration …) by nature, from items, or for a time from rituals; wounds are bad traits from heavy blows. See README, "Adding content".

### How each faction builds 📝
From the building design (2026-12-21); all of these are ideas for the creative lead to choose from. The shared rules are in [ROADMAP.md](ROADMAP.md), steps 8c, 10 and 11. Each faction bends one part of them.

| Faction | How it builds | How it bends land, people and control |
| --- | --- | --- |
| Senator | an estate around the villa: farms worked by slaves, slave quarters, a gladiator school, roads, aqueducts; rank is the building permit (forts from rank 5, nothing on Imperial land) | slaves are workers and future legionaries, so every regiment costs the estate output |
| Noble faction | a keep grants land to vassal villages, which send levies; few, sturdy buildings | strong control |
| Napoleon in exile | restores his old forts instead of building; each is a rallying point | |
| Conquistadors (the Golden Order) | airships and a flying shipyard; four sites of power need a temple | buildings move |
| Gnome supremacists | the strongest builders; machines are packed up and moved; tunnels join their Underworld sites | machines replace workers, only gnomes count as people |
| Lunatic Dragon | the lair grows with the hoard and shrinks when gold is spent | control comes from fear and fades when he is not seen |
| Imprisoned Darkness | roots spread corruption tile by tile; losing the trunk loses the game | each root is control |
| Order of Violet Robes | few, hidden, very strong sanctums on ley lines | |
| Mad Magi | binding pits and laboratories; experiments can go wrong | |
| Godslayer | one building, the forge, fed with gods' corpses | |
| Queen of Hearts | card castles: quick, cheap, fragile | executes people for power, spending her own workers |
| Zeitgeist | factories, rails, steam | huge yields; pollution ruins growth and biomes |
| Frost Queen | free ice buildings that melt outside winter and the north | |
| Lord of Shadows | builds nothing: every mortal building has a shadow counterpart in its realm | |
| Spirit Lunatic | cannot build; imagined shrines appear where he wanders | |
| The Promised Child | cult altars and sacrifice sites that count toward the apocalypse | |
| Dryad sisters | raze buildings and grow the forest back | gain control as buildings disappear, by how much of a region is forest |
| Cultivator Sect | a sect mountain on a spirit vein: pill furnaces, meditation halls | |
| Necromancer | graveyards raise the dead of battles nearby | needs no food or happiness; famine and war feed it |
| Insects | hives | eat the population, then must move on |

## Playable factions

### Dawn Covenant ✅ *(placeholder faction)*
1. **Identity:** a stand-in faction of light, to test the game until the creative lead's factions arrive. Its sprites will mostly go to the Noble faction.
2. **Start:** a citadel in the Mortal Realm; the Dawn Herald with 6 spearmen and 2 archers; 100 gold, 40 food, 20 wood, 10 stone, 10 iron, 4 white gems.
3. **Resources:** no resource of its own: its rituals take **white gems**, and it finds one a month at each of its citadels and shrines beside what they pay everyone.
4. **Units:** the Dawn Herald (caster commander, keen-eyed as a test trait); spearmen, swordsmen, archers; the Imperial Legionarius and the Chronomancer as recruits for now (see their roadmap notes).
5. **Magic:** Call the Sunguard, Summon a Lightbearer, Hymn of Mending, Dawn Prayer, Forge of Dawn, Dawnstride; light battle spells.
6. **Own rules:** none yet.
7. **Relations:** none yet (everyone is hostile).
8. **Ways to win:** the shared ones.
9. **AI:** the shared conquest AI.

### Dusk Conclave ✅ *(placeholder faction)*
1. **Identity:** a stand-in faction of shadow. Its sprites will mostly go to the Noble faction.
2. **Start:** a citadel in the Mortal Realm; the Dusk Seer with 6 shades and 2 slingers; 100 gold, 40 food, 10 wood, 20 stone, 4 blue gems.
3. **Resources:** no resource of its own: its rituals take **blue gems**, and it finds one a month at each of its citadels and shrines beside what they pay everyone.
4. **Units:** the Dusk Seer (caster commander); shades (fearless), slingers; nightmares by ritual.
5. **Magic:** Weave Shades, Call a Nightmare, Dark Mending, Dusk Vigil, Shadowforge, Shroud of Dusk.
6. **Own rules:** none yet.
7. **Relations:** none yet.
8. **Ways to win:** the shared ones.
9. **AI:** the shared conquest AI.

### The Senator 🔶
1. **Identity:** a senator of the Empire: a subject of the mad Kaiser, rising in rank and power inside a realm that is not as united as it looks.
2. **Start:** in the Mortal Realm, at the senator's **regional villa**, with soldiers, sellswords and slaves. Starts **allied** with the Empire.
3. **Resources:** gold; later goods (wood, stone, iron) and population, once those systems exist.
4. **Units:**
   - **Slaves:** cheap and weak; the raw material of the army.
   - **Training slaves** into regiments: legionary, slinger or gladiator for now, more later.
     - **By ritual:** needs at least 50 slaves in the army; trains them into the class the player chooses; costly, and the cost differs a little by class; a few die in training (1–5%, rolled).
     - **By experience:** a slave who reaches veteran is promoted to a training class at random, free, and stays veteran.
   - Soldiers and sellswords; Imperial troops bought or lent (see rank).
5. **Magic:** the Empire's religion: Roman-style gods who live in another dimension, whose priests are in contact with them. *(Rituals not designed yet.)*
6. **Own rules (its rulebook):**
   - **Taxes:** 30% of all its gold income each month goes to the Empire, really into the Empire's treasury. The rate falls with rank and with great achievements.
   - **Rank:** 9 ranks; the 10th is the Kaiser. Rank brings:
     - access to the Empire's facilities;
     - command of Imperial armies, sometimes given and, at a high enough rank, asked for (never the whole army);
     - from rank 7, Imperial armies bought for horrendous prices, serving about 20 months;
     - better market rates.
   - **Favor** (political power), gained by:
     - contributing armies (they join the Empire's own forces);
     - paying extra taxes in gold, and later in goods (wood, iron, stone …);
     - bringing another faction under the Empire *(needs diplomacy)*;
     - sending large numbers of population to it *(needs population)*.
     - Every way has a cooldown, so none can be abused.
   - **Feuds between senators are allowed:**
     - the Empire overlooks a battle or a few;
     - considerable damage (the value of units and sites taken from other senators or the Empire within a year) brings a demand for compensation of about that value;
     - unpaid, the Empire declares the senator a rebel and orders its termination.
   - **Coalitions:** a senator who conquers other senators or forces them to submit leads a political coalition. Each coalition has a banner on the theme of the two-headed eagle, the Empire's symbol, and a name drawn from a pool *(placeholders)*: Aquila Gemina, Concordia Senatus, Fides Imperii, Corona Ferrea, Pax Aeterna, Lex Aurea, Gladius Rubeus, Sol Invictus.
   - **The Senate** decides the Empire's laws; the Kaiser has the last word. Laws it can pass, for example:
     - **tax relief** for some months: for every senator, for a coalition, or for one senator;
     - **penalties or market sanctions** on other factions, NPC or player;
     - **mandatory contribution of soldiers:** a senator who breaks it pays heavy reparations, favored above all when the Empire is under attack by another faction and losing;
     - **war declarations** and the like;
     - **great works:** a grand cathedral, another castle in a region; every senator must contribute resources or money to it.
     - These are examples; more will come. Laws need the laws system (roadmap 12) and, for great works and market sanctions, buildings and markets (10, 13).
     - It meets every **4 years**, at the Capitolum (**every 2 years while testing**; raise it as games grow longer).
     - Every senator may attend and has to travel there.
     - Missing it costs favor; missing it too often costs rank, at last the title.
   - **Losing the title:** the senator becomes a **noble**: 50% tax and a small army cap (30 troops *(placeholder)*). A noble who still fails to pay becomes a target of the Empire.
   - **Imperial places:** a senator may enter the Capitolum and Imperial facilities with a small guard only (10 units *(placeholder)*); some castles and places are forbidden.
   - **Duties:** pay taxes, attend the Senate, follow the Kaiser's decrees. Failing them costs favor, then rank, then the title; the noble who still fails becomes a target.
7. **Relations:**
   - Allied with the Empire at the start.
   - With other senators, theoretically in the same boat, but free to feud.
   - The rest like any faction.
8. **Ways to win:**
   - **The shared ones**, inside the Empire, after breaking away from it, or after taking it over.
   - **Its own: the Immortal Empire.**
     1. **Take the throne**, either way:
        - **by force:** build a large coalition and political power, then usurp the Kaiser with an army. The Kaiser may declare war first if he notices a subject growing too powerful;
        - **by politics:** control every other senator and build an army in secret, fast enough; the Empire breaks into civil war and the coalition must dethrone the Kaiser.
     2. **Becoming Kaiser is not the win.** The new Kaiser must conquer the Mortal Realm.
     3. Then **seal it off from every other world**, so no being from another world can enter. This takes unique items that close and seal connections between worlds, found only in a certain other dimension.
     4. Then **reach divinity and finish the old Kaiser's secret project**, the one he went mad over: a seal that stops every other god from contacting or entering the Mortal Realm by any means.
        - When he attempts it, every faction and NPC learns of it and chooses to stop or support him.
        - No god wants it: the Mortal Realm is the gods' source of power, of slaves, sacrifices and treasure, and the bridge between the worlds. Sealing it dooms the other worlds into chaos and death.
9. **AI:** simpler than a player's game: pays taxes, attends the Senate, follows decrees, feuds when strong.
10. **Status:** 🔶 playable (step 3); the rest of its rulebook comes in steps 4 to 8.
    - **Built:**
      - starts at its **villa** (recruits slaves and sellswords; 18 gold a month) with the senator (your sprite), 6 legionaries, 4 sellswords and 50 slaves, and 150 gold; allied with the Empire;
      - **training rituals:** Train Legionaries, Slingers or Gladiators: every slave in the army (at least 50) becomes the chosen class, for 20 gold plus 3, 2 or 4 gold a slave; 1 to 5% of them die;
      - **promotion:** a slave who reaches veteran becomes a legionary, slinger or gladiator at random, free, and stays a veteran;
      - mercenary offers: a captain (its extra commanders), a band of sellswords, a slave market;
      - the AI plays it: it trains when it can.
      - **standing in the Empire** (step 4; the Empire window, P):
        - **taxes:** each month 30% of its gold income goes into the Empire's treasury, less at higher ranks (down to 20% at rank 9);
        - **favor and rank:** 9 ranks by favor (0, 40, 100 … 950); favor comes from gold given (1 per 10 gold, every 3 months at most) and armies given to the Empire's forces (by their strength, every 6 months; they must stand by an Imperial site, and the senator himself cannot be given);
        - **favor fades:** 1% of it each month (at least 1 while above 0, never below 0), so it is worth using before it is lost;
        - **the noble:** below -100 favor the title is lost for good: 50% tax and at most 30 troops in all its armies. Nothing lowers favor yet but the debug panel; missed duties and feuds come with steps 5 and 6;
        - **Imperial armies:** from rank 4 it may ask for one of the Empire's patrols for 50 favor, which serves it 6 months (every 12 months); from rank 2 one is now and then given unasked; from rank 7 it may buy one for 2,000 gold and 150 favor, serving 20 months. Then they go back to the Empire. Spent favor can cost the rank;
        - **access:** the Imperial Fortress opens to a senator of rank 6 with a small escort;
        - the AI gives half its gold above 300, asks for armies when it may and buys them when rich.
      - **the Kaiser's decrees** (step 5; in the Empire window):
        - every 6 months, while fewer than 2 stand, the Kaiser names a target at random, to be done within 12 months: **conquer** a site (60 favor), **destroy** an army in battle (40), or **keep the peace** with a faction (25 at the end; the design's "befriend" until diplomacy can do more);
        - a conquer or destroy decree nobody fulfils costs every senator 15 favor; attacking a faction under a peace decree costs 40 at once; a decree whose target is gone otherwise is void;
        - targets are on the Empire's world, never the Empire's or its senators'; while there are rebels, decrees name only them;
        - the AI follows them: it never attacks a faction under a peace decree, and values a decreed site highly.
      - **the damage ledger** (step 5):
        - the value of units killed (their price, or power when they have none) and sites taken (a year of their income) from the Empire or fellow senators in the last 12 months;
        - above 400 the Empire demands that much in gold within 6 months (a Pay button in the Empire window); paying clears the ledger;
        - unpaid, the senator is declared a **rebel** for good: it pays no taxes and serves nobody, the Empire's armies it commands go back, the two are irredeemable, and the Empire's patrols hunt it down (they go for its nearest site or army);
        - the AI pays when it can.
      - *(Units, prices and numbers are placeholders; no art yet but the senator's.)*
      - **the Senate, coalitions and NPC senators** (step 6): see the Empire and "NPC senators and the coalitions".
    - **Left:** Senate laws (roadmap 12), leaving a coalition or making others submit by diplomacy, heirs to a fallen senator, better market rates and lower taxes for great achievements (need markets and achievements), contributing population or vassals (need population and diplomacy).

## NPC factions

NPC factions play by the same rules as players: they own real resources and spend only what they have. What players give them really reaches them.

### The Empire 🔶
1. **Identity:** a vast realm loosely based on Rome, ruled by the Kaiser, who went mad with lust for power once the world learned the Creator god had vanished.
2. **Where:** the Mortal Realm only, with troops everywhere: military camps and castles across the map.
3. **The Capitolum:** its capital, a **3 × 3 area of tiles**.
   - The **Imperial Palace** in the middle; eight **districts** around it, each a tile of its own.
   - High stone walls with many hit points, breakable only by certain kinds of attack.
4. **The Kaiser's decrees:** he declares factions, groups, places and locations targets to conquer, destroy or befriend over time. Random for now; a logic behind them later. Decrees are also how senators earn favor.
5. **The Senate:** see the Senator. Two coalitions of higher-ranked senators already exist when a game starts.
6. **Relations:**
   - It avoids antagonizing the Shattered Kingdoms: united, they would be stronger than the Empire.
   - Allied with its senators until one becomes a rebel.
7. **Religion:** Roman-style gods in another dimension, in contact through its priests.
8. **Status:** 🔶 built as a standing faction with patrols; the Kaiser issues decrees to his senators (see the Senator).
   - **Built:**
     - an NPC faction with a seat of its own: no turns, not counted for winning;
     - a real treasury (600 gold, 60 iron at the start, income from its sites);
     - on the Mortal Realm, one Imperial Fortress (forbidden), two Imperial Castles and three Imperial Camps, each manned by a post of a captain, legionaries and archers;
     - it refills every post it still holds each month, as far as it can pay;
     - neutral toward everyone at the start;
     - entry rules: a friend or ally may enter a castle or camp with at most 10 units, the fortress never; an enemy fights its way in.
     - **the Capitolum:** a 3 × 3 block on the Mortal Realm's plains, the **Imperial Palace** in the middle (forbidden; the Kaiser, a captain, legionaries and archers) and **eight districts** around it (escort 10; a captain, legionaries and archers each). Every tile around the palace is a district, so an attacker must take one first.
     - **great walls** at the palace and every district: a Great Wall (220 hp) that only siege weapons break, and a Great Gate (120 hp) that anything breaks, slowly.
     - **the Kaiser** is a unit of his own; he is never bought again once he falls.
     - *(Counts, posts, prices and numbers are placeholders.)*
     - **stationed troops:** four of the eight districts hold troops without a commander; the other four, the Capitolum Garrisons, have a captain.
     - **patrols:** four armies (a captain, 12 legionaries, 6 archers) walk between its sites, each to a different one, and attack only what they clearly outmatch: armies of players at war with it, roaming monsters and bandits, and its own lost sites, which they take back. It starts with them; a fallen patrol is replaced at the Capitolum, or the Fortress or a Castle, once its treasury pays for all of it.
   - **Left:**
     - what happens when the Kaiser falls or the palace is taken (usurpation, step 7);
     - a logic behind the Kaiser's decrees (random now), and decrees to befriend through diplomacy;
     - "troops everywhere" on a bigger map.

### NPC senators and the coalitions 🔶
- **4–6 NPC senators** at the start, roughly equal in standing, with villas and armies across the Empire, most near the Capitolum.
- **Two coalitions** already formed, each with a banner on the theme of the two-headed eagle.
- They follow the Senator's rules in a simpler form: taxes, the Senate, decrees, feuds.

- **Built** (step 6; every number and name a placeholder):
  - **NPC senators:** one for every Senator's Villa; five are placed within 10 tiles of the Capitolum. Each villa has the senator, 8 legionaries, 4 slingers and 4 sellswords, and earns 40 gold. Each senator has one army (a captain, 8 legionaries, 4 slingers) that guards its villa and attacks bandits, monsters and enemies close by. They pay taxes, take part in decrees and the ledger, pay compensation when they can, and give half their gold above 300 to the Empire for favor.
  - **Feuds:** each month an NPC senator has a 4% chance to start a feud with a fellow senator (the player too), if that senator's villa is within 12 tiles and its army is 1.5 times stronger than what holds the villa. It turns hostile and marches on the villa, and gives up after 12 months. Striking back at a senator who started a feud with you within the last year is not counted as damage.
  - **Submission:** a senator whose villa another senator takes submits. It joins the taker's coalition (founded if the taker has none) and gets its villa back. A beaten head brings its whole coalition. The player can submit too.
  - **Coalitions:** two stand at the start. Their heads start at 400 favor (rank 6) and their one member each at 180 (rank 4); the others start at 40. Members are allied. Each member pays its head 5% of its gold income, and the head gets 5% of the favor its members earn by decrees. Banners: a name and a color from the pool (art to come).
  - **The Senate** meets every 24 months at the Capitolum. A senator attends if its senator stands on or next to the Capitolum that month; once the senator is dead, any of its commanders may go instead (until heirs exist). An NPC senator comes unless a 10% chance says otherwise. Coming brings 20 favor and missing costs 30; missing 2 in a row also costs a rank, and 3 the title.
  - **The vote:** those who come vote on one proposal, announced at the meeting before: tax relief (10 points off every senator's tax for 6 months), a great works levy (150 gold from every senator; one who cannot pay loses 15 favor) or a grant (100 gold from the treasury to everyone who came). A coalition's head votes for its present members. You vote in the Empire window; AI senators vote for relief and grants, and for a levy only when rich. The Kaiser vetoes 10% of what passes.
  - **The AI Senator** sends its senator to the Capitolum in time for the meeting.
  - **The Empire window** shows the next meeting, the proposal with For and Against buttons, the coalitions with their colors and every senator's rank and favor.

### The Shattered Kingdoms 💭
- **Local regional lords** with their own armies and territories.
- They have relations with each other and with the Empire.
- United, they would roughly outmatch the Empire, which is why the Empire treads carefully with them.

### Independents ✅
- Monsters, bandits and wild beasts in lairs and roaming groups (`data/independents.json`); they grow over time and guard sites.

## Named in the vision, not designed yet 💭
- **The Original Sin:** imprisoned in the Void, guarded by two archangels; meant to be a playable faction.
- **Satan, the cults and the Antichrist:** opening Hell's gates starts the End War, with demon portals and angels descending.
- **Gods and deities:** they act like NPC factions within their own domains, each with lore, events, items and agendas (the Chronomancer is meant as one such independent deity).
- **The gods of the Dreamrealm, of Olympus, of the Aztec world, the outer gods of the Void …** with their worlds.

## Building the Senator and the Empire

Each step is one or a few branches, playable and tested on its own.

| Step | What | Needs |
| --- | --- | --- |
| 0 ✅ | Unit experience and levels, for every faction | nothing |
| 1 ✅ | Relations between factions | nothing |
| 2 ✅ | The Empire as an NPC faction: treasury, camps, castles, the 3 × 3 Capitolum (wall-breaking attacks), entry rules | 1 |
| 3 ✅ | The Senator: villa start, slaves, training rituals, veteran promotion | 0, 2 |
| 4 ✅ | Rank, favor, taxes, the noble; contributions with cooldowns; buying and borrowing Imperial armies | 3 |
| 5 ✅ | The Kaiser's decrees; the damage ledger: compensation, rebel, termination | 4 |
| 6 ✅ | NPC senators, the two coalitions and their banners, the Senate meeting | 4, the AI framework (4d) |
| 7 | Usurpation: the Kaiser's war on a subject too strong; civil war after a political takeover | 5, 6 |
| 8 | The Immortal Empire: sealing the worlds, divinity, the Seal, the world's answer | 7, gods as NPCs (roadmap 15) |

**Later, with the systems they need:** goods taxes and contributions (roadmap 10), population contributions (11), Senate laws (12), markets and market rates (13), bringing factions under the Empire (17), the Shattered Kingdoms (15, 18), the Kaiser's real reasoning (14–15).

**Speed:** an Empire with troops everywhere, NPC senators and the Kingdoms make the crowded case `tools/month_benchmark.gd` measures; idle garrisons must cost the AI almost nothing, and the game's handling of large numbers of armies has to get faster (roadmap: "Performance and simulation").
