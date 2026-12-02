# Movement: the order, the route, the hourly march, and how far apart two provinces are

Read statically out of `hoi3_tfh.exe` on 2026-10-09, for the rewrite's movement. Addresses are
**VAs** unless a line says rva; `rva = VA - 0x400000`. Only valid for this build. The distance
rule of section 6 was afterwards checked against the cache the game itself wrote; nothing else
here was checked against a running game, and the last section says what was not read.

**In one line.** A unit holds a list of the provinces still ahead of it and one number, its
progress towards the first of them. Every hour it adds its **speed** to the progress, and when
the progress reaches the **distance** of the edge between the province it is in and the next,
it enters the next and keeps what is left over. The speed is the slowest brigade's
`maximum_speed` times a product of modifiers times `LAND_SPEED_MODIFIER`; the distance is **not
geometric** - it is the sum of the terrain `movement_cost` of every pixel on a walk between the
two provinces' unit points, worked out once when the map cache is built.

This corrects three things already in the record, each in its own section: `CTerrain +0x44
movement_cost` was recorded as "parsed and then never used" (section 6), `ProvinceEdge +0xC`
as "not geometric and not settled" in `FINDINGS-mapbuild.md` (section 6, which also finds the
writer of the bearing that write-up could not), and the weather term of the speed as reading
the province the unit is *heading for* (section 4: it is the one it is *in*).

---

## 1. The click: `CUnit::OrderToProvince`

`CUnit` slot 6 (`0x5C1AD0`, `ret 8`): `(province, bool append)`. It is what a right click on the
map reaches for each selected unit; `append` is the shift key - it is what keeps the path the
unit already has, and the maintainer confirmed the key from play on 2026-10-09 ("Yes it is
shift"); the caller that reads the keyboard was not looked for.

- a unit in a battle is never appended to: `append` is cleared;
- nothing happens for a unit with no brigades, for one that is retreating, or for one with an
  AI agent on any HQ above it;
- a land unit of the player's, outside the battle plan branch (`0x5B59C0`, not read):
  - the province is **the one it stands in**, and either `append` is clear or it has no path:
    a `CCancelMovementCommand` for the unit;
  - `CUnit::CanMoveTo(province)` (slot 35, already recorded) says no: the
    `illegal_selection_projection` effect on the province (section 13) and the `error` sound;
  - otherwise the `legal_selection_projection` effect (section 13), the sound `army_move`, and
    `CMoveCommand(unit, province id, clear = !append, safe = 0, very_safe = 0)`.
- a fleet and a wing take their own branches (`navy_move`, `air_move`), which were not read
  through; both end in the same `CMoveCommand`.

So **`CMoveCommand +0x68`, recorded as `mode_68`, is `clear`** - the key its `LoadKey` saves it
under (`avoid`, `clear`, `location`, `province`, `safe`, `unit`), and the opposite of
`append`.

## 2. The command: `CMoveCommand::Execute`

Slot 6 (`0x5D88C0`), recorded as `CMoveCommand::RouteUnit`; it is the command's `Execute`. In
order:

1. target `-1` means "retreat": `CUnit::FindRetreatProvince` picks the province, and nothing
   happens if there is none. (The retreat button of a battle posts exactly this, `0x732190`.)
2. a unit whose order has type `0x6E7` takes another path (`0x59EB10`, not read) and returns.
3. a fleet in a battle that does not yet want to disengage only notes the target (`+0xAC`) and
   sets `disengage`.
4. **where the route starts**: with `clear` unset and a path already there, from the **last**
   province of that path; otherwise from the province the unit is in.
5. the finder: `CVerySafePathFind` if `very_safe`, else `CSafePathFind` if `safe`, else
   `CPathFind` - all three built side by side on the stack.
6. `CPathFind::Find(finder, unit, from, to, &path)`.
   - found: `SetUnitPath(unit, &path, clear)`, the unit's two dates `+0xCC` and `+0xD0` are set
     to the null date, and its order is replaced by a null order (`CreateOrder(0x18D)`).
   - not found: the unit keeps what it had, and `+0x8C` / `+0x90` take the target province and
     the current hour - a record of the failed order, whose reader was not looked for.

## 3. The route: `CPathFind::Find`

`0x5A12B0`, already recorded as an A\* search. What the earlier reading did not say:

- **A province is settled the first time it is reached.** The visited byte is set when a
  neighbour passes `MayStep`, not when it is taken off the open list, and a visited province is
  never looked at again - so a cheaper way to it found later does not replace the first. The
  routes are therefore not always the cheapest.
- **The open list is one sorted chain**, threaded through an array of "next" indices: a new
  province goes in before the first one whose `f` is not smaller, so of equal ones the newest
  is taken first.
- **`f = g + h`**: `g` is the sum of `StepCost` so far and `h` is
  `IntegerSqrt(dx*dx + dy*dy) * 1000 * 1250 / 1000`, the straight line in map pixels between
  the bounding-box centres (`CProvinceTemplate +0x2C/+0x30`), `dx` wrapped at the map's width,
  times 1.25. The 1250 is a startup constant (`0x1A88618`, the floor of the float 1250.5).
- a neighbour whose `StepCost` is negative, or whose template flag `+0x13D` is clear, is
  marked visited and never queued.
- neighbours are tried in the order of the province's edge vector (section 7).
- the path handed back **leaves out the start and includes the goal**: `0x5A11F0` builds it
  from the came-from chain and `Find` then drops its first node.

`StepCost` (slot 0, `0x5A2A00`) is the edge's distance, times 1.1 into a province a country
hostile to the unit's owner controls, or times 2 when the owner also knows of units standing
there (intel 2 or more) - as recorded.

### May the unit go there at all

`CPathFind::MayUse` (slot 1) asks the unit's slot 34 about the **goal** - and for a fleet also
`0x4A7D70`, a sea connection test. `CPathFind::MayStep` (slot 2), for every step, in order:

1. the edge's kind is 3 (impassable): no.
2. the goal's template flag `+0x13D` is clear: no.
3. `IsCrossingBlocked(unit, edge)` (`0x5A2600`): on an edge of **kind 1** with a crossed
   province, for a unit that is not air - the crossed province is land and a country hostile to
   the owner controls it, or it is sea and a hostile fleet that is not retreating and has ships
   is in it: no.
4. a fleet may go land to sea and sea to land only through the one sea province a land
   province names (`CProvinceTemplate +0xA4`), never land to land.
5. the unit's slot 34 about the province stepped into: section 3.1.
6. for a land unit stepping into a province its own country does not control: the three
   recorded tests against a hostile controller (strength under the shatter threshold; no
   supplies received while it uses some; no fuel received while it uses some), and then
   **military access**: if the owner has access to the country controlling `from`, that country
   is not at war with the one controlling `to`, and the owner **is** at war with the one
   controlling `to` - no. A country cannot be attacked out of a neutral that merely lets you
   through. Read on the listing 2026-11-14: section 12.1.

### 3.1 Slot 34: may this unit stand in that province

`CUnit::MayStandIn` (`0x5C2AE0`, the base):

    the province's template flag +0x13D is clear                       -> no
    its controller is the controller of the province the unit is in    -> yes
    CCountry::MayEnterProvince(owner, province, false)                 -> yes
    the unit is on land, the province is the sea province its own names,
        and the unit's slot 34 says no to the province it is in        -> yes
    otherwise                                                          -> no

`CArmy::MayStandIn` (`0x5CE2A0`) goes first for a land unit:

    a sea province   -> only if a fleet of the same owner is there that is not in a battle, not
                        moving, not retreating, and can still carry the unit's weight
                        (0x5CEFB0: transport_capacity against what it carries plus this unit)
    a land province  -> its owner area's slot 0 has to say yes (not read; a COwnerArea or a
                        CNullOwnerArea), then yes outright where the byte at CArmy +0x1A8 is set
                        and the province's owner is the owner of the province the unit is in,
                        and the base test otherwise.

`CCountry::MayEnterProvince` (`0x4EFA50`; the country in `this`, the province in EDI, one bool
that also asks the canal test `0x4A7E30`) is the rule of **whose ground a country may walk on**:

    no, when the template flag +0x13D is clear
    no, when all of these hold:
        the country is at war with neither the province's owner nor its controller
        the province is land
        its controller is not friendly to the country
        its owner is not friendly either, or the owner is at war with the controller
        the province has an owner
        the country is not REB
    yes otherwise

with "friendly" being `CCountry::IsFriendly(country, tag, true)`, already recorded: the
country itself, its overlord or puppet, a faction or alliance partner, a co-belligerent, or
one it has military access to. So ground can be entered when it is one's own or a friend's,
when it belongs to nobody, or when one is at war with whoever owns or holds it.

### 3.2 An undeclared war is not a war here

*Read 2026-11-10, on the listing, after the maintainer put western Poland under an
`undeclared_war` of Germany's against Poland and found nothing could be attacked there.*

Every "at war" in `MayEnterProvince` is the **declared** war, `CDiplomacyStatus +0x20`:
`cmp dword [edx+0x20],0` at `0x4EFA9C` for the owner (`+0x330`), at `0x4EFAB5` for the controller
(`+0x338`), and at `0x4EFB15` for the owner against the controller. The undeclared war (`+0x24`)
is never read, and `UndeclaredWarCoversProvince` (`0x4763A0`) is not called from the body. So an
undeclared war over a **land** region lets neither side step onto the other's ground - no order
into it is legal, so no battle starts and nothing is taken. At sea nobody owns the water, which
is why the three Atlantic regions of Their Finest Hour work.

What happens **once a unit stands there** does see it. A land unit may stand in a covered province
by military access, which makes the ground a friend's (`IsFriendly` with `true`), and then:

- `CCombatManager::CheckForCombat` and `CUnit::CanEngage` fight the other side's units there
  (`FINDINGS-landbattle.md`);
- `CMapProvince::TakeControl`'s step 3 asks `CCountry::IsEnemy(controller, by, province)` - the
  province form, `call 0x42F210` at `0x4A1E8C` with the province in EDI - which answers yes for
  a covered province, so the walker takes it rather than leaving it to its controller.

So **undeclared war plus military access** should give fighting and capture inside the region and
nowhere else. That is a prediction from the reading; the maintainer's test of it was pending
when this was written.

### 3.3 Nor are the rebels an enemy here

*Read 2026-11-30, on the listing, after a revolt on a border in OpenHOI3 let the neighbour's
troops in to fight it.*

`+0x20` is the pair's `CWar` pointer, and REB is in no war. The rebels are "at war with everybody"
only where a test asks the tag: `CCountry::IsEnemyTag` (`0x42F1B0`) makes the same `+0x20` test and
then compares the tag bytes against `R`, `E`, `B` on either side. `MayEnterProvince` makes no tag
compare until its last line, which asks whether the **walking** country is REB (`call 0x42EFD0` at
`0x4EFB2E`). So for a province whose owner is a neutral and whose controller is REB:

- a third country is at war with neither by `+0x20`; REB is no friend of it, nor is the owner -
  **no**. The neighbour's troops stay out, which is what OpenHOI3 had wrong;
- the owner, and the owner's friend - an ally, a puppet, one with access - pass the owner test,
  the owner being friendly and not at war with REB by `+0x20` - **yes**;
- REB itself falls through to the last line - **yes**, anywhere.

`confirmed` on the listing. Shown wrong by any writer that sets `+0x20` on a status with REB on
one side; none was looked for.

## 4. Setting off: `SetUnitPath`

`0x5C9AC0`, `(unit, path, clear)`:

1. a unit in a battle first asks every battle whether it may leave (`0x5C0000`) and does
   nothing if none says so; otherwise it leaves them all (`0x5BFF70`), and where it was still
   holding ground (`0x5C0160`) it is marked **retreating** (`+0x158`).
2. with `clear`: **the progress (`+0x14C`) and the arrow's counter (`+0x154`) go back to zero
   unless the new path begins with the province the old one began with**, and the old path is
   emptied. So re-ordering a unit towards the province it was already walking to keeps what it
   has walked. Without `clear` the old path stays and the new provinces are added to its end.
3. a land unit at sea given a one-province path onto hostile land: the AI of the theatre there
   is told (`0x8D56A0`).
4. the provinces are appended, 16-byte nodes of a province id.
5. `0x44DCC0` on the game state, and with a path now set `CUnit::ShowMoving` (`0x5C9E10`): the
   avatar goes to the province's **moving** point, plays `move`, the arrow is made
   (`0x5CC230`), and the unit's counter changes stack (`CProvinceTemplate::MoveUnitCounter`).

The fields, on `CUnit`:

| offset | | |
| --- | --- | --- |
| `+0x134` | `previous` | the province it was in before this one; written just before every entry |
| `+0x138`, `+0x13C`, `+0x140` | the path | a `CList` of province ids: first node, last node, count |
| `+0x144` | | the list's "do not unlink" byte |
| `+0x14C` | `movement_progress` | thousandths, towards the first province of the path |
| `+0x150`, `+0x154` | | whole per cent of the way, for the arrow: `progress * 100 / distance` capped at 100, and a running sum of the hour's share |
| `+0x158` | `retreat` | |
| `+0xCC` | | an hour before which the unit does not move at all |
| `+0xD0` | `end_date` | an hour before which it does not **arrive**: it waits with full progress |
| `+0xD4` | `attack_delay` | thousandths of an hour |
| `+0x188` | | the arrow object, and `+0x18C` `arrow_state` |

**`+0x134` is recorded as `supplied_from_province_ptr`** with a comment already doubting it;
`CUnit::AdvanceMovement` stores the current province there immediately before
`CUnit::EnterProvince`, which with the save key `previous` settles it. `+0x138` and `+0x13C`
are recorded as province pointers and are list nodes: a province is reached as
`map->provinces[*node]`.

## 5. The hour: `CUnit::AdvanceMovement`

`0x5CA430`, `bool (unit, bool addSpeed)`, `ret 8`. `CUnit::CheckOrderAndCombat` (slot 31)
calls it for a unit with a path, **once with `addSpeed` set and then again with it clear for as
long as it answers true** (`0x5BAB26`..`0x5BAB3A`) - which is how one hour can carry a unit
through more than one short province.

**Corrected 2026-10-09.** This said `CUnit::UpdateHourly` calls it near its end. The two calls
lie in the function that starts at `0x5BA2F0`, which is `CheckOrderAndCombat`; `UpdateHourly` is
the function before it. So a unit moves **before** its organisation is seen to, on the tick
thread, one country after another - not on the worker threads. `FINDINGS-seaair.md`, section 3,
has the whole of that routine in order.

In order:

1. no brigades: stop.
2. progress zero, an attack delay still running, and the order not a strategic redeployment
   (type `0x5A4`): stop. A unit does not set off while it is delayed, but one already under
   way keeps walking.
3. a land unit at sea about to land on enemy ground, when its slot 33 says it cannot fight:
   the move is cancelled unless another of its country's units is landing on the same
   province.
4. the current hour is before `+0xCC`: stop.
5. the first province of the path is the one the unit is in: that node is dropped and the
   progress set to zero. Stop.
6. a wing in a battle that is not retreating: stop.
7. a land unit whose next province is controlled by an enemy, that has no battle for that
   province, and **has received no supplies** (`+0xFC` zero): the move is cancelled - and a
   unit that was retreating is removed from the game instead.
8. `speed = CUnit::MovementSpeed(unit)` and `distance = CUnit::MovementDistance(unit)`. With
   `addSpeed`, `progress += speed` - and nothing is added under a `support_attack` order (type
   `0x4E5`). A negative progress becomes zero.
9. **in a battle**: the progress is held at `distance` and the hour ends. The unit does not
   enter while it is fighting.
10. otherwise the two per cent figures of the arrow are brought up to date, and:
    - the unit has a battle in that province: stop;
    - the province the unit is in has no edge to the next (`CProvinceTemplate::HasEdgeTo`), or
      `IsCrossingBlocked` says no for a unit that is not air: **the move is cancelled**;
    - `progress < distance`: stop;
    - the hour is before `end_date`: `progress = distance`, stop;
11. **it arrives.** The first node is dropped, `progress -= distance`, the arrow counter is
    zeroed, and **`progress = 0` where an attack delay is running**. Its `current_combat` is
    left, `retreat` is cleared. If slot 34 no longer allows the province the move is
    cancelled; otherwise `previous = current`, `CUnit::EnterProvince(next)` and
    `CCombatManager::CheckForCombat`, and the AI of the theatre and of every country at war
    with the owner are told.
12. no battle came of it and the path is empty: `CUnit::AnnounceArrival` (`0x5C0D50`) - the
    message `UNITARRIVED_LAND`, `_NAVAL` or `_AIR` to the player, only for the player's own
    units and not under orders `0x42E`, `0x6E8`, `0x6E9` - the avatar plays `idle`, goes back
    to the standing point and the counter changes stack.
13. the answer: true when a path is left, the unit is in no battle, and the progress it kept
    already covers the next distance.

`CUnit::CancelMovement` (`0x5C9430`, `(unit, bool resetOrder)`) is the other way out: both
dates to null, a null order if asked, out of any battle it was attacking in, progress and
arrow counter zeroed, the path emptied, the avatar back to `idle` at the standing point, and -
standing on enemy ground, not retreating, in no battle - `CheckForCombat`.

**The halt the player gives is that, with the order reset**: `CCancelMovementCommand::Execute`
(`0x5D9770`, slot 6; read 2026-10-10) finds the unit by its id and calls
`CUnit::CancelMovement(unit, true)` and nothing else. Both a click on the unit's own province
and the unit panel's cancel button (for a land unit with a path that is not retreating,
`FINDINGS-unitpanel.md`, section 6) post it. The attack delay is not touched.

`CUnit::NextArrivalHour` (`0x5CA1A0`) is what an arrival date is shown from:

    hours = ceil( (distance - progress) / speed )
    hour  = max( now + attack_delay / 1000 + hours, end_date )

### 5.1 Speed

`CUnit::MovementSpeed` (`0x5C9140`), thousandths an hour:

    landing from the sea (a land unit at sea, next province land, carried by a fleet):
        AMPHIBIOUS_INVADE_SPEED_BASE + the fleet's amphibious_invasion_speed
    a land unit under a strategic redeployment order:
        STRAT_REDEP_BASE_SPEED * clamp(infra * (1000 + two modifiers) / 1000, 10, 1000) / 1000
        (the province's +0x60, +0x68 and +0x70 of its modifier block: read, not named)
    otherwise:
        maximum_speed * CUnit::MovementSpeedModifier / 1000

and then times `LAND_SPEED_MODIFIER`, `NAVAL_SPEED_MODIFIER` or `AIR_SPEED_MODIFIER` by the
unit's kind. `maximum_speed` is the unit's own definition's (`CUnit +0xC8`, `+0x108`), which
`CUnit::RebuildDefinition` keeps as the **minimum** over its brigades.

`CUnit::MovementSpeedModifier` (`0x5C8D10`) was recorded as a list of terms "read once each".
Read through now; it starts at 1000 and multiplies, each `x * term / 1000` cut:

1. **in a battle with a path**: where the unit is on the attacking side of one,
   `min(1000, max(10, (1000 + the country's combat_movement_speed + its technology figure +
   the leader effect of type 5) * (COMBAT_MOVEMENT_SPEED + the battle's own figure) / 1000))`;
   where it is in a battle on the other side the factor is the floor, 10.
2. **fuel**, for a land or sea unit that is not retreating, does not have the byte `+0x1A8`
   set, and whose definition uses fuel: `fuel_received * 900 / 1000 + 100`. A tenth of the
   speed with no fuel, all of it with a full ration. (`0x1A887B0` is 900 and `0x1A8874C` is
   100, both startup constants.)
3. **with a path**, for the *next* province:
   - `1000 + the unit definition's terrain adjuster for that province's terrain, its
     movement figure` - the average of the brigades';
   - `1000 + 0x5D0F80(unit, 0x1C, the terrain's name)`, a leader's trait for the terrain;
   - where the edge from the province it is in to the next is of **kind 1 or 2**,
     `1000 + the definition's river adjuster's movement` (`+0xA4`). A strait and a river
     crossing cost the same.
4. **a land unit**, for the province it is **in**:
   `1000 + CWeather::MovementEffect(its weather, owner) + its local_unit_speed`
   (`0x5C8FDF`: `mov eax,[ebx+0x130]`, the current province, then its modifier block and its
   weather at `+0x68`). `FINDINGS-weather.md` section 3 calls this province "where it is
   heading"; it is where it stands. **"Its `local_unit_speed`" is the province's modifier entry
   106** (`+0x350`), the entry of that kind's id - and a modifier block's `local_unit_speed` is
   not filed there but in entry 107, which nothing reads, while `strategic_resource_efficiency`
   is. Only a building's modifier of that key would reach this term
   (`FINDINGS-modifierslots.md`, 2026-12-02).
5. **a land unit**: `1000 + (the country's amm_movement_speed) * (the share of its brigades
   that are is_mobile) / 1000`, where that share is positive. `rubber` is what gives
   `amm_movement_speed` in the base game. (`CSubUnitDefinition +0x35` is `is_mobile`.)
6. **retreating**: `1000 + 100`. A retreat is a tenth faster.

Infrastructure is not a term. It decides the speed of a strategic redeployment and nothing of
an ordinary march.

**Checked against savegames, 2026-10-09.** Four saves of one unmodded game, 4 January 12:00 to
8 January 02:00 of 1936, in which the AI has some 480 of 950 divisions on the move. For every
division with the same `location` and the same `path` in two saves, no
`strategic_redeployment`, no `attack_delay` and no `combat`, the speed above was worked out
from the earlier save - its regiments, its `fuel`, the `weather` block of the province it is
in - and multiplied by the hours between, and set against the difference of the two
`movement_progress` figures (OpenHOI3's `tools/OpenHOI3.SaveCheck`, `march`):

| saves | weather effect and fuel the same in both | one of them changed in between |
| --- | --- | --- |
| 7 Jan 22:00 -> 8 Jan 02:00, 4 hours | **301 of 301 equal to the thousandth** | 73 of 73 between the two speeds |
| 7 Jan 14:00 -> 22:00, 8 hours | 289 of 290 | 65 of 68 |
| 4 Jan 12:00 -> 7 Jan 14:00, 74 hours | 151 of 167 | 32 of 40 |

That is terms 2 (fuel), 3 (terrain), the river part of 3, 4 (weather plus local speed) and 5
(`is_mobile`), both truncations and `LAND_SPEED_MODIFIER`, over infantry, cavalry, motorised,
armoured, garrison and mountain divisions. The misses of the longer spans are weather that was
something else in between than at either end. Three things the saves add:

- **`-637`** is what a frozen Soviet province costs: `COLDMOVEMENTMODIFIER` -750 times
  `(1000 - 150)/1000`, the 150 being `winter_effects` from the strategic resource `fur`. The
  country scaling of section 3 of `FINDINGS-weather.md` is therefore live in the base game.
- **the day's fuel arrives between 22:00 and 02:00**: a division with `fuel=0.000` in one save
  and `0.344` in the next gained two hours at each speed.
- **`movement_progress` is below the edge's distance in all 1,482 moving divisions** of the
  three earlier saves, and the first province of every `path` is a neighbour of `location` -
  the arrival of section 5, seen from outside.

Not covered by it: the hour of an arrival, a strategic redeployment, and the route. Of the
AI's paths 436 of 475 are what `CPathFind` as read in section 3 finds from `location` to the
path's end; the others may be `CSafePathFind`'s or `CVerySafePathFind`'s, or orders given in
stages, and were not followed up.

### 5.2 Distance

`CUnit::MovementDistance` (`0x5C9340`):

    no path                                   -> 0
    landing from the sea                      -> AMPHIBIOUS_INVADE_MOVEMENT_COST
    the province it is in has an edge to the next one of the path
                                              -> that edge's distance (ProvinceEdge +0xC)
    no such edge                              -> 1000

## 6. What an edge's distance is: `CProvinceTemplate::MeasureEdges`

`0x4A9E70`, the template in EDI, called by `CMap::LoadMapFiles` for every province from 1 up
(`0x48AE90`..`0x48AEB5`) **only when the map cache is being rebuilt** - otherwise the numbers
come straight out of `map/cache/adjacencies.bin`. For each edge of the province:

    distance = 0
    (x, y)   = this province's unit point          (CProvinceTemplate +0x64, +0x68)
    (tx, ty) = the neighbour's unit point
    this is land and the neighbour sea   -> (x, y)   = this province's naval base position
    the neighbour is land and this sea   -> (tx, ty) = the neighbour's naval base position
                                            (building_positions[naval_base], cut to ints)
    bearing = floor((atan2(...) / 2pi + 0.5 + 0.0005) * 1000)       # +0x10; see below

    until (x, y) is (tx, ty):
        t = the terrain painted at (x, y) in the terrain bitmap     # palette index 0 if off the map
        the river bitmap's byte at (x, y) is under 0xFE, and the edge's kind is 0
                                                                     -> its kind becomes 2
        distance += t.movement_cost                                  # CTerrain +0x44, thousandths
        x steps one pixel towards tx - the short way round the map - and
        y steps one pixel towards ty, both in the same turn

So the walk is diagonal until one coordinate is right and straight after, it is
`max(|dx|, |dy|)` pixels long, the pixel started from is counted and the one arrived at is
not, and each pixel costs what the terrain painted on it costs. **A pixel is a kilometre of
plains.** Three consequences:

- **`CTerrain +0x44 movement_cost` is used, here and only here** as far as was found: the
  record's "parsed and then never used" is wrong. It is spent once, when the cache is built,
  which is why a search of the simulation for a reader finds none - and why **changing
  `movement_cost` in `terrain.txt` does nothing until the cache is rebuilt**. `terrain.txt` is
  one of the seven files of the cache stamp, so the game does that by itself.
- the distance from A to B and from B to A differ: the two walks count different ends, and the
  diagonal part runs through different pixels.
- **a river is a line of pixels in `rivers.bmp` that a walk happens to cross.** Kind 2 is set
  on an edge whose walk touches any pixel of the river bitmap under `0xFE`, and only from kind
  0. Kind is per direction for the same reason distance is.

The terrain of a pixel is `CMap +0x2220[palette index] -> +0xC`: **`CMap +0x2220`, recorded as
an unidentified 0x400-byte table, is 256 pointers**, one per palette index of the terrain
bitmap, each to the entry `terrain.txt` declares for that index, whose `+0xC` is its
`CTerrain`.

**The bearing's writer is this routine too** - the pass `FINDINGS-mapbuild.md` section 5 says
it could not find. The angle is taken from the same two points before the walk; the call at
`0xC0BDBA` was not read, and the formula above is that write-up's, which fits its constants
here (`2pi` at `0x160A4F0`, `0.5`, `0.0005`, `1000`).

### Checked against the game's own cache

Their Finest Hour ships `tfh/map/cache/adjacencies.bin`, 1,728,596 bytes, in the format
`FINDINGS-mapbuild.md` section 5 gives: 14,169 counts and 83,596 edges. The rewrite builds the
edges from the map files by sections 6 and 7 and nothing else, and its
`OpenHOI3.SaveCheck adjacency` compares the two (run 2026-10-09 against the base game):

| | agree |
| --- | --- |
| provinces with the same neighbours | 14,168 of 14,168 |
| provinces with them in the same order | 14,168 of 14,168 |
| kind | 83,596 of 83,596 |
| province crossed | 83,596 of 83,596 |
| distance, land to land | 56,858 of 56,858 |
| distance, sea to sea | 19,116 of 19,116 |
| distance, land to sea and sea to land | 7,622 of 7,622 |

So the walk, the terrain cost, the river rule, the port as the land end, the order of the
edges and the adjacency file's overwriting are all `confirmed` by the game's own output, to the
thousandth, for every edge of the map. The bearing was not compared.

**It also settled what "the centre of the bounding box" is.** With the centre taken as
`(min + max) / 2` only 36% of the land distances agreed and the rest were a pixel out; with
`min + (max - min + 1) / 2` all of them do. So `CProvinceTemplate +0x88` and `+0x8C`, the
bounding box's width and height, count pixels - `max - min + 1` - and the centre at
`+0x2C/+0x30`, which is the default unit point of a province `positions.txt` does not place,
is rounded **up** where the span is even. The pixel list a province's neighbours are met in
(section 7) runs from the south row by row, west to east: the order agreeing everywhere is
what shows it.

One thing the agreement cannot show: the base game gives every land province that touches
the sea a `naval_base` position, so what the default of that point is where the file gives
none was not exercised. The rewrite uses the centre.

## 7. Which edges there are, and in what order

**`CMap::BuildAdjacencyFromRaster`** (`0x4911B0`, already recorded) decides the order, which
matters because the route finder tries neighbours in it. For each province from 1 up, for each
of its pixels in the order of its own pixel list (`CProvinceTemplate +0x6C..+0x70`, pairs of
x and y), for the four neighbours **east, west, north, south** in that order (x wraps, y does
not): a different province not yet seen on this pass, which does not already have an edge
back, gets an edge to this one appended, and this one an edge to it. So a province's edges are
first those to lower-numbered neighbours, in ascending order of the neighbour, and then those
to higher-numbered ones in the order its own pixels meet them.

**`CMap::LoadAdjacenciesFile`** (`0x48E520`) then reads `adjacencies.csv`, one line each,
`From;To;Type;Through`:

| `Type` | kind |
| --- | --- |
| `river` | 2 |
| `sea` | 1 |
| `impassable` | 3 |
| anything else, `canal` included | 0 |

Where `From` already has an edge to `To`, the kind and the crossed province are **written over
both directions**; where it has none, an edge is added each way. The crossed province's
template byte `+0x15` is set. So `adjacencies.csv` can make a land border impassable or a
river, not only add straits.

The kinds, then: **0** plain, **1** a crossing through a named province that can be blocked,
**2** a river, **3** impassable.

## 8. The terrain of a province

Not movement, but in the same block of `CMap::LoadMapFiles` (`0x48A94D`..`0x48AE11`, run on
every start whether or not the cache is used) and never written down. For each province:

    t = the terrain painted at its unit point                        # palette index 0 if off the map
    province 1737 (0x6C9): t = the terrain painted at its text position. Nothing else.
    any other land province:
        count, over the 20 x 20 pixels from (text_x - 10, text_y - 10), each pixel that belongs
        to this province, by the terrain painted on it
        the terrain with the highest count replaces t; of equals, the one declared first;
        with no pixel counted t stays
    a land province whose t is water: the first terrain declared that is not water
    template +0xC = t

The text position is `positions.txt`'s `text_position`, cut to whole pixels, or the centre of
the bounding box where the file gives none. **Province 1737 is in the executable by number.**
A sea province's terrain is whatever is painted at its unit point.

This is not "the terrain covering most of the province". It is the terrain around where the
province's name is written.

**Corrected 2026-11-13** (`FINDINGS-liveread.md`, section 74): the addresses above are virtual; the block is rva
0x8A94D-0x8AE11. And "the text position" is the template's `+0x3C`/`+0x40`, which **where the file gives none is the
bounding-box centre with y less 2.0**, not the centre: read so, the rule gives every province's terrain as the running
game holds it.

## 9. Where a moving unit stands

`CProvinceTemplate +0xCC` was recorded as five points of three floats with no reader named.
`CUnit::EnterProvince`, `CUnit::ShowMoving`, `CUnit::AdvanceMovement` and
`CUnit::CancelMovement` all pick the same way:

| point | offset | who |
| --- | --- | --- |
| 0 | `+0xCC` | a land or sea unit with no path |
| 1 | `+0xD8` | a land or sea unit with a path |
| 4 | `+0xFC` | an air unit |

A fleet in a land province is put at the naval base position instead, and a wing at its own
base at the province's unit point, each less the label point `+0x5C/+0x60`. Points 2 and 3
are the two sides of a battle (`FINDINGS-counters.md`).

**What writes the five** - found on 2026-10-10, after the maintainer saw an air unit in the
rewrite stand apart from the units it was bombing - is **`CProvinceTemplate::SetStackPoints`**
(`0x4AB310`, the template in EAX, a bare `ret`), read off its listing. Each point is
(x, height, y), an offset from the label point:

| point | | x, y |
| --- | --- | --- |
| 0 | standing | the unit point (`+0x64/+0x68`) less the label point |
| 1 | on the move | point 0 + (2.5, 1.0) |
| 2 | one side of a battle | point 0; **at sea only**, + (-2.4, -2.4) |
| 3 | the other side | point 0; **at sea only**, + (2.4, 2.4) |
| 4 | **air units** | **point 0** - copied from it as the routine's last act |

So **a stack of aircraft stands on the same point as the standing stack** - the original's
screenshot of a bombing has the bombers' counter lying over the defenders' stack, a quarter
of a counter south and east of its top counter, which is the four counters under that top one
fanned 0.3 west and north each. On land the two battle points are the standing point too: the
land branch (is_land, `+0x22`, set) looks the heights of points 2 and 3 up at their offsets
and never moves them by those offsets, which only a sea zone gets. Where it is land each
height is 0.5, plus 0.02 where the province under the point is land - the arrow's 0.02 of
section 10. The offsets are floats of the image: 2.5 (`0x171DBBC`), 1.0 (`0x171DBAC`), -2.4
(`0x160A60C`), 2.4 (`0x160A608`), 0.02 (`0x17179B0`), and the double 0.5 (`0x160A308`). Its four
callers (`0x69F6F7`, `0x69FA07`, `0x69FD17`, `0x856BC4`) were not read; each comes just after
the province's hemisphere byte (`+0xA2`) is set, which is what the positions loader does
beside the unit point.

`inferred`: that the third coordinate grows northwards, as the map's y does - the rewrite's
moving stack, measured on a screenshot as 2.6 east and 1.5 north, agrees in x and is half a
unit off in y, which is within what a tilted view and a fanned stack make of a screen
measurement.

**The five are offsets from the province's label point, not places on the map.**
`CUnit::MakeArrow` (section 10) starts its arrow at
`stack point - (unit point - label point) + unit point`, which is the label point
(`+0x5C/+0x60`) plus the stack point; and an avatar that is put somewhere other than a stack
point is handed that place *less* the label point. So whatever fills them writes each as a
difference from the label.

## 10. The arrow of a selected unit

Read on 2026-10-09 after the maintainer gave a screenshot of it: a hollow green band curving
from the unit to where it is going, with an outlined head.

**`CUnit::MakeArrow`** (`0x5CC230`, the unit in ECX) makes it, for a unit with a path and a
graphics owner; `CUnit::ShowMoving` calls it only for a selected unit, and so do `CUnit::EnterProvince` for a selected unit
with a path left, `CUnit::OnSelected`, and `CUnit::ShowFighting` and `CUnit::ShowCombatOver` for a selected
unit (section 11.1). `CUnit::RemakeArrow`
(`0x5CC200`) frees the old one and makes another; `CUnit::FreeArrow` (`0x5CB920`) frees it.

1. **Its points**, each of three floats - x, a height, y: the unit's own place, which is its
   stack's point (the moving one, or one of the two battle points) plus the label point; and
   then the unit point (`+0x64/+0x68`) of every province of the path, x moved by the map's
   width where that is the short way round. The height is 0.02 over land and 0 over sea. `CUnitArrow::BuildMesh` replaces these heights with its own
   (section 11.3), so they shape nothing that is drawn. For
   a fleet the first point is the naval base where it is in a land province and the last is
   the naval base where it ends in one; for a wing the same with air bases.
2. **A point is added beyond each end**, 5 from it in line with the end's own leg, so that
   the curve has something to bend from.
3. **Which arrow**: `unitInvasionArrow` for a landing from the sea, `retreatArrow` for a
   retreat, `attackArrow` where `CUnit::IsNextProvinceEnemyHeld` (`0x5C5B20`) says so - an
   enemy of the unit's owner controls the next province of its path
   (`FINDINGS-combatview.md`, section 9) - `stratArrow` under a strategic
   redeployment order (type `0x5A4`), and `moveArrow` otherwise - the names of `arrowType`
   blocks in `interface/arrows.gfx`.
4. The object is a **`CUnitArrow`**, 0x160 bytes, a `C3dVisibleObject`
   (vftable VA 0x15E3C14); its constructor (`0x87F250`, the type in ECX) copies the points into a vector at `+0x14C` - the first and last always, and any other unless its x, y and
   z each lie within 0.1 of the next point's, in which case **both it and the next point are left out** (section
   11.2) - and calls `CUnitArrow::BuildMesh`.
5. `+0x15C` is set at once to `movement_progress` over `CUnit::PathDistance`, and
   `CUnit::AdvanceMovement` keeps it so each hour.

**`CUnitArrow::BuildMesh`** (`0x87FA30`) makes the band:

    for each leg between two of the real points, twenty times, t = k / 20:
        p = D3DXVec3CatmullRom(the point before, this, the next, the one after, t)
        q = the same at t + 0.05
        across = the direction of q - p turned a quarter in the ground plane, one long
        from the second leg on: across = the mean of this and the cut before's, one long
        two vertices: p + across * 2 and p - across * 2
        u = 0.5
        for the last 119 cuts only, where the cut's centre p is within 4 of the last real point:
            u = 0.5 + 0.5 * clamp(1 - distance * 0.25, 0, 1)
    each vertex's progress = its cut's number over the number of cuts

So the band is **4 map units wide**, a Catmull-Rom curve through every point of the path,
twenty cuts to a leg; the shaft is the middle column of the texture and **the head is its
right half, laid over the last 4 units**. The 20, 0.05, 2.0, 0.5, 4.0 and 0.25 are constants
of the image (`0x160A318`, `0x160A850`, `0x160A360`, `0x15AB304`, `0x171DF34`, `0x160A258`);
the declaration's `size = 5.0` is not what the width comes from.

**The shader**, `gfx/FX/arrow.fx`, is plain text: a vertex whose progress is not more than
`CurrentProgress` takes its texel from the lower half of the texture, any other from the
upper. `gfx/mapitems/movearrow.tga` is 64 by 128: above, the arrow in outline; below, the
same filled. So **the arrow is hollow ahead of the unit and filled behind it**, by the share
of the whole path walked - and since the arrow is made again in each province the unit
enters, the fill starts again from nothing there.

Against the screenshot: the shaft's two lines are about 1 map unit apart and the head about
3.3 wide and 3.4 long, at 14.5 pixels to a unit; the texture's shaft is 18 of its 64 rows and
its head 52, which of a band 4 wide are 1.1 and 3.25. `confirmed` by that for the width and
the head's length. The band does stop at the last cut, a twentieth of the last leg short of the end, and the distance in the
head's rule runs from the cut's centre on the curve to the last real point (section 11.3). So the tip is
clipped by about a twentieth of the last leg less 0.19 - on the screenshot about 0.15 unit, two pixels, which
is why it looked whole.

## 11. The arrow through arrow.fx, whole

*Read off the listing on 2026-11-07, every store and call, by a delegated agent (fragment `interface-arrowfx.json`), for
a program that draws the path arrow through the install's own `arrow.fx`; the constructor's skip and the texture's binding
checked again off the bytes by the collecting session. VAs as in the rest of this file; `confirmed` except where a line
says otherwise. **[exe]** marks a figure in the executable, **[file]** one a mod can change.*

**Corrections, rather than additions**: the constructor drops a point within 0.1 of the next *and skips the next one
too*, and its turn test never fires; the arrow's world matrix is a lift of 0.48 (land) or 0.78 (sea), not the identity;
the vertices' heights are BuildMesh's own, not MakeArrow's; the texture drawn is `bodytexture`'s, not `textureFile`'s;
and MakeArrow has six callers, not three.

### 11.1 Who makes it, and which

`CUnit::MakeArrow` (`0x5CC230`) is called for a **selected** unit (CUnit `+4`) by `CUnit::ShowMoving`,
`CUnit::EnterProvince`, `CUnit::OnSelected` (`0x5C0646`), `CUnit::ShowFighting` (`0x5C7C46`) and `CUnit::ShowCombatOver`
(`0x5C8070`), and by `CUnit::RemakeArrow`; each frees the old arrow first, and `CUnit::OnDeselected` frees it. So every
selected unit with a path has an arrow of its own (*inferred* for a selection of several: the calls are per unit). The
`arrowType` is found by name in the graphics' object-type registry (`+0x6BCF0`): `unitInvasionArrow` where `0x5C2E80(unit,
1)`, `retreatArrow` where retreating (`+0x158`), `attackArrow` where `CUnit::IsNextProvinceEnemyHeld`, `stratArrow` under
order `0x5A4`, else `moveArrow`. `invasionArrow` is made by another function (`0x5CB980`), and `AutomationArrow` and
`OtherAutomationArrow` by `0x6682E0` from `CInGameIdler::ShowSelection` - all through the same `CUnitArrow`.

### 11.2 The constructor (`0x87F250`)

Type in ECX, then the object, the graphics (`+0x13C`), the object layer (`+0x140`, and the scene `+0xE8`), the graphics
owner (`+0x144`), the list of points and `overLand` - which MakeArrow passes as `is_land` of the unit's **current**
province. The list is doubly linked (x, y, z, prev `+0xC`, next `+0x10`). The first and last nodes are always copied
into `+0x14C`. Any other node whose x, y and z each lie within 0.1 **[exe]** of the next node's is dropped **and the next
node is passed over too** - neither is copied (`next` taken at 0x87F39E and again at 0x87F605). A turn test follows (acos
of the two legs' dot × 57.296 against **−500°**), which can never be met, so it removes nothing. Then
`BuildMesh(this, overLand)`.

### 11.3 The vertices: `CUnitArrow::BuildMesh` (`0x87FA30`)

R real points (the vector less the two added ends), R ≥ 2. Leg j runs from real point j to j+1; k = 0..19:

    p = D3DXVec3CatmullRom(P[j-1], P[j], P[j+1], P[j+2], k/20)
    q = the same at k/20 + 0.05                                  [exe] 20, 0.05
    n = normalize(-(q-p).z, 0, (q-p).x)          -- (q-p) x (0,1,0): horizontal, left of travel
    across = n on the first leg; from the second leg on normalize((n + previous cut's n) / 2)
    A = p + 2·across   (v = 0)                                    [exe] 2.0
    B = p - 2·across   (v = 0.5)                                  [exe] 0.5
    u = 0.5, except for the last 119 cuts (cut number > total - 120): d = |P[last real] - p|, the straight
        3D distance from the cut's centre on the curve to the last real point; where d <= 4,
        u = 0.5 + 0.5 · clamp(1 - d/4, 0, 1)                      [exe] 4.0, 0.25, 120

Each side is appended unless its position lies within a **squared** distance of 0.001 of that side's last vertex, which
is then reused (a degenerate case only). Its index goes onto a 16-bit list, **A then B every cut**. Afterwards every
vertex gets **TEXCOORD0.x = floor(index/2) / (indices/2)**: its cut's number over the number of cuts, 0 to (N−1)/N,
never 1. TEXCOORD0.y is **never written**; the shader reads only `.x`.

The buffer: `VertexBuffer_Create(count, stride 0x1C, **FVF 0x202 = D3DFVF_XYZ | D3DFVF_TEX2**, not dynamic)` in a managed
MeshBuffer of primitive kind 1. The layout is x, y, z, TEXCOORD0 (progress, unused), TEXCOORD1 (u, v). Copying into it
**replaces every height**:

    y = (0 where the province at pixel (trunc(x + 1.0), trunc(z + 0.5)) of the province raster has is_land clear,
         else 0.02 - a missing province counts as land)
      + (0.62 where overLand, else 0.05)                          [exe] 0.02, 0.62, 0.05, 1.0, 0.5

The raster is CMap `+0x20E0`, reached through `+0x144 → +0x1DC0`, at data + row·stride + x·2, with **no bounds test**: a
vertex past the map's east or west edge reads the row beside. MakeArrow's own 0 / 0.02 shape only the curve's y, which is
thrown away. The index buffer holds the list as built. So the arrow is a **TRIANGLESTRIP of 2·cuts − 2 triangles**,
cuts = 20·(R − 1). Seen from above with z north, the first triangle (A0, B0, A1) runs counter-clockwise. That does not
matter, since nothing culls (11.6).

**The head.** The band stops at the last cut, at t = 0.95 of the last leg, so the head is drawn only up to
u = 0.5 + 0.5·(1 − d_last/4), with d_last ≈ 1/20 of the last leg. `movearrow.tga`'s tip is at about u = 0.977, so a last
leg longer than about 3.8 units clips the tip. On the 2026-10-09 screenshot (head 3.4 long, against 3.56 unclipped) that
clip is about 0.15 unit, two pixels, which is why it looked whole there.

### 11.4 Where it stands

After the constructor, MakeArrow translates the arrow's local matrix by (−label_x, **−0.52**, −label_y) of the current
province (`C3dObject::Translate`; template `+0x5C/+0x60`), adds it to the graphics owner's layer at `+0x8F4`, and calls
`ProvinceGraphics_PlacePicture(that province, raise)`. That adds 1.0 to the height and sets world = local × the anchor's
world. The anchor stands at (centre, 0) on land and (label, 0.3) at sea, and the label is a copy of the centre
(`FINDINGS-weathersim.md` C.3, B.9 - *likely* there). So **the world is a translation by (0, 0.48, 0) over land and
(0, 0.78, 0) at sea**, and a vertex stands at

    land province:  1.10 (sea pixel) or 1.12 (land pixel) above y = 0
    sea province:   0.83 or 0.85

flat, whatever the terrain's own height. Then `+0x15C = movement_progress / PathDistance`, and Show (slot 13). The unit's
`arrow_state` (`+0x18C`) is stepped and handed to the arrow's slot 23, which for an arrow is a no-op.

### 11.5 The draw: `CUnitArrow::Render` (slot 10, `0x87F770`)

`MapObjectGroup_Draw` takes the arrow down its no-mesh path, because the type's slot 19 is ReturnZero. That path sets
WORLD = `+0x94`, ZENABLE = !`+0x135` (0, so **on**), and ALPHABLENDENABLE 1, then calls slot 10. Slot 79 asks only
`visible` (`+0x29`). Render reads none of the arguments it is handed but the graphics, and then:

| step | value |
| --- | --- |
| effect | graphics `+0x6BD00`[type `+0x140` − 1] - the ArrowEffect (11.7) |
| technique | `SetTechnique("tec0")`, the name as the handle |
| begin | `Begin(&passes, 0)` once |
| `WorldViewProjectionMatrix` | world (`+0x94`) × view (camera slot 91) × projection (slot 93), camera = graphics `+0x6BC88 → +0x1C`, `D3DXMatrixMultiply` twice; by name |
| `CurrentProgress` | `+0x15C`, by name |
| `tex0` | the texture named by the type's `bodytexture` (`+0x100`, read at 0x87F9B8), looked up in the graphics' map at `+0x6B81C` each draw and read from the texture table; null where absent |
| draw | per pass: BeginPass; `VertexBuffer_Draw`: SetFVF(0x202), SetStreamSource(0, VB, 0, 28), SetIndices, `DrawIndexedPrimitive(TRIANGLESTRIP, 0, 0, vertices, 0, indices − 2)`; EndPass |
| twice | the whole of the above runs for i = 0 and 1; for i = 1 the world's `_41` is moved by the map width (CMap `+0x2A74`), east where `_41` ≤ 0 (it is 0), so a second copy one map width east |
| end | `End` once |

No CommitChanges is called: the parameters are set before each BeginPass. A type with no `effect` leaves `+0x140` at −1,
and Render does not test for it.

### 11.6 Render states

From the pass: ALPHABLENDENABLE and ALPHATESTENABLE true. From the device's defaults: **ALPHAREF 8, ALPHAFUNC
GREATEREQUAL** (written nowhere else). From `MapObjectGroup_Draw`: **SRCBLEND SRCALPHA / DESTBLEND INVSRCALPHA**.
**ZENABLE on** (the no-mesh path, `+0x135` = 0). ZWRITEENABLE is set by none of this code (*inferred* TRUE: D3D's
default, and `GraphicsOwner_DrawLayers` sets it back to 1 after the layer at `+0x480`). **CULLMODE NONE**: a census of
immediate SetRenderState writes found all six CULLMODE writes in the image writing NONE (positive control: the same scan
finds `MapObjectGroup_Draw`'s ALPHABLENDENABLE and ZENABLE writes), and effects under Begin(0) put their state back.
The samplers are the file's: min anisotropic 4, mag linear, no mip, clamp. Every arrow picture is 64×128, a power of
two, so the loader's no-filter padding does not come in.

**When.** The arrow is in the graphics owner's layer at `+0x8F4`. `GraphicsOwner_DrawLayers` draws that layer after the
map's 3D scene - third, after `+0xEE4` and `+0xC`, before `+0x480` - with ALPHATEST and ALPHABLEND off at its start.
Before drawing it, it refills the layer's draw list from a map keyed by object address, so arrows draw in address order
(*inferred*). The counters queued in the layer's group flush after it, as section 10 of FINDINGS-counters.md says.

### 11.7 The arrowType: `CArrowType`

The class has no RTTI (the table at VA 0x16051A0 has no complete-object locator), so the name is ours. It is 0x144
bytes, made by `ObjectType_CreateByToken` for token 86 (`0xB06440`). `LoadKey` (`0xB06700`):

| key | where | what it does |
| --- | --- | --- |
| `name` | base | the registry key MakeArrow looks up |
| `size` | `+0x8C` float | **nothing** - the band is 4 wide |
| `endAt` | `+0x90` float, default 1.0 | nothing |
| `textureFile` | `+0x94`, loaded to `+0xB0` | loaded, **not drawn** |
| `color` | `+0xB4` CColor | nothing (arrow.fx has no colour) |
| `colortwo` | `+0xD0` CColor | nothing |
| `height` | `+0xF4` float | nothing |
| `type` | `+0xF8` int | nothing |
| `heading` | `+0xFC` float, default 0.2 | nothing |
| `bodytexture` | `+0x100` | **the texture drawn**, found by name each draw |
| `effect` | `+0x120` | registered by LoadResources (`0xB06910`) under the fixed key **"ArrowEffect"**; FxHandler_Register loads nothing for a key it already holds, so **every arrow type uses the first one's effect** |

"Nothing" means: no read in CUnitArrow's constructor, BuildMesh, Render or destructor, in MakeArrow or the two other
makers' type handling, or in any of the type's 31 slots. A reader elsewhere that finds an `arrowType` by name was not
excluded by a full scan (*inferred*). The bodytexture's load index is thrown away, so FreeResources never releases it.

### 11.8 What the shader then does

A vertex is "walked" (output 1) where `CurrentProgress` ≥ its progress. The pixel shader samples (u, v + 0.5), the
filled lower half, wherever the interpolated value is above 0. So the fill runs **through the first cut not yet
reached**. It is counted in cuts - equal to every leg whatever its length - against a `CurrentProgress` that is a share of
the path's distance.

**Not established here**: who calls slot 11; `0x5C2E80` (the landing test); the bodies of the `invasionArrow` maker
`0x5CB980` and the automation-arrow maker `0x6682E0`, and the constructor's caller at `0x676F68`; `0x8E7DD0` and
`0x6434C0` inside the draw-list rebuild; the texture loader `0xA60F30`, and whether its name index is keyed by the exact
string Render looks up (it must be, since the game draws arrows); ZWRITEENABLE traced through the whole frame. Frontier
(rvas): 0x1CB980, 0x2682E0, 0x2764F0, 0x660F30, 0x1C2E80, 0x4E7DD0, 0x2434C0.

## 12. Too weak, out of a neutral, and the arrival message

*Read 2026-11-14 on the decompiled C and the listing, for OpenHOI3's `movement.md`, sections 1, 3 and 6. Nothing here
was watched in a running game. The collecting session checked 12.1 off the listing.*

### 12.1 The end of `CPathFind::MayStep` (`0x5A2700`)

After the edge kind, `from == to`, the goal's flag `+0x13D`, `IsCrossingBlocked` and the fleet's port rule, in this
order:

    0x5A27C2  unit slot 34 (MayStandIn) with `to`                     no -> refuse
    0x5A27D3  unit slot 15 (IsLand)                                   no -> allow (fleet, air: done)
    0x5A27E4  to.controller id (+0x338) == unit owner id (+0x128)     -> allow
    -- a land unit stepping into ground its own country does not hold --
    0x5A282D  IsEnemyTag(country[to.controller], &owner) (0x42F1B0, REB counted)
              and strength x 1000 / GetTotalStrengthCeiling (slot 24) < ShatterThreshold (0x5C3140) -> refuse
              (ceiling 0 gives -1: always refused)
    0x5A28F1  IsEnemyTag and supply_received (+0xFC) == 0 and SupplyConsumption (0x5BB560) > 0     -> refuse
    0x5A292F  FuelConsumption (0x5BB7A0) > 0 and IsEnemyTag and fuel_received (+0x100) == 0         -> refuse
    0x5A29A6  owner.diplomacy[from.controller].hasMilitaryAccess (+0x4C)
              and not IsEnemyTag(country[from.controller], &to.controller)
              and owner.diplomacy[to.controller].war (+0x20) != 0                                   -> refuse
    0x5A29E4  allow

`edi` is the unit, `ebx` is `to`, `[ebp+0x10]` is `from`; the diplomacy array is the owner country's `+0xE28`.

- The record's earlier comment (from `FINDINGS-redeploy.md`, `inferred`) left out the stand-in and shatter tests, and
  left `+0x4C`/`+0x20` unnamed.
- Each of the three hostile-ground tests asks slot 15 again: they are a land unit's only, and only where the province's
  controller is not the owner.
- The too-weak test is `CanMoveTo`'s word for word, and uses the threshold a unit shatters below (`FINDINGS-shatter.md`).
  Every finder calling the base asks it, so it binds player and AI alike; `CPlannedPathFind::MayStep` does not call the
  base.
- The first three tests use `IsEnemyTag` (REB on either side counts). The fourth reads the owner's own pair record's
  war, so it never counts the rebels.

### 12.2 `CUnit::CanMoveTo` (`0x5C2BA0`, slot 35; CUnit, CArmy and CNavy share the body), whole

    no unless slot 34 says yes
    no where a land unit at sea is sent to land with no edge to its province (HasEdgeTo)
    no where it has battles and CanRetreatToProvince refuses
    -- land unit --
    no where CCountry::IsEnemy(country[province.controller], &owner, province) (0x42F210, province form:
        an undeclared war covering it counts) and it is under ShatterThreshold
    no where not carried by a fleet (CArmy +0x300 == 0), IsEnemy(..., province), supply_received 0, SupplyConsumption > 0
    no where FuelConsumption > 0, IsEnemy(..., province), fuel_received 0
    -- every unit --
    no where it has a path, battles, and a battle in the next province of its path
    yes for anything but a fleet; a fleet: no unless SeaConnected(province, its own sea);
        then no where any land unit it carries (CNavy +0x2E4, the carrying list) has a path (+0x140 > 0); else yes

It is the click's test (`CUnit::OrderToProvince`), not `CMoveCommand::Execute`'s. Its two land differences from 12.1
(the province form of "at war", and the carried unit let off the supply test) mean an order the click passes can still
find no way. `CEU3AI::MoveUnit` asks it too, as its second gate (`FINDINGS-liveread.md`, section 88).

**Corrected 2026-11-14** (the `canmove` agent; the collecting session checked the loop at `0x5C2E41`..`0x5C2E64`): the
block said a fleet is allowed where "one ship has +0x140 > 0". The loop at the end of the body walks `*(AsNavy() +
0x2E4)` - node data at +0, next at +8 - and exits to the refusal on the first entry whose `+0x140` is 1 or more, answering
yes only at the end of the list. `+0x2E4` is the fleet's **carrying** list (`CNavy::AddCarried` appends the land unit
there; `SumTransportWeight` is called with eax = fleet + 0x2E4; `+0x2F0` is that list's no-unlink byte), and a `CShip` is
0xF8 bytes with no `+0x140` at all; the entries are land units, whose `+0x140` is the count of provinces left on their
path. So **a fleet is not sent while anything it carries has a path of its own** - which `FINDINGS-seaair.md` section 5
already said.

The edge clause, as the body has it: the unit is land (slot 15), the province it stands in is sea (the path node's
`is_land` clear), the target is land, and **the target's own** edges (`CProvinceTemplate::HasEdgeTo` on the target's
template, with the unit's province id) do not lead to the unit's sea -> no. A unit aboard a fleet is sent only to the
coast beside its sea; a path that would run on inland is refused at the click, though the route would find it. The
fleet's "own sea" is its province, or where that is land the sea province its template names (`+0xA4`, unconditionally).

### 12.3 `CUnit::AnnounceArrival` (`0x5C0D50`)

`void __stdcall (CUnit*)`, `ret 4`. It raises nothing unless all three hold:
- the owner id (`+0x128`) is the game state's player id;
- the unit is land (slot 15) or a fleet (slot 16), **or an air unit whose home base object (its slot 0) answers its
  current province**;
- it has no order, or the order's type id is none of `0x42E` patrol, `0x6E9` convoy raid, `0x6E8` convoy escort.

The message: type `UNITARRIVED_LAND` / `_NAVAL` / `_AIR` by kind; variables `BuildMessageVariables` of the player's
country, then `MESSENGER` = the text of `MESSAGE_HEAD_MARS`, `NAME` = the unit's GetName, `PROV` = the current
province's name, `TYPE` = rendered `ARMY` / `NAVY` / `EXP_SQUADRON`; the `CMessage` has the current province, an empty
head string, the player's tag and id as both countries, and the unit's type and id last; posted through
`PostMessage_CMessageHandler` with `CMessageHandler::GotoUnitForMessage`.

### 12.4 Where `CUnit::AdvanceMovement` (`0x5CA430`) calls it

Both calls are in the arrival branch, after the first node is popped (`dec [unit+0x140]` at `0x5CABE4`).

1. **`0x5CAD61`, on boarding.** A land unit whose next province is sea takes the first fleet there for which
   `CNavy::CanCarry` holds. Where the path's last node (`+0x13C`, read after the pop) is that sea, it announces while
   still on the shore; then `AddCarried`, `previous = current`, `EnterProvince(sea)`, the path freed, on to the tail.
   With no fleet: `CancelMovement(unit, true)` and out, with no message.
2. **`0x5CB13E`, the common tail.** With `combats.count < 1` and `remaining_provinces_count < 1` it announces; then the
   avatar's `idle`, the standing point, the counter's stack, and the arrow freed. The tail is reached after an ordinary
   entry, after boarding, and from the arm where slot 34 no longer allows the province - `CancelMovement` empties the
   path there, so **a unit halted on arrival is told it arrived**, naming where it was halted.

A land unit boarding at its way's end is told once, in the sea. One whose path ran on and back to the same sea is told
twice, the first time naming the shore.

### 12.5 Checked

OpenHOI3 built all of it 2026-11-14. `march` (7 Jan 22:00 to 8 Jan 02:00, 1936) gave 301 of 301 before and after;
`agents` (1 to 4 Jan 1936) the same figures line for line. On screen, the popup ticked: the 3. Panzer-Division sent
from Berlin to Frankfurt an der Oder raised "Army Arrived! ... has safely arrived in Frankfurt an der Oder", its log
line appeared, and its Goto closed the popup with the division selected. Not checked in the running game: the shatter
and access refusals, and the double message on boarding.

### 12.6 What the battle clause and the fleet clause rest on

*Read 2026-11-14 on the decompiled C by the `canmove` agent, for OpenHOI3's movement.md section 1, and built there the
same day; the click refusing a far province for a unit in a battle and taking a neighbour was seen in OpenHOI3, not in
the original.*

**Slot 19, `CanRetreatToProvince`** (CUnit `0x5C5C60` for land units and fleets alike; CAir `0x5D0B30` - hoi3-98
recorded the slots, `FINDINGS-liveread.md` section 88):

    CUnit's:  the target is the province the unit is in, or one an edge of the unit's province leads to (any kind of edge,
              impassable included: the walk compares to_province only); then yes where
                  (not CCountry::IsEnemy(country[target.controller], &owner, target)    - the province form: an undeclared
                   or GetAverageOrganisation (slot 20) >= the global at 0x170D7EC)         war covering the target counts
              and EnemyLandStrengthIn(target's units, owner) < 1
    CAir's:   EnemyAirStrengthIn(target's units, owner) < 1, and nothing else - no edge, no controller

So a fleet in a sea battle may be sent only to its own sea or the next one (a sea has no controller; no land unit stands
at sea), and an air unit in an air battle anywhere but where enemy aircraft stand.

**`EnemyLandStrengthIn`** (`0x5D67C0`) and **`EnemyAirStrengthIn`** (`0x5D69C0`): over the province's units, the land
units (not slot 16, not slot 17) or the air units (slot 17); an enemy is `CCountry::IsEnemy`'s province form with **each
unit's own province** (`+0x130`) - written out in place in the air count: a war in the owner's pair record towards the
asker, REB on either side, or the owner's undeclared war towards the asker covering the unit's province; each counted
unit adds the strength (`+0x5C`) of every brigade or wing on its own list (`+0x38`); and the **sum of thousandths over
every unit is divided by 1000 once**, an int division. So "under 1" is "under one whole point of strength between all of
them": a province whose enemies are down to 0.999 between them can be fallen back into.

**`SeaConnected`** (`0x4A7D70`) replaces each end that is land with a `CPort` by its sea province, wants both ends sea,
and asks **`SeaRegionsConnected` (`0x4A7F80`) both ways**, (to, from) and then (from, to). `SeaRegionsConnected`, read
whole, one way, with f and t the first region of each (0 where a province is in none) and closed(X) `WaterIsClosed` of
the defines' map entry:

    f == t                                                          -> yes
    f == black_sea:   closed(BLACKSEA, map[6])                      -> no
                      t == mediterranean or t == black_sea          -> yes
                      closed(GIBRALTAR, map[8]) and closed(SUEZ, map[0]) -> no
                      else                                          -> yes
    f == baltic and closed(BALTIC, map[4])                          -> no
    f != mediterranean                                              -> yes
    t == black_sea                                                  -> not closed(BLACKSEA)
    t == mediterranean                                              -> yes
    closed(GIBRALTAR) and closed(SUEZ)                              -> no
    else                                                            -> yes

The three are the regions named `black_sea_region`, `baltic_sea_region` and `mediterranean_region` (cached by name at
`0x48B6D0`..`0x48B79F`). A name missing from a mod's `region.txt` leaves its global null, which is also what a sea in no
region compares as - so with one of the three missing, every sea in no region is taken for it (an oddity, not a case in
Their Finest Hour). Into the Baltic or the Mediterranean is never refused one way; out of them is, and asking both ways
makes it symmetric.

**`OrderToProvince` clears append for a unit in a battle** (section 1's first line) before any branch, the plan branch
included.

Checked: OpenHOI3 built all of it and ran `march` (7 Jan 22:00 to 8 Jan 02:00, 1936) and `agents` (1 to 4 Jan 1936)
before and after - identical, line for line, but the run's time. Seen in OpenHOI3 on the Ireland game's save of 6
September 1939 played as Germany (console `tag GER`, its theatre's AI taken off): the 21. Infanterie-Division defending
Johannisburg was refused Plock (two provinces off, Polish) - "21. Infanterie-Division may not go to Plock.", still
defending, the map's tooltip saying `UTM_NOT_LEGAL_RETREAT` - and sent to Ortelsburg next door, which it then retreated
to. Not checked in the original's running game: any of it.

## 13. The click's marks: `legal_selection_projection` and `illegal_selection_projection`

*Read 2026-11-14 on the decompiled C and the listing, for OpenHOI3's `movement.md`, section 7. Not watched in a running
game; OpenHOI3's build of it was set on screen with `--click` and looks as the reading says (a blue ring at the province's
unit point, a red cross at a sea zone's), with no screenshot of the original's to set it beside.*

Section 1 named the two marks and stopped. They are **projections**: a `projectionType` of `interface/mapitems.gfx`, made
into a `CProjectionObject` hung on the clicked province's anchor and drawn through `gfx/FX/project.fx`, which lays the
picture flat on the map from above. They grow, pulse, fade and are gone two seconds after the click.

### 13.1 The type: `CProjectionType` (vftable VA 0x15E1FDC)

The constructor (rva 0x44D670, `this` in EAX, the graphics on the stack, `ret 4`) and LoadKey (rva 0x44E330, already
recorded with its ten keys) give the layout and every default:

| offset | key | type | default |
| --- | --- | --- | --- |
| +0x8C | - | CGraphics* | the constructor's argument |
| +0x90 | - | int | the effect's index, -1 until LoadResources |
| +0x94 | - | int | the texture's index, -1 until LoadResources |
| +0x98 | `textureFile` | Hoi3CString | empty |
| +0xB4 | `additative` | bool | no |
| +0xB5 | `pulsating` | bool | no |
| +0xB8 | `expanding` | float | 0 |
| +0xBC | `size` | float | **1.0** (the float at VA 0x171DBAC) |
| +0xC0 | `pulseLowest` | float | **0.4** (VA 0x170AC10) |
| +0xC4 | `pulseSpeed` | float | **3.0** (VA 0x171DC88) |
| +0xC8 | `spin` | float | 0 |
| +0xCC | `duration` | float | 0 |
| +0xD0 | `fadeout` | float | 0 |
| +0xD4 | - | IDirect3DVertexDeclaration9* | null until LoadResources |

**LoadResources** (slot 6, rva 0x44D840, `ret 4`): the texture through the texture handler (VA 0xA60F30, flag 1) into
+0x94; the effect by `FxHandler_Register(graphics +0x6BCFC, "gfx/FX/project.fx", "projectioneffect", device)` into
+0x90 - **the path and key are hardcoded and there is no `effectFile` key**, so every projection type shares one effect
[exe]; then CreateVertexDeclaration (device slot 86) of the static elements at VA 0x170ACD0 into +0xD4, a failure being a
message box "CreateVertexDeclaration failed!! (WaterVertexDecl, projection)" and FatalExit(1). **ReleaseResources**
(slot 7, rva 0x44D970, `ret 4`): the texture released (VA 0xA610E0) where +0x94 is not -1, +0x94 = -1, the declaration
released. Slot 0 (rva 0x44D740) is the scalar deleting destructor.

The install's two (both files, `interface/` and `tfh/interface/`, alike) [mod]: `size = 4`, `spin = 0`, `pulsating =
yes`, `pulseLowest = 0.8`, `pulseSpeed = 1`, `additative = no`, `expanding = 0.3`, `duration = 1`, `fadeout = 1`;
`gfx\\test\\legal.tga` (a blue ring, 128 x 128, transparent outside 7..116) and `gfx\\test\\illegal.tga` (a red cross,
transparent outside 9..118). `selection_projection` names `gfx\\test\\selection.tga`, where the install has only
`selection.dds` (the usual wrong extension), and has no `duration`.

### 13.2 Where they are made: `CUnit::OrderToProvince` and `CUnit_ShowOrderProjection`

*The collecting session checked the selected-unit test off the listing: six of the seven calls of `0x5C0C10` stand
directly behind `cmp byte ptr [edi+4], 0`; the seventh (`0x5C1E72`) behind `test al, al` at `0x5C1E50`, reached by a
jump, the byte loaded where the jump comes from - likely the same, not traced.*

**`CUnit_ShowOrderProjection`** (rva 0x1C0C10, `__stdcall`, `(unit, province, type name)`, `ret 0xC`), its seven callers all
inside `CUnit::OrderToProvince`: the map graphics from the unit's in-game screen (+0x160, slot 15); the province's graphics
entry (graphics +0x1DF0 [province +0xD0]) and its anchor (+0x10); the type by name (StringHashFind); `new 0x148` and
**`CProjectionObject::CProjectionObject(this, type, anchor)`**; the object added to the map's object group (graphics
+0x5FC, slot 4) and shown (slot 13); `ProvinceGraphics_PlacePicture(entry, owner, object, raise 0)`; and then slot 33
(Translate) by **the unit's GetPosition in that province (slot 30) less the province template's label point
(+0xD4 -> +0x5C/+0x60)**. So the mark lies where the unit would stand in the province: the unit point
[mod: map/positions.txt `unit`], a fleet's naval base in a land province, an air unit's air base where it is at its own base
there (CNavy::GetPosition, CAir::GetPosition, both recorded).

**The constructor** (rva 0x44D490; `this`, the type and the anchor all on the stack, `ret 0xC`): C3dVisibleObject's, its
own vftable (VA 0x15E1DCC), **+0x138 = the anchor**, the byte +0x144 = 0, and **+0x13C and +0x140 = the platform clock's
seconds** (g_PlatformClock slot 5) - when it was made, and where its pulse starts from.

**Every call is behind `is_selected`** (the unit's +4): only a selected unit leaves a mark, one each. In OrderToProvince
(the branches section 1 had not read are read here as far as the marks):

| branch | legal | illegal |
| --- | --- | --- |
| land, agent of its own (above a division) | after the plan objective's toggle or a set axis, with `army_move`; **where SetPlanAxisTo answers false the click returns with no sound and no mark** | a division (oob level 4 and up) with an agent of its own: the mark and `error` |
| land, Ctrl held | - (the orders window, kind 2) | - |
| land, the player's | after `CanMoveTo` (slot 35) says yes, with `army_move` and the CMoveCommand | `CanMoveTo` refuses: the mark, and `error` for the player's |
| land, its own province (append clear or no path) | - (CCancelMovementCommand, no mark, no sound) | - |
| air, in a battle (or not selected, when no mark is made) | the mark and a CMoveCommand, nothing tested; then `air_move` | never |
| air, out of battle and selected | - (the orders window, kind 1) | - |
| fleet, the sea joins (SeaConnected) | with a path, its own province: CCancelMovementCommand, none; append clear, out of battle, selected: the orders window (kind 0), none; else `navy_move`, then `COrder::IsTargetInRange` yes: CMoveCommand and the mark | `IsTargetInRange` no: the mark, no `error` |
| fleet, the sea does not join | - | unless (a coastal land province, the fleet carrying (CNavy +0x2EC), the first carried unit's slot 34 saying yes, append clear, out of battle) - which opens the orders window - the mark, and `error` for the player's |

**The air branch, read whole on the listing** (2026-11-14 by the `airclick` agent, for OpenHOI3's right click with an air unit in a battle;
`0x5C2336`..`0x5C2492`). After slot 17 (`IsAir`) answers yes:

    if (combats.count (+0x11C) < 1 && is_selected (+4) == 1)
        CInGameIdler::OpenOrdersView(1, idler, idler, unit, province)      # Shift plays no part
    else
        if (is_selected) CUnit_ShowOrderProjection(unit, province, "legal_selection_projection")
        post CMoveCommand(unit, province id, clear = !append, safe 0, very safe 0)
    play "air_move" unless it is already playing

- **Nothing is tested.** No call of slot 35 (`CanMoveTo`, so not CAir's cloud gate either) and none of
  `COrder::IsTargetInRange` lies in the branch; the move is never refused at the click and never gets the illegal mark.
  Whether the unit may get there is the route's alone, when the command runs (`CMoveCommand::RouteUnit`, `CPathFind`
  asking `MayStandIn` of the goal and `MayStep` of every step).
- **`clear` is always set** for an air unit sent this way: the routine's first lines let go of `append` for a unit with
  a battle (`mov [ebp+0xc], bl` at `0x5C1AFD`), and only a unit with a battle reaches the move from the player's click.
- The command is posted as the land branch's is: the unit's in-game screen (`+0x160`), its slot 18, that object's
  `+0x38`, slot 6.
- **The sound comes after either arm**, the window's too: `GetSound`, `Sound_NameToId("air_move", 1)`, the sound's slot 25
  (is it playing) and, only where that answered no, slot 9 (play).
- When the command runs, `SetUnitPath` takes the unit out of its battles - every kind's slot 12 lets it go - and marks it
  retreating where it was holding ground (`FINDINGS-landbattle.md`, section 7), and `RouteUnit` leaves it with no order.

**Several air units selected** (the right release gives each selected thing slot 6 in turn, `FINDINGS-selection.md`
section A): one in no battle after the first finds the window of mode 1 up and `OpenOrdersView` returns at once - the
window keeps the first unit - while **one in a battle is still sent**, wherever it comes in the selection. The same holds
for fleets in a battle among fleets clicked without Shift.

`OpenOrdersView`'s same-mode test (`0x677283`..`0x677296`) asks the view's slot 1 and nothing about whether it is shown,
and writes nothing into the view before it jumps to the epilogue at `0x677364`.

### 13.3 How long it stays: the draw's clock

The draw (rva 0x44D9B0, below) takes the type, the anchor, the current view's camera, the object's local translation
(+0x84), the start (+0x13C) by value and the pulse phase (+0x140) by pointer, with **EAX the byte +0x144**, and works
first on time, from the platform clock's seconds `now` as a float - **real time, not the game's: a paused game's marks
still play out**:

- `elapsed = (float)(now - start)`, `scale = size`, `alpha = 1`.
- **Growing**, while `expanding + start > now` (doubles): `scale = (float)((double)(float)(elapsed / expanding) ×
  (size - 0.1) + 0.1)`, 0.1 being the float 0.1 widened (VA 0x160A3C0) [exe], **and the phase = now** - so the pulse later
  starts from the last frame of growing.
- **Fading or over**, where `duration > 0` and `elapsed > duration`: where `fadeout > 0` and `fadeout + duration > elapsed`,
  `alpha = P × (1 - (elapsed - duration) / fadeout)`; **otherwise the byte is set and nothing is drawn** - the object's
  slot 10 then takes it off the map (13.5). P is the pulse below, **taken here whether or not the type pulsates** [exe].
- **Otherwise**, where `scale >= size` and `pulsating`: `alpha = P`.
- **P** = `pulseLowest + (1 - pulseLowest) × (sinf((float)((now - phase) × 3.14 × pulseSpeed)) + 1) × 0.5`, 3.14 the float
  widened (VA 0x160A700) [exe], the sine FloatSin's.
- **The angle** = `(float)((double)(float)elapsed × 3.14 × spin)` radians.

With the install's figures: 0 to 0.3 s it grows from 0.1 to 4 units at full alpha; to 1 s it pulses from 0.9 (the sine at
nought) up to 1 and back; from 1 s to 2 s the pulse is faded linearly to nothing; at 2 s it is gone. Nothing turns it.

### 13.4 How it is drawn

- **Device**: ALPHABLENDENABLE 1; SRCBLEND / DESTBLEND **ONE / ONE where `additative`, else SRCALPHA / INVSRCALPHA**;
  ZWRITEENABLE 0, ZENABLE 0; the pass's own (ZENABLE false, ZWRITEENABLE false, ALPHABLENDENABLE true, ALPHATESTENABLE
  false) over them [mod: project.fx]. Afterwards ZENABLE 1, ZWRITEENABLE 1, ALPHABLENDENABLE 0, SRCALPHA / INVSRCALPHA.
  No SetTechnique: the effect's one, `tec0`.
- **The look down**: `D3DXMatrixLookAtLH(eye, at, up)` with **eye = (anchor world x + x, anchor world y + y + 50, anchor
  world z + z)** and **at the same 49 up** (the doubles 50.0 at VA 0x160A4C8 and 49.0 at VA 0x160A6F8), x, y, z the
  object's local translation (+0x84..+0x8C) and the anchor's world translation its +0xC4..+0xCC; **up = (sin a, 0, cos a)**,
  a the angle (sin at 0x588890, cos at VA 0xC0BCC0); then **`D3DXMatrixOrthoLH(scale, scale, 1, 70)`** (70.0 at VA
  0x160A6F0); then the bias matrix built on the stack, rows (0.5, 0, 0, 0), (0, -0.5, 0, 0), (0, 0, FLT_MAX, 0),
  (0.5, 0.5, FLT_MIN, 1) - its third column feeds a coordinate nothing samples. So **the picture covers a square `scale`
  map units a side about the mark, its top to the north, turned by the angle** [exe].
- **What it is laid on** - asked of the anchor's slot 95, which is ReturnTrue for `CProvinceObject` (a land province) and
  ReturnFalse for `CProvinceWaterObject` (a sea zone):
  - **land**: `TextureMatrix` = the province's tile's world matrix (tile +0x17C) × the look × the ortho × the bias, and the
    effect drawn on **the province's own land triangles in its tile** - VA 0x863CA0, whose loop stops at the first tile
    that holds the province and draws that province's group (DrawIndexedPrimitive, triangle list, the group's range of
    the tile's index buffer) with the land's SHORT2 declaration. So **the picture is cut to the province's shape**; and
    the land vertices reach project.fx's float2 POSITION as plain numbers, without the 0.5 terrain_2_0.fx adds.
  - **sea**: world = translation(local x, 0, local z) × the anchor's world (Matrix4x4_Multiply), the same in front of the
    look; the declaration +0xD4, and `DrawPrimitiveUP(D3DPT_TRIANGLEFAN, 2, ...)` of four float2 corners (-10,-10),
    (-10,10), (10,10), (10,-10) (-10.0 at VA 0x160A588, 10.0 at VA 0x171DBB0): **a square 20 units a side about the mark**,
    the picture clamped (project.fx's sampler) and transparent at its edges.
  - Either way nothing is drawn where VA 0x869F10 - the first tile, of the visible ones, holding the anchor's province
    id (+0x144) - finds none.
- **Parameters**, each by name each frame: `TextureMatrix`, `Alpha`, `WorldViewMatrix` (world × the camera's view, which
  project.fx declares and never reads), `WorldMatrix`, `ViewMatrix` (camera slot 91), `ProjectionMatrix` (slot 93) and
  `tex0`. project.fx puts every vertex at y 0.25 (`LAND_ALT`) [mod].

The anchor's world is absolute (CProvinceObject's Translate) where a tile's world matrix is camera-relative
(FINDINGS-mapdraw.md, A.2); that the two agree in play is *inferred* - the mark lies where it should in the running game by
every account, and how the object group's camera reconciles them was not read.

### 13.5 Taken away

Slots 10 (Render, rva 0x44D5F0, `ret 0x18`, six arguments of which only the graphics is read) and 11 (rva 0x44D570,
`ret 8`) have one body: the draw (13.3, 13.4); then, where the byte +0x144 is set and the byte +0x50 is not, slot 17
(GetScene) and VA 0xA76F50 on it - the scene's queued destruction - slot 14 (Hide), and +0x50 = 1. So a mark is drawn once
a frame until its clock says it is over, and goes the frame after. Nothing else takes a click's mark away - a second click
makes a second mark beside the first.

### 13.6 Hardcoded or mod-able

- [mod: `interface/*.gfx`, `projectionType`]: the picture, size, spin, pulsing, its lowest and speed, additive blending,
  growing, duration and fading - and the names `legal_selection_projection` / `illegal_selection_projection` are looked up
  by name [exe].
- [mod: `gfx/FX/project.fx`]: the shader - its height, sampler and the alpha multiply; [exe] that it is that file.
- [mod: `map/positions.txt`]: where the mark lies (the unit point, the naval base, the air base's `building_position`).
- [exe]: the start at 0.1; 3.14; the pulse's form, and fading pulsing whatever `pulsating` says; the real-time clock; the
  look from 50 to 49 up and the ortho's 1 and 70; land cut to the province and the sea's 20-unit square; the blend states;
  that only a selected unit leaves one; which branches leave which.

### 13.7 Not read

- ~~What `selection_projection`'s maker does~~ - read 2026-11-14, section 13.8: an abutting function it was (trap 2),
  and the mark is made only without `alwaysCounters`.
- The vertex declaration at VA 0x170ACD0 was not dumped; float2 POSITION is inferred from the stride of 8.
- How the map object group's camera relates to the tile matrices' camera-relative space (13.4).

### 13.8 The mark under a selected unit: `selection_projection`

*Read 2026-11-14 on the listing and the decompiled C by the `selproj` agent, for OpenHOI3's `movement.md`, section 7;
the boundary and the gate (`mov al, [eax+0xF9]; test al, al; jne 0x5C0857` at `0x5C065C`, before the maker's call at
`0x5C06DD`) checked off the listing by the collecting session. Not watched in a running game.*

**The maker 13.7 could not find is a function of its own.** `~CEU3Graphics` (VA `0x840790`) ends `ret 4` at VA
`0x84085D`, and the next byte, VA `0x840860`, is a fresh `push ebp; mov ebp, esp` - no padding at all, so `functionStart`
inside it answers VA `0x840790` (trap 2; a new known pair). Ghidra already held it as `FUN_00840860`.

**`CEU3Graphics_CreateProjection`** (VA `0x840860`, `ret 0xC`; graphics, type name and anchor on the stack, the object
group in EDI): the type by StringHashFind in the object-type registry (graphics `+0x6BCF0`) - with no test for a miss -
`new 0x148`, `CProjectionObject::CProjectionObject(this, type, anchor)`, the group's slot 4 (add); it answers the object.
It neither shows nor hangs it. Its one caller is `CUnit::OnSelected`.

**`CUnit::OnSelected`** (slot 4, one body for all four unit classes), after it has made the unit's arrow again:

    if settings.alwaysCounters (+0xF9) is clear:
        mark = CEU3Graphics_CreateProjection("selection_projection", anchor of the unit's province's graphics entry)
               - added to the group at +0x778 of the map graphics (the click's marks go to +0x5FC)
        unit +0x168 = mark
        mark: Show (slot 13); ProvinceGraphics_PlacePicture(entry, owner, mark, raise 0)
        if (a fleet in a land province) or (an air unit at its own base, CUnit_IsAtOwnBase):
            mark: Hide (slot 14)
        else mark: SetPosition (slot 90, local to the anchor) at
            an air unit:          CProvinceTemplate +0xFC  (stack point 4)
            a unit in a battle:   the unit's own +0x19C    (not read; by its place a battle stack's point)
            one with a path:      +0xD8                    (point 1, the moving stack)
            one without:          +0xCC                    (point 0, the standing stack)
    (then the rings, the unit row and the selection sound, as before)

**So with `alwaysCounters` on there is no selection mark at all** [exe] - the install ships `alwaysCounters=yes`, and the
counters the setting gives are marked by their rings alone (`FINDINGS-hierarchy.md` section 6). The mark is the
figures' mode's: one for **every** selected unit, land, sea and air, under the unit's stack, hidden while a fleet is in
port or an air unit at its base.

**How long**: until the unit is deselected. The install's type (`interface/mapitems.gfx`, `tfh/` alike) [mod]:
`gfx\\test\\selection.tga` (the install has `selection.dds`), `size = 5`, `spin = 0.4`, `pulsating = no`, `pulseLowest =
1.0`, `pulseSpeed = 3`, `additative = no`, `expanding = 0.7` and **no `duration`** - so by 13.3 it grows from 0.1 to 5
units over 0.7 s, stays at full alpha, never fades, and turns 0.4 x 3.14 radians a second, on the process's clock. One
object per selection, kept at `+0x168`.

**It follows the unit.** Every site asks the unit's selected byte (`+4`) and `+0x168` not null: `CUnit::EnterProvince`
re-anchors it to the new province and hides it or sets it at the air, moving or standing point (which of the function's
two flags hides it is *inferred* from the avatar's matching branches); `CUnit::ShowMoving` hides it for the port and base
cases, else sets it at the moving point `+0xD8` - **for an air unit too**, where the avatar takes `+0xFC`;
`CUnit::AdvanceMovement` and `CUnit::CancelMovement` show it where hidden and set it at the avatar's stack point.

**Taken away**: `CUnit::OnDeselected` - slot 32 on it, `CGraphics::DestroyVisibleObject` with the mark's scene, `+0x168`
= null; `CUnit::~CUnit` destroys one still held. Nothing else writes `+0x168` (a scan of every recorded CUnit, CArmy,
CNavy and CAir function for that displacement). A mark made with `alwaysCounters` off survives turning it on until the
unit is deselected, since only `OnSelected` tests the setting.

**Hardcoded or mod-able**: [exe] the gate on `alwaysCounters`, the name `selection_projection`, which stack point, the
hiding in port and at base, that it lasts the selection; [mod: `interface/*.gfx`] its picture and figures; [mod:
`settings.txt` `alwaysCounters`] whether there is one at all.

---

## 14. A fleet's route and closed waters

*Read 2026-11-21 on the listing, for the question whether a fleet's route search takes closed waters into account and
how, as against the click's test of the goal. Nothing here was watched in a running game. Sections 3, 3.1 and 12.6 and
`FINDINGS-seaair.md` section 5 already had most of the pieces; this puts them in the search's order for a fleet, reads
`CPathFind::MayUse` and the two careful finders' fleet arm whole, and corrects three records.*

**In one line.** Closed water is refused edge by edge, not only at the goal: every step asks the unit's slot 34 of the
province stepped into, and `CNavy::MayStandIn` (`0x5CEE70`) calls `WaterIsClosed` (`0x4A7E30`) before the base rule. The
region test `SeaConnected` (`0x4A7D70`) is asked once, of the goal, before the search - by the click and again by the
finder - and is only a shortcut.

### 14.1 One search, one slot, three kind tests

`CPathFind::Find` (`0x5A12B0`) is the same routine for every unit, and it dispatches slot 1 once (`0x5A12E5`), slot 3
for each province taken off the list (`0x5A13B3`), slot 2 for each edge (`0x5A143A`) and slot 0 for its cost
(`0x5A145C`). The branches by kind are not in the finder's slots; they are in the **unit's**:

| unit slot | vftable | asked by | CArmy | CNavy | CAir |
| --- | --- | --- | --- | --- | --- |
| 34 `MayStandIn` | `+0x88` | `MayUse` of the goal (`0x5A25C6`); `MayStep` of `to` (`0x5A27CD`) and, for a fleet leaving land, of `from` (`0x5A27B8`) | `0x5CE2A0` | `0x5CEE70` | the base, `0x5C2AE0` |
| 16 IsNaval | `+0x40` | `MayUse` (`0x5A25DB`): `SeaConnected`; `MayStep` (`0x5A2747`): the port rule | no | yes | no |
| 15 IsLand | `+0x3C` | `MayStep` (`0x5A27DA`): no -> allow, the land tests of section 12.1 are skipped | yes | no | no |
| 17 IsAir | `+0x44` | `IsCrossingBlocked` (`0x5A2633`): yes -> never blocked | no | no | yes |

So there is no separate "may pass" slot: the province a unit may stand in and the province it may pass through are one
question, slot 34, and a fleet's answer is `CNavy::MayStandIn`.

### 14.2 `CPathFind::MayUse` (`0x5A25B0`), whole

    unit slot 34 (to)                                   no -> false
    unit slot 16                                        no -> true
    SeaConnected(to in ECX, from in EAX, &unit.owner)   no -> false
    true

`ret 0xC`; `[ebp+8]` unit, `[ebp+0xC]` from, `[ebp+0x10]` to. It is the only thing the search asks of the goal as a
goal; `CPathFind::IsGoal` is `goal == at`. `CSafePathFind`, `CVerySafePathFind` and `CSafeNavalPathFind` hold the same
body at slot 1; `CPlannedPathFind`'s is `mov al,1`. `CMoveCommand::RouteUnit` (`0x5D88C0`) asks nothing of the goal
before `Find` (between the fleet-in-battle clause at `0x5D8A21` and the call at `0x5D8F08` it picks the start and the
finder) and nothing after.

### 14.3 What a step refuses for a fleet

`CPathFind::MayStep` (`0x5A2700`), in the body's order, with what each means for a fleet:

1. `0x5A270C` the edge's kind is 3; `0x5A271A` `from == to`; `0x5A2727` the goal's template `+0x13D` clear.
2. `0x5A2734` `IsCrossingBlocked` (`0x5A2600`): the edge's kind is 1, it has a crossed province (`+8`) and the unit is
   not air. The crossed province land (template `+0x22`): `CCountry::IsEnemyTag(country[its controller], &unit.owner)`.
   Sea: any unit in it (`+0x2B8`) that is a fleet (slot 16), whose owner `IsEnemyTag` holds for, not retreating
   (`+0x158`) and with ships (`+0x40 > 0`). **A fleet is not exempt.** Of the 147 `sea` lines of Their Finest Hour's
   `adjacencies.csv`, 146 join two land provinces through a sea and one joins two seas through land:
   `10518;10531;sea;1572;Kiel Canal`. So the Kiel Canal is an edge closed to whoever is at war with Kiel's controller,
   and open to a neutral. (The eight `canal` lines are kind 0, land to land, section 7.)
3. `0x5A274D`..`0x5A27BC` the port rule of `FINDINGS-seaair.md` section 5. Its last arm - land to sea, and slot 34
   refuses `from` - jumps to `0x5A29E2`, the `mov al,1` exit, **past** the slot 34 test of `to`: a fleet in a port it
   may no longer lie in puts to sea whatever the sea is, a closed strait included.
4. `0x5A27C2` slot 34 of `to`. `CNavy::MayStandIn`: for a land province, owner (`+0x330`), `CPort` (`+0x354`), naval
   base level (`+0x300 -> +0x20`) above 0, not `CCountry::IsEnemy(country[controller], &fleet.owner, province)`
   (`0x42F210`, the province form), `CCountry::IsFriend(fleet's country, &controller, true)` (`0x4EF7C0`), the owner
   area's slot 0; then, land or sea, `WaterIsClosed(province)` with the fleet's owner tag in ESI must be false
   (`0x5CEF4A`); then `CUnit::MayStandIn`.
5. `0x5A27DA` slot 15 false -> allowed. None of the land tests of section 12.1 is a fleet's.

**`WaterIsClosed`, corrected.** Its enemy test is `call 0x42F1B0` at `0x4A7E71` - `CCountry::IsEnemyTag`, on the
country `CCountryTag::GetCountry` (`0x402610`) answers for the blocker's controller tag (`+0x334`), with the asking tag
(ESI) as argument. The record and `FINDINGS-seaair.md` section 5 said `CCountry::IsEnemy`; no province is passed, so an
undeclared war closes no strait. The five ids are compared in the order of the `map` block's `+8`, `+0`, `+0x10`,
`+0x18`, `+0x20`: PANAMA, SUEZ, BALTIC, BLACKSEA, GIBRALTAR. In Their Finest Hour: 11383 / 7717, 11381 / 5612,
10517 / 1482, 11382 / 4503, 10559 / 5191.

The cost (`CPathFind::StepCost`, `0x5A2A00`) knows nothing of closed water: a closed province is refused, never
weighed. A province refused is marked visited in `Find` (`0x5A1552`..`0x5A155B` is reached only on a step allowed with
a bad cost or flag; a refused step leaves the byte clear), so it can still be reached later by another edge - which is
what lets the Kiel Canal's two seas be reached round Denmark when the canal's edge is blocked.

### 14.4 A goal that cannot be reached

`Find` answers false where `MayUse` does (`0x5A12E9`) and where the open list runs out with the out list empty
(`0x5A158F` -> `0x5A15AB` -> `0x5A15B3` -> `0x5A1615`, `xor al,al`). There is no second search and no nearest province.

`CMoveCommand::RouteUnit`, `Find` false (`0x5D8F4D`): the unit's path, order and dates are left alone. Then
(`0x5D8FD9`..`0x5D907A`) it walks the goal's own edges for one with `to_province` (`+4`) equal to the goal's id and
kind 1, and where it finds one and `WaterIsClosed(goal, unit.owner)` is false it leaves without the failed-order
record. No province has an edge to itself, so the loop finds nothing and `+0x8C` (the goal) and `+0x90` (the hour) are
written every time (`0x5D90F0`..`0x5D9106`). The compare reads `+4` where `+8`, the crossed province, would make a
test of "the goal is the water a crossing goes through"; that it was meant so is inference.

At the click a fleet is refused earlier: `CUnit::OrderToProvince` asks `SeaConnected` first and
`COrder::IsTargetInRange` after (section 13.2), and `CUnit::CanMoveTo` (section 12.2), which the AI's `MoveUnit` asks,
begins with slot 34 and ends with `SeaConnected` and the carried units. `SeaConnected` is by region and never looks at
an edge: it does not know the Kiel Canal, and it knows PANAMA not at all - a goal cut off only by something it does
not model passes the click and `MayUse`, the search runs over every sea it can reach and fails, and the fleet stays.

Under way, the hour asks again (section 5, steps 10 and 11): `IsCrossingBlocked` on the edge ahead cancels the move,
and slot 34 refusing the next province on arrival cancels it.

### 14.5 The careful finders, for a fleet and an air unit

**`EnemyNavalStrengthIn`** (`0x5D6900`, new; the list in EAX, the asking tag by value, `ret 8`): over a province's
units, those that are neither land (slot 15) nor air (slot 17), kept where
`CCountry::IsEnemy(country[unit.owner], &asking, the unit's own province)` (`0x42F210`) holds; the strength (`+0x5C`)
of every ship on each one's list (`+0x38`) summed and divided by 1000 once. The twin of `EnemyLandStrengthIn` and
`EnemyAirStrengthIn` (section 12.6). Two callers in the image: `0x5A2BF7` and `0x5A2CE9`.

**`CSafePathFind::MayStep`** (`0x5A2AE0`) and **`CVerySafePathFind::MayStep`** (`0x5A2C40`) both call the base, allow
the step into the goal outright, and then, for a unit whose slot 16 or slot 17 answers, do the same thing
(`0x5A2BE3`..`0x5A2C22` and `0x5A2CD5`..`0x5A2D0E`):

    weight = EnemyNavalStrengthIn(to.units, unit.owner) * 1000
    own    = sum of +0x5C over the list at CUnit +0xB8
    weight > own  -> refuse

`CUnit +0xB8` is `list_b8`, empty on all 2,588 units of a running game (`FINDINGS-liveread.md`, section 102). With it
empty `own` is 0, and a careful fleet or air unit steps into no province short of its goal where enemy fleets total
1.000 or more. Enemy aircraft and land units are not counted for it. For a fleet or an air unit the two finders are
one test; they differ for a land unit alone (`FINDINGS-moving.md`, A.4c).

**Corrected, the safe finder's land arm** (`0x5A2B56`..`0x5A2BDB`): it passes fleets over (slot 16), and for each other
unit `IsEnemyTag` holds for, a unit of `REB` in a province whose owner (`+0x330`) is **not** the mover's own refuses
the step at once (`cmp eax,[ebx+0x128]; jne 0x5A2B09`); in the mover's own province it is added like any other
(`UnitSumStrength`, thousandths, not divided). The record had it skipped in the mover's own province.

**`CSafeNavalPathFind`** (the naval orders' finder, `FINDINGS-navalmissions.md`) holds `CPathFind`'s slots 1 and 2, so
it refuses what the plain finder refuses. Its `StepCost` (`0x5A2E00`) is the base cost times 3 for a naval base and
times 3 for an air base (level above 0, `+0x300` and `+0x304`) on a neighbour of the sea stepped into, each once.
**Corrected**: the war test (`[country+0xE28][neighbour.controller]+0x20`) is made only until the first neighbour
passes it - the byte at `[esp+0xD]` stays set and `0x5A2F7A` jumps over the test - so every later neighbour in the
edge order counts whoever holds it. Nothing is applied where the province stepped into is land.

### 14.6 Hardcoded or mod-able

- The five closed waters and their blockers: `common/defines.lua`, the `map` block. That there are five, and that the
  test is the blocker's **controller** at war with the asker: the exe.
- Which edges are crossings and through what: `map/adjacencies.csv` (`sea` = kind 1). That a land crossed province
  closes by its controller and a sea one by an enemy fleet: the exe.
- The three regions of `SeaConnected`: `map/region.txt`, by the names `black_sea_region`, `baltic_sea_region`,
  `mediterranean_region`; the rule between them: the exe.
- The careful finders' 1000, the whole-point division, the two x3 of the naval finder: the exe.

### 14.7 Not read, not checked

- What fills `CUnit +0xB8`. If anything does, the careful finders' comparison is against it and not against 0.
- Which finder the AI's fleet moves ask for (`CEU3AI::MoveUnit`'s flags for a fleet) - the callers were not walked.
- Whether a sea outside `baltic_sea_region` touches one inside it other than through 10517 - a question about the
  map's raster, on which it hangs whether `SeaConnected` and the search can disagree about the Baltic.
- Nothing here was seen in the running game. The cheapest check: a fleet at war with Kiel's controller ordered from
  10531 to 10518 should route round Denmark; a neutral's should take the one edge.

## What was not read

- **`0x5D0F80`**, the leader's term in the speed, and `CommandEffect` type 5.
- **the branch of the click behind `0x5B59C0`.** The test itself is read since:
  `CUnit::HasAgentAbove`, true where the unit or one above it has an AI agent
  (`FINDINGS-unitpanel.md`, section 2) - so the branch is what a click does to a unit an AI
  commands. The fleet's and the wing's branches are read since too: `FINDINGS-seaair.md`,
  section 1.
- ~~**of the arrow** (section 10): the loader of an `arrowType` and what its keys do; the test
  `0x5C5B20`; what the head's distance is measured to~~: read since - section 11, and
  `FINDINGS-combatview.md` section 9 for `0x5C5B20`.
- **`CSafePathFind` and `CVerySafePathFind`** beyond what is recorded; the player's click asks
  for neither.
- **order type `0x6E7`** in `CMoveCommand::Execute`, and the reader of the failed-order record
  at `CUnit +0x8C/+0x90`.
- ~~**the owner area's slot 0**, which `CArmy::MayStandIn` asks of every land province~~: whether the province is in an
  area at all - `ReturnTrue` for a `COwnerArea`, `ReturnFalse` for the null one - so no land unit stands in land with one
  level of infrastructure or none; seen in the running game, `FINDINGS-liveread.md` section 32.
- **`0x5C2F20` and slot 33** in step 3 of the hour were read only as far as said there.
- ~~the naval distances~~: read since, and checked against `navaldist.bin` cell for cell -
  `FINDINGS-seaair.md`, section 4.
- **what `CProvinceTemplate +0x13D` is.** Every test here treats a province with it clear as
  one nothing may enter; it is 1 on every province seen.
- **the default of a naval base position** where `positions.txt` gives none.
