# A widget's font, and the widget under the mouse

Read statically on 2026-12-04, for a **UI Fonts** page in the DLL's Debug group: one that names the
interface widget under the mouse and draws a chosen widget's text in another of the fonts the
game has loaded. The page was written, built and then **shelved the same day, unused** - the
maintainer wanted the page in the rewrite instead, where it reads its own interface and nothing
here - and it sits in a git stash of the mod's repository rather than in the DLL's source. So no
`GameClasses` header carries these offsets yet; they are in the record, and a header citing this
file is the step left if the DLL ever wants them. Addresses are **virtual** (image base
`0x400000`) with the rva beside anything the record needs. No live game was available, so what
needs one is under *Not established*.

Section 3 also settles an open question of the rewrite's: which of the two font registries the
original asks first for an interface element. **`fonts` (the `font = { }` entries) first, then
`bitmapfonts`**, for a `textBoxType` and for a `CGuiText` alike.

## In one line

A `textBoxType` widget holds **its font object at `+0x12C`**, found by its font name at `+0x70`
in the graphics' `fonts` registry and then its `bitmapfonts` one, and `SetText` renders its text
between that font's `PushColor` (slot 15, with the box's own `CColor` at `+0x110`) and `PopColor`
(slot 17); a `CGuiText` - the instant text box's and a plain button's - looks its font up the
same way into `+0x1BC` and copies that font's colour into `+0x16C`; and the gui's hovered object
is written only for a widget whose `+0x3C` is above -2, the widget's `hovered` byte for every
widget the pick reports.

---

## 1. `textBoxType`: the font object and the colour around the render

`GuiObject_textBoxType`'s constructor (`0xA87770`, rva `0x687770`), after the display object is
made and placed:

    0x00A87A8A  mov  edi, [esi + 0x48]          ; the graphics
    0x00A87A8D  push ebx                         ; the font name
    0x00A87A8E  lea  eax, [edi + 0x88]           ; `fonts`
    0x00A87A94  call 0xA77F90                    ; StringHashFind_AtC
    0x00A87A9B  jne  0xA87AA9
    0x00A87A9D  push ebx
    0x00A87A9E  lea  eax, [edi + 0x94]           ; `bitmapfonts`
    0x00A87AA4  call 0xA77F90
    0x00A87AA9  mov  [esi + 0x12C], eax          ; the font object
    0x00A87AAF  ... call [vftable + 0x40]        ; its slot 16, into a local: a CColor*
    0x00A87ABC  mov  ecx, [eax + 4]       -> +0xF8        ; the CColor's token
                movq [eax + 8], [eax + 0x10] -> +0xFC, +0x104   ; r g b a
                mov  dl, [eax + 0x18]  -> +0x10C              ; opaque
    0x00A87AEA  then the same four values again into +0x114, +0x118, +0x120 and +0x128

Earlier in the same constructor `+0xF4` and `+0x110` are each given the same table pointer and
`+0x114` the token `0x18D` with three floats after it - two **`CColor`s held by value**, at
`+0xF4` and `+0x110`, whose layout (`token` at `+4`, `r g b a` from `+8`, `opaque` at `+0x18`) is
the record's `CColor`. Both start as the font's own colour. What changes one without the other was
not followed, so only `+0x110`'s use is read (below) and the names are `font_color` and `color`.

`GuiObject_textBoxType::SetText` (`0xA87F30`), after the early return on an unchanged text and the
assignment to `+0xD8`:

    0x00A87F59  mov  ecx, [esi + 0x12C]          ; the font object
    0x00A87F61  mov  eax, [eax + 0x3C]           ; slot 15: CEU3BitmapFont::PushColor
    0x00A87F64  lea  edx, [esi + 0x110]          ;   with the box's colour
    0x00A87F6B  call eax
    ...                                           ; CTextSprite slot 61, as recorded
    0x00A87FB3  mov  ecx, [esi + 0x12C]
    0x00A87FBB  mov  edx, [eax + 0x44]           ; slot 17: CEU3BitmapFont::PopColor
    0x00A87FBE  call edx

So the font a text box renders with is **found twice**: once here, into `+0x12C`, for its colour,
and again by `CTextSprite::RenderText` from the name handed to it. A change of font has to change
both, and that is what the shelved page did: it rewrote `+0x70` with the game's own string assign,
put the new font in `+0x12C`, and replayed the push, `CTextSprite::SetText` with the box's own
fields, and the pop - `SetText`'s body without its early return, which would otherwise refuse to
render an unchanged text. Rewriting `+0x70` is also what makes the change survive the game's own
next `SetText` (the top bar sets its figures every frame). It was built and never run in a game.

One more thing the listing shows that the record did not: the string handed to slot 61 is
**the caller's** (`push edi`), not `+0xD8` - the same text by then, since `+0xD8` was just assigned
from it.

## 2. `CGuiText`: the same lookup, and the colour block

`CGuiText::CGuiText` (`0xB32350`):

    0x00B324B1  mov  ebx, [esi + 0x14C]          ; the graphics
    0x00B324BD  push edx                         ; the font name
    0x00B324BE  lea  eax, [ebx + 0x88]
    0x00B324C4  call 0xA77F90
    0x00B324CB  jne  0xB324DC
    0x00B324D1  lea  eax, [ebx + 0x94]
    0x00B324D7  call 0xA77F90
    0x00B324DC  mov  [esi + 0x1BC], eax          ; the font
    0x00B324E4  mov  edx, [edx + 0x40]           ; its slot 16
    0x00B324EF  mov  ecx, [eax + 4]        -> +0x170
    0x00B324F8  movq [eax + 8]             -> +0x174
    0x00B32505  movq [eax + 0x10]          -> +0x17C

so `+0x16C` - the colour block `CGuiText::Draw` hands to slot 15 - is a **`CColor` copied from the
font** as the text is made. The record said the font was "found by name through the gui"; it is
found through the graphics, `fonts` first, with `StringHashFind_AtC`, exactly as the text box's is.

Two consequences for anything that changes a `CGuiText`'s font:

- **Either kind of font can be a `CGuiText`'s**, since `fonts` holds the TrueType `font = { }`
  blocks and is asked first; slot 8, which the draw calls, has the same argument list on both.
- **Changing `+0x1BC` changes the font and not the colour**: the block keeps the old font's colour
  until the widget is made again. The text box keeps its old colour the same way, at `+0x110`.

## 3. The font registries, enumerated

`CGraphics +0x88` (`fonts`) and `+0x94` (`bitmapfonts`) are the `{count, bucketCount, buckets}`
tables of `FINDINGS-gui.md` section 1, nodes `{value, next}`. `StringHashFind_AtC` (`0xA77F90`)
reads the key at **value `+0xC`** - the font's `name`, which `CEU3BitmapFont::LoadKey` writes there
- and compares exactly, with case. Walking every bucket of both therefore lists every font a `.gui`
file can name, and a name in both answers the `fonts` one, as it does for the game. Nothing new in
the record; recorded here as the route the page's font list takes.

## 4. What the pick writes

`CGuiObject::OnPointerOver` (`0xA80000`, slot 0), whole:

    mov  eax, [esi + 0x3C]
    cmp  eax, -1 ;  je  -> hovered (+0x2C) = 1
    cmp  [ebp + 8], eax ;  setle -> hovered = (depth <= +0x3C)
    cmp  eax, -2 ;  jle -> return                      ; nothing more at -2 and below
    call [vftable + 0x5C]                              ; slot 23
    test al, al ;  je -> return
    mov  ecx, [esi + 0x28] ;  mov [ecx + 0x98], esi    ; the gui's hovered object
    ret 4

So `+0x3C` is a **depth limit**: -1 is no limit, a value from 0 up lets the widget count as hovered
only when the pick's depth is at most that, and -2 or below keeps it out of `CGui +0x98` while
still letting its own byte be set. `CGui +0x98` - what `CInGameIdler::GetTooltip` asks for a
tooltip - is therefore a **filtered** answer to "what is under the mouse", and the `hovered` bytes
the unfiltered one. Which is why the page lists both. What slot 23 answers was not read.

## Not established

1. **Whether the pick reports every widget under the pointer or only the top one.** The page
   assumes nothing either way: it lists every widget whose `+0x2C` or `+0x2D` is set, and marks
   the one in `CGui +0x98`. The live answer is one look at that list over a button on a window.
2. **What `+0x2C`, `+0x2D` and `CGui +0x98` hold at Present time.** The record has
   `CGui::ProcessInput` clearing `+0x98` and moving `+0x2C` into `+0x2D` "after each frame's
   updates"; whichever side of that Present falls on, one of the two bytes is set, which is why
   the page reads both. Not observed.
3. **That rendering a text box's text from the Present hook is harmless.** The game makes its own
   offscreen pictures in scenes of their own, and the shelved page called the render between frames, before
   its own scene - by analogy, not by test.
4. **A TrueType font in a `textBoxType`.** `CTextSprite::RenderText` takes either kind by name
   (`TrueTypeFont_DrawTextToTexture` has the same twelve arguments), so it should; not tried.
5. What slot 23 of `CGuiObject` answers, and what writes `+0x3C`.
6. What changes a text box's `+0x110` without its `+0xF4`, if anything.
