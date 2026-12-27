# Dragging a moveable window

*Read on 2026-12-01, statically, by the main session, for OpenHOI3's interface - asked because its brigade card,
`brigade_view`, could not be dragged to the right of the screen. Every address is a virtual address of this build
of `hoi3_tfh.exe`; the record's are rvas (trap 1).*

**Synopsis.** A window whose file says `moveable` is dragged by a handler the window hangs on its own background
button, `CFixedWindow::Drag` (`0xAC1B90`). It moves the window by what the mouse moved since the last call and then
holds it on the screen - **by the size `CFixedWindow::GetSize` answers, which is the background's where the window
has one and the file's `size` only where it has none**. So `brigade_view`, declared 1024 by 768 around a much
smaller picture, is held by its picture. Nothing was corrected in the record; two functions and six fields are new.

| rva | name | new or revised | confidence | one line |
| --- | --- | --- | --- | --- |
| `0x6C1B90` | `CFixedWindow::Drag` | new | confirmed | moves a moveable window by the mouse's step and holds it on the screen by `GetSize` |
| `0x6C17A0` | `CFixedWindow::SetMoveable` | new | confirmed | writes the `moveable` word from a byte |
| `0x6C17C0` | `CFixedWindow::BeginDrag` | new | inferred | keeps the object the drag asks for the mouse's point, and that point |

| struct | offset | name | type | new or revised |
| --- | --- | --- | --- | --- |
| `CFixedWindow` | `0x238` | `background` | `void*` | new |
| `CFixedWindow` | `0x248` | `drag_last_x` | `int` | new |
| `CFixedWindow` | `0x24C` | `drag_last_y` | `int` | new |
| `CFixedWindow` | `0x250` | `drag_pointer` | `void*` | new |
| `CFixedWindow` | `0x258` | `moveable` | `short` | new |
| `CFixedWindow` | `0x25A` | `drag_margin` | `short` | new |

## 1. Where `moveable` goes

`CWindowType +0x128` (`FINDINGS-guicontainers.md`) is handed to the window's constructor by the factory at
`0xAC508A`-`0xAC5098` as a word, `movzx edx, word ptr [esi+0x128]`, the eleventh value pushed for it counting from
the last - the constructor reads it at `[ebp+0x30]` (`0xABFA76`) and stores it at **`+0x258`, a word**
(`0xABFA8C`). The record's comment on `CWindowType +0x128` calls it the constructor's sixteenth argument; by the
pushes it is the eleventh on the stack, and the record's field is left as it is - the count was never what it
rested on.

Beside it the constructor zeroes `+0x248`, `+0x24C`, `+0x250` and the word `+0x25A` (`0xABFA7A`-`0xABFA95`).
`CFixedWindow::SetMoveable` (`0xAC17A0`, `ret 4`, slot 10 of the window's primary table) writes `+0x258` from its
byte argument, widened.

## 2. The handler

The constructor fills five `CButtonObserver`s (`CButtonObserver_Init`, `0xA9A740`, `FINDINGS-scrollbar.md`,
section 1) at `+0xA8`, `+0xF8`, `+0x148`, `+0x198` and `+0x1E8`. The first, at `+0xA8`, is given one handler,
`0xAC1B90`, as its first (`0xABF9B6`-`0xABF9C4`); and once the background is made, the background is told of the
observers at `+0xA8` and `+0xF8` (`0xAC0BDD`-`0xAC0C05`, the background's observable at `+0x48`, its slot 1). So
the handler is **the background button's**: a window with no `background` has nothing that calls it. Which of the
button's events the first handler is was not read; that it runs again and again while the button is held is
*inferred* from what it does - it moves by a step.

`CFixedWindow::BeginDrag` (`0xAC17C0`, `ret 4`) stores its argument at `+0x250` and that object's point - its slot
19, two dwords - at `+0x248` and `+0x24C`. It is slot 40 of the window's primary table, so no direct call shows; it is taken to be
what a press does, *inferred*.

## 3. What a call does

`0xAC1B90` to the one `ret` at `0xAC1D9D`, the window in ECX, no stack argument:

    if moveable (+0x258) == 0 or drag_pointer (+0x250) == null: return
    if drag_last_x == 0 and drag_last_y == 0:                     ; 0xAC1BBA
        drag_last = drag_pointer->point()                          ; slot 19
    now = drag_pointer->point()
    x (+0x240, a short) += now.x - drag_last_x                     ; 0xAC1C2F
    y (+0x242, a short) += now.y - drag_last_y                     ; 0xAC1C21
    m = drag_margin (+0x25A)
    if x + m <= 0: x = -m                                          ; 0xAC1C47-0xAC1C51
    if y + m <= 0: y = -m                                          ; 0xAC1C5B-0xAC1C63
    if moveable != 0:                                              ; asked a second time, 0xAC1C6A
        size = this->GetSize()                                     ; slot 24, 0xAC1C9A
        if x - m + size.width  >= screen width:  x = m - size.width  + screen width    ; 0xAC1C9C-0xAC1CE6
        if y - m + size.height >= screen height: y = m - size.height + screen height   ; 0xAC1D11-0xAC1D5D
    drag_last = drag_pointer->point()                              ; 0xAC1D64-0xAC1D89
    this->SetPosition(x | y << 16)                                 ; slot 6, 0xAC1D95

The screen's width and height are the graphics' `+0x6B9BC` and `+0x6B9C0`, the pair `CFixedWindow::SetPosition`
uses. Four things follow, each `confirmed` off the listing:

- **The window follows the mouse's step, not the mouse.** The position is what it was, plus the step, then held;
  the last point is set to where the mouse is whatever the hold did. So a mouse carried past the edge and brought
  back moves the window off the edge at once - the point held slips along the window by as much as the edge held
  it back.
- **The left and the top are held first, the right and the bottom after.** A window wider than the screen
  therefore ends with its right edge on the screen's and its left off it: any x of nought or more crosses the
  right, and the second hold is the one that stands.
- **`drag_margin` is nought.** The constructor zeroes it, and a search of the window's own code, `0xABF8E0` to
  `0xAC68E0`, finds that store and the five reads in this function and nothing else. A writer elsewhere in the
  image was not searched for. With it nought the window may not leave the screen by a pixel on any side.
- **The size is `CFixedWindow::GetSize`'s** (`0xAC3500`, `FINDINGS-tradeui.md`, section B): the background's own,
  through its slot 61, where `background (+0x238)` is set, else the two ints at `+0x490` and `+0x494`, the file's
  `size`.

## 4. The background's size

`background (+0x238)` is made by the constructor from the window type's `background` name (`0xAC01B7`-`0xAC01C8`,
through `0xAC71A0`), or left null with none (`0xAC020C`). As it is made its drawable (`+0x88`) is handed the
window's own size - its slot 64 with `+0x490` and `+0x494` packed as two words (`0xAC01BC`-`0xAC01EA`).

What the background then answers for its size was **not read**: slot 61 of the button's table (`0x1607698`) is
`0xB41300`, the function the record has as `GuiObject_instantTextBoxType::GetSize`, shared. OpenHOI3 measured, on
the orders windows, that a plain picture named as a background keeps its own size and is not stretched to the
window's, while a cornered tile fills the window; a hold by the picture's size for the first and by the window's
for the second is what would agree with both that and this reading. *Inferred*, and the one thing here a look at
the running game would settle: `brigade_view` dragged to the right edge of a screen wider than 1024 stops with
its picture's right edge on the screen's if this is right, and 1024 from its left if it is not.

## 5. Not settled

- Which button event calls the handler, and what calls `CFixedWindow::BeginDrag`.
- What the background's slot 61 answers for a plain picture and for a tile (section 4).
- What the other four observers' handlers do. The one at `+0x1E8` holds `0xAC1B80`, a jump to the window's own
  slot 11 (`0xAC11D0`), `BringToFront`: a press raises the window, but it is hung on the background only where the file says
  `click_to_front`, which none does. A dialog has an observer of its own for it (`FINDINGS-guistatic.md`, section 6.5). The
  one at `+0xF8` holds `0xAC35E0`, which only stores the pointer's point in `drag_last`; it stands at the observer's +0x10, the
  press, while `Drag` at `+0xA8` stands at +8, the click. How a held drag follows from those two was not worked out.
- Whether anything outside the window's code writes `drag_margin`.
