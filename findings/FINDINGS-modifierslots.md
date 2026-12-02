# A modifier's value is filed by position and read by id: the six kinds where the two differ

*Read 2026-12-02 by the collecting session, for the question "the `local_unit_speed` modifiers do not work in the
original - why". The fragment is `fragments/merged/modifier-slots-position-against-id.json`. Addresses are rvas unless
written as `0x4...`/`0x5...`/`0x6...` virtual addresses, which the disassembly quotes. Nothing here was provoked in a
running game; every claim is a reading of the listing, and section 6 says what a live check would be.*

## In short

- **A modifier block's value is stored at its definition's *position* in the definition vector**, and **the code
  that uses a kind reads the entry of the definition's *id***. For the first 102 definitions the two are the same
  number. For the last six of the engine's 108 they are not, because `InitModifierDefinitions` makes them out of
  order and makes `naval_intel_boost` twice. `confirmed`.
- So **`local_unit_speed` written in a static modifier, an event modifier, a law, a minister or any other modifier
  block does nothing**: it is filed in entry 107, which nothing reads. `confirmed` for the filing and for the absence
  of a reader through a province's or a country's values.
- **The march's local speed term reads entry 106, which is what `strategic_resource_efficiency` fills.** Their Finest
  Hour's `covertopsmod_damage_resource = { strategic_resource_efficiency = -0.99 }` therefore slows a march through
  the province to a hundredth and leaves the strategic resource alone. `confirmed` as a reading; not seen in play.
- **A building's modifier is the exception: it is added at the definition's id.** A building that carried
  `local_unit_speed` would reach the march, and one that carried `strategic_resource_efficiency` would reach the
  resource. `local_underground`, the one of the six a building of either install carries, lands where its id says.
  `confirmed`.
- The same shift swaps the radar's two boosts: `naval_intel_boost` in a file is read as the boost over **land**, and
  `local_underground` in a file as the boost over **sea**; `land_intel_boost` in a file is read by nothing. No file of
  the base game, Their Finest Hour or BlackICE writes any of those three in a modifier block. `confirmed`.
- The 32 mission efficiencies and the factions' `suseptibility_<tag>` are given the vector's length as their id, so
  from position 108 on the two agree again. `confirmed`.

## 1. Position and id

`InitModifierDefinitions` (`0x56E00`) calls `CModifierDefinition_Construct` (`0x56D50`) 108 times, each with the id
in `EDX` and the save token on the stack, and appends each to the definition vector in the order made
(`ModifierDefinitionDatabase::Add`, `0x5C5D0`). Read down the whole function, the id given equals the count of
definitions made before it for the first 102, and then:

| position in the vector | id (`+0x24`) | token | name | constructed at |
| --- | --- | --- | --- | --- |
| 101 | 101 | `0x5D6` | `MODIFIER_SW_NATIONAL_UNITY_EFFECT` | |
| 102 | **103** | `0x7F1` | `MODIFIER_LAND_INTEL_BOOST` | `0x45916F` |
| 103 | **104** | `0x7F2` | `MODIFIER_NAVAL_INTEL_BOOST` | `0x4591C4` |
| 104 | **102** | `0x782` | `MODIFIER_LOCAL_UNDERGROUND` | `0x459219` |
| 105 | **104** | `0x7F2` | `MODIFIER_NAVAL_INTEL_BOOST`, a second time | `0x45926E` |
| 106 | **105** | `0x7F3` | `MODIFIER_STRATEGIC_RESOURCE_EFFICIENCY` | `0x4592C4` |
| 107 | **106** | `0x7F4` | `MODIFIER_LOCAL_UNIT_SPEED` | `0x45931A` |

The ids are a permutation of 102..106 with 104 twice; the positions run on to 107. It reads as an enumeration that
`local_underground` was added to in the middle of (id 102, before the two boosts) while its definition was added to
the initialiser after them, with a copied block for `naval_intel_boost` left behind it. That is a guess at the
history and nothing rests on it.

`InitMissionEfficiencyModifiers` (`0x183810`) takes each mission's id from the vector's length as it stands
(`mov ebx,[0x1A86198]; sub ebx,[0x1A86194]; sar ebx,2` at `0x583863`), and `CIdeologyGroup::LoadKey`'s `faction` case
does the same (`FINDINGS-modifierkinds.md`, section 1). So from position 108 the id is the position, and the one
position with no id of its own is 107.

`reversing/ghidra/modifierIds.json` is the list **by id** (106 is `MODIFIER_LOCAL_UNIT_SPEED`); the `CModifierValues`
structure the record generates from the DLL's header is the list **by position** (entry 106 is
`STRATEGIC_RESOURCE_EFFICIENCY`, entry 107 `LOCAL_UNIT_SPEED`, entry 105 `NAVAL_INTEL_BOOST_105`), having been read
off a live country's array, each entry of which points at the definition in the same position (`CLASSES.md`,
*Modifiers*). Both lists were right and they had not been set side by side.

## 2. Who files by position

`CModifier::LoadKey` (`0x59620`). The loop at `0x459683` walks the vector with `EDI` as the index and compares each
definition's token (`+0x20`) with the key's; on a match it jumps to `0x4597D7`, parses the value, and stores it with

    0x00459819  mov  ecx, dword ptr [eax + 0x18]      ; this->values
    0x00459820  mov  dword ptr [ecx + edi*8], edx     ; values[position] = value

`EDI` is still the loop's index; the matched definition's id (`+0x24`) is never read. Every class that reads a
modifier block goes through it (`FINDINGS-modifierkinds.md`, section 2): static and event modifiers, triggered
modifiers, laws, minister types, governments, government positions, ideologies, occupation policies, strategic
resources and a faction's modifier.

Everything that then moves values between modifiers does it entry for entry over the whole vector's length - the
province rebuild's sums, the country's, the scaled copies (`FINDINGS-occupation.md`, A.4 and A.7;
`FINDINGS-revolt.md`, section 3) - so a value stays in the position it was filed in all the way into a province's
or a country's total.

## 3. Who files by id

**A building.** `CBuilding::LoadKey` keeps the matched *definition* in `effect` (`+0xC`), not a number
(`FINDINGS-modifierkinds.md`, section 3). `RebuildProvinceModifierValues`' building step adds the building's worth
with

    0x0049F4FA  mov  ecx, dword ptr [eax + 4]         ; the kind the building carries
    0x0049F501  mov  ecx, dword ptr [ecx + 0x24]      ; its id
    0x0049F504  mov  edx, dword ptr [edx + 0x18]      ; the province modifier's values
    0x0049F509  add  dword ptr [edx + ecx*8], eax     ; values[id] += level_current * effect_size / 1000

So `underground = { local_underground = 1 }` puts its level in
entry 102, which is `local_underground`'s id and `land_intel_boost`'s position - `FINDINGS-occupation.md` already
gives "value 102 (+0x330)" for it and finds no reader.

## 4. Who reads, and what each therefore gets

Readers found with `scripts/fieldchain.py` over a province's values (`--holder 0x114`) and a country's
(`--holder 0xDA8`), entries 102 to 107; positive control, the two reads of `+0x350` are the two the record already
describes.

| entry | read by | as | what a modifier block fills it with | what a building fills it with |
| --- | --- | --- | --- | --- |
| 102 (`+0x330`) | nothing found | - | `land_intel_boost` | `local_underground` |
| 103 (`+0x338`) | `UpdateIntelFunctor_SerialBody`, the country's, `0x688A33` | the radar's boost over **land** | `naval_intel_boost` | `land_intel_boost` |
| 104 (`+0x340`) | the same, `0x688A25` | the radar's boost over **sea** | `local_underground` | `naval_intel_boost` |
| 105 (`+0x348`) | `UpdateStrategicResources`, the province's, `0x68C311` | the strategic resource's efficiency, added flat | **nothing** - the second `naval_intel_boost` is never the first match | `strategic_resource_efficiency` |
| 106 (`+0x350`) | `CUnit::MovementSpeedModifier`, the province's, `0x5C8FEB`; `BuildSpeedModifierTooltip`, `0x5C8594` | the march's local speed, and the tooltip's `SPEED_MODIFIER_LOCAL_MOD` line | `strategic_resource_efficiency` | `local_unit_speed` |
| 107 (`+0x358`) | nothing found | - | `local_unit_speed` | - |

In the terms of a file's author, for a modifier block:

| the key written | what it does in the original |
| --- | --- |
| `local_unit_speed` | nothing |
| `strategic_resource_efficiency` | changes the speed of land units **in** the province, as `local_unit_speed` was meant to; the resource is untouched |
| `naval_intel_boost` | on a country, raises the radar's intelligence over **land** |
| `local_underground` | on a country, raises the radar's intelligence over **sea** |
| `land_intel_boost` | nothing |

and for a building's one modifier every key does what it says, with the catch that a building's value goes into the
*province's* modifier and the two boosts are read from the *country's*.

**What the screen says goes by the key written.** A modifier's tooltip lists each entry under the name of the
definition in the same position, so a province under `covertopsmod_sabotage` reads "Other local speed effects: -20%"
while nothing is slowed. `inferred` - from each entry carrying the definition of its own position (`CLASSES.md`), not
from reading `CModifier::DescribeAllValues` for this.

## 5. What the installs' files do

Searched: every `.txt` and `.lua` of the base game and Their Finest Hour (the install without `tfh/mod`), and of
BlackICE's working copy, for the five keys.

- **Their Finest Hour, `static_modifiers.txt`.** `covertopsmod_sabotage = { local_unit_speed = -0.2 }` and
  `covertopsmod_scout = { local_unit_speed = 0.2 }`, which `common/covert_ops.txt`'s `sabotage_area` and `scout_area`
  give every province within 60 for 30 days: **no effect on anything** - though the modifier is on the province, so
  `has_province_modifier` holds and the operation cannot be repeated there until it ends.
  `covertopsmod_damage_resource = { strategic_resource_efficiency = -0.99 }`, from `sabotage_strategic_resource`: the
  province's term of the march becomes `1000 + weather - 990`, so **a land unit standing in it marches at a hundredth
  of its speed in clear weather for 30 days**, and the resource's efficiency is what it was.
- **BlackICE** keeps those three, and adds `local_unit_speed` to `province_nuked_I` and `_II` (`-0.4`) and to nine
  `province_mud_`/`_snow_`/`_monsoon_` modifiers that nothing in the mod gives a province: none of them can slow
  anything in the original.
- **`local_underground`** is written only as the `underground` building's modifier, in all three.
- **`land_intel_boost` and `naval_intel_boost`** are written by no file of the three.

The covert operations are the player's alone - the AI gives none (`FINDINGS-espionage.md`, B.7 and its AI section) -
so in an unmodded game the fault shows only where a player sabotages a strategic resource and then moves through the
province, or expects `scout_area`/`sabotage_area` to change a speed.

## 6. Not established

- **Nothing was provoked.** The check is one covert operation: with `sabotage_strategic_resource` on a province, the
  unit panel's speed tooltip of a division standing there should show the `SPEED_MODIFIER_LOCAL_MOD` line at -99%,
  and with `sabotage_area` no such line. Or, read live, a province's values `+0x350` and `+0x358` after each.
- **What the term does below nought.** `1000 + weather + values[106]` is not floored where it is formed
  (`0x5C9014`..`0x5C9028`: `add eax,0x3E8; add eax,[esp+0x18]; imul [esi]`, then the cut by 1000), so with `-990` and
  any cold or mud the multiplier is nought or negative. What `CUnit::MovementSpeed` and the arrival's division make
  of that was not read.
- **Whether anything besides a building writes an entry by a definition's id.** No search was made for other stores
  indexed by `+0x24`.
- **Readers through another holder.** The search covers reads through a province's and a country's values. A read
  of one modifier's own values (`[x+0x18]`) at these offsets was searched for too and gives only unrelated fields at
  `+0x338` (0x18 is too common a holder to be read as a chain); a read through a call of `CModifier::GetValue` with
  the entry as its argument was not searched for.
- **Entry 102's reader.** `FINDINGS-occupation.md` found none for `local_underground`; that stands, and so
  `land_intel_boost` in a file is taken to do nothing rather than shown to.

## Corrections

- `FINDINGS-movement.md`, section 5.1, term 4, and `FINDINGS-weather.md`, section 3: "its `local_unit_speed`" is the
  province's entry 106, which a modifier block fills from `strategic_resource_efficiency` and only a building could
  fill from `local_unit_speed`. The save check of 5.1 could not have told: no province of those saves held either.
- `FINDINGS-countrymodifier.md`, section 4 and its *Not established*: "which script key writes province modifier
  entry 105" - none does; a building's `strategic_resource_efficiency` would.
- `FINDINGS-espionage.md`, the radar step: the two boosts are read by id, 103 and 104, and a file's
  `land_intel_boost` and `naval_intel_boost` are filed at 102 and 103.
- `CModifier::LoadKey`'s record said the slot "is its id below 102" and stopped there.
