# The Statistics ledger's pies: where they stand, how they are drawn, what they say

Read 2026-12-05 for OpenHOI3, whose pies on pages 22 to 25 were drawn from guesses
(`FINDINGS-topscreens.md`, B.5, had the pie as "inferred" and its geometry as "not read").
Addresses are **virtual** (image base `0x400000`) unless marked rva. Every statement is
`confirmed` off the instructions named unless it says otherwise.

What was read: `CPieChartLedgerGraphical::CPieChartLedgerGraphical` (VA `0x7C0260`) whole; the pie
object it makes (constructor `0xAA3090`, draw `0xAA34D0`, the two hit tests `0xAA3150` and `0xAA3270`,
`0xAA37D0` that hands it its slices, its size slots); `C2dObject::SetScreenPosition` for the pie's
height term; `LedgerPage_PieAllUnits` (`0x7B2920`) for what it gathers, what each slice is made of and
what it passes the pie; `LedgerPage_PieLandUnits` (`0x7B72A0`) the same, and the air and naval pages
(`0x7BC0C0`, `0x7B99D0`) set beside it; and the sixteen colours `CStatisticsLedger::CStatisticsLedger`
puts in its list.

## 1. Where a pie stands

A page makes four pies, each from one position type `pie_one_offset` .. `pie_four_offset`, and one size
for all four, **`pie_LR` minus `pie_UL`** (`0x7B31A8..0x7B31EF`: 270 - 200 and 100 - 30, so 70 by 70 in
the shipped file). The point it hands the pie is, with W and H the screen's size from the graphics object:

    P = (W / 2 - offset.x, H / 2 - offset.y)          0x7B45BF..0x7B461C, 0x7B8FA6..0x7B8FFD

- the **offset is subtracted**, so `pie_one_offset` (220, 180) is up and to the left of the middle and
  `pie_four_offset` (-120, -60) down and to the right;
- the halves are whole: `cdq; sub eax, edx; sar eax, 1`.

The constructor's arguments, read off `ret 0x44` and the call at `0x7B4636..0x7B46A1`: the graphics in
ECX; on the stack the new object, the page's vector of slices, the gui, the ledger's parent, the ledger,
two vectors of four-int rectangles by value (16 bytes each; the page fills them with 150-wide boxes and
**nothing in the constructor reads them** - they are copied to `+0x88` and `+0x98` and freed), the size
(x, y) and P (x, y).

**The pie is a circle whose middle is (P.x, P.y + size.y) and whose radii are size.x and size.y.** Three
readings that agree:

- the constructor gives the pie object its size through slot 64 (`0xAA3870`: the two words packed into
  `+0x150`) and P through slot 51, `C2dObject::SetScreenPosition`;
- that routine's translation is `x - own.x / 2` and `own.y / 2 - h - y` (`0xA5EC91..0xA5ED2F`), where
  `own` is the size the object was constructed with - the **screen's**, which the maker `0xA70220`
  packs from the graphics object - and `h` is the height word of what slot 54 answers, which for this
  class is `0xA8F8F0`, `+0x150` again: the pie's own height;
- the hit test `0xAA3150` takes the middle as (W / 2 + `+0xC4`, H / 2 - `+0xC8`) and the radius as the
  word at `+0x150`; that `+0xC4`/`+0xC8` hold that translation is `inferred` from the two agreeing.

The maintainer's screenshot of the screen numbered 23 - page 22, all units - (2026-12-05, 144 brigades,
11 air units, 17 ships) agrees: the heading, the labels and the colour bars all stand where P puts them
with the circle's top at P.y.

**The same pie object draws the politics screen's popularity chart** (`CPoliticsView::FillPopularityChart`
makes its slices as whole percents too), so section 2 is that pie's drawing as well. `0xAA3270` has three
callers (`0x61FEAE`, `0x675E07`, `0x6C000E`), none read.

## 2. How a pie is drawn

`0xAA34D0`, slot 10 of the pie object's table (VA `0x15FFDA8`, no RTTI), `ret 0x18`.

- Nothing with no slices. Texture stage 0 is set to take colour and alpha from the second argument and
  the second argument to be the vertex's own (`SetTextureStageState` 0: 1 = 3, 3 = 1, 4 = 3, 6 = 1), the
  vertex format to position and diffuse (`SetFVF(0x42)`), and put back afterwards.
- **A slice is a whole number of hundredths**: the int at `+0` of its 0x24-byte record. One below 1 is
  not drawn (`0xAA35B6`).
- Each slice is one triangle fan (`DrawPrimitiveUP(6, percent, vertices, 0x10)`, `0xAA3714..0xAA372C`):
  the middle (0, 0), the point the slice before it ended on - (width, 0) for the first - and then one
  point for each of its hundredths:

      step  = the count of hundredths drawn so far, over all slices, + 1
      angle = step x 6.28319 / 100                          0xAA3678..0xAA369B
      point = (cos(angle) x width, sin(angle) x height)     0xAA36A9..0xAA36DF

  every vertex at z 1.0 in the slice's colour (`CColor::ToPackedArgb`).
- So **a pie is a hundred wedges of 3.6 degrees, begun on the right and going round against the clock**,
  and the slices follow each other in the order they were given. **Which way is up is read off the hit
  test** `0xAA3270`, which measures the same angle from the pointer: `atan2(|dy|, |dx|)` unfolded by
  quadrant so that right-and-above is the angle itself, left-and-above pi less it, left-and-below pi more
  and right-and-below two pi less - above being a smaller screen y (`0xAA33C3..0xAA3440`).
- **Because each slice is cut to whole hundredths, the hundredths rarely add to a hundred, and what is
  left is not drawn**: a gap below the three o'clock line, at the end of the last slice. It is in the
  screenshot.
- The hit test then answers the slice whose running total first passes `angle / 6.28319 x 100`
  (`0xAA3444..0xAA34A2`). Who calls it was not followed.

## 3. The heading, the labels and the colour bars

All in the constructor, all from P, the size and five position types of `hoi3ledger.gui`. Each has a
fallback in the code for a file without the position, given in brackets.

| what | where | |
| --- | --- | --- |
| `pie_heading` (instantTextBoxType) | P + `pie_header_offset` [P + (-70, -170)] | `0x7C0626..0x7C0681` |
| label i, a `pie_text` | (P.x + `pie_text_offset`.x - size.x, P.y + `pie_text_offset`.y + run) [(P.x - size.x + 30, P.y + run - 140)] | `0x7C078B..0x7C07ED` |
| bar i, from | (P.x + `pie_line_offset`.x - size.x, P.y + **`pie_line_offset_two`**.y + run) [(P.x - size.x + 10, P.y + run - 132)] | `0x7C0872..0x7C0932` |
| bar i, to | (P.x + `pie_line_offset_two`.x - size.x, P.y + `pie_line_offset_two`.y + run) [(P.x - size.x + 15, P.y + run - 132)] | `0x7C093E..0x7C09C7` |

- `run` starts at 0 and grows after each slice by the label's `+0x90` (`0x7C0A7F..0x7C0A92`). `likely`
  the text box's `maxHeight`: the file gives `pie_text` 16 and the labels in the screenshot are 16 apart.
- **The bar's first point takes its y from `pie_line_offset_two`**, not from `pie_line_offset`, whose y is
  loaded and dropped (`0x7C08EB`, `0x7C08FE`). The two are 25 and 25 in the shipped file.
- **What the findings before this called a leader line is the legend's colour bar.** It is a line object
  of two points (`Graphics_CreateLineObject`), in the slice's colour, **10 wide** (`0x7C0A0C..0x7C0A2E`:
  10.0 into `+0x1134` and to the device line's `SetWidth`). With the shipped positions it runs from x 81
  to 85 at the label's top + 5: a block 4 by 10 left of each label. No line runs from a slice to its
  label.
- The label's text is the slice's own (section 4); the heading starts as the literal `Test` and the page
  sets it afterwards (`0x7C0CC0`).
- **With no slices at all** the constructor makes none of that but the heading, and puts the window
  `no_pie_data_window` at P (`0x7C0B17..0x7C0B85`); the pie object is handed an empty list.

A slice as the page hands it over is 0x3C bytes: a CColor (`+0`, 0x1C), the label (`+0x1C`, a string)
and **the whole percent as an int** (`+0x38`).

## 4. Page 22, all units

**What is gathered** (`0x7B2BBE..0x7B2F7D`), over the played country's units (CCountry `+0xBAC`):

- by the unit, through `IsLand`, `IsNaval`, `IsAir` (slots 15, 16, 17) in that order:
  `CUnit::SupplyConsumption(unit, out, 0)` and `CUnit::FuelConsumption(unit, out, 0)`, each a thousandths
  int made a float and divided by 1000, added to its kind's sum;
- by each of its brigades, through `CSubUnit` slot 9 (land), slot 11 (air) and otherwise (naval): one more
  of its kind, and `0x5ACD60(brigade, out)` over 1000 added to its kind's need (section 6).

**The slices.** Every pie's are land, then air, then naval, in red (1, 0, 0), green (0, 1, 0) and blue
(0, 0, 1). A slice's percent is `(int)(its figure / the three added x 100)`, cut toward nought
(`cvttsd2si`), and its label is

    <LEDGER_LAND | LEDGER_AIR | LEDGER_NAVAL> + " - " + <figure> + " " + <unit word>

| pie | heading | figure | written | unit word |
| --- | --- | --- | --- | --- |
| 1 | `LEDGER_UNIT_SPLIT` | brigades of the kind | `_itoa` / `IntToString` | `LEDGER_BRIGADE_TITLE`, `AIRWINGS`, `LEDGER_SHIP_TITLE` |
| 2 | `LEDGER_SUPPLY_CONSUMPTION` | supplies | `FormatFloat(x, 0)`, rounded | `LE_SUPPLIES` |
| 3 | `LEDGER_FUEL_CONSUMPTION` | fuel | the same | `LE_FUEL` |
| 4 | `LEDGER_UNIT_REINFORCE_NEED` | need | the same | `IC_MOD_TECH` ("IC") |

- **Pies 1, 2 and 3 always have their three slices**, a kind with nothing among them: "Air - 0 Air
  Units". With nothing of any kind the division is by nought, the percent comes out below 1 and nothing is
  drawn, but the three labels stand.
- **Pie 4 has its three slices only where the three needs added are above 0.1** (`0x7B6680..0x7B6697`),
  and none otherwise - the "No data for this pie" of the screenshot.
- **In pies 2, 3 and 4 the air and the naval figures are under each other's names.** Pie 1 is right: its
  `LEDGER_AIR` slice is the count of slot-11 brigades (`0x7B3BC8`, `0x7B3C7B`). But pie 2's `LEDGER_AIR`
  slice takes the sum the slot-16 units - the navies - added to (`0x7B4CD6`, `0x7B4D82`) and its
  `LEDGER_NAVAL` slice the slot-17 units' (`0x7B5172`, `0x7B5202`); pie 3 the same (`0x7B5C19` and
  `0x7B6073`); and pie 4's `LEDGER_AIR` slice takes the need of the brigades that were neither land nor
  air (`0x7B6997`) and its `LEDGER_NAVAL` slice the air brigades' (`0x7B6C67`). That slots 16 and 17 are
  `IsNaval` and `IsAir` was checked against the tables: `CNavy` alone answers true at 16 and `CAir` at 17.
  So "Air - 6 Supply Units" in the screenshot is the navy's and "Naval - 19 Supply Units" the air
  force's. The colours go with the names: the navy's supplies are drawn green.

## 5. Pages 23, 24 and 25, one kind by type

The three are one routine three times, instruction for instruction but for the test and the word:
land `0x7B72A0` (brigade slot 9, `LEDGER_BRIGADE_TITLE`), air `0x7BC0C0` (slot 11, `AIRWINGS`), naval
`0x7B99D0` (slot 10, `LEDGER_SHIP_TITLE`).

- **Gathered** into a table with a 0x30-byte record for each sub-unit type, by the type's place in the
  database (`+0x24`): count, supplies, fuel, need, name, and a byte that says a brigade of the kind was
  met. For every brigade of every unit of the played country that passes the test:
  `CRegiment::SupplyConsumption` and `CRegiment::FuelConsumption` - **the brigade's own figures, not its
  unit's** - over 1000, one more, `0x5ACD60` over 1000, and the name from the type's slot 6 the first
  time (`0x7B7600..0x7B784C`). The four totals are kept beside.
- **A slice for each type met, in the database's order**, in all of pies 1, 2 and 3; in pie 4 only where
  the total need is above 0.1 (`0x7B8B6C..0x7B8B80`), every type or none.
- The label is `<type's name> + " - " + <figure> + " " + <unit word>`, the words and the number formats
  those of page 22; the percent `(int)(the type's figure / the total x 100)`.
- **The colours are the ledger's own list of sixteen**, `CStatisticsLedger +0x1B0`, filled by its
  constructor (`0x7C136A..0x7C1746`): the k-th type met takes the k-th, and after the sixteenth the first
  again (`0x7B7DD5..0x7B7E09`, `0x7B8F75`). In order, as red, green, blue:

      (1, 1, 1)  (1, 0, 0)  (1, 1, 0)  (0, 1, 1)  (1, 0.6, 0)  (1, 0, 1)  (1, 1, 0.5)  (0, 1, 0.5)
      (0.5, 0.5, 1)  (1, 0, 0.5)  (0.2, 0.2, 1)  (1, 0, 0.2)  (1, 0.2, 0.2)  (0.6, 0, 0.2)
      (0, 0.5, 0.5)  (1, 0, 0.2)

  The first is white, and the twelfth and the sixteenth are one colour.
- With no brigade of the kind there is no slice, and all four pies say `no_pie_data_window`.

## 6. The need

`0x5ACD60(brigade, out)`, `ret 8`, **not read through**. What was: nought where the brigade's unit
(`+0xB0`) has its byte `+0xA6` clear, and nought where `CSubUnit::CanReinforce` says no; otherwise a
figure built from the type's three build costs (`+0xF8`, `+0xFC`, `+0x100`), 1000 less a figure of the
owner's (`+0xDA8` then `+0x1A8`), the brigade's strength (`+0x5C`) against its most (slot 12), and for a
ship or a wing how much its base holds against what stands in it (`NavalBaseCapacity`). The page writes
it with the word `IC_MOD_TECH`, "IC". So it is `likely` what the brigade's reinforcement would cost in IC
a day - the reinforcement pass's own price for it - and not the strength it lacks; that it is the same
arithmetic as the pass's was not checked.

## What is not established

- Who calls the hit tests, and so whether a slice has a tooltip.
- `0x5ACD60` beyond the above.
- The pie's place in the order things are drawn over each other.
- What `+0xA8` and `+0xF4` of the pie (the ledger's parent and the ledger) are used for.
