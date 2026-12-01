# The convoy arrows of the supply and naval map modes

Read 2026-11-30 against `hoi3_tfh.exe`, this build only, for OpenHOI3, which drew no convoy routes. Addresses are virtual
(`VA - 0x400000` = rva) unless marked rva. `[exe]` = hardcoded in the executable; `[mod: file]` = changeable by a mod.
Everything is read off the listing unless marked *inferred*. Fragment `convoy-arrows.json`.

**In one line.** In the supply mode (4) and the naval mode (19), and in no other, the in-game screen hangs one
`CUnitArrow` on the map for each of the player's convoys and for each lend-lease convoy he gives: province centre to
province centre along the convoy's path, a land end at its naval base, a quarter of the last leg beyond the end,
`attackArrow` for a supply convoy, `unitInvasionArrow` for lend-lease and `moveArrow` for trade and resources, fully
filled. They are made again only when the player's country says its convoys changed, or when fewer are hung than it
has convoys.

## 0. How this was found, and the negative that was wrong

`interface/arrows.gfx` [mod] declares `convoyArrow1` (`movearrow.tga`, green to red) and `convoyArrow2`
(`attackarrow.tga`, green to blue). **Neither name occurs in the image** - a byte search over every section, plain,
case-folded and UTF-16, and the code section for the name stored as `mov` immediates; positive control, the same search
finds `moveArrow`, `attackArrow`, `retreatArrow`, `stratArrow`, `invasionArrow`, `unitInvasionArrow`, `AutomationArrow`
and `OtherAutomationArrow`, each with its references. Every arrow type is found by name (`StringHashFind` over the
graphics' object types, `+0x6BCF0`), so **the two `convoyArrow` blocks are dead** [mod-able only in that they cost
nothing].

The first conclusion drawn from that - that the original draws no convoy arrows - was **wrong**, and the maintainer
said so (the German 1936 start shows them in both modes). The convoy arrows are made from the *unit* arrow types. The
site at 0x676E5C, which pushes `moveArrow`, had been taken for the selected unit's arrow; it tests the `CConvoy` bytes
`+0xA1` `is_lend_lease` and `+0xA0` `is_trade` and the goods mask `+0x5C`. The four callers of the `CUnitArrow`
constructor (0x87F250) are the invasion arrow (0x5CC066, in the stretch the record files under CUnit::FreeArrow),
CUnit::MakeArrow (0x5CCC52), the automation arrow (0x66862E) and this (0x676F68).

The lesson, for `TRAPS.md`'s closing section: **a name's absence proves that name unused, not the thing it names
undrawn.** The positive control showed the search worked; it could not show the search asked the right question.

## 1. When: `CInGameIdler::Update`, every frame

At 0x655B0A, after the front line's prune and before the game-state block:

    if current_map_mode (+0xD34) is neither 4 nor 0x13:      ConvoyArrows_Clear(idler)           [exe]
    else:
        wanted = ConvoyArrows_CountWanted()
        if idler.convoy_arrows_count (+0x16C) < wanted
           or player.convoys_changed (+0x9C):                player.convoys_changed = 0
                                                             ConvoyArrows_Rebuild(idler)

(`player` is CInGameIdler slot 23, GetPlayer.) Both arms meet at 0x655B5E, which clears the flag and rebuilds.

**Who sets `convoys_changed`** (every store of a constant to a `+0x9C` byte, a 32-bit displacement, filtered to the
country's code): CCountry::CCountry (1), CCountry::LoadKey twice (the `convoy` key appending), a country reset,
CCountry::CreateConvoy, CCountry::MaintainSupplyConvoys and CCountry::MaintainResourceConvoys (where they delete one),
CCountry::RemoveLendLeaseSource, CCountry::UpdateLendLeaseRoutes, and CCancelConvoyCommand::Execute - each 1. The only
store of 0 is the one above. **CConvoy::RebuildPath does not set it**, so a convoy that finds a new way keeps its old
arrow until one of those happens or the mode is left and entered again.

## 2. How many are wanted: `ConvoyArrows_CountWanted` (0x676250)

No arguments, bare `ret`, answer in EAX. Through the game state (`[0x1A89790]`, made where null) and its played country
(`+0xC34`):

    wanted = player.convoys_count (+0xA8)
           + for each receiver in player.lendlease_distributions (+0x6B8..+0x6BC, 16 bytes each):
                 the receiver's convoys with is_lend_lease and lend_lease_partner's id (+0xA8) = the player's id

One arrow per convoy is the expectation; a convoy whose path crosses the map's edge makes two and one with an empty path
none (section 4), so the comparison is `<` and a convoy with no path makes the first arm true every frame - a rebuild
each frame for as long as it lasts. *inferred* that an empty path ever reaches here; harmless either way.

## 3. Rebuilding: `ConvoyArrows_Rebuild` (0x6763A0)

`ret 4`, the idler on the stack. ConvoyArrows_Clear first, then a running height `h`, starting at 0.0:

    for each convoy on player.convoys (+0xA0), in list order:
        ConvoyArrows_Make(idler, convoy, h);  h = h - 0.1                                      [exe]
    for each receiver in player.lendlease_distributions, in vector order:
        for each of its convoys, in list order, with is_lend_lease and partner = the player:
            ConvoyArrows_Make(idler, convoy, h);  h = h - 0.1

So a lend-lease convoy the player *receives* is on his own list (CCountry::CreateConvoy is called for the receiver,
`FINDINGS-convoywindows.md`) and drawn in the first loop; one he *gives* is drawn in the second. `h` is the arrow's
height offset (section 5), so each later convoy sits 0.1 lower than the one before.

## 4. One convoy's arrows: `ConvoyArrows_Make` (0x6764F0)

`ret 0xC`: (idler, convoy, float h). 

**The kind** (0x676516 and again at 0x676E82):

    supply = not is_lend_lease and not is_trade and (mask[0] or mask[1])    ; mask at +0x5C: supplies, fuel
    type   = is_lend_lease ? unitInvasionArrow : supply ? attackArrow : moveArrow               [exe names, mod: arrows.gfx]

So trade convoys and resource convoys both draw `moveArrow`.

**The points.** A doubly linked list of nodes `{float x, float z, float y, prev +0xC, next +0x10}`, closed into a
*segment* - a pair of the list and a province id - at the map's edge and at the end. `prev` starts as the province of
`start_province_id` (+0xC0); then for each node of the convoy's `path` (+0xB0, each node's `+0` a province id, `+8` the
next), counting them:

    A = prev's template centre (+0x2C, +0x30);  B = this province's template centre
    if supply: A += (3, 3);  B += (3, 3)                                                       [exe, once-set statics]
    if prev is land (template +0x22) and this is sea:  A = prev's naval base position          (no offset)
    else if prev is sea and this is land:              B = this province's naval base position (no offset)
    append A
    if |A.x - B.x| > map width (+0x2A74) / 2:                                ; the leg crosses the map's edge
        B'.x = A.x < B.x ? B.x - width : B.x + width
        append (B'.x, B.y)
        d = ((int)((B'.x - A.x) x 0.25), (int)((B.y - A.y) x 0.25))                           [exe]
        append B' + d;  close the segment with prev's id
        start a new list with B + d
    if this is the path's last node (count = path_count +0xB8):
        append B
        append B + ((int)((B.x - A.x) x 0.25), (int)((B.y - A.y) x 0.25))
        close the segment with prev's id
    prev = this

The naval base position is the template's `building_positions` entry (+0x258, 16 bytes each, x at +8 and y at +0xC,
truncated to int) indexed by the `naval_base` building's `+0x54`, found through `g_CBuildingDataBase` (`[0x1A870D4]`,
`+0x20`) - positions.txt's `building_position` [mod: map/positions.txt]. A land-to-land leg (a canal) uses the two
centres; so does a sea-to-sea one.

Points are whole map pixels, `y` northward as the template's centre is. Each point's `z` is 0 where the map's province
bitmap gives a sea province at that pixel and 0.02 otherwise (land, or no province) [exe] - the arrow's height over
the surface, of no account on a flat map.

**What looks wrong and is the original's:**

1. **After a crossing the second piece starts a quarter-leg beyond `B` and runs back to it**: `B + d` is past `B` in the
   leg's direction, and the next point appended is `B` itself (the next leg's `A`). The first piece's end `B' + d` and
   the second's start `B + d` are one place, a map's width apart.
2. **A last leg that crosses the edge overshoots across the map**: its end point is `B + (B - A) x 0.25` with the
   *unwrapped* difference, more than an eighth of the map's width, the wrong way. Only a path whose last leg is the
   crossing; a convoy ends in a port, so it needs a port beside the edge.
3. A segment is hung on the province before its end (`prev` when it closes), and its points are placed relative to that
   province's centre (section 5) - which matters only for the original's culling of province pictures, not for where
   the arrow lies.

**The arrows.** For each segment, in order: `new 0x160` and the CUnitArrow constructor with (the graphics, the
graphics owner's layer `+0x5FC`, the graphics owner, the segment's points, `overLand` 1); the constructor drops points
within 0.1 of the next and builds the band (`FINDINGS-movement.md`, sections 10 and 11). The arrow goes on the idler's
list (+0x164 head, +0x168 tail, +0x16C count; nodes `{arrow, prev, next, byte}`), then:

- slot 33 (SetPosition) with (-centre_x, -(h + 0.52), -centre_y) of the segment's province [exe; 0x160A8D0 = 0.52];
- slot 44; ProvinceGraphics_PlacePicture(the province's graphics, owner, arrow, raise 1) - hung under the province's
  anchor, whose transform adds the centre back, so the points stand where they were computed;
- the province graphics' `+0xC -> +0x398` count of pictures raised by one; the arrow entered in the owner's map at
  `+0x60B0` (arrow to province id);
- a draw priority through slots 26 and 23 (slot 26's answer + 0x63) - *not read*;
- **`+0x15C` (`CurrentProgress`) = 1.0** [exe]: the whole band is drawn filled, as a unit's way already walked;
- slot 13, Show.

So a convoy arrow is drawn through `arrow.fx` with its type's `bodytexture` [mod: interface/arrows.gfx, gfx/FX/arrow.fx],
as any unit arrow is.

## 5. Clearing: `ConvoyArrows_Clear` (0x677130)

`ret 4`, the idler. For each arrow on the list: slot 14 (hide); find it in the owner's `+0x60B0` map, lower its
province's `+0x398` count and erase the entry; CGraphics::DestroyVisibleObject-style release through 0xA6FBC0 with the
layer `+0x5FC`. Then the list's nodes are freed and +0x164, +0x168, +0x16C zeroed. Callers: CInGameIdler::Update (a mode
other than 4 or 19, every frame), ConvoyArrows_Rebuild, the in-game screen's destructor and CInGameIdler::RequestQuit.

## 6. Not established

- **Which arrow is in front where two overlap.** Each is depth-tested at its height `-(h + 0.52)` with `h` falling 0.1 a
  convoy; which way the map's up axis runs for an object hung on a province anchor was not read, so whether the first
  convoy or the last is on top is open. A live look settles it: two convoys on one way, a supply and a resource one, are
  drawn side by side (the 3-pixel offset) and so do not settle it.
- Slots 26, 23 and 44 of the arrow (the priority and the call after SetPosition).
- Whether the original culls an arrow with its anchor province off screen.

Frontier (rvas): 0x279C90 (the segment pair's constructor, *inferred* from its use), 0x75920 (a point-list append),
0x46C580 and 0xAC750 (the `+0x60B0` map's find and erase), 0x66FBC0 (the release), 0x279C30 and 0x279BD0 (the two
lists' destructors).
