# What changes a country's officers

*Read 2026-11-21 by the agent `officers`; fragment `officers-writers.json`. Addresses are **VAs** unless marked rva. Static reading of the install's `hoi3_tfh.exe`; none of the sites is near a `Patch_*` site (trap 19).*

`CCountry +0xC4` is `officers`, the officer pool, in thousandths. This file lists every writer of it in the image and answers whether anything spends, caps or decays it.

**The short answer: nothing caps the pool and nothing decays it.** Every writer that adds a signed amount floors the result at 0; none compares it with a maximum. `MAX_OFFICERS` bounds the *ratio* at `+0xD4`. The only things that take officers away in play are combat losses, a unit removed with its officers flag clear, going into exile, and script.

## 1. The search, and what it cannot see

`0xC4` is above the disp8 limit, so every `[reg + 0xC4]` in the image carries the dword `C4 00 00 00`.

- `image.findValue(0xC4)` gives **1,509** places in `.text`.
- Each was decoded backwards (1 to 11 bytes) for the instruction holding it as a memory displacement or an immediate, preferring the memory reading. The first pass took the shortest decode, which hid `mov [reg+0xC4], edi` and `cmp [reg+0xC4], imm` behind a bogus `mov reg, 0xC4` (the modrm byte `B8`-`BF` is itself an opcode); the second pass fixed that and is the one counted here.
- Stack-based operands (`esp`, `ebp`) were dropped. The four `[ebp + 0xC4]` sites were listed and all are GUI or runtime code.
- That leaves **484 instructions**: 186 stores, 38 `lea`, 28 immediates (`add reg, 0xC4` and the like), 232 loads.
- Every store, `lea` and immediate was attributed by function start and nearest recorded name. Each one in or near a `CCountry` function, or with no telling name, was read in place. The rest are constructors and methods of other classes - convoys (`+0xC4` is a convoy's end province), `CLandCombatant`, `CLeader`, `CSubUnitDefinition`, the views, the GUI and the C runtime.

**Positive control.** The scan finds every writer already known: the day's gain (`0x51E030`), `RemoveUnit` (`0x684F63`), combat (`0x5C39AA`), exile (`0x502C56`), `CCountry_Reset` (`0x4D2E83`), `LoadKey` (`0x4CDE92`, the control `FINDINGS-opsarea.md` section 5 used), and `split_troops`, which it finds as the helper at `0x43A686` whose two callers are the effect.

**What it cannot see** (`inferred` absent, not shown absent):

- a store through a pointer rebased off the country (`lea reg, [country + N]` then a disp8 store). Every `lea` and `add` of exactly `0xC4` was read - none is on a `CCountry` except `CCountry::GetOfficers`, which copies the value out - but a rebase by another constant would not show;
- a block copy over a `CCountry`. None is known;
- an index-only operand. Checked: there is none with displacement `0xC4`.

## 2. Every writer of `CCountry +0xC4`

| site | function (rva) | what it writes | when | confidence |
| --- | --- | --- | --- | --- |
| `0x4C8B3E` | `CCountry::CCountry` | 0 | construction | confirmed |
| `0x4D2E83` | `CCountry_Reset` | 0 | session reset | confirmed |
| `0x4CDE92` | `CCountry::LoadKey` | the save's `officers` | load | confirmed |
| `0x65B696`, `0x65B6F4` (floors `0x65B6B2`, `0x65B717`) | `CInGameIdler::Enter` (`0x25A2B0`) | `+=` each unit's definition `officers`, times `officers_ratio` (`+0x1C`) / 1000 where that is not 0; floored at 0 | once, a session not loaded from a save (`FINDINGS-unitstart.md`, section 7) | confirmed |
| `0x51E030` (floor `0x51E03E`) | `CDistributeNCO::Distribute` (`0x11DF40`) | `+=` share x leadership x `LEADERSHIP_TO_OFFICERS` x (1 + officer recruitment modifier), fixed 15, truncated to thousandths; floored at 0 | daily, `RunCountryDailyPass`'s leadership loop (`0x4DB610`) | confirmed |
| `0x5C39AA` (floor `0x5C39B2`) | `CUnit::SettleCombatDamage` (`0x1C3820`) | `-=` the combat loss (`FINDINGS-landbattle.md`: lost x definition officers ... x `OFFICER_COMBAT_LOSS`), the expeditionary owner's pool where there is one; floored at 0 | each combat hour a land unit loses strength | confirmed |
| `0x684F63` (floor `0x684F72`) | `CGameState::RemoveUnit` (`0x284E40`) | `-=` strength share x the regiments' officers x `OfficerRatio` / 1000; floored at 0 | only where `keepOfficers` is 0 (`FINDINGS-effectrun.md`, 3.11 and 3.12) | confirmed |
| `0x502C56` | `SetGovernmentInExile` (`0x102BC0`) | `= officers x 100 / 1000` | going into exile, not already in exile | confirmed |
| `0x9B9C1B` (floor `0x9B9C2A`) | `COfficerPoolEffect::Execute` | `+= N`, floored at 0 | the effect `officer_pool = N` | confirmed |
| `0x43A686` (floor `0x43A695`) | **`CCountry_AddOfficers`** (`0x3A680`, new) | `+= delta`, floored at 0; country in EAX | `CSplitTroopsEffect::Execute` only: `0x9BB637` takes a moved unit's officers x the giver's `OfficerRatio` / 1000 off the giver, `0x9BB661` gives the same figure to the recipient | confirmed |
| `0x417C56` | **`CCountry::SetOfficers`** (`0x17C50`, new) | `= value`, **no floor** | `COfficersChange::Apply` only (`0x5F16FD` forward, `0x5F171F` backward): the country-history key `officers = N` | confirmed |
| `0x41E1C4` | `ApplyCustomGameSettings` (`0x1D560`) | `= settings figure x 1000 + a local` | custom game mode only; not read further here | confirmed that it writes; the formula not read |
| `0x43D468` (floor `0x43D470`) | `ConsoleCmd_AddOfficers` | `+= N x 1000`, floored at 0 | the console's `addofficers` | confirmed |

Thirteen functions. Two are new to the record as functions (`CCountry_AddOfficers`, which the `split_troops` entry already cited by bare rva, and `CCountry::SetOfficers`), and one is a new *mechanic*: the history key.

### The history key `officers`

`CCountryHistory::LoadEntry` (`0x5ECA90`) has a case for the token 0x542, `officers` (`scripts/switchmap.py 0x5ECA90` prints `officers 1346 COfficersChange`). The case at `0x5EDC37` reads the value with `ParseFixedPoint` - thousandths - and builds a 0x18-byte `COfficersChange` (vftable `0x15C9A54`).

Its `Apply` (slot 7, `0x5F16A0`), forward: keeps the country's `officers` at entry `+0x14`, then `CCountry::SetOfficers(country, entry +0x10)`. Backward: sets it to the kept figure. It sets the pool outright, with no floor, no cap and no reference to the units.

- **Mod-able**: a country file's `officers = N`, dated or not.
- **Nobody uses it**: no file under Their Finest Hour's or BlackICE's `history/countries` has the key (grep, 2026-11-21).
- *Inferred, not traced*: in a new game the sum over the order of battle (`CInGameIdler::Enter`, `0x65B651`) is added on top afterwards, the history being applied before it.

## 3. The daily and hourly passes

`RunCountryDailyPass` (`0x4DA530`) has three loads of `[esi + 0xC4]` (`0x4DABFD`, `0x4DAC9A`, `0x4DAD06`). **All three are a convoy's end province**, in the daily look at the country's convoys; none is the country's officers. The pass has no direct store to `+0xC4`.

By the writer list of section 2, what the two passes can do to the pool is exactly this:

| pass | writer reached | effect |
| --- | --- | --- |
| daily | `CDistributeNCO::Distribute`, the leadership loop | the day's gain, floored at 0 |
| daily | `SetGovernmentInExile` at `0x4DBE6E` | called with 0 - an exile that leads its faction comes back; the cut to a tenth is on the going-into-exile arm, so nothing here |
| hourly (`RunCountryHourlyPass`, `0x4D8EB0`) | `CGameState::RemoveUnit` at `0x4D8FB5` and `0x4D8FFD`, flags (0, 1) | an empty land unit of a country nobody plays, and every unit of a landless country not in exile, each charged as section 2 says. An empty unit has no regiments, so the first charges nothing |
| hourly, on a worker | `CCountry::RecountUnitTotals` then `CCountry::UpdateOfficerRatio` | reads the pool, writes `+0xD0` and `+0xD4`, never `+0xC4` |

So, each `confirmed` as far as section 1's search sees:

- **Decay: none.** No writer multiplies the pool down or subtracts a rate.
- **Spend: none in the passes.** Reinforcement, upgrades, a finished unit, a placed unit and a leader's promotion do not write the pool. `CPromoteLeaderCommand`'s gate already says "no leadership, officer, money or dissent check".
- **Clamp to a maximum: none.** The only bound on the pool is the floor at 0 in each adding writer.

**`MAX_OFFICERS` is a cap on the ratio.** `CCountry::UpdateOfficerRatio` (`0x417C80`): where `officers_required` (`+0xD0`) is above 0, `OfficerRatio (+0xD4) = min(officers x 1000 / officers_required, MAX_OFFICERS)`, the `cmp eax, edi; cmovg eax, edi` at `0x417D0A`; otherwise 1000. It is applied **hourly**, as the last thing `RecountUnitTotals` does, so it comes after the day's gain only in the sense that the next hour's recount sees the larger pool. A pool above `MAX_OFFICERS` x required is kept and keeps growing; it is simply not shown in the ratio.

## 4. Deploying, reinforcing, disbanding

- **Building or deploying a unit** does not write the pool. A new unit raises `officers_required` at the next hourly recount (a finished unit waiting to be placed is already counted, `RecountUnitTotals`' third pass), so the *ratio* falls. `confirmed` by the writer list.
- **Reinforcing** does not write the pool. Lost strength cost officers when it was lost (`SettleCombatDamage`); getting it back costs none and returns none. `confirmed` by the writer list.
- **Disbanding gives nothing back and takes nothing.** `CDisbandCommand::Execute` calls `RemoveUnit(unit, 1, 1)`; the one store in `RemoveUnit` is inside the block the first flag skips (`0x684E87`). The pool is untouched and the requirement falls at the next recount, so the ratio rises. `confirmed`.
- **A unit removed any other way** (flags 0, x) costs its owner - its lender, where it is on loan - the officers of its remaining strength times the owner's ratio. `FINDINGS-effectrun.md` 3.12 has the callers.

## 5. `officers_ratio`, settled on the way

`FINDINGS-unitstart.md` left "the loader's case for `officers_ratio`" open and the record called `CCountry +0x1C` "taken to be" that key. The case is `0x5EDDDB` in `CCountryHistory::LoadEntry`: token 0x543, `ParseFixedPoint`, a 0x18-byte `COfficerRatioChange` (vftable `0x15C9A78`). Its `Apply` (`0x5F1A00`) writes entry `+0x10` into **`CCountry +0x1C`**, keeping the old value at `+0x14`. So the name is confirmed by the loader. It touches neither the pool nor `OfficerRatio`; its only reader found is the new-game sum at `0x65B67D`.

## 6. What reads the pool

All of them, by the same scan (the 232 loads; the candidates read in place):

- `CCountry::UpdateOfficerRatio` (`0x417CE1`) - the ratio; the only reader that feeds the simulation.
- `CCountry::SaveContents` (`0x4D0DC8`) - the save key `officers`.
- `SetGovernmentInExile` (`0x502C41`) - the cut's own operand.
- `CCountry::GetOfficers` (rva `0x1ECA00`), one caller (`0x6D00D5`, the top bar's officer tooltip, `BuildOfficerTooltip`); its address is taken nowhere, so it is not a Lua accessor.
- `COfficersChange::Apply` (`0x5F16BD`) - keeps the old figure for undo.
- `CCountryManpowerChange::Apply` (`0x5F17EA`) - **keeps the country's officers as the "previous manpower"**, the fault its record already describes: undoing a history `manpower` entry writes the officers figure into manpower.
- The floor compares of the adding writers.

No AI function, no trigger, no map mode and no other formula reads the pool itself; the ~20 loads in `CAIUnit_*` functions are a vector's end pointer (`[x+0xC4] - [x+0xC0] >> 2`) on the AI object.

## 7. Hardcoded or mod-able

| rule | where the number comes from |
| --- | --- |
| day's gain | `defines.lua` economy `LEADERSHIP_TO_OFFICERS` (4 in TFH); the modifier `officer_recruitment` (laws, ministers, technologies); the slider share. The formula's shape is in the exe |
| ratio cap | `defines.lua` military `MAX_OFFICERS` (1.4), read once into a static on first use |
| combat loss | `defines.lua` military `OFFICER_COMBAT_LOSS` (0.007); the `/ (n x 100)` shape is in the exe |
| removal charge | exe: remaining-strength share x definition `officers` x the owner's ratio. The brigade's `officers` is the unit file's |
| exile's tenth | exe-hardcoded: a static initialised to floor(100.5) = 100, over 1000 |
| floor at 0 | exe-hardcoded, in every adding writer |
| no pool maximum, no decay | exe: there is nothing to mod |
| starting pool | the order of battle's brigades x the history's `officers_ratio`; or the history key `officers`; both mod-able |
| `officer_pool`, `split_troops` | script |

## Not established

- **Whether the history's `officers` is applied before or after `CInGameIdler::Enter`'s sum** on a new game. Section 2 takes it as before (so the sum adds on top), from the order `Enter`'s record gives; the application of start-date history entries was not traced. No shipped file uses the key, so nothing measures it.
- **`ApplyCustomGameSettings`' formula** at `0x41E1C4` (`settings +0x54` x 1000 plus a local at `[esp+0x20]`): custom game mode, not read.
- **Other writers of `CCountry +0x1C`.** A disp8 offset, so the byte search does not apply; only `COfficerRatioChange::Apply` and the reader in `Enter` were looked at.
- **The `scenario` gate on the day's gain.** `RunCountryDailyPass` at `0x4DB5BE` zeroes the officers share while the game state's `+0xD0C` is set. The record describes that pointer two ways - "the scenario, or null in a loaded save" on the field, "in a stand-alone scenario no officers are trained" on the instruction. Start saves two days in show two days of training, which says it is null in a new campaign, but the pointer's writer was not read here. Worth one reading, because the other meaning would stop officer training in every game never saved and loaded.
- **The forms section 1 cannot see**: a rebased-pointer store and a block copy. None was met.
- `COfficerRatioChange::COfficerRatioChange` was listed for its first twelve instructions only; the two zero stores are assumed from its sibling.
- Nothing was watched running.
