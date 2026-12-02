# What a country's modifier is made of

`CCountry::RebuildStaticModifiers` read from its first instruction to its `ret`, on 2026-10-08, for
OpenHOI3's `docs/mechanics/modifiers.md`. Until now only its espionage arm had been read, and three
write-ups - `FINDINGS-leadership.md`, `FINDINGS-researchshare.md`, `FINDINGS-manpowergain.md` - each
ended with a country or two that would not fit a savegame for something this routine decides.

Addresses are rvas in the tables and `project.json`; the listings quoted are virtual addresses,
which are those plus `0x400000` (trap 1). Values are thousandths and divides truncate.

## 1. What was settled

A country's modifier is rebuilt from nothing out of twenty-one sources in a fixed order. Laws,
ministers and the government are added whole; a strategic resource is added **scaled**, by a level
the country keeps for each resource; triggered modifiers come from a list a separate daily routine
maintains; event modifiers carry an expiry date. **Corrected:** `FINDINGS-manpowergain.md` guessed
that a strategic resource reaches a country through its province's modifier. It does not.

| rva | name | new or revised | confidence | one line |
| --- | --- | --- | --- | --- |
| `0xDDD80` | `CCountry::RebuildStaticModifiers` | revised | confirmed | read through; was `likely` with one arm read |
| `0xD8070` | `UpdateTriggeredModifiers` | new | confirmed | keeps the list of triggered modifiers that apply |
| `0x5BC00` | `CTriggeredModifier::AppliesTo` | new | confirmed | `potential` and then `trigger`, both true |
| `0x28C190` | `UpdateStrategicResources` | new | confirmed | each country's level of each resource; only ever raised |
| `0x28BEF0` | `CCountry::GetsStrategicResourcesFrom` | new | confirmed | who is given whose resources |
| `0x28BB90` | `RebuildStrategicResourceProvinces` | new | confirmed | the provinces of each resource |
| `0x28BD60` | `CollectSeaNeighboursOfNavalBases` | new | inferred | the name's "sea" rests on `is_land` |
| `0x2EBD0` | `MarkRegionsTouched` | new | inferred | what the entries are is not established |
| `0x282C58` | `RunDailyPass_UpdateStrategicResources` | new | confirmed | the first thing a day does |
| `0x25B06B` | `CInGameIdler_Enter_StrategicResourcesOnlyOnLoad` | new | confirmed | a new game skips it |
| `0xDEA50` | `RebuildStaticModifiers_AddControlledProvinceModifiers` | revised | confirmed | no longer says it carries strategic resources |
| `0x168640C` | `g_strategic_resources` | new | confirmed | the database |
| `0x16861E0` | `g_triggered_modifiers` | new | confirmed | the database |

| struct | offset | name | type | new or revised |
| --- | --- | --- | --- | --- |
| `CStrategicResource` | - | the struct itself, 0x50 bytes over `CModifier` | | new |
| `CStrategicResource` | `+0x2C` | `name_token` | `int` | new |
| `CStrategicResource` | `+0x30` | `key` | `Hoi3CString` | new |
| `CStrategicResource` | `+0x4C` | `index` | `int` | new |
| `CCountry` | `+0x648` | `active_modifiers` | `CList` | revised - the comment says what it holds and how an entry expires |
| `CCountry` | `+0x658` | `triggered_modifiers` | `void*` | new |
| `CCountry` | `+0x668` | `strategic_resource_modifiers` | `void*` | new |
| `CCountry` | `+0x678` | `strategic_resource_levels` | `int*` | new |
| `CCountry` | `+0x67C` | `strategic_resource_levels_end` | `int*` | new |
| `CCountry` | `+0x700` | `unfilled_modifier` | `CModifier` | new |
| `CCountry` | `+0xAD4` | `war_exhaustion_modifier` | `CStaticModifier` | new |
| `CCountry` | `+0xB1C` | `dissent_modifier` | `CStaticModifier` | new |
| `CCountry` | `+0xB64` | `neutrality_modifier` | `CStaticModifier` | new |
| `CMinisterType` | `+0x50` | `decay` | `int*` | new |
| `CGameState`, `CCurrentGameState` | `+0xF4` | `strategic_resource_provinces` | `void*` | new |
| `CGameState`, `CCurrentGameState` | `+0x104` | `player_strategic_resource_provinces` | `void*` | new |

## 2. The rebuild, in order

`0x4DDD80` to the `ret 4` at `0x4DF97D`. The destination of every addition is `country + 0xD90`,
kept at `[esp+0x10]` from `0x4DDDFA`; its values pointer is the `+0xDA8` everything reads. Each step
adds one modifier's values id by id and appends that modifier to the country modifier's contributor
vector, which is what a tooltip lists.

| | what is added | when |
| --- | --- | --- |
| 1 | nothing - the modifier is cleared | always |
| 2 | static `base_values` | always |
| 3 | the faction's own modifier (`CFaction +0x7C`) | the faction is a real one |
| 4 | *`tech_decay_modifier` is zeroed* | |
| 5 | **each minister's type for the post he holds** | the minister is a real one |
| 6 | *technology's per-category decay into `tech_decay_modifier`* | |
| 7 | **each law** | the law is a real one |
| 8 | **the government** | always |
| 9 | **each strategic resource, times the country's level of it** | the level is above 0 |
| 10 | the modifier of every province the country controls | always |
| 11 | static `war`, or static `peace` | at war, or not |
| 12 | the two espionage unity modifiers | another country's spies are here |
| 13 | static `war_exhaustion`, times the country's war exhaustion | the block exists |
| 14 | static `dissent`, times the country's dissent | the block exists |
| 15 | static `neutrality`, times effective neutrality / 100 | the block exists |
| 16 | the modifier embedded at `+0x700` | always; nothing found that fills it |
| 17 | **each event modifier** | not expired |
| 18 | **each triggered modifier on the country's list** | |
| 19 | the overlord's faction's `align_towards_*` | a subject in no faction, its overlord in one |
| 20 | a difficulty block | not on normal |
| 21 | static `government_in_exile` | in exile |
| 22 | static `fractured_government` | `0x4F7160` says so; unread |

**Not in it:** an ideology, and technology, which the consumers read beside the modifier.

### Ministers, and what `decay` does

For cabinet post `i`, the minister's `postings` list is searched for the `i`-th government position
and the type found is added; a minister with no entry for the post he holds counts as the shared
`noMinisterType`, which is empty. So the same man is a different modifier in a different seat, which
`modifiers.md` had as inference.

Straight after, the same type's array at `CMinisterType +0x50` is added into the country's
`tech_decay_modifier`, one int per technology category:

    0x4DE36F  mov eax, [eax+0x50]         ; the type's decay array
    0x4DE372  mov edx, [eax+edi*4]
    0x4DE375  mov eax, [ebx+0x1174]       ; country->tech_decay_modifier
    0x4DE37B  add [eax+edi*4], edx

That array is `decay = { naval_engineering = -0.25 }` in `minister_types.txt`, on 24 of the types. It
is what `FINDINGS-research.md` could not place. The monthly decay step multiplies by
`1000 + tech_decay_modifier[category]`, so -0.25 takes a quarter off that category's decay.

### The scaled statics

Three static modifiers are copied into a `CStaticModifier` of the country's own and every value
multiplied by a factor over 1000 before being added:

| static | the country's copy | factor |
| --- | --- | --- |
| `war_exhaustion` | `+0xAD4` | `war_exhaustion` (`+0xAD0`) |
| `dissent` | `+0xB1C` | `dissent` (`+0x10B4`) |
| `neutrality` | `+0xB64` | `max(neutrality - threat from the highest threat, 0) * 1000 / 100000` |

So `dissent = { global_ic = -0.01 }` is 1% of IC for each point of dissent, and
`neutrality = { drift_speed = 0.05 }` is 0.05 at a neutrality of 100. The 100000 is the float
`100000.5` floored (`0x160A718`).

### Event modifiers

`active_modifiers` (`+0x648`) is what `add_country_modifier` fills and what a save writes as
`modifier = { modifier = us_new_deal date = 1.1.1.0 }`. Each entry has the modifier at `+8` and a
date at `+0xC`:

    if (today > entry->date && year(entry->date) > 1)   remove and delete the entry
    else                                                add entry->modifier

A date in year 1 or earlier is how one with no end is stored.

### Difficulty

`gamestate->difficulty` (`+0xC98`, 0 to 4) through two jump tables, one for a country in
`played_countries_array` and one for the rest:

| | 0 | 1 | 2 | 3 | 4 |
| --- | --- | --- | --- | --- | --- |
| played | `very_easy_player` | `easy_player` | nothing | `hard_player` | `very_hard_player` |
| not played | `very_easy_ai` | `easy_ai` | nothing | `hard_ai` | `very_hard_ai` |

## 3. Triggered modifiers

`UpdateTriggeredModifiers` (`0x4D8070`), called immediately before `RebuildStaticModifiers` in
`RunCountryDailyPass` and in `CInGameIdler::Enter`, and nowhere else:

    for each entry of triggered_modifiers.txt, in file order
        if (entry.AppliesTo(country) && the country's list does not hold it)
            append it                       ; a message, for the player's country
    for each entry on the country's list
        if (!entry.AppliesTo(country))
            remove it                       ; a message, for the player's country

`AppliesTo` (`0x45BC00`) builds a country scope and evaluates the entry's `potential` and then its
`trigger`; both must hold. So a triggered modifier is tested **once a day for every country** and is
on or off from that day's rebuild. Country id 0 is skipped.

**The list keeps the order things joined it**, not the file's: a new entry is appended at the tail
(`+0x65C`) and a lost one unlinked where it stands. `RebuildStaticModifiers` adds the list in that
order, so a modifier's sources name the triggered ones in the order they came on.

### The two messages

Added 2026-10-14, for OpenHOI3, read off the decompilation of `0x4D8070` whole. Both are raised only
when the country is the player's (`g_CCurrentGameState->player`), and both start from
`CCountry::BuildMessageVariables(country)`:

| when | type | variables added, in order |
| --- | --- | --- |
| an entry joins the list | `TRIGMOD` | `MESSENGER` = `MESSAGE_HEAD_GOV` localised; `NAME` = the entry's name localised (slot 6); `EFFECT` = every value of its modifier (slot 7, `DescribeAllValues`); `EXPLANATION` = `desc_` + its key, localised (slot 13) |
| an entry leaves it | `TRIGMODLOST` | `MESSENGER`, `NAME` and `EFFECT` as above - no `EXPLANATION` |

Each is posted to the country with the first and second countries `---` and no province.
`EXPLANATION` is rendered when it is added, so a `$COUNTRYNAME$` in a `desc_` text reaches the
message as it is; English's `TRIGMOD_*` texts never ask for it (only Italian's and Hungarian's
`TRIGMODLOST_2` do).

Slot 13 of `CStaticModifier`, inherited by `CTriggeredModifier`, is `CStaticModifier::GetDescription`
(`0x5A1B0`): `"desc_" + name`, through `GetText` and rendered with the game settings' colours.

### The Strategic Effects window

Added 2026-10-14. The window `modifier_window` of `interface/modifier_interface.gui` - its label is
`MODIFIERS_ACHIEVMENTS`, "Strategic Effects" - is `CTriggeredModifiersView`, made in
`CInGameIdler::CInGameIdler` (`0x2474A0`, at `0x249476`) and kept at **`CInGameIdler +0x1D4C`**.

- **It is opened by `menubar_modifiers_button`**, the button by the minimap. `EnterGame_SetInGame`
  binds the button (at `0x25DC17`) to the idler's command at `+0xBB8`, which the idler's constructor
  had bound (at `0x247CA5`) to `CInGameIdler::ToggleTriggeredModifiers` (`0x249F20`): hidden, the
  window is shown, raised, refreshed at once and its day set to -1 so the next frame refreshes it
  again; **and the window at `+0x1D48` is hidden**. Shown, it is hidden. `menubar_goals_button` is
  the same with the two windows swapped (`+0xB68`, `0x249F70`), so the two never stand together.
  The button's tooltip is `STRATEGIC_EFFECT_BUTTON_TOOLTIP` alone (`CInGameIdler_NamedElementTooltip`
  at `0x2C4DA9`).
- **What it lists** (`CTriggeredModifiersView::Refresh`, `0x2D1930`): for the player's country, every
  entry of `triggered_modifiers.txt` whose **`potential`** holds (`CTriggeredModifier::PotentialHolds`,
  `0x5BB70`, the `potential` block alone in a country scope), **in file order**. The list's rows are
  made again only when that count changes. It is refreshed once a game day while shown
  (`RefreshTriggeredModifierPanel`, section 10 of `FINDINGS-triggereval.md`).
- **Each row** (`BuildTriggeredModifierEntry`, `0x2D1130`, on a `CTriggeredModifierItem`):
  - `modifier_name` the entry's name, localised; `modifier_effect` every value of its modifier;
    `modifier_strip`'s frame the modifier's **`icon`** (`CModifier +0x28`, where `CModifier::LoadKey`
    puts `icon`). These three only when the row shows another modifier than it did.
  - **Drawn plain where the entry is on the country's list and greyed where it is not**: the row's
    background (`modifier_entry_bg`) and the strip both get state 1 or 4 - the button states'
    "up" and "disabled" - and the background is enabled or disabled to match.
  - `modifier_status` is `"%d / %d"`, the `trigger` block's met and counted conditions
    (`CountEvaluation`, slot 11), and `modifier_progress` met x 100 / counted - nought where nothing
    is counted. **Corrected:** the record put the tally in `modifier_strip`; it is assigned to the
    row's `+0x30`, which the row's constructor (`0x2D0F50`) fills with `modifier_status`, and the
    function's receiver is the row, not the window.
- **A row's tooltip** (`CTriggeredModifiersView_ElementTooltip`, `0x2D1DE0`, then
  `CTriggeredModifierItem_Tooltip`, `0x2D14D0`): **the row's `modifier_info`, the "?", and nothing
  else in it**, gives the **`trigger` block's account of itself**. The window hands the element to each
  row's slot 22 of its second table (`CTriggeredModifierItem::IsInfoIcon`, `0x2D15F0`), which answers
  only for the row's `+0x38`, `modifier_info`: `cmp edx, [ecx+0x1c]; sete al` with `ecx` the row's
  `+0x1C`. **Corrected the same day**: this said any element of a row, which the maintainer's look at
  the original contradicted ("It should only show on the '?' icon") and the bytes then bore out - the
  first reading had taken slot 22 for "holds the element" without reading it. The text is the
  `trigger` block's account - `CAndTrigger::GetBlockText` (slot 9) in the player's country scope with
  `redWhen` false and depth 0, the same text a technology's `allow` block gives. Nothing where the
  row holds no modifier or nobody is played.
- `close_button` hides it.

| rva | name | new or revised | confidence | one line |
| --- | --- | --- | --- | --- |
| `0x5A1B0` | `CStaticModifier::GetDescription` | new | confirmed | slot 13: `desc_` + the key, localised |
| `0x5BB70` | `CTriggeredModifier::PotentialHolds` | new | confirmed | the `potential` block alone |
| `0x249F20` | `CInGameIdler::ToggleTriggeredModifiers` | new | confirmed | `menubar_modifiers_button` |
| `0x249F70` | `CInGameIdler::ToggleGoals` | new | inferred | `menubar_goals_button`; what the window is was not read |
| `0x2D1610` | `CTriggeredModifiersView::CTriggeredModifiersView` | new | confirmed | |
| `0x2D1800` | `CTriggeredModifiersView::Build` | new | confirmed | slot 0: finds `modifier_list` and `close_button` |
| `0x2D1930` | `CTriggeredModifiersView::Refresh` | new | confirmed | the rows, for the player |
| `0x2D14D0` | `CTriggeredModifierItem_Tooltip` | new | confirmed | the `trigger` block's text, for the "?" |
| `0x2D15F0` | `CTriggeredModifierItem::IsInfoIcon` | new | confirmed | slot 22 at `+0x1C`: only `modifier_info` answers |
| `0x2D1130` | `BuildTriggeredModifierEntry` | revised | confirmed | the greyed look and the progress; the tally is `modifier_status`; was `inferred` |
| `0x2D1DE0` | `CTriggeredModifiersView_ElementTooltip` | revised | confirmed | was `IdlerWindow1D4C_ElementTooltip`, its window unknown |
| `0xD8070` | `UpdateTriggeredModifiers` | revised | confirmed | the two messages and the list's order |

| struct | offset | name | type | new or revised |
| --- | --- | --- | --- | --- |
| `CInGameIdler` | `+0x1D4C` | `triggered_modifiers_view` | `CTriggeredModifiersView*` | new |
| `CInGameIdler` | `+0x1D48` | `goals_view` | `void*` | new |
| `CModifier` | `+0x28` | `icon` | `int` | new |

## 4. Strategic resources

### The level

`UpdateStrategicResources` (`0x68C190`), the game state in `EDI`. For each resource and each province
that has it:

    infra      = values[INFRASTRUCTURE] * (1000 + values[LOCAL_INFRASTRUCTURE] + values[GLOBAL_INFRASTRUCTURE]) / 1000
    infra      = min(max(infra, 10), 1000)
    efficiency = max(infra * 1000 / province->MaxInfrastructure + values[105], 0)

- The values are the province's own modifier. `MaxInfrastructure` (`+0x5C`) is what the province's
  infrastructure was built to, so **the efficiency is the share of its infrastructure still
  standing**: 1 for an undamaged province, less for a bombed one.
- A province with **no** infrastructure has a quotient of -1 and gives nothing.
- Entry 105 is added flat. Its definition key duplicates `NAVAL_INTEL_BOOST`; which script key
  writes it was not established. **None does** (2026-12-02, `FINDINGS-modifierslots.md`): 105
  is `strategic_resource_efficiency`'s *id* and the second `naval_intel_boost`'s *position*, a
  modifier block files by position, and no key matches the second definition. A file's
  `strategic_resource_efficiency` goes to entry 106, where the march reads it as the local unit
  speed; only a building's modifier of that key would land here.

Then, for every country that owns at least one province and is given the controller's resources
(below):

    country->strategic_resource_levels[resource] = max(what it holds, efficiency)       0x68C388

**It is a maximum, so a resource counts once however many provinces of it a country has the use
of, at the best of them.** That much is the instruction itself.

**Nothing else lowers it within a session, and a load resets it** - section 7.

`RebuildStaticModifiers` step 9 then copies the resource's modifier, multiplies every value by
`level / 1000`, and adds it.

### Who is given whose

`CCountry::GetsStrategicResourcesFrom` (`0x68BEF0`), `this` the receiver:

    the same country                                            -> yes
    at war with each other                                      -> no
    one of:
      (receiver is_major  OR  receiver max_ic > 100)
          AND receiver's faction is real AND holder is in it
      receiver's faction is real AND receiver is its leader
          AND holder is NOT in it AND receiver is at war
          AND holder's alignment is within FACTION_STRAT_BONUS_DIST of the faction
    and then one of:
      the two acting capitals are on continents of the same name
      both have a naval base beside a sea province of the same entry of CMap +0x2A5C

So a faction's **majors and its countries with more than 100 IC** share what any member holds, and a
faction's **leader at war** also gets the resources of outsiders aligned closely enough to it. The
leader is the first of the faction's `Members`. `max_ic` is the province sum before the country's
own bonuses (`FINDINGS-ic.md`).

The second link is the coast regions of `map/coastlines.txt` - section 7: `CollectSeaNeighboursOfNavalBases`
gathers the non-land neighbours of each country's naval bases, `MarkRegionsTouched` marks which of those regions they
fall in, and the answer is yes when one region is marked for both.

### When

- **The top of every daily pass** (`0x682C58`), before any country's own, unless a scenario says
  otherwise. `image.functionStart` attributes that call to `RunHourlyPass`: `RunDailyPass` begins at
  `0x682C20` with no padding after it (trap 2).
- After a load, and in `RebuildEventCandidatesAndDailyCaches`.
- **Not on entering a new game.** `CInGameIdler::Enter` calls it only under
  `loaded_from_save != 0` (`0x65B06B`). So when `SetUpCountryForNewGame` runs every level is 0, and
  the starting manpower it reads off `max_manpower` is worked out without any resource. That is the
  thing `FINDINGS-manpowergain.md` section 7 measured and could not explain.

## 5. Against a savegame

The vanilla Their Finest Hour saves of `FINDINGS-manpowergain.md`: 1 January 1936 two daily passes
in, and four later ones of the same game.

- **The United Kingdom's manpower fits exactly** once it is given France's black soil: both are
  majors in the Allies with capitals in Europe. It started without the 10% and gained with it, which
  is the new-game skip. That was the one country of the four misfits nothing had explained.
- **The Soviet Union and France** fit as before, now for a reason.
- **No money figure moved**: the Netherlands, the Philippines and South Africa hold gold and none of
  them is in a faction with a major on its own continent, so all 100 still agree.
- **The Soviet Union's research** on atomic theory agrees again only with its heavy water counted,
  which is the level reaching `nuke_research`.
- **Minister decay**: of the monthly ability figures in two pairs of saves, 140 more now agree than
  could be compared before - 1067 of 1123 over February and 1042 of 1240 over March.

Still not fitting, and each now has a named cause: the United States (an event modifier from a
decision), France's manpower and ninety countries' research (triggered modifiers), Brazil (a
minister appointed after the last day ran).

## 6. Not established

- ~~what the entries of `CMap +0x2A5C` are, and so exactly when two countries on different
  continents share;~~ - the coastlines' regions, section 7;
- ~~which script key writes province modifier entry 105;~~ - none, `FINDINGS-modifierslots.md`;
- whether anything fills the modifier at `CCountry +0x700`;
- `0x4F7160`, the test for `fractured_government`;
- what a faction's own modifier (`CFaction +0x7C`) is loaded from;
- `0x4DD8D0`, the first helper of the country's daily pass.

## 7. The coast regions, and whether a level is ever lost

Read 2026-11-14 by the `searesources` agent for OpenHOI3's `docs/mechanics/modifiers.md`, section 6, settling the two things section 6
left open; the store at 0x48F721 and the naval base test at 0x4E2F70 checked off the listing by the collecting session. Listings are virtual addresses (rva + 0x400000).

| rva | name | new or revised | confidence | one line |
| --- | --- | --- | --- | --- |
| `0x8F4D0` | `CMap_LoadCoastlinesFile` | new | confirmed | reads `map/coastlines.txt` into a CCoastlines at CMap +0x2A5C |
| `0x2E7B0` | `CCoastlines::Load` | new | confirmed | slot 3: every word of the block, as a name |
| `0x2E960` | `CCoastlines::ResolveRegions` | new | confirmed | the names to regions, in region.txt's order, case-sensitive, once each |
| `0x2EBD0` | `MarkRegionsTouched` | revised | confirmed | its entries are the coastlines' CRegion objects |
| `0x28BD60` | `CollectSeaNeighboursOfNavalBases` | revised | confirmed | was inferred; NavalBases is controlled provinces with a base built |
| `0x28BEF0` | `CCountry::GetsStrategicResourcesFrom` | revised | confirmed | the second link named |
| `0x28C190` | `UpdateStrategicResources` | revised | confirmed | nothing lowers a level but a session reset, which a load is |

| struct | offset | name | type | new or revised |
| --- | --- | --- | --- | --- |
| `CCoastlines` | - | the struct, 0x44 bytes over `CPersistent`, table 0x15B650C | | new |
| `CCoastlines` | `+0x24` | `names` | `Hoi3CString*` | new |
| `CCoastlines` | `+0x34` | `regions` | `CRegion**` | new |
| `CMap` | `+0x2A5C` | `strategic_resource_coastlines` | `CCoastlines*` | new |
| `CCountry` | `+0x678` | `strategic_resource_levels` | `int*` | revised - the session reset and the load |
| `CCountry` | `+0xD80` | `NavalBases` | `CList<CProvince*>` | revised - what fills it |

### The object at CMap +0x2A5C is map/coastlines.txt

Every instruction with the displacement 0x2A5C (findRefs over .text, five hits): CMap::CMap's zero
(0x48867C), a store at 0x48F721, the map teardown's delete (0x488B38), the read in
GetsStrategicResourcesFrom (0x68C06E), and one mis-decode in the history loader. The store is in
`CMap_LoadCoastlinesFile` (0x48F4D0, `ret 4`), which opens the path at CMap +0x217C - default.map's
`coastlines` - and at each top-level `strategic_resource_coastlines` (token 0x7B6, 0x48F653):

    0x48F65C  push 0x44 ; call operator new
    0x48F6B5  mov dword ptr [esi], 0x15b650c         ; CCoastlines' vftable (RTTI)
    0x48F6D2  mov [esi+0x24..0x2C], 0 ; mov [esi+0x34..0x3C], 0
    0x48F715  call [vftable+0xC]                      ; slot 3, Load
    0x48F71C  call 0x42e960                           ; ResolveRegions(object, map)
    0x48F721  mov [edi+0x2a5c], esi

Any other key is passed over. A second block of the key replaces (and leaks) the first. It is called once,
by CMap::LoadMapFiles at 0x489F3C, straight after 0x48F750, which reads the path at +0x2160 (region.txt) -
so the regions exist when the names are matched. Missing file or key: +0x2A5C stays null and
GetsStrategicResourcesFrom's sea link is false (`je` at 0x68C076).

`CCoastlines::Load` (slot 3, 0x42E7B0) appends the text of every token up to a closing brace or the end of
the file to the vector of 0x1C-byte strings at +0x24 - nothing matched there.

`CCoastlines::ResolveRegions` (0x42E960, `ret 8`):

    for each region R of CMap +0x2A40..+0x2A44, in order        ; region.txt's order
        for each name N of +0x24
            if R.key (CRegion +0x18) has N's length and N's bytes   ; case-sensitive
                append R to +0x34; go on to the next region
    if (regions taken < names) log "Warning: Couldn't find some of the coastlines in region definitions."

So the list is in region.txt's order, each region at most once; a name given twice warns although nothing
is missing.

Their Finest Hour's file, and BlackICE's and Dies Irae's, are the same three names:

    strategic_resource_coastlines = { indian_coast_region atlantic_coast_region pacific_coast_region }

whose region.txt blocks list 90, 256 and 215 sea zones along the three oceans' coasts (`indian ocean`,
`french coast`, `pacific ocean` ... in definition.csv).

`MarkRegionsTouched` (0x42EBD0) walks +0x34 and each region's province ids (CRegion +8..+0xC): out[k] = 1
where one of them is the id (+0xD0) of a province in the vector given. GetsStrategicResourcesFrom sizes the
two arrays by `(+0x38 - +0x34) / 4` - one int per coast region - and answers true at the first k set in
both (0x68C127..0x68C130).

### Which naval bases

`CollectSeaNeighboursOfNavalBases` walks `CCountry +0xD80`, NavalBases, and for each province every edge of
its template (+0x90, 20 bytes each, the neighbour at +4), keeping a neighbour whose template is not
is_land. What NavalBases holds is filled in `CCountry::RebuildNeighbours`:

    0x4E2F38  mov eax, [ebx+0xd00]          ; ControlledProvinces
    0x4E2F6A  mov eax, [esi+0x300]          ; the province's naval_base building
    0x4E2F70  cmp dword ptr [eax+0x20], 0   ; level_max
    0x4E2F74  jle skip
              ... append to +0xD80/+0xD84/+0xD88

So **the provinces the country controls whose naval base was built to any level** - the built level, so a
bombed base counts; owning is not asked, nor the faction, nor a port. RebuildNeighbours runs in each
country's pre-daily pass - after UpdateStrategicResources, which is the first thing a day does - and at a
change of hands, so a base finished in play is in the list from the next rebuild.

### Nothing lowers a level within a session; a load resets it

Section 4 rested this on a scan that set three stores aside unproven. Done again over the whole of .text,
for **every instruction whose memory displacement or immediate is any of 0x674, 0x678, 0x67C, 0x680** (the
vector's begin, end and capacity, and the dword before). Positive control: it finds the raise at 0x68C377
and the three reads already known. Against a CCountry:

| where | what |
| --- | --- |
| CCountry::CCountry, 0x4C8DB3, 0x4CA311 (resize, 0x4CA31B) | sized, zeros |
| 0x4CB074..0x4CB093, in 0x4CA740 | freed and nulled: ~CCountry's body, whose one caller is the deleting destructor 0x4CA670 (CCountry slot 0) |
| CCountry_Reset, 0x4D2BE2..0x4D2DCB | refilled: every entry set to 0 (`mov [eax+ecx*4], esi`, esi zero) |
| RebuildStaticModifiers 0x4DE797, 0x4DE876; CProductionView 0x7FF0AF | reads of an element |
| UpdateStrategicResources 0x68C377..0x68C38C | the raise |

The rest are other objects' own fields at the same offsets - CInGameIdler::CInGameIdler (0x6478D1), CGameSetup
(0x705081) and a lobby window (0x71283E, the three section 4 set aside), CFrontEnd::Reload (+0x680) - stack
slots, token ids (0x674 is one) and the C runtime.

CCountry_Reset is called by the constructor and by CGameState::ResetSession for every country (0x67BDFC),
and **CGameState::LoadFromSave calls ResetSession first** (0x67CE58), then, after reading the file,
UpdateStrategicResources (0x67CF9D). So:

- **within a session a level is only ever raised**: a country that loses a resource province keeps the
  resource at the best level it had (`confirmed`, by the scan);
- **a load forgets it**: every level is set to 0 and worked out again from the provinces as the save has
  them, so a resource lost before the save is gone after the load (`confirmed`).

Not watched in a running game. A writer through a pointer handed out by one of the three reads would not
show in the scan; none of the three stores through it.

### Not established

- whether a running game keeps a lost resource until a load - BiceLib or the Cheat Engine bridge reading
  `CCountry +0x678` before and after a resource province changes hands, and after a load;
- 0x48F750 (the region file's reader) is unnamed in the record.
