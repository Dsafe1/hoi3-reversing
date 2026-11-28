# A land unit come off a fleet, hung under a theatre's headquarters

*Read 2026-11-28 from the decompilation of a private copy of `Hoi3_v12.1.2` and from the listing, for OpenHOI3's
missing-feature worklist, item 29. Addresses are rvas unless marked VA. Nothing here can be changed by a mod: every
branch is code, and what it reads - theatres, areas, focus areas, the sea distance table - is made by the engine.*

## In one line

When the AI takes a land unit off a fleet, the first agent up the fleet's chain is told, and both kinds of agent hand the
unit to one helper, `CEU3AI_AttachLandedUnit` (`0x497B40`). For a country the AI runs, and for a unit whose chain a
theatre heads, it picks one of the country's theatres by where the unit came ashore and posts a `CAttachUnitCommand`
putting the unit straight under that theatre's headquarters, unless the unit's chain is that theatre already.

## 1. Who calls it

`findRefs.py --callers 0x897B40` finds two direct calls and no others:

| from (VA) | caller | arguments |
| --- | --- | --- |
| `0x8A190C` | `CAIInvasion::OnUnitUnloaded` (slot 70, `0x4A18E0`) | the invasion's owner AI (`+0x8C`), the unit, the province |
| `0x8D54FC` | `CAIUnit::OnUnitUnloaded` (slot 70, `0x4D54A0`) | the agent's owner AI (`+0x60`), the unit, the province |

The province is slot 70's second argument: what `RemoveFromTransport` (`0x1CF120`) was handed, which is the province the
unit is about to step into - a fleet's port at the end of its path, a beach, a sea with a fleet to board - and the fleet's
own province from `CNavy::UnloadCarried` (`0x1CFE10`). Both callers are recorded already; their comments say where the
unit goes.

**The invasion's hook** (`0x8A18E0`-`0x8A1912`, `ret 8`) is the whole function:

```
0x8A18E3  eax = invasion->embarkation_port (+0x88)
0x8A18EC  if (eax && province->area (+0x2B4) == eax->area (+0x2B4)) return   ; 0x8A18F7, je 0x8A1911
0x8A190C  CEU3AI_AttachLandedUnit(invasion->owner_ai (+0x8C), unit, province)
```

So **an invasion's unit put off in its embarkation port's area stays where it is in the order of battle**, and one put off
anywhere else - the beach, or any port when the invasion has no embarkation port yet - is handed on. The unit agent's
hook calls the helper whatever the area (it is recorded: the fleet's order cleared where its carrier holds a second list,
the unit's held-back and garrison word zeroed, the helper, the reassign flag).

## 2. `CEU3AI_AttachLandedUnit` (`0x497B40`-`0x4980D1`, `ret 0xC`)

`void __stdcall (CEU3AI* ai, CUnit* unit, CMapProvince* province)`, every argument on the stack. Read whole on the
listing; the decompilation agrees but for its tangle of the neighbour loop, which the listing settles.

### 2.1 The gates, in order

```
0x897B66  province null                                   -> return
0x897B6E  province->area (+0x2B4) slot 0 false            -> return     ; the null area, CNullOwnerArea
0x897B85  ai->runs_units (+0x2C) == 0                     -> return     ; the played country
0x897B91  top = CUnit_TopOfChain(unit)                                   ; 0x5B9B50, walks +0x1E0 to the end
0x897B9A  top->oob_level (+0x1F4) != 0                    -> return     ; the chain is not headed by a theatre
```

`CUnit_TopOfChain` (`0x1B9B50`, VA `0x5B9B50`) is eight instructions - `mov ecx,[eax+0x1E0]`, loop while non-null,
answer in `eax` - and this is its only caller. **So a unit that stands alone, with no superior, is never attached**, nor
one whose chain stops below a theatre.

### 2.2 The theatre, by where the unit came ashore

The pair `{type, serial}` it ends with is a theatre's object id. `owner` below is `ai->country_id` (`+0x24`); "ours"
means `CTheatre +0x80` (owner id) equals it, the theatre being found by `FindPersistentByIdPair`.

1. **The province is ours** (`controller_id`, `+0x338`, is the owner): its theatre (`+0x380`/`+0x384`) where that is found
   and ours (`0x897BBD`-`0x897BFD`) - done. Otherwise straight to step 4.
2. **Else, where `CCountry::CanOperateIn` the controller** (`0x897C14`): the province's area goes to step 3a.
3. **Else, where `CCountry::IsEnemy(controller, province)`** (`0x897C31`, the overload that also asks a war nobody
   declared about the province): over the province template's edges (`+0xD4`, `+0x90`..`+0x94`, `0x14` bytes each), in
   order, an edge of kind 3 (impassable) passed over (`0x897C88`), a neighbour that is land (`+0xD4 +0x22`) and simulated
   (`+0x13D`):
   - held by us (`0x897D4E`) and its theatre found and ours (`0x897D74`-`0x897D94`): that theatre - done, at once;
   - else, where we may operate in its controller (`0x897E01`): its area remembered - **the last such neighbour's**, as
     each overwrites `[esp+0xC]` (`0x897E10`).

   After the loop, the remembered area, if any, goes to 3a. A province of neither kind goes to step 4.
   - **3a.** Over the AI's unit agents (`+0x40`) in list order, the first whose focus areas (`CAIUnit +0x338`) hold the
     area (`0x897DD3`-`0x897DE2`): its own area id (`+0x68`/`+0x6C`, a theatre) where non-zero - done; **where it is zero
     the look goes to step 4 at once** (`0x897E51` falls into `0x897E57`), not to the next agent. No agent holding it: step 4.
4. **The nearest port** (`0x897E57`-`0x897F73`): over the country's areas (`CCountry +0xD30`) and each area's ports
   (`COwnerArea +0x48`, largest first), a port whose area is real (slot 0): `d = NavalDistanceTo(port, province) / 1000`,
   that is the sea table's own figure; where `d` is **strictly** under the best so far, from `10000000` (`0x989680`), and
   the port's theatre is found and ours, it is taken and `d` is the new best. So the first of equals wins, and **a port with
   no way by sea, at 0 in the table, is as near as can be**.
5. **The acting capital** (`0x897F7B`-`0x897FA1`): `GetActingCapitalLocation`'s theatre pair, **with no test of whose
   theatre it is**; a zero pair returns.

### 2.3 The attach (`0x897FA7`-`0x8980BE`)

```
theatre = FindPersistentByIdPair(pair)        ; null -> return
hq      = CTheatre_GetUnit(theatre)
if (CUnit_FindTheatre(top) == theatre) return ; asked of the chain's top (0x897FDA, [esp+0x18] from 0x897B96)
if (hq == null) return
post new CAttachUnitCommand(unit, hq)         ; 0x5DE890, through the session's command sink (slot 6)
```

The unit is attached **directly under the theatre's headquarters**, whatever its level - not under an army or a corps of
that theatre. The ordinary attach command's own tests then apply when it runs.

## 3. What this settles for OpenHOI3

`docs/mechanics/moving.md` section 15 had "the unit hung under a headquarters" as unread. It is the rule above. Two
things that look odd and are the original's: a theatre found at step 3a with no area id sends the look to the ports
without trying the next agent, and the capital's theatre is taken whoever's it is (its attach then meets the command's
own owner test).

## Not established

- What `CAttachUnitCommand::Execute` refuses: read elsewhere for the player's attach, not again here.
- Whether an agent's area id can be zero while it is in the AI's list; step 3a's early exit only matters if it can.
