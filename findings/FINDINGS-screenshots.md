# The two pictures a game saves: F11 and F12

*Read 2026-11-25, statically, for both consumers: the rewrite builds the two keys, and the DLL gets the two request
bytes. Everything here is `confirmed` off the listing unless marked. Addresses are virtual unless they say rva.*

The in-game screen has two keys that write a bitmap into `Screenshots/` under the write directory (the user folder in
Documents, a mod's own where it has one): **F11, the screen as shown**, and **F12, the whole map coloured by who
controls each province**. Each raises a notice for fifteen frames afterwards - `SCREENSHOT_TAKEN` and `MAP_SAVED`,
`reversing/findings/FINDINGS-loadingscreen.md`, section 3.3. The front end has the first key only
(`CFrontEnd_TakeScreenshot`, `reversing/findings/FINDINGS-frontend.md`, section A.3), and its routine is the same
code over the front end's own two bytes.

## 1. The keys

`CInGameIdler::DispatchEvents` (`0x651980`, `__thiscall`, bare `ret` at `0x651D2C`, called once a frame from
`CInGameIdler::Update` at `0x655EFB`, in no virtual table) walks the frame's list of input events (head at idler
`+0x1CB0`, next at event `+0x20`) **before** the interface is handed them. For an event of kind 1 (`+8`), a key, whose
message (`+4`) is not `0x102` (`WM_CHAR`):

| key (`+0`) | what |
| --- | --- |
| `0x7A`, F11 | `screenshot_requested` (idler `+0x1D86`) = 1, the event marked handled (`+0x18` = 1) |
| `0x7B`, F12 | `map_picture_requested` (idler `+0x1D88`) = 1, the event marked handled |
| `0x0D`, Enter, while the keyboard's slot 9 answers for `0x12` (Alt) | windowed and full screen are swapped (`0xA755C0`, not read) |

Only the first that matches is taken for an event; an event of kind 0 goes to `0x6634F0` (not read). So neither key
asks what is on screen, what is selected or whether a window is open: **they work everywhere in a game**, and nothing
else sees the key. `inferred`: a key held gives a request for every key-down event the system repeats, which the ten
frames below then thin out.

## 2. F11: the screen

`CInGameIdler_TakeScreenshot` (`0x64E150`, `__stdcall`, the idler on the stack, `ret 4` at `0x64EA21`; called once,
from `CInGameIdler::Update` at `0x655E1C`, every frame).

- Nothing is saved unless `screenshot_requested` is set **and** the cool-down `g_ScreenshotCooldown` (`0x1BEA468`) is
  nought. Either way the request byte is cleared at the end and a cool-down above nought is decremented - so **a
  request made during the cool-down is dropped, not kept**.
- The name is the first of `Screenshots/HoI3_<n>.bmp`, n from 1, that does not exist (`FileExists` of the write
  directory's path); n stops at 9999, and with every one taken nothing is saved.
- `VirtualFile_MakeParentDirs("Screenshots/")`; then the device's `CreateOffscreenPlainSurface`, `GetFrontBufferData`
  and `D3DXSaveSurfaceToFileA` as a bitmap. Each failure is logged by its own line (`CreateOffscreenPlainSurface
  failed: `, `GetFrontBufferData failed: `, `D3DXSaveSurfaceToFileA failed: `, under `Failed taking screenshot: ` or
  `Screenshot error.  `), a success as `Screenshot taken: <path>` (`eu3idler.cpp`).
- Then, **whether it was saved or failed**, the cool-down is set to 10 and `screenshot_taken` (`+0x1D87`) to 1, which
  starts the notice (`0x64E9A4`, `0x64E9AE`).

The front buffer is what is on the screen, the interface and the tooltip with it.

## 3. F12: the map

`CInGameIdler_SaveMapPicture` (`0x64EA30`, `__stdcall`, the idler on the stack, `ret 4`; called once, from
`CInGameIdler::Update` at `0x655E22`, every frame, straight after the screenshot's routine). The same gate over
`map_picture_requested` (`+0x1D88`) and a cool-down of its own, `g_MapPictureCooldown` (`0x1BEA46C`), 10 frames.

### 3.1 The name

    Screenshots/HoI3_MAP_<tag>[mp]_<year>.<month>.<day>.<hour>_<n>.bmp

- `<tag>` is the played country's, the text of the tag `CInGameIdler::GetPlayer` (slot 23) hands back; **`mp` follows
  it in a multiplayer game** (idler `+0x68` not nought).
- The date is the game's hour through `FormatTickAsDate` (`0x44C710`), `sprintf("%d.%d.%d.%d")` of year, month, day
  and hour - no leading noughts: `1936.1.1.0`.
- `<n>` is the first from 1 whose file does not exist, to 9999 as the screenshot's.

So `Screenshots/HoI3_MAP_GER_1939.9.1.0_1.bmp`. The log line is `Map look saved: <path>` (`eu3idler.cpp`, line 2672).

### 3.2 The picture

An image object (`0x28` bytes, the table of `ImageObject::SaveBmp`) of **the map's own width and height** (`CMap`
`+0x2A74`, `+0x2A78` - 5616 by 2160 for the game's map), 24 bits. For every pixel of the province raster (`CMap`
`+0x20E0`, a 16-bit province id a pixel) one colour, written blue, green, red; raster row y goes to image row
height - 1 - y, and the image's `+0x24` byte is set, so the file comes out north up
(`reversing/findings/FINDINGS-mapcache.md`, section F, on the writer). The file is opened through
`VirtualFile_Open` for writing and written by the object's slot 2.

The colour of a pixel, in this order:

1. **White** where the id has no province template, the template's id is not above nought, or the province is not
   land (template `+0x22`). So the sea and the lakes are white.
2. Otherwise, **without Shift** (the keyboard's slot 10 answers false):
   - **black** where nobody controls it (controller id, province `+0x338`, nought);
   - else **the controller's colour** (`CCountry_GetColour`, the country file's `color`).
3. **With Shift held**, the picture is of the players alone:
   - **black** where nobody owns it (owner id, `+0x330`, nought);
   - **the controller's colour** where a person plays the controller (the game state's `played_countries_array`,
     `+0xBCC`, by the controller's id);
   - else, where the controller is a subject (`CCountry` `+0xF34`) and a person plays its overlord (`+0xF38`): **the
     overlord's colour, each of red, green and blue times 0.75** (the double at `0x160A638`);
   - else **black**. (A subject of an overlord nobody plays is tested against a list the routine makes empty and never
     fills, `CountryIdListContains` at `0x64F3BE`; it is always black.)

A colour becomes bytes through `CColor_ToArgb` (`0xA62810`): each part times 255.0, **cut towards nought**
(`fistp` under the control word `| 0xC00`).

It asks nothing of the map mode on screen, of what the player knows or of the fog of war: **every province's true
controller, whoever looks**. Shift is read at the moment the picture is made, a frame after the key.

Then the cool-down is set to 10 and `map_saved` (`+0x1D89`) to 1. `not read`: whether the write can fail without a
notice - the notice byte is set on the one path there is after the name is found.

### 3.3 The file's slips

`ImageObject::SaveBmp` is on record (`FINDINGS-mapcache.md`, section F): `bfSize` is width + 3 x height + 0x6E and not
the size in bytes, `biSizeImage` nought, both resolutions 0xB12. A reader that trusts `bfSize` is told a wrong size;
the usual ones do not ask it. The row padding was not read: 5616 x 3 is a multiple of four, so the game's map never
needs any.

## 4. What is hardcoded

All of it: the two keys, the folder and the names, ten frames between two pictures, the colours' rule, 0.75 for a
player's subject, white for water and black for nobody's land. The only things a mod moves are a country's `color`,
the map's size and its provinces.
