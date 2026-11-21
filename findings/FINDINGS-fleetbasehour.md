# A fleet's base check in the hour, the removal of a fleet with no base, and two technology effects

Read on 2026-11-20 for OpenHOI3's loose ends "a fleet's base check in its hour" and "read and not built:
`escort_efficiency`, `radar_efficiency`". Static, on the listing; nothing here was watched in the running game.

## 1. Where a unit's hour checks its base (confirmed)

`CNavy::CheckBase` (rva `0x1D01B0`) is CNavy's slot 18, and `CAir::CheckBase` (`0x1D0E20`) CAir's. `slotcalls.py 18`
finds the call that runs them every hour: the **last step of `CUnit::CheckOrderAndCombat`** (`0x5BA2F0`, CUnit slot 31,
which CNavy's override tail-jumps into):

    0x5BAC15  lea ecx, [state + 0xB5C]; call 0x430960        ; the step before
    0x5BAC20  mov edx, [esi]
    0x5BAC22  mov eax, [edx + 0x48]                          ; slot 18
    0x5BAC25  mov ecx, esi
    0x5BAC27  call eax
    0x5BAC30  add [esi + 0x9C], -1                            ; the two countdowns, after it
    0x5BAC36  add [esi + 0xA0], -1

`RunCountryHourlyPass` calls slot 31 for every unit of every country in turn on the tick thread, so **every fleet's base is
checked at the end of its hour, idle or not**, in its country's order of units. The same function also runs as a unit
block closes (`CUnit::AfterLoad`, already recorded).

## 2. The removal of a fleet with no base (confirmed)

After the country's and the faction's walks (already recorded), at `0x5D0386`:

    if fleet->base (+0x98) != 0: done
    country = countries[fleet->owner id (+0x128)]
    if country->total_num_of_ports (+0x1060) != 0: done
    state = g_CCurrentGameState, made (0xDA8 bytes, its constructor) where it is null
    CGameState::QueueUnitRemoval(fleet in EAX, state)            ; 0x5D0443

`QueueUnitRemoval` (`0x284C80`, already recorded) pushes the unit's id pair on the end-of-hour queue, whose drain removes
each live unit with `CGameState::RemoveUnit(state, unit, 0, 1)` - its officers lost, its passengers with it, what it
commanded left at the top of the order of battle (`FINDINGS-effectrun.md`, section 3.11). So the fleet is gone at the
end of the hour in which the check found nothing, and a fleet queued twice is removed once.

`total_num_of_ports` is every province the country owns with a port and a naval base built, whoever controls it and
however damaged (`FINDINGS-scriptgaps.md`): a fleet whose country still owns a port an enemy holds is left with no base
and kept.

## 3. `escort_efficiency` (confirmed)

`CConvoy::GetDefence` (`0xC7C10`), read whole on the bytes:

    defence = escorts (+0x9C) x 5000
    if the way has provinces (+0xB8):   defence = defence x 1000 / (count x 1000)     ; _allmul, _alldiv: cut towards nought
    defence = defence x (1000 + countries[convoy +0x34] -> +0xDF8 -> +0x78) / 1000      ; imul, _alldiv, 64 bits

The country is the convoy's own. `+0xDF8 +0x78` is `escort_efficiency` by `CTechStatistics`' loader
(`FINDINGS-uinumbers2.md`), which settles the name `FINDINGS-convoys.md` had by elimination. `fieldchain.py --holder
0xDF8 --index 30 --stride 4` finds this function as **the one reader** of the field.

## 4. `radar_efficiency` (likely: no reader)

`fieldchain.py --holder 0xDF8 --index 13 --stride 4` - the same search, on `+0x34` - finds **no reader**. The positive
control is section 3: the same search on the neighbouring field of the same block finds its one reader. And the radar,
read whole for OpenHOI3's intelligence (its `docs/mechanics/intelligence.md`, section 4), takes the controller's
`radio_strength` (`+0x38`) and the radar station's level, and nothing at `+0x34`. What reads the field is the technology
tooltip, which shows it as `RADAR_EFFICIENCY_TECH` (`FINDINGS-techtext.md`). So a technology's `radar_efficiency` is
loaded and shown and, as far as a static search can say, does nothing. *Not excluded*: a read through a pointer copied
off `+0xDF8` across a call, which the chain search does not follow; a data breakpoint on a country's `+0xDF8 -> +0x34`
in the running game would settle it.

## 5. The air unit's base check, whole (confirmed)

`CAir::CheckBase` (rva `0x1D0E20`) is `0x5D0E20` to one bare `ret` at `0x5D0ECC`, 43 instructions, three `int3` and the
next function at `0x5D0ED0`. `vtable.py --holding` answers CAir slot 18 alone and `findRefs.py --callers` no direct call.
Read on 2026-11-21, static.

    0x5D0E29  cmp [ecx+0x98], 0 ; jne exit                  ; a unit with a base: nothing
    0x5D0E43  country = [g_CCountryDataBase +0x16C][unit +0x128]
    0x5D0E5C  node = country +0xD70                          ; AirBases, from the head
    0x5D0E62  best = 0x5F5DD18                               ; 99,999,000, an immediate
    0x5D0E71  node == 0: exit
    0x5D0E73  from = unit +0x130 -> +0xD0                    ; the province it is in, its id
    loop:
    0x5D0E88  province = [node], node = [node+8]
    0x5D0E98  d = CMap::DistanceBetweenProvinces(province +0xD0 in EAX, from in EDX, g_CMap) * 1000
    0x5D0EA3  cmp d, best ; jge next                         ; strictly nearer
    0x5D0EA7  candidate = province +0x54 ; best = d          ; the province's air base object
    0x5D0EB4  candidate == 0: exit
    0x5D0EC1  CUnit::SetBase(unit in EDI, candidate)

So it does one thing: **a unit with no base is given the nearest, in a straight line from where it is, of its own
country's air bases; the first of equals in the list wins; and with none it is left as it is.** There is no test of who
holds a base the unit has, none of a base's level, none of the unit's order, and no removal. The store at `0x5D0E4F` of
the unit's `+0x124` into a local is dead - the local is overwritten at `0x5D0E7F` before it is read.

**The list and its order.** `CCountry::RebuildNeighbours` (`0x4E21E0`) fills `AirBases` in the same walk of
`ControlledProvinces` (`+0xD00`) that fills `NavalBases`: at `0x4E2FC2`, `province +0x304 -> +0x20 > 0` (the air base's
level_max), a 0x10-byte node appended at the tail (`+0xD74`, count `+0xD78`), to `0x4E3014`. So the list is the
controlled provinces with an air base built to any level, working or not, in `ControlledProvinces`' order. The only
other stores to `+0xD70` are the constructor's zero and the free at `0x4CACF9`-`0x4CAD27`.

**Against `CNavy::CheckBase`** (section 2 and the record):

| | fleet | air unit |
| --- | --- | --- |
| acts when | no base, or its base held by an enemy | no base only |
| measure | `CMapProvince::NavalDistanceTo` | `CMap::DistanceBetweenProvinces` x 1000 |
| lists | the country's NavalBases, then each faction member's | the country's AirBases only |
| best starts at | 999,999,000; 1,410,000,920 for the faction walk | 99,999,000 |
| with none | queued for removal where the country owns no port | nothing |
| comparison | strictly below, first of equals | the same |

The faction's bases are tried for an air unit elsewhere, in `Province_SetController`, when its base changes hands
(already recorded): a unit that was moving or fighting then and had no candidate is the one left with `+0x98 = 0`, and
this check gives it a base of its own country's at the end of its hour.

**Callers**, all through slot 18: `CUnit::CheckOrderAndCombat`'s last step (`0x5BAC22`, section 1), `CUnit::AfterLoad`
(`0x5B815C`), `CGameState::DisposeSubUnit` (`0x684DB9`) and `CGameState::RemoveUnit` (`0x685157`). The last two are the
letting go of a carrier's air groups: `+0x98 = 0` (`0x684D5C`, `0x6850FA`), a fresh null order, the call, then
`CUnit::EnterProvince(unit +0x130)`. *How they were found*: `slotcalls.py 18` gives 1512 candidate sites of
`[reg + 0x48]`, nearly all other classes' slot 18; filtered to calls that push nothing and whose result is not read,
these four are the ones on a unit, and the two in CGameState are the only functions of the 740 that store 0 to
`[reg + 0x98]` before such a call. A filter, not a proof: one site (`0x6E8D25`, in a function `functionStart` cannot
place, in the province view's code) was not read.

**Open**: the order of `ControlledProvinces` after play, which decides ties - province-number order on a new game, a
tail append on a gained province, and a rebuild after a load, so a tie could fall otherwise after a save and load
(inferred from the record's comments, not read).
