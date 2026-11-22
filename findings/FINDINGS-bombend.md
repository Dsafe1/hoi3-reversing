# FINDINGS-bombend.md: the report when a bombing ends

*Read 2026-11-22 from the install's `hoi3_tfh.exe`. Addresses are virtual (image base `0x400000`) unless marked rva. No `Patch_*` site is near this function (trap 19).*

**Synopsis.** `CBomberCombatant::ReportBombingEnd` (rva `0x15E030`, VA `0x55E030` to the bare `ret` at `0x55FDEC`, 0x1DC0 bytes) is slot 10 of `CBomberCombatant`. It builds one damage text, tells the local player `BOMBENDTHEM` or `BOMBENDUS` or nothing, hands the side to the strategic-warfare tally and disposes of spent rockets. Read whole, every instruction from the entry.

## 1. Who calls it, and on which side

`CCombat::End` (rva `0x17AB00`) calls slot 10 of both sides. `vtable.py` over the combatant family: slot 10 is the shared empty stub `0xABF890` (a single `ret`) on `CCombatant`, `CGroundTargetCombatant`, `CLandTargetCombatant`, `CNavalTargetCombatant`, `CLandCombatant`, `CAirCombatant` and `CNavalCombatant`; `0x55E030` is held by `CBomberCombatant` slot 10 alone (`vtable.py --holding`). **So the bombed side's call does nothing and both messages come from the bombers' call.** *confirmed.*

## 2. Early outs (`0x55E051`-`0x55E074`)

Straight to the epilogue, with no message, no tally and no rocket disposal, where:

1. the combat is a convoy raid's (`this->combat` +0x3C, then `CCombat +0x2B` not nought); or
2. this side's `countries` list is empty (count at `CCombatant +0x5C`; the record says this list is emptied on a beaten side, which was not re-read here); or
3. this side's `units` list is empty (count at `+0x48`).

*confirmed.*

## 3. The variables, in order

At `0x55E07A` the tag of **the first country on this side's `countries` list** (`+0x54` head node; letters, then id) is kept at `[esp+0xB8]`. It is "the attacker" for everything below.

The list the variables go on is `CCountry::BuildMessageVariables(country)` for **the local player's country** (`CGameState +0xC34` indexing the country array at `[0x1A855A4]+0x16C`). It is made at `0x55E131`, before any test of whether the player is involved. That function clears and refills the country's own list, so every bombing's end does that to the player's list. *confirmed.*

Appended at the tail, each as a 0x44-byte node copied from a `{key, value}` pair (`StringPair_Construct`, VA `0x42F070`):

| key | value | where |
| --- | --- | --- |
| `PROV` | the name of the combat's province (`CCombat +0x18`; `CProvince@8` slot 7, `GetName`) | `0x55E13A`-`0x55E197` |
| `ATTACKER` | `CountryNameOfTag` of the first bomber country | `0x55E28A`-`0x55E2D9` |
| `ATTACKER_ADJ` | `CountryAdjectiveOfTag` of the same | `0x55E3CC`-`0x55E41B` |
| `ORDER` | `COrder::GetNameKey` (slot 6) of the order (`CUnit +0xB0`) of **the first unit on this side's `units` list** (`+0x40` head) | `0x55E52A`-`0x55E587` |
| `DAMAGE` | the damage text, section 4 | `0x55F628`-`0x55F663` |
| `DAMAGE_SHORT` | **the same string**, section 5 | `0x55F6ED`-`0x55F728` |

`ORDER`'s value is a localisation *key* (`STRAT_BOMB`, `LOG_BOMB`, `AIRFIELD_BOMB`, `INSTALLATION_BOMB`, `GROUNDATTACK_BOMB`, `INTERDICT_BOMB`, `PORTSTRIKE_BOMB`, `NAVALSTRIKE_BOMB`, ... by `OrderMissionIndexToKey`). It shows as the mission's name because a message's texts look every value up as a key (`FINDINGS-messageshow.md`, section 3). *confirmed.* The same order object is kept at `[esp+0x2C]` and asked three more questions below.

## 4. The damage text

One `std::string` at `[esp+0xC0]`. Each line is `GetText(key)`, its replacements, `CInternationalizedText::Render` with the sixteen bytes of colours at game settings `+0x6C`, and an append. In this order:

**4.1 Buildings** (`0x55E680`-`0x55E9BA`). For `i` from 0 to the building database's count (its vector at `+0xC`/`+0x10`), where `buildings_destroyed[i]` (`+0x10B4`) is not nought:
`BOMB_DAMAGE_BUILDING` with `NAME` = the building's display name (`CBuilding` slot 6, a copy of `+0x38`) and `SIZE` = `FormatFixedPoint(figure, 3)`; then one line feed (`0x15B57D0` = `0A`).

**4.2 Stockpile** (`0x55E9BF`-`0x55EC50`). For good `g` from 0 to 6 (supplies, fuel, money, crude oil, metal, energy, rare materials), where `stockpile_destroyed[g]` (`+0x10C4`) is not nought:
`BOMB_DAMAGE_STOCKPILE` with `NAME` = `GoodName(g)` and `SIZE` = `FormatFixedPoint(figure, 3)`; then a line feed.

**4.3 Production** (`0x55EC56`-`0x55EF6A`). The same over `production_destroyed[g]` (`+0x10D4`): `BOMB_DAMAGE_PRODUCTION`, `NAME`, `SIZE`; then a line feed.

`FormatFixedPoint(v, 3)` is `v / 1000` with three decimals, truncated, no thousands separator (its record). These three run whatever the order is. The test is "not nought", so a negative figure would also be listed.

**4.4 The rescale** (`0x55EF70`-`0x55EF91`), always, before any test:

    strength_damage_dealt (+0x10E4) = strength_damage_dealt * k_thousandths_10_combat / 1000

a 64-bit signed product through `__alldiv`, truncated toward nought, **written back**. `k_thousandths_10_combat` (`0x1A88104`) is the compiled-in 10, not a define. So the field holds a hundredth of what it held. *confirmed*, as the record said.

**4.5 The last line - exactly one of these, and no line feed after it** (`0x55EF97`-`0x55F3FA`):

    if rescaled != 0 and order.slot28():        BOMB_DAMAGE_MEN,  SIZE = FormatMen(rescaled)
    else if not order.slot27():                 nothing
    else if this side's sunk list is not empty: BOMB_SINK_SHIP,   SUNK = SunkShipList_Describe(list)
    else if rescaled != 0:                      BOMB_DAMAGING_SHIPS
    else:                                       nothing

- Slot 28 (`GoesForLandUnits`) is `ReturnTrue` on `CGroundAttackOrder` and `CAirInterdictionOrder` only. Slot 27 (`GoesForShips`) is `ReturnTrue` on `CNavalStrikeOrder`, `CPortStrikeOrder` and `CCarrierProtection` only (`vtable.py` over all 33 order classes). **The men line's condition is the bombers' own first unit's order, not anything on the other side.** *confirmed.*
- The sunk list is the *bombers'* side's (`CCombatant +0x28`, count `+0x30`), where `CBomberCombatant::FireUnit` puts a ship its bombs finish.
- **The men figure.** `FormatMen(x)` is `trunc(float(x / 1000.0) * 100.0f)` in single precision, then its usual grouping (as it is under 1000; thousands, comma and three padded digits under 100,000; `K`; `M`). With `x` already a hundredth of the damage dealt, the figure is **the strength dealt in whole points**: 46.039 dealt (46039) rescales to 460 and reads `46`. Less than 0.1 strength dealt rescales to nought, giving no men line and no "Damaging ships" line.
- **`SUNK`** (`SunkShipList_Describe`, VA `0x56F370`): for each ship of the list in order, a line feed, `@` and the owner's three-letter tag (`CSubUnit +0x94`), a space, `£` and the ship's type key (its definition's `+8`), a space, and the ship's name (`CSubUnit` slot 8, `+0x68`). So `Sinking $SUNK$.` is followed by one line a ship (flag, counter icon, name), and the text begins with a line feed.

**So:** lines are separated by a line feed, each province line ends in one, and the men or ship line ends the text with none. A strategic bombing's text ends in a line feed. *confirmed.*

**4.6 Nothing damaged** (`0x55F50A`-`0x55F626`). Where the text is under 3 characters long (signed compare of its length at `[esp+0xD0]` with 3), it is **replaced** by the rendered text of the key `NONE` ("None"). So the message is sent anyway and reads "Doing the following damage / None." *confirmed.*

## 5. `DAMAGE_SHORT` is `DAMAGE`

At `0x55F3FA`, before the NONE test, the function copies the text into a second string at `[esp+0xDC]`, looks for the first line feed (`std::string::find` from 0, VA `0x50E4C0`) and, where there is one, replaces that one character with a space (`0x15B4E94` = `20`; one `std::string::replace`, VA `0xA5BD60`, no loop).

**The copy is never read again.** Both `StringPair_Construct` calls take the value at `[esp+0xC0]`: `lea ecx,[esp+0xC0]` at `0x55F646` and `lea eax,[esp+0xC0]` at `0x55F70B`, each with no push outstanding. The copy's only later mention is its free at `0x55FD8D`. So `$DAMAGE_SHORT$` in `BOMBENDUS_LOG` shows the full multi-line text; a fault of the original, and even as intended only the first line feed would have gone. *confirmed.* Search behind the negative: grep of the full listing for `esp + 0xDC` to `0xF0`; the hits at `0x55F90F`, `0x55F932` and `0x55FAC0` sit under 0x8C to 0xA0 more stack and are the variable list and the type name.

## 6. Who is told (`0x55F7A8`-`0x55FA63`)

1. **Nothing** where the first bomber unit's order's slot 24 says no. Slot 24 is `ReturnTrue` on `COrder` and every subclass and `ReturnFalse` on `CNullOrder` alone, so: no message where that unit has no order.
2. Walk this side's `countries` list (`+0x54`; nodes: tag letters `+0`, id `+4`, next `+0xC`) comparing each **id** with the local player's (`CGameState +0xC34`). Found: **`BOMBENDTHEM`**, and the other test is not made.
3. Otherwise walk **the combat's defender's** `countries` list (`CCombat +0x14`, then `+0x54`) the same way. Found: **`BOMBENDUS`**.
4. Otherwise no message.

So: the local player only; by the two sides' lists of countries still in the fight, not the province's owner or controller as such; never both; no test of what was damaged. For a ground bombing, `CCombatManager::CreateCombat` puts the province's controller on the defender's list; for a bombing of units, their owners get there through `AddUnit` (`FINDINGS-bombing.md`, not re-read). The second test names `CCombat +0x14` outright, not "the other side". That is the same thing only because the bombers are always the attacker, which is *likely* (from `FINDINGS-bombing.md`).

## 7. The message and the post

Both are built alike (`0x55F893`-`0x55F96F` and `0x55FA68`-`0x55FB19`): `CMessage::CMessage` into the 0x78 bytes `PostMessage` takes by value, with

| argument | value |
| --- | --- |
| type | `CMessageHandler::FindType("BOMBENDTHEM")` or `("BOMBENDUS")` |
| variables | the list of section 3 |
| province | the combat's province (`CCombat +0x18`) |
| head string | empty (`0x15B4945`, length 0) |
| sixth | 0 |
| first country | the first bomber country's tag and id |
| second country | **the same tag and id again** |
| unit id pair | 0, 0 |

Posted by **`PostMessage<CMessageHandler>`** (VA `0x434290`), handler and receiver both `GetMessageHandler()`, callback **`CMessageHandler::GotoProvinceForMessage`** (VA `0x6995D0`). *confirmed.* Both flags are the bombers', also on `BOMBENDUS`; the bombed player's own country is nowhere in the message's fields.

Both types are declared in `interface/messagetypes.txt` (`log=no onmap=yes popup=no pausepopup=no`, `cat_combat`), which the player's settings override. Their texts: `_1`..`_5` use `$ORDER$`, `$PROV$`, `$ATTACKER_ADJ$`, `$DAMAGE$`; `BOMBENDUS_LOG` uses `$DAMAGE_SHORT$`; `_MAP` is `$ORDER$`. `$ATTACKER$` is set and used by neither.

## 8. What else it does (`0x55F9B3` on) - messages or not

- `GameStrategicWarfare_RecordBombingEnd(CGameState +0xD68, this)` at `0x55FBAC`. It runs after the rescale, so whatever it reads of `+0x10E4` is the hundredth.
- The rocket disposal, confirmed as recorded (`FINDINGS-effectrun.md`, section 3.12): for each unit of `this + 0x40`, each sub unit whose definition's `is_rocket` (`+0x33`) is set goes through `RemoveRegimentFromUnit` and `CGameState::DisposeSubUnit`; a unit that lost one and has none left (`+0x40` nought) is taken off the list, `CUnit_ForgetCombat`, `CGameState::QueueUnitRemoval`; then `CUnitList::RemoveSpentSubUnits(list, 0)` at `0x55FD83`.
- Five inlined "make the game state singleton if null" blocks (`[0x1A89790]`) and one for the building database (`[0x1A870D4]`), of no consequence in play.

## 9. Hardcoded or mod-able

- **Hardcoded in the exe:** the rescale by 10/1000, the under-3-characters rule, the separators, the order of lines, which orders give the men and ship lines, who is told, both flags being the attacker's, the dead `DAMAGE_SHORT` copy.
- **Mod-able:** every text (`BOMB_DAMAGE_*`, `BOMB_SINK_SHIP`, `BOMB_DAMAGING_SHIPS`, `NONE`, `BOMBENDTHEM_*`, `BOMBENDUS_*`, the mission names, good and building names, in `localisation/*.csv`); how each message shows (`interface/messagetypes.txt`); which buildings exist and their order (`common/buildings.txt`).

## 10. Corrections to the record

1. `CBomberCombatant::ReportBombingEnd`: `inferred` to `confirmed`. "A condition on the other side not read" is the first bomber unit's order's slot 28.
2. **`MakeMessageVariable` is recorded at rva `0x42F070`, which is its virtual address** (trap 1). VA `0x82F070` is the `push edi` in the prologue of an unrelated function starting at `0x82F050`; the function described (key at +0, value at +0x1C, `ret 0xC`) is VA `0x42F070`, rva `0x2F070`.
3. `SubWindowMap_Add` (VA `0xAC44F0`) is also what an inlined `CInternationalizedText::Replace` appends its replacement object with (EDI = the text's vector, `0x55E7DC` and five more sites here). Its record describes a 0x20-byte `{name, window}` element; that may be a second instantiation folded onto one body. Not re-read; flagged only.

## Not settled

- That the bombers are always the combat's attacker, so that `CCombat +0x14` is the bombed side: taken from `FINDINGS-bombing.md`, not re-read.
- When a side's `countries` list is emptied before `End` (whether a bombing's bombers can reach slot 10 with it empty): the record's sentence, not re-read.
- What `GameStrategicWarfare_TallyBombing` reads of the rescaled `+0x10E4`: only the order of the two was established.
- `std::string::replace` past its head, the class behind vftable `0x15FE32C`, and the `SubWindowMap_Add` element question (correction 3).
- `CountryAdjectiveOfTag` is still `inferred` in the record; `FormatMen`'s grouping above 1000 is taken from its record.
- Whether the message texts' lookup of each value as a key can hit for `DAMAGE` (a rendered sentence, or "None" beside the key `NONE`): that is the popup builder's behaviour, outside this function.
- Frontier, unnamed: rvas `0x5BD30` and `0xB8AA0` (the building database's lazy construction), `0xB6760` (`CBuilding` slot 7), `0x6C6C50` (the folded name getter).
