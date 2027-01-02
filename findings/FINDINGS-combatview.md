# The battle on screen: the combat window, its entry in the unit panel, the marker, and tactics

*Read on 2026-10-09 for the rewrite's third piece of land combat, after the maintainer gave three
screenshots of a battle of his own - the marker on the map, the unit panel with its battle row,
and the window. Static only: nothing here was watched in a running game. Addresses are virtual
(image base `0x400000`); the record holds them as rvas.*

`FINDINGS-landbattle.md` is what a battle *does*. This is what the original *shows* of one, and
the one rule of the fight that the window makes impossible to leave out: the tactics.

## In one paragraph

A battle is a selectable thing. Selecting it - by its row in a unit's panel, among other ways -
asks the in-game screen to show a **`CCombatView`** for it, which makes the window `combat` out of
`interface/combat.gui`, hangs a side window on each half, and is then refreshed **every frame**:
a bar and a number for the attacker's share of the two sides' strength, the battle's width, an
arrow that says whose tactic counters whose, an icon for every modifier in play on either side,
and for each side its flag, its leader, its tactic and two lists of units, those on the front and
those in reserve. The same share picks the colour of the round marker on the map and is the number
written on it. A land battle's two tactics are picked when it starts and again every
`TACTIC_SWAP_FREQUENCEY` hours, by weight, out of `common/combat_tactics.txt`.

## 1. How the window comes up and goes away

`CCombat` has a second table at `+8`, a `CSelectable`. Its slots:

| slot | function | what it does |
| --- | --- | --- |
| 4 | `CCombat::OnSelected` (`0x56E420`) | `inGameScreen->ShowCombatView(this)` |
| 5 | `CCombat::OnDeselected` (`0x56E4E0`) | if the view on screen is this battle's, `ShowCombatView(null)` |
| 6 | `CCombat::OrderUnits` (`0x56E5C0`) | a right click with a battle selected: passes the two arguments on to slot 6 of every unit **of the player's** on the side the player has a country in - the defender's side is looked at first |
| 7 | `CCombat::GetName` (`0x57AB80`) | section 8 |

**`CInGameIdler::ShowCombatView`** (`0x664E90`, slot 58 of the screen) does nothing when the view
it holds (`CInGameIdler +0x1364`) is already of that battle. Otherwise it hides and frees the old
view, and for a battle that is not null allocates `0xA50` bytes, constructs a `CCombatView`
(section 2), shows its window, and **hides the window of the object at `+0x1CC0`** - which was not
identified; by what is on screen when a battle opens it is the panel of the selected unit - before
it sees to the message log and the chat window. `CInGameIdler::GetCombatView` (`0x674EE0`, slot
59) returns `+0x1364`.

The screen's own frame routine (the function at `0x650700`) calls **`CCombatView::Update`**
(`0x72F820`) on that view at `0x650952`, every frame, and when it answers false calls
`ShowCombatView(null)`. So a window closes itself; section 3 says when.

## 2. The constructor

`CCombatView::CCombatView` (`0x72E710`; the screen in ECX, then the memory and the battle). The
class has no table of its own - its two `CButtonObserverGlue<CCombatView>` members at `+0x10` and
`+0x3C` are what the RTTI export knows it by.

1. `+0x00` the window, made from the type **`combat`**; `+0x04` the battle; `+0x70` the screen.
2. By the battle's kind (`CCombat` slot 11: 1 land, 2 naval, 3 air; any other, where slot 8 says it
   is a bombing, takes the air's):

   | kind | side windows | added as |
   | --- | --- | --- |
   | land | `combat_side_l`, `combat_side_r` | children `attacker`, `defender` |
   | naval | `naval_l_combat_side`, `naval_r_combat_side` | the same two names |
   | air, bombing | `air_combat_side` twice | the same two names |

   **The names `attacker` and `defender` are given by the code**, not by the file: every later
   lookup goes through the window's child of that name.
3. **A land battle's picture** (`combat_terrain`): the file
   `gfx/interface/prov_pictures/provimg_` + the province's id + `.dds` where there is one - a
   sprite made in the shape of `GFX_terrainimg_plains` with that file for its texture - and
   otherwise the sprite `GFX_terrainimg_` + the name of the battle's terrain (`CCombat +0x24`,
   its slot 7).
4. The window's group is `combat_view`. `closebutton` is given the first observer (its handler is
   the five bytes at `0x734710`, which were not read) and `retreat_button` the second
   (`CCombatView::OnRetreatClicked`, section 7).
5. `CCombatView::UpdateSides(true)` (section 4).
6. Of `combat_bg`, `combat_naval_bg` and `combat_air_bg` the one for the kind is shown and the
   other two hidden; `combat_terrain` is shown for a land battle and hidden for any other.
7. `label_battlename` is the battle's name (section 8), set once.
8. A generator of the view's own (`+0x88`) is seeded from the clock. Only the sounds use it.

## 3. Every frame: `CCombatView::Update`

In this order:

1. **`combat_progress`**: `share * 100000 / 1000 / 1000`, a whole number from 0 to 100, handed to
   the icon's slot 18 (`+0x48`) - which for a progress bar is how full it is. `share` is
   `CCombat::GetAttackerStrengthShare` (section 10), so **the bar is the attacker's share**, and
   its first texture (`progress_bar_combat_a`) is the attacker's part.
2. **`combat_width`**: `CCombat::GetCombatWidth` over 1000, as a whole number.
3. **`combat_attack_indicator`**, land only (hidden for any other kind) - a frame by whose tactic
   counters whose (section 11 has what countering is):

   | frame | when | tooltip |
   | --- | --- | --- |
   | 2 | the attacker's tactic counters the defender's | `DEFENDER_COUNTERED` |
   | 3 | the defender's counters the attacker's | `ATTACKER_COUNTERED` |
   | 1 | neither, or a side has no tactic | `NONE_COUNTERED` |

   The first test wins where both hold. The two tests are also functions of their own,
   `CCombat::IsDefenderCountered` (`0x57CFD0`) and `CCombat::IsAttackerCountered` (`0x57CFA0`),
   the battle in EAX, which the tooltip uses.
4. **The modifiers are worked out again, for the window**: `attacker->ApplyCombatModifiers(defender,
   1)` and then `defender->ApplyCombatModifiers(attacker, 1)` (`CCombatant` slot 19). The third
   argument is 1 here and 0 from the battle's own hour.
5. **`retreat_button`** is enabled (the button's slot 46) where `CCombat` slot 12 says yes and
   disabled (slot 47) where it does not. Slot 12 is the shared "true" for a land battle.
6. **`combat_modifiers`**, a box of overlapping elements. The 30 bytes of `modifier_used`
   (`CCombatant +0x08`) are counted, one for each id set **on either side**; where that is not the
   number of entries the box holds, the box is emptied and filled again: for each id from 0 to 29
   set on either side, a window `combat_modifier` whose icon `combat_mod_icon` takes the sprite
   **`CMOD_` + the modifier's key** (`CombatModifierKey`, the `BM_...` names) where a sprite of
   that name exists, and whose entry is given the id as its name. So the icons stand in the order
   of the ids, and one icon serves both sides.
7. **Whether the window stays.** It hides itself and answers false -
   - a land battle: where either side has no units (`CCombatant +0x48`), or both lists of the
     attacker's side window are empty, or both of the defender's;
   - a naval battle: where either side has no units;
   - an air battle: where the attacker's `planes` list is empty, or the defender's;
   - a bombing: where the **attacker's** `planes` list is empty. The defender's is not asked
     (the listing `0x730220`..`0x730440`, read on 2026-10-10: slot 8 first with the child
     `attacker` alone, then kind 3 with both).
8. Otherwise: `UpdateSides(false)`; the child `attacker` is put at the place of the icon
   `left_pos` and `defender` at `right_pos`; and unless the byte at `+0x68` is set, when the
   sound it last started (`+0x84`) is over it starts another: `land_combat_` 1 to 6,
   `air_combat_` 1 or 2, `naval_combat_` 1 to 3, or `bomb_` 1 to 3, by a draw of the view's own
   generator.

## 4. A side

`CCombatView::UpdateSides` (`0x732340`, the view in ESI, one bool) calls
**`CCombatView::UpdateSide`** (`0x7325E0`: the view, the `CCombatant`, whether it is the attacker,
its side window) for the attacker and then the defender. For a land battle:

- **`committed_label`**: the text `COMMITED_LABEL` with `$COUNT$` the number of units on the front
  (`CCombatant +0xB8`) and `$WIDTH$` `SumUnitListCombatWidth` (`0x5D6460`) of the front over
  1000 - each unit's `CUnit::GetCombatWidth`, summed.
- **`reserves_label`**: `RESERVES_LABEL` with `$COUNT$` the number in reserve (`+0xC8`).
- **The lists `committed` and `reserves`**, each by `CCombatView::FillUnitList` (`0x732440`): where
  the list has as many entries as the side's list has units and every entry's unit is still in it,
  each entry is only refreshed (its slot 8); otherwise the list is emptied and a `CUnitOption`
  (section 5) made for each unit **in the order of the side's own list**.

Then, for every kind of battle:

- **The leader** is `CCombatant::GetHighestRankedLeader`. Where that is a real leader (its slot 8)
  with a unit: `leader_name` is his name and `leader_photo` a sprite in the shape of
  `GFX_empty_position` with the file `gfx/pictures/portraits/` + his picture + `.tga` - both set
  only when the leader is another than the one the view remembers for that side (`+0x74` the
  attacker's, `+0x78` the defender's). Where there is none and the side has a country,
  `leader_name` is the text **`NO_COMMANDER`**.
- **`shield`** is given a country (the icon's slot 53, `+0xD4`): the leader's unit's owner; with no
  leader the first of the side's countries (`+0x54`); with no country either, the controller of
  the battle's province (`CMapProvince +0x334`).
- A side with no tactic (`+0xAC` null) is done here.
- **`initiative_indicator`** is shown on the attacker's side where the attacker's leader has more
  skill than the defender's, and on the defender's where the defender's has more; hidden where they
  are equal. No leader counts as 0.
- **The tactic**, when it is another than the one remembered (`+0x7C`, `+0x80`): `tactic_name` is
  its name as the localisation gives it (slot 6), and `tactic_picture` a sprite in the shape of
  `GFX_empty_tactics` with the file `gfx/pictures/tactics/` + the tactic's `picture` + `.dds`,
  **where that file exists**; without it the picture is left as it was.

For a naval battle the side has one list, `ships`, a label `SHIPS_LABEL` and a `positioning`
figure - section 12; for an air battle and for a bombing one list, `planes`, and `PLANES_LABEL`
- section 13.

## 5. A unit in a list: `CUnitOption`

`CUnitOption::CUnitOption` (`0x729570`), `0x58` bytes, a list entry made from the window
**`division_option`**; it keeps a reference to the unit (`+0x28`), the view (`+0x50`) and whether
its side is the attacker (`+0x54`).

| element | what it is given |
| --- | --- |
| `counter_type` | the sprite `GFX_counter_` + the type of the unit's first brigade, for a unit the player knows at intel level 3 or more (`CUnit +0x1F8`, section 15) that has a brigade with a type; any other takes `GFX_counter_unknown` - the default key at `0x170D858` is `unknown`. Set only where a sprite of that name exists. *Corrected 2026-11-13: this said "at division level or below (`oob_level >= 3`)"; `+0x1F8` is the intel level* |
| `unit_cw_strip` | a frame by the unit's width (its summed definition's `+0xE8`): 1 under 2, 2 under 4, 3 under 6, 4 under 8, 5 from 8 |
| `combat_unit_bg` | a progress bar: 100, full |
| `name` | the unit's name |

and then its **`CUnitOption::Update`** (`0x7299B0`, slot 8), which is also what a refresh calls:

| element | what it is given |
| --- | --- |
| `str_bar` | the brigades' strengths added up, over the unit's full strength (slot 24), as a whole number of hundredths |
| `org_bar` | the unit's average organisation (slot 20) over its summed definition's `max_organisation`, the same |
| `location` | the name of the province the unit is in |
| `combat_unit_bg` | for a unit landing from the sea only: how far the landing has got. For every other it stays full |

The entry's group is `army_option`. Its own button handler (the eight bytes at `0x734720`) was not
read.

## 6. Tooltips

`CCombatView::BuildTooltip` (`0x731120`: the view, the tooltip to fill, the element under the
mouse) is a router and was read only as far as the routes:

| under the mouse | what is written |
| --- | --- |
| `combat_terrain` | the terrain's own description |
| `combat_width` | the text `COMBAT_WIDTH` |
| `retreat_button` | `COMBAT_RETREAT` |
| `positioning` | `FLEET_POSITIONING` |
| an entry of `committed` or of the defender's `reserves` | `CCombatView::BuildUnitTooltip`, which the record already has |
| an entry of the attacker's `reserves` | the function at `0x72BD70`, not read |
| `tactic_name` or `tactic_picture` of a side | the tactic's own text (`CCombatTactic::BuildTooltip`, section 11) |
| `combat_attack_indicator` | one of the three texts of section 3 |
| `leader_name` or `leader_photo` of a side | the leader's own tooltip, with `LEADER_INITIATIVE` added where he has more skill than the other side's |

## 7. The retreat button

`CCombatView::OnRetreatClicked` (`0x732190`, the view in ECX): for every unit of the attacker's
side and then of the defender's whose owner is the player, a `CMoveCommand` made with
`(-1, 1, 0, 0)` is handed to the session. So **the button orders every unit of the player's in the
battle to stop**, whichever side it is on; what a move command of those arguments does to a unit
in a battle is `FINDINGS-landbattle.md`, section 7.

## 8. The battle's name, and its row in a unit's panel

**`CCombat::GetName`**: the text `BATTLE_OF`, a space, and the name of the battle's province; for
a bombing `BOMBING_OF` in its place. Nothing else goes into it.

**`CCombatEntry`** is the row a unit's panel adds for each battle the unit is in
(`FINDINGS-unitpanel.md`, row 11 of its table), made from the window **`combat_entry`** of
`interface/single_unitpanel.gui` by the constructor at `0x756B90`, which keeps the battle
(`+0x28`) and the unit (`+0x2C`).

`CCombatEntry::Update` (`0x756D60`, slot 9 of its second table) does nothing unless the battle is
still one of the unit's (`CUnit +0x114`, or `+0x110`) and `CCombat::IsLive` (`0x56E700`, slot 9)
says so - both sides with a country and a unit, no country of either side an enemy of its own
side, and every country of each an enemy of **at least one** of the other side's. That last is
`CountryNodes_AnyEnemyOf` (`0x5186A0`): a war in the two countries' status, or either of them `REB`;
an undeclared war does not count. It is also the test that ends a battle when its war does
(`FINDINGS-war.md`, A.9). Then:

| element | what it is given |
| --- | --- |
| `desc` | the battle's name |
| `progress` | the attacker's share as a whole number from 0 to 100, exactly as the window's bar |
| `attacker_flag` | the first of the attacker's countries; left alone where it has none |
| `defender_flag` | the first of the defender's countries; with none, the controller of the battle's province |

`CCombatEntry::OnClick` (`0x757020`, slot 4), under the same two conditions: clears the selection
(the screen's slot 43 with 0), **selects the battle** (slot 38, with the battle's `CSelectable`) -
which is what brings the window up, by section 1 - and centres the map on the battle's province.
`CCombatEntry::BuildTooltip` (`0x7572E0`, slot 13) lists the attacker's units, the text
`COMB_TT_VS`, and the defender's.

## 9. The marker on the map

`FINDINGS-gui.md`, sections 6 and 7, has what the marker is - two billboards, `combat_status` and
`combat_status_close` of `interface/mapitems.gfx`, three frames each, made the first time
`CCombat::UpdateCombatStatusWindow` runs for a battle **the player has a country in**, and freed
with the battle - and how it is placed and turned. Read again here for what that write-up left
open:

- **Which battles, and from when** (read on 2026-10-10, from the tail of `CCombat::Tick`,
  `0x56EBE0`). The call is the last thing in the block that asks each side whether it has lost,
  so it is not reached before the battle's **fourth hour** (`duration > 3`, the count already
  added to this hour) and never for a convoy battle; and it is made only where slot 8 says the
  battle is **no bombing**, its kind is **neither 3 nor 2**, and the player is among the
  defender's countries or the attacker's. `findRefs.py --callers 0x57BD70` gives that one call
  in the image. So **the marker is a land battle's alone**: a battle at sea, a battle in the
  air and a bombing have none, and a land battle has none in its first three hours. Section 14
  has what the map shows of the others.
- **The frame**, from the listing of `0x57C1E7..0x57C296`. The player's id is looked for among the
  **defender's** countries:

  | the attacker's share | the player is not defending | the player is defending |
  | --- | --- | --- |
  | above 660 | 0 | 2 |
  | above 330 | 1 | 1 |
  | otherwise | 2 | 0 |

  The picture `gfx/mapitems/combat_status.dds` is green, yellow, red from the left, so **frame 0
  says it goes well for the player** and 2 that it goes badly. Both billboards take the same
  frame.
- **The number**: `FormatFixedPoint(share * 100000 / 1000, 0)` - the share as a percentage with
  **no decimals**. That write-up's "66.000" was the figure before it is formatted.
- **Where**: half way between the place of the attacker's first unit and the defender's first
  unit (each unit's slot 30). The marker is hung on the battle's province, which is why the
  routine hands it half the difference and not the middle itself. Both sentences are read (`FINDINGS-billboardfx.md` 3). The marker is hung on the province's anchor and stands at the
anchor plus half the defender-to-attacker vector, **at height 0**: the hanging's 1.0 raise is overwritten at every call.
- **Which way it points**: the heading (`CUnit +0x104`) of the attacker's first unit, stored as −(h + π) by
  CBillboardObject::SetRotation (`FINDINGS-billboardfx.md` 2).

**The arrow of a unit that attacks** is the `attackArrow` of `interface/arrows.gfx`, drawn as
every selected unit's arrow is (`FINDINGS-movement.md`, section 10). What picks it is
`CUnit::IsNextProvinceEnemyHeld` (`0x5C5B20`, the unit in EAX): the unit has a path, the first
province of it has a controller, and that controller is an enemy of the unit's owner
(`CCountry::IsEnemy`). **Whether anybody stands there does not come into it**: a walk into
undefended enemy ground has the attack's arrow too.

**What a click on the marker does was not read.** Each billboard is entered in a table of the
map's objects by the battle's province (`0x640CA0`), which is presumably how a click finds the
battle; by section 1 selecting the battle is all it would take to open the window.

## 10. The share

`CCombat::GetAttackerStrengthShare` is `a * 1000 / (a + d)`, each sum at least 1
(`FINDINGS-combat3.md`). The sums are `CCombatant::SumSubUnitStrength`, whose land arm, read off
the listing of `0x566334..0x566434`, is for every brigade of **every unit of the side, on the
front or not**:

    b = organisation * strength / 1000
    p = (unit.attack_b * unit.attack_product / 1000) * (unit.defend_b * unit.defend_product / 1000) / 1000
    s = (soft_attack + hard_attack + (the side attacks ? toughness : defensiveness)) * 1000 / 10000
    if s > 1000:  p = p * s / 1000
    sum += b * p / 1000

`attack_product` and `defend_product` are the unit's two products of the hour's modifiers
(`CUnit +0xEC`, `+0xF0`); `attack_b` and `defend_b` (`+0xF4`, `+0xF8`) are set to 1000 with them
and nothing read for a land battle changes them. The three figures of `s` are the brigade's own
definition's. **Both products go in for both sides**, so a unit's defence modifiers count for it
when it attacks.

This is a figure for the player and nothing else: it is worked out only for a battle the player
has a country in (`FINDINGS-slot11.md`), and by section 3 the window works the modifiers out again
before it asks for it.

## 11. Tactics

`FINDINGS-landbattle.md`, section 5, has when they are picked and what four figures of a battle
they fill. This is the rest.

**A `CCombatTactic`** is `0xDC` bytes, loaded by `LoadCombatTactics` from
`common/combat_tactics.txt`, one for each block, into a list whose **entry 0 is a
`CNullCombatTactic`** made by the loader - so the first tactic of the file is number 1.

| offset | key | |
| --- | --- | --- |
| `+0x08` | the block's name | |
| `+0x40` | `countered_by` | the name, as read |
| `+0x5C` | `picture` | |
| `+0x78` | | the number of the tactic `countered_by` names, looked up when the whole file is in; 0 for none. A name that is no tactic is logged |
| `+0x80` | | the tactic's own number |
| `+0x84` | `aggressiveness` | |
| `+0x88` | `base` | |
| `+0x8C` | `trigger` | |
| `+0xCC` | `combat_width` | |
| `+0xD0` | `attacker` | |
| `+0xD4` | `defender` | |
| `+0xD8` | `movement_speed` | |

The six numbers are fixed point, so `base = 15` is 15000. Any other key is logged as
`Unknown combat tactic effect`.

**This corrects `FINDINGS-landbattle.md` and the record on which of `+0x78` and `+0x80` is
which.** They had `+0x80` for `countered_by`. `+0x80` is the tactic's own number: it is what the
loader copies *into* another tactic's `+0x78`, what the tooltip looks other tactics up by, and
what indexes the country's table of bonuses below. So tactic A **counters** tactic B where
`A +0x80 == B +0x78`, and `CCombat::SumTacticEffects` leaves out a side's tactic where **the other
side's `+0x80` equals its `+0x78`** - the same rule that write-up states in words, with the two
offsets the other way round.

**`CCombatant::PickTactic`** (`0x5649A0`: the side, an aggressiveness, the number of a tactic to
favour, and a difference in skill), for each tactic from number 1:

    weight = 0
    if the tactic is a real one (slot 7) and its trigger holds for this side:
        weight = country.tactic_bonus[number] + base
        if number == favoured:
            weight = weight * (1000 + INITIATIVE_PICK_COUNTER_ADVANTAGE_FACTOR * skill difference) / 1000
        d = |aggressiveness - the tactic's aggressiveness|, held between 0 and 1000
        weight = weight * (1000 - d * AGGRESSIVNESS_SELECTION_IMPACT / 1000) / 1000

`country` is the first of the side's countries and `tactic_bonus` the table at `+0x24` of its
technology status, indexed by the tactic's number. The skill difference is a whole number and is
taken as that many units (`floor((d + 0.0005) * 1000)`).

Then **one draw of the game's generator** `r`, as a signed number: with `total` the sum of the
weights above 0, the tactic picked is the first whose running sum of those weights is above
`r % total`. A draw below 0 has a remainder that is not above 0, so it picks the first tactic with
any weight. Where nothing has weight the side has no tactic.

**The routine makes two draws**, not one: before the weights it builds the scope the triggers are
judged in, and that takes a draw for the scope's own seed. So a pick of both sides is four.

**Who picks first** (`CCombat::PickTactics`, re-read): each side's leader gives a skill and, where
he has a unit, an aggressiveness (`CUnit::GetAggressiveness`, `0x5D3F10`: the first unit from his
own upward with an active plan gives -1000, -500, 0, 500 or 1000 by its stance 0 to 4; with none,
the first unit upward with an aggression of its own gives that; else 0). The side with **less**
skill picks first, favouring nothing; the other then picks **favouring the tactic that counters
the first's** - the first's `+0x78` - with the difference in skill. Equal skill: the attacker
first, the defender second, favouring nothing.

**The conditions a tactic's `trigger` is made of** that belong to a battle - each judged on the
side that is picking (`+0x40` of the scope):

| key | class | true when |
| --- | --- | --- |
| `is_attacker` | `CIsAttackerTrigger` | the side's `is_attacker` is the value |
| `frontage_full` | `CFrontageFullTrigger` | for `yes`: the battle's width less the widths of the side's front is **below 0** (`CLandCombatant::HasRoomOnFront`, `0x56BDF0`, says no) |
| `reserves` | `CReservesTrigger` | for `yes`: the side has a unit in reserve (`+0xC8` above 0) |
| `skill_advantage` | `CSkillAdvantageTrigger` | the side's leader's skill less the other side's is at least the value |
| `skill` | `CSkillTrigger` | the side's leader's skill is at least the value |
| `has_armour_unit` | `CCombatHasArmourUnitTrigger` | for `yes`: a unit **on the side's front** has a brigade whose type is `is_armor` (`CSubUnitDefinition +0x34`) |

`frontage_full`, `reserves` and `has_armour_unit` are false outright for a side that is not a land
side (`CCombatant` slot 6). `trait`, `CTraitTrigger`, was not read.

**A technology names a tactic at its own top level**: `CTechStatistics::LoadKey` keeps any key it
does not know that begins `tactic_`, with its number, in a list at `+0x1E8`. **How that reaches
the country's table was not read**; that each level of the technology adds it once is what every
other figure of a technology does, and is `inferred` here.

**A tactic's own text** (`CCombatTactic::BuildTooltip`, `0x439830`): its four figures where they
are not 0 (`CCombatTactic::BuildEffectsText`, `0x438C10`: `COMEV_COMBATWIDTH`,
`COMEV_DAMAGE_ATTACKER`, `COMEV_DAMAGE_DEFENDER`, `COMEV_MOVEMENTSPEED`), then
`TACTIC_COUNTERED_BY` with the name of the tactic at `+0x78`, then `TACTIC_COUNTERS` and every
tactic whose `+0x78` is this one's number.

## 12. The naval side

Read on 2026-10-10 for the rewrite's sea battle on screen; sections 2 to 4 said only what its
elements are called.

**`CCombatView::UpdateSide`, the naval arm** (`0x732F1F`..`0x733190`, the battle's slot 11
answering 2):

- **`positioning`**: `FormatFixedPoint(side.positioning * 100000 / 1000, 1)` and a `%` - the
  side's positioning (`CNavalCombatant`) as a percentage with one decimal.
- **`ships_label`**: the two bytes `A7 59` (the colour escape for yellow, at `0x15B5C54`), the
  count of the side's ships, the three bytes `A7 57 20` (white, and a space; `0x15C73CC`), and the
  text `SHIPS_LABEL`. The count is `CUnitList::CountSubUnits` (`0x5D6330`, the list in EAX): for
  each unit its sub units - the list's own count for a unit that is no fleet, the nodes counted
  for one that is.
- **The list `ships`**: where it has as many entries as that count and every entry's ship is still
  on a unit of the side, each entry is only refreshed (its slot 8); otherwise the list is emptied
  and a `CShipOption` made for every ship of every unit of the side, **in the side's order of
  units and each unit's order of ships**.

Then the leader and the shield, as section 4 has them for every kind; a naval side has no
tactic and no initiative marker.

**`CShipOption::CShipOption`** (`0x7273C0`; `0x58` bytes), a list entry made from the window
**`ship_l_option`** for the attacker's side and **`ship_r_option`** for the defender's; it keeps
a reference to the ship (`+0x28`), the battle (`+0x50`) and whether its side attacks (`+0x54`).

| element | what it is given |
| --- | --- |
| `name` | the ship's name (its slot 8) |
| `ship_icon` | the sprite `GFX_navalcombat_` + `l_` or `r_` by the side + the key of the ship's definition, **where a sprite of that name exists**; without one the icon keeps the sprite the file gives it |

and then its **`CShipOption::Update`** (`0x7277B0`, slot 8), which is also what a refresh calls;
the entry's group is `navy_option`.

| element | what it is given |
| --- | --- |
| `str_bar` | `strength * 1000 / GetMaxStrength`, as a whole number of hundredths |
| `org_bar` | `organisation * 1000 /` the definition's `max_organisation` (`+0xF0`), the same |
| `ship_icon`, its place | below |
| `ship_icon`, its frame | by whether the ship's remembered target (`CSubUnit +0xB8`, resolved by `0x5ABD70`) still exists: the attacker's 2 with a target and 1 with none, **the defender's 1 with a target and 2 with none** |

**Where the picture stands** (`0x7279B5`..`0x727B40`). With `W` the entry window's width (its
slot 24), `w` the icon's (the icon's slot 61) and `x0` the entry window's own place (slot 15 of
the object at its `+0x18`):

    t = min(current_distance / 1000.0 / 40.0, 1.0)        the doubles 1000.0 (0x160A300) and
                                                          40.0 (0x160A2F8), the float 1.0 (0x171DBAC)
    o = (int)(t * (W - w))
    the defender's:  x = x0 + o - 19
    the attacker's:  x = W + (x0 - o - w) + 19
    y is left as it was

So **each row is a scale of the ship's distance**, nothing at the end nearer the middle of the
battle's window and forty or more at the far end, and both sides' pictures are put nineteen past
their near end towards the middle. The two sides' sprites are different pictures - a ship seen
from the one side and from the other - which is presumably why their two frames are used the
other way round; what the frames show was not looked at.

**The share** for a naval battle - `CCombatant::SumSubUnitStrength`'s other arm, read from the
decompiled C: for every ship of every unit of the side,

    sum += (organisation * strength / 1000) * (defend_product * attack_product / 1000) / 1000

with the **ship's own** two products (`CSubUnit +0x54`, `+0x50`) and nothing of its definition.

Section 3 already has the rest of what differs for a naval battle: `combat_naval_bg` shown and
`combat_terrain` hidden, `combat_attack_indicator` hidden, the retreat button enabled by
`CNavalCombat::MayLeave` - not in the battle's first four rounds - and the window gone when
either side has no unit.

**Corrected 2026-10-10: a battle at sea has no marker.** This section ended "the marker of
section 9 is the base class's and is the same for a battle at sea". The routine is the base
class's, but its one caller leaves out kinds 2 and 3 and every bombing - section 9.

## 13. The air side, and a bombing's

Read on 2026-10-10 for the rewrite's air combat on screen. An air battle (kind 3) and a bombing
(kinds 4 to 6, slot 8) both take the side window **`air_combat_side`**, twice, the background
`combat_air_bg`, no picture of the ground and no arrow between tactics. The retreat button is
always enabled: slot 12 is the shared "true" for `CAirCombat` and for the three bombings.

**`CCombatView::UpdateSide`, the air arm** (`0x733285`..`0x73360A`):

- **`planes_label`**: the two bytes of yellow, `CUnitList::CountSubUnits` of the side's units,
  white and a space, and the text `PLANES_LABEL` - as `ships_label` is made.
- **The list `planes`**: where it has as many rows as `CUnitList::SumSubUnitCounts` (`0x5D6670`,
  each unit's own count added up) and every row's sub unit still resolves
  (`CWingOption::GetSubUnit`, `0x72E650`) and is on a unit of the side, each row is only
  refreshed (its slot 8); otherwise the list is emptied and a `CWingOption` made for every sub
  unit of every unit, **in the side's order of units and each unit's order of sub units**.

**The bombing arm** (`0x73360F`..`0x733DCA`):

- **`planes_label`**: the attacker's as above; **the defender's is set to nothing**.
- **The defender's list has more than units in it.** Where the attacker has a unit, with
  `order` the order of the attacker's **first** unit and `province` the battle's:

      for each building of the game's list, in its order:
          the building's slot 8 (which was not identified), and order's slot 30 (bombs this building),
          and the province has built any of it (its building's +0x20 above 0)   ->  a row
      for each good from 0 to 6:
          order's slot 31 (bombs stockpiles of this good)                        ->  a row of what is held
          order's slot 32 (bombs production of this good)
          and the province can make any (CMapProvince +0x294 + good * 4 above 0) ->  a row of what is made

  and then, as the attacker's list has alone, a row for every sub unit of every unit of the side.
- The list is filled again when its number of rows is not that number, when a row is no longer
  there (`CWingOption::IsStillThere`, `0x72E690`: a sub unit's row by its id, a building's by
  slot 8 of its definition, a good's always), when a row's sub unit is on no unit of the side,
  or when the routine's last argument - the constructor's "first" - is set.

Then the leader and the shield, as section 4 has them for every kind; neither kind has a tactic.

**`CWingOption::CWingOption`** (`0x72C160`; `0x44` bytes), a list entry made from the window
**`wing_option`**. It keeps the id of a sub unit (`+0x28`), a building of the province (`+0x30`),
a good made (`+0x34`) and a good held (`+0x38`) - 7 for neither - the province (`+0x3C`) and the
battle (`+0x40`), and is one of four things:

| the row stands for | `name` | the picture |
| --- | --- | --- |
| a sub unit | its name (slot 8) | `counter_type` takes the sprite `GFX_counter_` + the key of its definition, **where a sprite of that name exists**; `produce` and `pool` hidden |
| a building | the building's name (slot 6 of its definition) | `counter_type` takes `icon_build_` + the building's key, where there is such a sprite; `produce` and `pool` hidden |
| a good held | the good's name | `pool` takes the frame good + 1; `counter_type` is left as the file gives it |
| a good made | the good's name | `produce` takes the frame good + 1; `counter_type` likewise |

A good's name is `GoodName` (`0x523860`): the text whose key is `SUPPLIES_IRO`, `FUEL_IRO`,
`MONEY_IRO`, `CRUDE_OIL_IRO`, `METAL_IRO`, `ENERGY_IRO` or `RAREMAT_IRO` for goods 0 to 6 (the
table at `0x170AF54`). The entry's group is `wing_option`.

**`CWingOption::Update`** (`0x72C950`, slot 8), each bar a whole number of hundredths:

| the row stands for | `str_bar` | hidden |
| --- | --- | --- |
| a sub unit | strength * 1000 / its full strength (slot 12); and `org_bar` is organisation * 1000 / the definition's `max_organisation` | `produce`, `pool` |
| a building | its present level (`+0x24`) * 1000 / its built level (`+0x20`) | `org_bar`, `produce`, `pool` |
| a good held | the province's pool of it (`CMapProvince +0x164 + good * 4`) * 1000 / **200000** - full at two hundred | `org_bar`, `produce` |
| a good made | what the province makes of it now (`+0x270 + good * 4`) * 1000 / the most it can make (`+0x294 + good * 4`) | `org_bar`, `pool` |

So a strategic bombing's window shows the factory, the anti-aircraft guns and the rest wearing
down as bars, beside the wings that do it. **The rows are by the first bomber's order**: a
second unit under another order adds nothing to the list.

**The share** behind the bar is section 10's for every kind, and it is taken **sub unit by sub
unit**: `CCombatant::SumSubUnitStrength` asks each sub unit's slot 9 and gives a land one the
land arm - its unit's products and a tenth of its arms - and a ship or a wing its own two
products and nothing else. So the regiments of a division under bombs are worth what they are
in a land battle, and a side with no unit is worth the least there is, 1.

**The row in a unit's panel** (section 8) is made for a unit's bombing as for its battles. Slot 9 is the
shared "true" for `CGroundBombing` alone, the bombing of a province's buildings, so its row is written
for as long as the bombing is the unit's; `CLandBombing` and `CNavalBombing` hold `CCombat::IsLive`
(`vtable.py --holding 0x56E700`), so theirs is written while the two sides are at war. Its name is `BOMBING_OF` and the province.

## 14. What the map shows of a battle that is not on land

Read on 2026-10-10. With no marker of their own (section 9), an air battle and a bombing are on
the map only **after they are over, and only in the air map mode** - mode 18, `mapmode_15` of
`FINDINGS-mapmode.md`. `CInGameIdler::DailyUpdate` (`0x661CA0`) calls **`UpdateAirMapIcons`**
(`0x86A1E0`) in that mode, as it calls the supply colours in mode 4; the routine has two more
callers (`0x66801A`, `0x678A20`) that were not read.

It goes through **the combat manager's list of finished battles** (`FINDINGS-combat.md`) and
keeps three counts for every province. For each entry of kind 3 or of kinds 4 to 6, by the
entry's province:

    ours  =  the player owns the province, or controls it, or is the entry's defender
          or the entry's defender is a country other than REB, and
                 is on the player's side (CCountry::IsSameSide)
                 or is the player's co-belligerent and no enemy of the player's
    if ours:                              a bombing counts as "bombed us", an air battle as an air battle
    else if the player is the entry's attacker
         or the attacker passes CCountry::CanOperateIn
         or the entry's defender is the player's enemy:
                                          a bombing counts as "bombed them", an air battle as an air battle
    else:                                 the entry is left out

Then for every province three billboards of `interface/mapitems.gfx`, each made when its count
is above 0 and destroyed when it is not:

| count | type | routine | vector given to its slot 33 |
| --- | --- | --- | --- |
| bombed us | `air_bombed_us_icon` | `ShowBombedUsIcon` (`0x642690`) | (0, 3, 3) |
| bombed them | `air_bombed_them_icon` | `ShowBombedThemIcon` (`0x6427F0`) | (0, 3, -3) |
| air battles | `air_battle_icon` | `ShowAirBattleIcon` (`0x642530`) | (3, 3, 0) |

What slot 33 does with the vector was not read; the three differ so that the icons of one
province do not lie on one another. The routine then goes on to two more icons of each land
province, by the levels of two of its buildings (`CMapProvince +0x304`, `+0x308`) - the level
for a province the player knows better than 1, and otherwise only whether there is one.

The naval mode, 19, has its own routine (`0x86A6F0`) and its own icons -
`naval_convoy_sunk_icon`, `naval_raider_attacked_icon` and their two fellows - which were not
read. `airnaval_combat_icon` is declared in the file and named nowhere in the image.

*Corrected 2026-10-11: the last line of the test read "or exists and is no enemy of the
player's". The byte it tests is the player's diplomacy status with the defender, `+0x58`,
`co_belligerent`, not anything of the defender's own. The rest of the mode - its colours, its
tooltip, the circles of `0x86AD60`, the large air base and anti-aircraft pictures, and how long an
entry stays on the list (a week) - was read that day: `FINDINGS-airmap.md`.*

## 15. What the window hides of a unit the player knows little of

*Read 2026-11-13 from the listing, for OpenHOI3, after a screenshot of the original showed question
marks on an enemy's entries. Static only; addresses virtual, the record holds rvas.*

**The rules**

1. **The player's knowledge of a unit is `CUnit +0x1F8`, `intel_level`** - the figure the map's
   counters use (`FINDINGS-counters.md`, section 5): 9 for the player's own units, his faction's and
   his allies' (`CUnit_IsSeenAsOwnBy`), otherwise the player's intelligence on **the province the unit
   stands in**, rewritten when it enters a province and every hour. A defender's units stand in the
   battle's province; an attacker's in the provinces they attack from, which is what their `location`
   shows, so the attacker's side is judged by those (*inferred* from where an attacker stands,
   `FINDINGS-landbattle.md`). `confirmed` for the field.
2. **One element changes, at one threshold.** A land unit's entry (`division_option`) takes the type
   picture `GFX_counter_` + its first brigade's type's key only where `intel_level` is **3 or more** and
   it has a brigade with a type; otherwise **`GFX_counter_unknown`** - Their Finest Hour's
   `interface/counters.gfx` points it at `gfx/mapitems/counters/unknown.dds`, a counter box with a "?".
   Signed, `< 3`; **the 3 is an immediate, not a define**. The picture is moddable; where a mod
   declares no sprite of the computed name, the file's `GFX_temp_unit_icon` stays. `confirmed`
3. **Nothing else in the entry is masked.** `name`, `str_bar`, `org_bar`, `location`, `unit_cw_strip`
   and `combat_unit_bg` are written whatever the intel level. **No element of the battle window writes
   `???` or `?`**; the map counter's other gates (under 2 not drawn, under 5 the name `???`, under 7 the
   figures `?`) have no counterpart here. `confirmed`, with the caveat below.
4. **The picture is fixed when the entry is made.** Only the constructor sets it; `CUnitOption::Update`
   never touches it, so it changes only when the list is rebuilt (section 4) or the window opened again.
   `confirmed`
5. **Both sides alike, and anyone not a friend**: the constructor does not ask whether its side attacks;
   own, faction and allied units are at 9; a co-belligerent who is no ally is judged by its province.
   `confirmed` for the code.
6. **Land battles only.** A ship's entry takes `GFX_navalcombat_` + side + its definition's key and a
   wing's `GFX_counter_` + its definition's key, neither testing the intel level: sea, air and bombing
   windows show every ship and wing as it is. `confirmed`
7. **The tooltip is not changed** - over any element of an entry, the "?" picture included, it is the
   full one of `FINDINGS-battletooltips.md`; the ship, wing and reserve tooltips likewise. `confirmed`,
   with the same caveat.
8. **A battle's row in a unit's panel does the same**: its tooltip's `@TAG £key name` takes the key
   `unknown` for a land unit under 3 or with no brigade with a type, so the inline counter is the "?"
   box; the tag and name are still written; ships and wings are not gated. `confirmed`
9. **The default key is the string `unknown`**: a static std::string, empty in the file and set at
   start-up by a CRT initialiser. Every "first brigade's type, else the default" fallback in the image
   uses it, so the map's `GFX_small_counter_unknown` and `GFX_map_counter_unknown`
   (`FINDINGS-counters.md`, section 4, "run-time value not read") are what an unknown unit's map
   counters show. `confirmed`

**Evidence**

- `CUnitOption::CUnitOption` (`0x729570`, rva `0x329570`): the unit is the second stack argument (`mov
  esi,[ebp+0xC]` at `0x729611`). `0x729668 cmp dword ptr [esi+0x1F8],3; jl 0x72968B`; `cmp [esi+0x40],0;
  jle` (brigade count); the first node `[esi+0x38]`, its data, `[data+0x58]` (the type), `+8` (its key);
  else `0x72968B mov eax,0x170D858`. Joined to `GFX_counter_` (`0x729647`), looked up in the sprite
  database (`0x729749 call 0x9C7D60`), given to `counter_type` only where found (`0x729750 je`). Byte for
  byte the shape of `CUnit_GetCounterTypeKey` (`0x5BDB60`), inlined: nothing in the combat view calls it.
  `name` (`0x7298AD..0x7298E5`) is the unit's slot 7, `0x5C47A0`, a plain copy of `+0x16C`.
- `CUnitOption::Update` (`0x7299B0`): a cfg walk of 317 instructions to `0x729D32` finds no operand with
  displacement `0x1F8`; its indirect calls are the unit's slots 23 and 20 (`0x5C6520`, `0x5C6580`,
  neither reading `0x1F8`), the province's name slot and window slots `+0x44`/`+0x48`.
- **The sweep.** A cfg walk of every combat-view entry routine and its direct callees - the constructor,
  `Update`, `CCombatView::BuildUnitTooltip` (`0x729D40`), the reserve, ship and wing tooltips
  (`0x72BD70`, `0x727CD0`, `0x72D100`), `CShipOption` (`0x7273C0`, `0x7277B0`) and `CWingOption`
  (`0x72C160`, `0x72C950`), `CCombatView::FillUnitList`, `UpdateSide` and `BuildTooltip` (`0x732440`,
  `0x7325E0`, `0x731120`) - found **one** read of `0x1F8`, the one above, and no call to the intel-gated
  helpers `0x5BDB60`, `0x5BE500` (the `???` name), `0x84AD10`/`0x84AEB0` or `0x5D37D0`
  (`IsSeenAsOwnBy`). **Positive control:** the walk of `FillUnitList` finds the known read through its
  callee; a linear disassembly of `0x727000..0x735000` found it and one other, at `0x734B64`, in the order
  of battle browser's neighbourhood. No `???` or `?` literal is pushed anywhere in that range.
- `CombatSide_UnitNames` (`0x56F690`): `0x56F7D7 cmp dword ptr [edi+0x1F8],3; jl 0x56F7FA` ... `mov
  ecx,0x170D858`, pushed in place of the type key at `0x56F808`. No second read to `0x5703DC`, so the
  fleet and air arm is ungated.
- **The default key.** `0xCC4510`: `push 7; push 0x15C80A8; mov ecx,0x170D858; call 0x40A160; push
  0xD22A60; call 0xB95F84; ret` - `unknown\0`, the std::string assign, atexit and the destructor; its
  address appears once in `.rdata`, at `0xD4022C`, in the CRT initialiser table; the file bytes at
  `0x170D858` are an empty SSO string. Of 22 references to `0x170D858` in `.text`, one is that store, two
  the destructor and 19 fallbacks of the same shape; three were read.
- The install: `tfh/interface/counters.gfx` and the base game's declare `GFX_counter_unknown`,
  `GFX_map_counter_unknown` and `GFX_small_counter_unknown`, BlackICE's too; its `combat.gui` keeps
  `counter_type` at (-12,-12) beside `name` at (38,5).

*Checked by the collecting session the same day off the bytes: `0x729668 cmp [esi+0x1F8],3; jl
0x72968B` ... `0x72968B mov eax,0x170D858`, `0x56F7D7` the same, and `0xCC4510` pushing `'unknown'`.*

**Not established**

- Virtual calls were spot-checked, not all followed; an intel test reached only through one would be
  missed. The cheap check is a running game: an enemy unit under 3 in a battle should show the "?" box
  with its real name beside it.
- How often a province an attacker stands in or a defender holds is under 3 for the player.
- The other 16 users of `g_UnknownCounterKey`; each presumably a counter or text icon under the same rule.
- Whether a co-belligerent that is no ally is in practice ever shown as unknown.

## What was not read, and what is not established

- **What a click on the marker does**, and the two small button handlers (`0x734710`,
  `0x734720`).
- **The object at `CInGameIdler +0x1CC0`** that opening a battle hides.
- **How a technology's `tactic_` figures reach the country's table**, and `CTraitTrigger`.
- The tooltip at `0x72BD70`, and everything a tooltip writes - a ship entry's and a wing
  entry's own among them.
- **The air map mode** beyond its three icons, and the naval mode's icons: section 14.
- **What the two frames of a ship's picture show**, and the ship entry's button handler.
- **The second pair of multipliers** (`CUnit +0xF4`, `+0xF8`): reset to 1000 with the products
  and read by the share and by `FireUnit`; no writer of any other value was found in what was
  read for land battles, and none was looked for elsewhere.
- Nothing here was watched in a running game. The maintainer's screenshot of 2026-10-09 agrees
  with it as far as it goes: a title of "Battle of" and the province, a bar with a small first
  part beside a marker reading 6, a width of 10, "1 units, 3 width." over each front and
  "0 units in reserve." under it, and a tactic's name over each side.
