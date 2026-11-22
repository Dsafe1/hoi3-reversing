# FINDINGS-battleover.md: the three battle-over messages

*Read 2026-11-22 from `hoi3_tfh.exe`, statically. Addresses in this file are **virtual** (image base `0x400000`) unless written as an rva. Everything is `confirmed` (read off instruction boundaries decoded from the function's entry) unless marked otherwise. The bombing's two, `BOMBENDTHEM` and `BOMBENDUS`, are in `FINDINGS-bombend.md`.*

## 1. Where it is, and a correction to the extent

`CCombat::Conclude` (rva `0x174580`, VA `0x574580`), `(CCombat* combat, bool attackerLost)`, `ret 8`.

- **It ends at the `ret 8` at `0x57AAF6`: 0x6579 bytes.** The 0x69D0 in the record and in `FINDINGS-landbattle.md` section 4 runs on through two other functions (trap 2).
- After seven `int3` comes `CCombat::End` (`0x57AB00`, rva `0x17AB00`, CCombat slot 14).
- Then `CCombat::GetName` (`0x57AB80`, rva `0x17AB80`), slot 7 of the CSelectable at CCombat +8 in all seven combat classes.
- `BOMBING_OF` (`0x57ABBD`) and `BATTLE_OF` (`0x57AD77`) are `GetName`'s strings. Conclude reaches them only through the virtual call that makes `NAME`.
- No branch of Conclude has a target outside `0x574580`-`0x57AAF6` (scan of every jump of the decoded body).

Layout of the body:

| range | what |
| --- | --- |
| `0x574580`-`0x5745E4` | once-only guard (+0x28, +0x2B); both sides' `countries` counts (+0x5C) non-zero, else jump to the naval part at `0x578793` |
| `0x5745E4`-`0x574C6F` | the figures, and the six last-battle-losses writes (already recorded) |
| `0x574C6F`-`0x574C97` | winner and loser sides |
| `0x574C97`-`0x576BB0` | **land**, GetKind (slot 11) == 1: relation change, variables, message, on_battle_won / on_battle_lost |
| `0x576BB0`-`0x578793` | **air**, kind == 3: variables, message, on_air_battle_* |
| `0x578793`-`0x57AAE2` | **naval**, kind == 2, reached also when a side is empty: variables, message (only when both sides non-empty), on_naval_battle_* |

A bombing (kinds 4, 5, 6) passes all three compares (`0x574CA0`, `0x576BB9`, `0x57879F`) and builds nothing.

## 2. What is common to the three

### 2.1 Who is told

- **Only the local player**: the country in `CCurrentGameState` +0xC30 (tag) / +0xC34 (id).
- "Involved" means the player's id is found on the attacker's (combat +0x10) or the defender's (combat +0x14) **`countries` list, CCombatant +0x54**, by `CountryIdListContains` (rva `0xA8630`). It is not `own_countries` (+0x64) and not the units' owners.
- **At most one message per concluded combat.** There is no loop over countries or sides.
- A player on neither list gets no message. The variable list is still partly built: `CCountry::BuildMessageVariables(player)` is called and `WINORLOSE` appended before the involvement test in every kind, and thrown away.
- **Both `countries` lists must be non-empty.** Land and air sit wholly inside the head's test (`0x5745D2`, `0x5745DE`). Naval builds its variables regardless and tests the two counts again just before making the message (`0x57A572`, `0x57A57F`); with an empty side there is no message, but the naval on_actions still run.
- **Nothing tests the message handler or the type before building.** The handler's enabled byte, `g_NoPopups` and a null type are all tested inside the PostMessage instantiation (`FINDINGS-messageshow.md`, section 2).

### 2.2 The figures, made once at the head

Made before the kind is asked, so they are the same code for all three kinds.

- **attacker's losses, defender's losses** = `CCombatant +0x84 / 1000`, cut toward nought (`0x5746A2`-`0x5746D8`), plus the `+0xA8` terms that `CCombat_Conclude_RecordLastBattleLosses` already records as dead in this build.
- **attacker's men, defender's men** (`0x57463B`-`0x57469D`): for each sub-unit type of the sub-unit database in order, take its `type_index` (definition +0x24) and add `men[type_index] / 1000`, where `men` is the vector at CCombatant +0x74 (saved as `size`).
- **Each entry is cut toward nought before it is added**, so the total is a sum of truncations, not a truncated sum.
- `attackerWon` = not `attackerLost` (`0x5745E4`).

### 2.3 Won or lost

`playerLost` starts as `attackerLost`. If the player's id is on the **defender's** `countries` list it becomes `not attackerLost`.

- So a player on neither list is treated as the attacker (no message follows anyway).
- A player on both lists is treated as the defender for `WINORLOSE`, while the per-side variables below take the attacker's arm, because that arm is tested first.
- Sites: land `0x574D87`-`0x574E42` (inline walk), air `0x576BC7`-`0x576C7F` (through `CountryTagList_Find`, rva `0x9CB0`), naval `0x5787A8`-`0x578841` (inline).

### 2.4 How a variable is added

The list is the one `CCountry::BuildMessageVariables` returns for the player's country: its fourteen standing variables, `$COUNTRY$` first.

- Each addition is `MakeMessageVariable(pair, key, value)` (rva `0x2F070`), a 0x44-byte node allocated and filled by `MessageVariableNode_Construct` (rva `0x32F70`), linked at the tail inline, then `DestroyStringPair` (rva `0x709E20`).
- So the variables below are appended in the order given, after the fourteen.
- "the text X" means `CInternationalizedText::Render(GetText("X"))` with the game settings' sixteen bytes of text colours: the localisation of key X, rendered (a text that is exactly `*` comes out empty).
- A number is `IntToString`: plain decimal, sign if negative, no thousands separator.

### 2.5 The message object and the post

`CMessage::CMessage` (rva `0x29AA70`) is given, in its recorded argument order:

1. the 0x78 bytes reserved on the stack for the by-value argument of the post
2. the type: `CMessageHandler::FindType(GetMessageHandler(), name)`; an unknown name comes back as the null type, not a refusal
3. the variable list
4. the province: combat +0x18
5. the head string: **empty** (the C string at `0x15B4945` is a zero byte)
6. zero
7. the first country's tag and id (arguments 7, 8)
8. the second country's tag and id (arguments 9, 10)
9. the unit id pair: `0, 0` (arguments 11, 12), so the message is about no unit

Nothing else is set on the message. It is posted with **`PostMessage_CMessageHandler`** (rva `0x34290`, the 91-caller instantiation, `ret 0x84`): handler = `GetMessageHandler()`, receiver = `GetMessageHandler()`, callback = **`CMessageHandler::GotoProvinceForMessage`** (rva `0x2995D0`), which centres the map on the message's province.

- It is not `PostMessage<CProvince>` (rva `0x110A50`) and not `CProvince::SelectBattleForMessage`.
- A battle-over message's Goto goes to the province and does not select a battle.
- The callback immediate `0x6995D0` is pushed at `0x57692E` (land), `0x578517` (air), `0x57A6D5` and `0x57A839` (naval).

### 2.6 Order inside Conclude

For every kind:

1. the once-only flag
2. the figures and the last-battle-losses writes
3. (land only) the relation change
4. the variables
5. **the message, posted**
6. the on_actions: every winning country's `*_battles_fought` and `*_won`, then every losing country's and `*_lost`

So the message is always before that kind's on_actions; an event the on_action fires comes after the battle-over message in the same call. Posts are at `0x57694F` (land, on_actions from `0x576974`), `0x578538` (air, from `0x57855D`) and `0x57A85A` (naval, from `0x57A879`).

## 3. Land: `LANDBATTLEOVER` (kind 1), `0x574C97`-`0x576974`

Variables, in order:

1. **`OUREXHAUSTION`** (`0x574E75`) and **`ENEMYEXHAUSTION`** (`0x575006`): both are `FormatLabelledChange("WE", value 0, sense -1.000)` (rva `0x17B110`).
   - The result is the constant text `WE: ` + the yellow colour escape + `0.00`.
   - That function builds a white `%` suffix into a temporary and discards it, so nothing follows the number.
   - A leftover of the engine's war-exhaustion report: always the same text, land only, and no shipped `LANDBATTLEOVER_*` text uses either key (grep of the install's `localisation/` for the key names).
   - They do belong to the message, in the sense that a mod's text could write `$OUREXHAUSTION$` and get that constant.
2. **`WINORLOSE`** = the text `YOU_WON` when not `playerLost`, else the text `YOU_LOST` (`0x5750F6`).
3. Only when the player is on the attacker's or the defender's list (`0x57539A`, `0x575426`):
   - **`MESSENGER`** = the text `MESSAGE_HEAD_MARS` (through `LocaliseKey`, rva `0x2F290`).
   - **`NAME`** = `CCombat::GetName`: the text `BATTLE_OF`, a space, the province's name (the province's own CSelectable slot 7). It is made at this moment, from the combat's province; a land battle is never a bombing, so never `BOMBING_OF` here.
4. When the player is on the **attacker's** list (`0x575647`):

   | key | value |
   | --- | --- |
   | `USLOSS` | attacker's losses |
   | `THEIRLOST` | defender's losses |
   | `USNUM` | attacker's men |
   | `THEIRNUM` | defender's men |
   | `OTHER` | `CombatSide_CountryNames` (rva `0x170C60`) of the **defender's units** (+0x40): each unit's owner's name once, joined `, ` with ` AND ` before the last, REB as its faction |

   - Attacker won: `RESULT` = the text `RESULT_WON`, then `OTHERRESULT` = the text `RESULT_LOSS`.
   - Attacker lost: `OTHERRESULT` = the text `RESULT_WON`, then `RESULT` = the text `RESULT_LOSS`.
5. **Otherwise**, when the player is on the **defender's** list (`0x575ECD`), the mirror: `USLOSS` defender's losses, `THEIRLOST` attacker's, `USNUM` defender's men, `THEIRNUM` attacker's men, `OTHER` the **attacker's** units' countries; `RESULT` won / `OTHERRESULT` loss when the attacker lost, the other way round when it won.
6. On neither list: none of steps 3 to 5, and no message.

The message (`0x576813`-`0x57694F`) is made when the player is on either list. Type `LANDBATTLEOVER`; province the battle's; **first country = the player; second country = the first country of the defender's `countries` list**, whichever side the player is on. So a defending player who heads the defender's list has his own country as both, and a defending player further down the list has an ally as the second.

For the land battle the losses are men (`CCombatant +0x84` is strength lost times 100 a brigade, per the record), and `USNUM` / `THEIRNUM` are the men tallied on the side.

## 4. Air: `AIRBATTLEOVER` (kind 3), `0x576BB0`-`0x57855D`

The same as land in every respect, except:

- no relation change;
- **no `OUREXHAUSTION` / `ENEMYEXHAUSTION`**;
- type name `AIRBATTLEOVER`.

`WINORLOSE`, `MESSENGER`, `NAME`, then `USLOSS`, `THEIRLOST`, `USNUM`, `THEIRNUM`, `OTHER`, `RESULT`, `OTHERRESULT` with the same sources, the same two arms and the same append order.

- Attacker's arm from `0x577283`, defender's from `0x577B1E`.
- The four numbers read the same four head figures; the canonical stack slots were checked at all sixteen `IntToString` sites of land and air.
- The message (`0x578423`-`0x578538`): first country the player, second the defender's first country, province the battle's, callback as above.
- The shipped `AIRBATTLEOVER_*` texts use only `NAME`, `RESULT`, `OTHER`, `OTHERRESULT`; the four numbers are in the list all the same.

## 5. Naval: `NAVALBATTLEOVER` (kind 2), `0x578793`-`0x57A879`

Reached after the land/air part, or directly when a side's `countries` is empty.

- The winner and loser sides are worked out again here (`0x5787A8`-`0x5787C7`); the on_actions use them.
- The head's four numbers are **not used**: no number goes into the naval message.

Variables, in order:

1. **`WINORLOSE`** as for land (`0x57886E`).
2. Two texts prepared, not yet variables (`0x578A8F`-`0x578C18`): the **attacker's sunk ships** and the **defender's sunk ships**.
   - Each is the text `NONE` when that side's sunk-ship count (CCombatant +0x30) is 0.
   - Otherwise it is `DescribeSunkShips(side +0x28)` (rva `0x16F370`): for each ship on the list in order, a line feed, `@` + the ship's owner tag (the flag escape), a space, `£` + the ship's type key (the counter-icon escape), a space, the ship's name.
   - So one line a ship, and the text begins with a line feed.
3. On neither list: straight to the on_actions (`0x578CCF` to `0x57A879`). Otherwise **`MESSENGER`** and **`NAME`** as for land (`BATTLE_OF` + the sea province's name).
4. Then one of four arms, with "our side" being the attacker when the player is on the attacker's list, else the defender. Each appends in this order:

   | key | our side won | our side lost |
   | --- | --- | --- |
   | `RESULT` | the text `RESULT_WON` | the text `RESULT_LOSS` |
   | `OTHER` | `CombatSide_CountryNames` of the **other** side's units | the same |
   | `OTHERRESULT` | the text `COMBAT_FLEE` | the text `COMBAT_TRIUMPH` |
   | `SHIPS` | our side's sunk-ships text + two line feeds | the same |
   | `THEIRSHIP` | the other side's sunk-ships text (nothing appended) | the same |
   | `WINNER` | the text `COMBAT_WINNERTYPE_OUR` | the text `COMBAT_WINNERTYPE_THEIR` |

   - Arms: attacker player lost `0x578ECF`; attacker player won `0x5794C3`; defender player won `0x579A69`; defender player lost `0x579FDB`.
   - The jump at `0x5794BD` into `0x579A69` is the unreachable else of the second attacker test.
5. **Then the test that both sides' `countries` counts are non-zero** (`0x57A572`, `0x57A57F`); if either is zero there is no message.

**Why the name appears twice.** There are two constructions of the message, differing only in the order of the two countries, and one shared post at `0x57A85A`:

- player on the **attacker's** list (`0x57A5DA`, name at `0x57A5F5`): first country = the player, second = the defender's first country;
- else player on the **defender's** list (`0x57A74B`, name at `0x57A766`): first country = **the attacker's first country**, second = the player.

So for a naval battle the first country is always on the attacking side and the second on the defending side, where land and air always put the player first and the defender's first country second. Type `NAVALBATTLEOVER`, province the battle's, empty head, no unit, same post and callback.

## 6. Hardcoded or moddable

- **Exe-hardcoded:** who is told, the list tested, the both-sides rule, every key name, which figure goes under which key, the constant exhaustion text, the sunk-ship line format, the two countries, the callback.
- **Moddable, localisation:** the texts `YOU_WON`, `YOU_LOST`, `MESSAGE_HEAD_MARS`, `BATTLE_OF`, `RESULT_WON`, `RESULT_LOSS`, `COMBAT_TRIUMPH`, `COMBAT_FLEE`, `COMBAT_WINNERTYPE_OUR`, `COMBAT_WINNERTYPE_THEIR`, `NONE`, the province and country names, and the `<TYPE>_1..6`, `_LOG`, `_MAP`, `_HEADER` lines that use the variables.
- **Moddable, message settings:** whether it pops up, pauses, logs or shows on the map is the message type's settings (`messagetypes`), applied inside the post.

## 7. Method and controls

- Whole body decoded once from the entry (6,762 instructions to `0x57AF50`), never from a guessed address; helpers decoded from their call targets.
- Every `IntToString` operand was checked against the pushes before it.
- The CMessage argument order was taken from the record's `CMessage::CMessage` entry and matched to the pushes at each of the four constructions.
- The exhaustion variables being in no shipped text and `NONE` existing as a key are greps of the install's `localisation/`, with a positive control: the same grep finds the `LANDBATTLEOVER_*` lines using `$USLOSS$`.
- A check that tripped: a helper recorded as "rva `0x42F070`" (a VA written as an rva, trap 1) was missed by a grep for rva `0x2F070`; the fragment of `FINDINGS-bombend.md` corrects that entry.

## Not settled

- **When a side's `countries` list is actually empty at the moment Conclude runs.** The field comment says it is "emptied on the beaten side"; the tests of the list were read, not its writers. If a beaten side is emptied before Conclude, that battle posts no message at all (land, air and naval alike), and for land/air fires no on_action either.
- **What `men` (+0x74) holds in an air battle**: `USNUM` / `THEIRNUM` read it; what the tally means per wing was not read. The unit of the air losses figure comes from the existing record, not from this reading.
- **Nothing was run.** That `@TAG` and `£key` render as flag and counter icon in the popup is taken from their known use elsewhere, not observed here.
- **The message type's settings and the `_1.._6` line layout** of the three types (`messagetypes.txt`, the popup's text assembly) were not read; `FINDINGS-messageshow.md` covers the post.
- **`CSubUnit` slot 8** (VA `0xAC6C50`, copies the name string at +0x68) is noted in the fragment's `slots_noted` but left unrecorded: the body is shared with `CEU3DialogGuiType` slot 8, so it takes no class's name.
- `FINDINGS-landbattle.md` section 4 still says 0x69D0.
