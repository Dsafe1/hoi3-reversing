# Manpower: what the drain is made of

Written while splitting the manpower tooltip into land, air and naval, and then chasing
what "manpower rotation" actually is. Both are in `BiceLib/Hooks/Tooltips/ManpowerText.hpp`;
this is the reversing behind them.

*Where manpower comes **from** - the daily income, `max_manpower`, and what a new game starts a
country with - is `FINDINGS-manpowergain.md`, read on 2026-10-08. The reinforcement pass below
is read through line by line in `FINDINGS-unitdaily.md`, section 4, the same day: what a day
brings back, what it costs in IC, and that a brigade short by less than a thousandth of its
strength is skipped.*

Addresses are rvas, the way `project.json` wants them. The disassembler prints virtual
addresses, which are these plus `0x400000` - a trap this work fell into once already.

## The three counters

`CCountry` carries three figures that the reinforcement pass rebuilds from nothing every
day:

| offset | what | where it shows |
| --- | --- | --- |
| `+0xA98` | `reinforcement_cost`, the IC | already named, the `_REINFORCEMENT_` pool |
| `+0xA9C` | manpower **needed** to bring every subunit back to strength | `$NEED$` |
| `+0xAA0` | manpower **spent** doing it today | `$USED$` |

`+0xBCC` is the pool the spending comes out of: the pass does
`country->Manpower -= used` and floors it at zero, which is the only write to it in the
function. **That field was already named** - the Lua API's `CCountry::GetManpower`
gives it - which this work found out only after adding a second name for it. The
duplicate has been taken out.

## The reinforcement pass

`CDistributeReinforcement::Distribute` (`0x11BA60`), slot 0 of its virtual table. The
class derives from `CDistributionSetting`, so this is the reinforcement **slider**
spending what it has been allocated - and every sibling distributor (supply, upgrade,
production, research...) has its own body at the same three slots.

    zero the three counters at +0xA98, +0xA9C, +0xAA0        0x11BBF0..0x11BBFC
    build a list of the country's units wanting reinforcement, priority first
    for each unit
        for each subunit                                     0x11BF8D
            missing = maximum - strength
            if missing <= 0: next
            ...work out the manpower and the IC...
            country->manpower -= used, floored at 0          0x11C5C7
            country->reinforcement_cost += ic                0x11C5FC
            country->reinforcement_manpower_used += used     0x11C5EB
            country->reinforcement_manpower_needed += need   0x11C60C

**The subunit the share belongs to is at `[esp + 0x44]`** from `0x11BF98` to the end of
the loop body - written on the way in, read back three times after, the last at
`0x11C43D`, with the stack unmoved. That is what makes a single hook on `0x11C60C`
enough to split the total by `CRegiment` / `CWing` / `CShip`.

### What a point of strength costs in manpower

Worth writing down, because the arithmetic looks worse than it is. The pass computes

    scale = maximum x 1000 / definition->max_strength
    need  = (missing x 1000 / maximum) x (definition->build_cost_manpower x scale / 1000) / 1000

and `maximum` cancels out of it completely, leaving

    need = missing x build_cost_manpower / max_strength

**Refilling all of a subunit costs exactly what building it cost.** Both fields are on
the definition the subunit *owns* rather than on the shared type, so they already have
its technology in them.

## Troop rotation

`peacetime_manpower_rotation` is a law modifier - conscription and training laws set it -
and its name is misleading twice over.

It is read in exactly **one** place in the executable: `0x1BB171`, inside
`CUnit::UpdateDaily` - virtual slot 32, at `0x1BAF70`. Checked by pairing every fetch of
a country's modifier array (`+0xDA8`, 153 of them) with a read of entry 50 within the next
0x200 bytes; nothing else comes back.

    if (!this->IsLand()) goto the rest of the tick           0x1BB091
    ...dig in, if at war and standing still...               0x1BB097..0x1BB145
    rotation = owner->modifier.PEACETIME_MANPOWER_ROTATION   0x1BB171
    if (this->supply_received_percentage < 1000)
        rotation x= 1 + (1 - supply) x PEACETIME_MANPOWER_ROTATION_LOW_SUPPLY_FACTOR
    for each subunit
        strength = clamp(strength - maximum x rotation / 365000, 0, maximum)   0x1BB25D

The `/365000` is a thousandth-scaled rate over a year.

### Why the slot is called UpdateDaily, and what that claims

`CArmy` and `CNavy` share `0x1BAF70` and `CAir` overrides it at `0x1D0B60`; nothing else
derives from `CUnit`, so those three tables are all of it.

**The period in the name is inference, not something read off a caller.** What the code
shows is the work: rotation divides an annual rate by 365000 and applies it once a call,
and dig-in advances by exactly one level a call. Both only make sense once a day.

The caller would settle it and was not found. The slot is reached through a virtual
table, and `+0x80` as a call displacement is 150 sites in 119 functions - of the three
that also walk units, one is a cleanup whose `+0x80` is on another object, one is the
country's economic pass reached through a different class, and neither leads here.
`CInGameIdler::DailyUpdate` (`0x261CA0`) is the GUI's daily hook - map repaint and the
autosave check - and never reaches a unit.

So `Update` is the part to rely on, and `Daily` is the part to check if a caller ever
turns up.

### It costs no manpower directly

Rotation takes **strength**. The manpower only appears a step later, when the
reinforcement pass puts that strength back - so it is the reason a quiet army still
bleeds manpower, and it can be priced exactly with the formula above.

### It is land only

**`IsLand` at `0x1BB091` is the single gate**, and all three unit classes reach it.
`CArmy` and `CNavy` share `0x1BAF70`; `CAir` overrides slot 32 with `0x1D0B60`, which
does its own air-specific work and then **ends by calling `CUnit::UpdateDaily` on
every path**. So an air unit is not spared rotation by skipping the function - it
runs it and fails the test, exactly as a navy does.

Worth stating carefully because the first reading here was that `CAir` replaced the
base entirely. It does not, and the decompiler is what showed it: the tail call is
the last statement of the override.

### It is not gated on war, though it reads as though it were

The `isAtWar` test at `0x1BB0F7` belongs to the **dig-in** block above, not to rotation.
Read off the flow graph rather than off one jump: `0x1BB146` has seven incoming edges,
six of them branches taken to skip digging in -

    0x1BB146  <- 0x1BB09F(taken), 0x1BB0AC(taken), 0x1BB0B9(taken),
                 0x1BB0CF(taken), 0x1BB0F7(taken), 0x1BB13A(taken), 0x1BB13C(flow)

and the decompiler agrees: the dig-in conditions are one nested `if` whose whole body is
`dig_in_level += 1000`. Digging in needs a unit that is at war, stationary
(`movement_order_remaining_provinces_count < 1`), out of combat (`combats.count < 1`) and
two further conditions; rotation runs whichever way every one of them goes.

## Attrition

`ApplyAttrition` (`0x1C7530`), which `CUnit::UpdateDaily` calls.

    if (unit->combats.count > 0) return          // not while fighting
    if (!unit->IsLand()) return                  // 0x1C756C, the same gate rotation has
    for each subunit
        lost = province attrition x a global x maximum strength / 30000
        strength = clamp(strength - lost, 0, maximum)     0x1C76E2
        total += lost

The `/30000` makes it a monthly rate applied daily, where rotation's `/365000` is an
annual one. The attrition itself comes off the **province's** modifier, not the
country's - `[province + 0xFC + 0x18]`, entry 7 - which is why the country-modifier scan
that found rotation and trickleback finds nothing for it.

**The store at `0x1C76E2` is the same shape as rotation's** at `0x1BB25D`: the clamp, the
write through `[reg + 0x5C]`, the ceiling at `+0x30` raised after. So it is hooked the
same way and priced with the same formula. The one difference is that the unit is not in
a register - it comes off the frame at `[ebp + 8]`.

### Read whole, 2026-11-14

Read for OpenHOI3's attrition, decompiled on a copy and checked on the listing. **The "global" is `Define10`**, a fixed
0.010, and each step truncates:

    a    = GetProvinceAttrition(the unit's province, out, the brigade)
    lost = ((a x 10 / 1000) x the brigade's maximum strength / 1000) x 1000 / 30000
    GameStrategicWarfare_TallyAttrition(the brigade, lost)        where lost is not nought
    strength = clamp(strength - lost, 0, maximum); the ceiling raised to it

**`GetProvinceAttrition` (`0xA0990`) is asked per brigade**: the province and the out pointer on the stack (`ret 8`),
**the brigade in EAX** - not the unit, as the record had it. In thousandths:

    nought where the brigade's slot 9 (IsLand) says no
    base     = the province's ATTRITION modifier (CModifierValues, modifier 7)
    infra    = INFRASTRUCTURE x (1000 + LOCAL_INFRASTRUCTURE + GLOBAL_INFRASTRUCTURE) / 1000   (modifiers 12, 13, 14)
               held between Define 10 (floor of 10.5) and 1000
    weather  = CWeather::AttritionEffect(the province's weather, the brigade's owner)          (0xB3F30)
               + the brigade's unit's CommandEffect(6, winter_attrition) where the province's temperature is below 0
               floored at 0
    sum      = base + (1000 - infra) + weather
    terrain  = the brigade's definition's terrain adjuster for the province's terrain, its attrition (+0x14)
               + the terrain's own attrition (CTerrain +0x5C);   added only where above 0
    where the province's OWNER (+0x330) IsFriend(the brigade's owner, with military access):
               sum = sum x 1000 / 10000 at the front (CProvince::IsFrontProvince(false)), else 0
    answer   = (1000 + the owner's technology maximum_attrition (TechnologyStatus +0x88)) x sum / 1000, floored at 0

**`CWeather::AttritionEffect`** is a chain, the first that holds: temperature at or above HIGHTEMPERATUREATTRITIONTHRESHOLD
gives 1000, times (1000 - the owner's jungle_effects) / 1000 where the terrain's humidity is above 0; at or below
LOWTEMPERATUREATTRITIONTHRESHOLD, 1000 - winter_effects; windspeed at or above WINDATTRITIONTHRESHOLD, 1000; else 0.

**The unit panel's `unitattrition`** (`CUnitStatusEntry::Update`, `0x3593E3`) asks it of the unit's **first brigade**
(the first node of its regiments list) and writes whole percent.

**Consequences**, all of the reading: an army at home and away from the front takes nothing; at a front of its own or a
friend's, a tenth; on an enemy's ground or a neutral's, the whole; a province's land_province attrition of 1 and a
whole infrastructure give 1.000, which at a brigade of 3.0 is 0.001 a day; the infrastructure term grows as infrastructure
falls, to 0.990 more at the floor.

### At sea, and on ground nobody owns: nothing, by the null country (2026-12-07)

Read for OpenHOI3, which had troops aboard a fleet losing a sixth of their men a day in BlackICE's North Pacific
(`map/terrain.txt`, `north_pacific = { attrition = 500 }`) - which the maintainer says the original does not do. It does
not, and the reason is in the friend test, not in `ApplyAttrition`:

    owner = countries[province->owner id (+0x330)]             0x4A0ADB..0x4A0AEB, no test of the id
    if owner->IsFriend(&the brigade's owner, true):            0x4A0AF7
        sum = IsFrontProvince(false) ? sum / 10 : 0

**A province nobody owns holds owner id 0**, so the country asked is `countries[0]`, the null country. `CCountry::IsFriend`'s
second arm (`0x4EF7F9`-`0x4EF80F`) answers true where the *other* country's overlord id (`+0xF3C`) equals the asking
country's own id (`+0xCA8`) - and a country with no overlord holds 0 there, the null country's id. So **the null country
is a friend of every country with no overlord** (found for the supply pass, `FINDINGS-supplypass.md` section 4, where a
save measures it), and `CProvince::IsFrontProvince` answers false at once for a province whose owner id is 0. The sum is
set to nought:

- **a land brigade of a country with no overlord takes no attrition in any province nobody owns** - every sea, so every
  passenger of such a country, whatever the sea's terrain, weather or infrastructure term come to;
- **a puppet's brigade takes the whole sum there**: its overlord id is somebody's, no arm of `IsFriend` holds for the
  null country and it, and the sum stands - the province's modifier, 0.990 for the infrastructure a sea has none of, the
  weather, and the terrain's own attrition where above 0. In BlackICE's North Pacific that is over 500, a sixth of a
  brigade's full strength a day.

`confirmed` for the arithmetic, each instruction above read on the listing (`scripts/disasm.py 0x4A0990`, `0x4EF7C0`,
`0x5C7530`). "A sea's owner id is 0" is not read off a sea province: the routine indexes the countries by it with no
test and is reached every day for every passenger (`ApplyAttrition` has no test of being carried, below), so the id is
one that names a country, and `IsFrontProvince`'s own first test treats 0 as "nobody owns it".

**Measured by a save, the same day.** The base game's `Germany1936_01_07_22.hoi3` and `_01_08_02.hoi3`, four hours
apart across a midnight, have France's Division de Tonkin aboard a fleet at sea: its three brigades, 30 at full
strength, go 29.984 to 29.982 - troop rotation's 0.002 and nothing else. A sea's whole figure, 0.990 for the
infrastructure alone, would take `(990 x 10 / 1000) x 30000 / 1000 x 1000 / 30000` = 0.009 more, and OpenHOI3's
`SaveCheck load` over that pair, which until then took a province with no owner for no friend's, gave exactly that -
29.973 against the save's 29.982 on each of the three - and gives the save's with the null country's answer put in,
3,974 of 4,072 brigades the save's where 3,971 were. It also agrees with the maintainer's play of BlackICE, where
divisions cross the North Pacific whole. **The puppet arm is the reading alone** - nobody has watched a puppet's
division aboard. What would show that arm wrong: a puppet's passenger keeping its strength across a midnight at sea
in a game where the sea's figure makes a loss a thousandth can show.

**`ApplyAttrition` itself has no test of the unit being carried** (`CArmy +0x300`): its two gates are the battle count
(`+0x11C` above 0, `0x5C7557`) and slot 15, IsLand (`0x5C756C`), and the province it asks about is the unit's own
(`+0x130`), which for a passenger is the sea its fleet is in. `FINDINGS-transport.md` A.4 took that, rightly, for
"attrition is asked for a passenger" and, wrongly, for "a passenger suffers the sea's attrition": the answer it is given
is nought. The unit panel's `unitattrition` therefore reads 0% aboard, and its tooltip (`BuildAttritionTooltip`, the same
friend test first) `IN_FRIENDLY_FOR_ATT` alone.

## What an overloaded fleet does to its cargo

`CheckTransportOverload` (`0x1CFBD0`), the last thing `CUnit::UpdateDaily` does and only
for a fleet. **It throws cargo overboard until the load fits**, re-measuring each pass:

    do
        for each unit in fleet->carrying
            if (its province's info byte +0x22 is set)
                RemoveFromTransport(...)          # writes CUnit::carrying
                unit->EnterProvince(province)     # writes current_province_ptr
            else
                RemoveRegimentFromUnit(its first regiment)   # clears regiment->unit_ptr
                delete that regiment
                if that was its last, post {unit->type, unit->id} into the game
                    state's message ring at +0xBF8, through an interlocked slot
    while (carried weight > capacity)

So a unit that **can** be put ashore is put ashore, and one that cannot is taken apart a
regiment at a time until the fleet is within its `transport_capacity`.

The two writes are what settle it and neither is a guess: `0x1CF19F` writes
`CUnit::carrying` and `0x1BF4D3` writes `current_province_ptr`. Which units are eligible
turns on a byte of the province's info object at `+0x22`; 246 places in the image read
it, so it is something fundamental - most likely land against sea - but nothing read here
says which way round.

## Casualty trickleback

`AddCasualtyTrickleback` (`0x1C3F30`), the only reader of the `casualty_trickleback`
modifier in the executable.

    manpower = casualties x build_cost_manpower / max_strength
             x (trickleback + a technology bonus) / 100000
    country->Manpower += manpower, floored at 0       0x1C3FF2

The first half is the reinforcement pass's own pricing, so a casualty is valued at what
replacing it costs and the modifier decides how much of that comes home. It credits the
**expeditionary owner** where the unit has one (`+0x28C`), the owner otherwise.

**The technology bonus is the technologies' `casualty_trickleback`** (read 2026-11-21): at `0x5C3FA4`, `trickleback =
modifiers (+0xDA8) +0x2E8 + CTechnologyStatus (+0xDF8) +0x84`, then `jns`, else nought - the modifier and the technology
figure of the same name (`FINDINGS-fieldmap.md`), summed before the floor. The base game's industry technology gives 0.01
a level.

**Nothing to price at the hook**: unlike attrition and rotation, the game hands over a
manpower figure already.

No signature is recorded for it. The compiler gave it a register convention - the unit in
`eax`, the casualties on the stack - so it cannot be written as an ordinary function, the
same reason `CCountry::IsEnemy`'s second overload has none.

### Attrition runs, and its gate is `in_game`

`ApplyAttrition` has **exactly one caller**, and it is behind
`if (g_CCurrentGameState->in_game)` at `0x1BB3E8` in `CUnit::UpdateDaily`.

`CCurrentGameState +0xDA4` is **"the in-game screen is live"**. One instruction in the
whole executable writes it nonzero - `mov byte [ecx + 0xDA4], 1` at `0x25D126`, inside
`CInGameIdler` slot 3, after the session is built and before the in-game GUI is - and it
is unconditional on its path, so it opens in every game. `CFrontEnd` slot 3 clears it on
the way back out, and about twenty other sites test it before touching live game data.

So the gate is not about attrition at all. It guards the end-of-day unit upkeep as a
whole - `ApplyAttrition` and `CheckTransportOverload` both - against running while no
game is on screen.

**Measured, not only traced.** Sampling the byte every frame gives 0 at the main menu
with the pointer already live, 1 once a campaign is up, and 0 again on returning to the
menu. The 0 -> 1 was seen while the clock still reported not-in-play, which is the write
landing before the in-game GUI is built. So both the set in `CInGameIdler` and the clear
in `CFrontEnd` hold at runtime. The tool is `Reversing/Watch.hpp`, which hooks nothing -
it reads the one pointer a frame and refuses an offset outside the object.

**Counted in a running game**, which settles how much of this block actually runs. Three
counters on the gate, over four game days of an ordinary campaign:

| | per day |
| --- | --- |
| the gate is reached | ~8270, once per unit |
| the gate is passed | ~8270, the same number every day |
| the inner branch is taken | ~860 |

Reached and passed are *identical* on every row, which is what `in_game` being 1 for the
whole session predicts, and is how the counters show they are counting rather than
sitting still. So `ApplyAttrition` runs for every unit in the game every day.

The inner branch is `IsNaval` - slot 16, which `CNavy` overrides and `CArmy` and `CAir`
inherit from `CUnit` - so `CheckTransportOverload` runs for every *fleet* every day, and
about 10.4% of the units in that campaign were fleets. That agrees with the signature
from the other direction: it takes a `CNavy*`.

Neither of those was dead code, which is the thing the disassembly could not say.

**`in_game` is the straight answer to a question BiceLib has always had to infer.**
`CCurrentGameState::current()` being non-null proves only that a session was started at
some point, which is why the Present hook watches the clock instead. This byte is the
game's own flag. Nothing has been changed to use it - the clock check works, and swapping
a load-bearing guard is its own piece of work - but it is there.

**Two earlier readings of this byte were wrong**, and in the same way. It was first
written up here as a leftover development switch that might mean attrition never runs,
and then guessed at as an `EnableAttrition` setting. Both took the shape of the code -
a byte, zeroed at construction, gating a whole mechanic - as evidence of intent. It is
the shape of a lifecycle flag too, and that is what it turned out to be.

Two things went wrong mechanically, and both are worth knowing because they will happen
again:

- **A search that cannot be run cleanly returns "nothing found", and "nothing found"
  got written up as "probably nothing there".** One game day settled what the scan could
  not. The live counter now beside the DLL exists because of this.
- **The scan was drowned by inlining.** MSVC inlined the `GetCurrentGameState()` lazy
  singleton at 3054 sites, and every copy ends with the constructor tail zeroing this
  byte - so 2772 of the 2820 hits on displacement `0xDA4` are one inlined constructor.
  Filtering on "is the `CCurrentGameState` vftable written within the preceding 0x30
  bytes" cuts it to 48, of which exactly one writes a nonzero value. A second factor:
  the writer sits `0x2E76` into a `0x7900`-byte function, past `image.functionStart`'s
  default `limit`, so it reported no owning function and looked unattributable.

`CCurrentGameState`'s recorded size of `0xDA8` is confirmed correct: every use of the
displacement is byte-sized, `0xDA5`..`0xDA7` are used nowhere, and the 3054 allocation
sites all pass `0xDA8`. So `+0xDA4` is the last field, followed by padding.

### Why these two are averaged rather than projected

Rotation is a rate, so one day of it projects honestly over a month. These two are not:
attrition depends on where the army is standing, and trickleback only happens when
somebody is being shot at. BiceLib keeps 30 days of each and reports the average day
times a month, which starts rough and settles.

## The `country` block of defines.lua

`CDefines +0xCC` points at it, one dword per entry in file order, x1000 - the same shape
as the `economy` block at `+0x9C`.

**Anchored at both ends rather than counted from one.** Pairing each fetch of `+0xCC`
with the read that follows it names **38 of the block's 43 entries**, from `CORE_LOSE` at
`+0x0` to `SPY_MILITARY_INTEL_LOCAL_TIME_BASE` at `+0xA8`, with the stride holding all the
way through. `PEACETIME_MANPOWER_ROTATION_LOW_SUPPLY_FACTOR` is entry 30 at `+0x78`, read
at `0x1BB184`, which is what tied rotation's low-supply scaling to the comment the mod's
own `defines.lua` puts on that line. The five with no reader found (4, 9, 10, 11, 35) are
named from their place in the file alone.

## The tooltip

`0x2D0540`, `__cdecl`, taking the string to build and the country's tag. The only
reference to `MANPOWER_DETAILS_IRO` in the image.

It reads `+0xA9C` and `+0xAA0`, formats each with `FormatFixedPoint` (`0x65ACA0`,
`__stdcall`, `ret 0xC`: the value over a thousand with as many decimals as asked for, no
separators), and replaces `$NEED$` and `$USED$`. **The whole thing exists twice**, once
with two decimals and once with one, chosen at `0x2D0639` by whether the need reaches
10000 - which is why `0x2D0885`, the first call after both halves converge, is where
BiceLib adds its own variables.
