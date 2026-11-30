# The mouse cursor: what is loaded, and when each one is shown

*Read off the listing of `hoi3_tfh.exe` on 2026-11-30, statically, for OpenHOI3's item "the cursor's picture while
dragging", by a delegated agent; fragment `fragments/merged/cursor-choice.json`. Addresses are VAs (image base
`0x400000`) unless marked rva. Each figure and rule is tagged **[exe]** for hardcoded or **[file]** for what a file
supplies. The collecting session checked the province, port and nothing-selected branches of section 3 off the listing
itself.*

**Synopsis.**
- **Thirteen cursor files, numbered by their order in a list [exe].** Windows loads them itself (`LoadCursorFromFileA`),
  so animated `.ani` cursors are animated by Windows.
- **One object owns them:** the application's mouse (`CEU3Application +0xE4`). Its slot 4, `Mouse_SetCursor`, is the
  only `SetCursor` in the image.
- **On the map**, `CInGameIdler_UpdateCursor` picks a number every frame from:
  - whether a drag is under way;
  - what is selected;
  - whether the pointer is over the interface;
  - whether the selected units are under AI command;
  - what is under the pointer, and the diplomatic state with its controller and owner.
- **Everywhere else** only "normal" (0) and "busy" (1) are ever set, around loading, saving, launching and the
  multiplayer screens.
- **`cant_move` (2) and `exploration` (9) are loaded and never shown.**

## 1. The cursors and how they are loaded

**The list [exe; the files are in the install].** `CEU3Application::LoadEverything` (rva `0x22FAC0`; the cursor part is
`0x630300`..`0x6308B0`, log section `Cursors Defines`, `eu3application.cpp:299`) pushes thirteen strings in this order.
The number of a cursor is its place in the list:

| # | file | | # | file |
| --- | --- | --- | --- | --- |
| 0 | `normal.cur` | | 7 | `attack_move.ani` |
| 1 | `busy.ani` | | 8 | `embark.cur` |
| 2 | `cant_move.cur` | | 9 | `exploration.cur` |
| 3 | `dragselect.ani` | | 10 | `deploy_valid.ani` |
| 4 | `selected.cur` | | 11 | `deploy_not_valid.cur` |
| 5 | `no_move.ani` | | 12 | `objective.cur` |
| 6 | `friendly_move.ani` | | | |

Each string is `/cursors/<file>`. The install holds them in `gfx/cursors/`; `embark` and `exploration` are spelled
`.CUR` there, which Windows does not distinguish. There is also an unused `normal - Copy.ico`.

**The folder (confirmed; what it means for mods is inferred).**
- Each path is built as a base plus the string, through `std::string::operatorPlus` (`0xA5B0D0`). There are two
  possible bases:
  - `g_CDirectorySettings +0xB8`: the base name of folder slot 2, which the constructor (`0x44BB32`) sets to `gfx`;
  - `+0x25C`: slot 2's override directory.
- The folder mode `+0x4C` (slot 2's) decides between them:
  - mode 1 (replace) uses the override for every file;
  - mode 2 (extend) uses the override where `FileExists` (`0xB84A20`) finds the file, else the base;
  - any other mode uses the base.
- **`CDirectorySettings` is never loaded in this build** (`FINDINGS-modlayer.md` section 7). So the mode is always 0,
  and the paths are always `gfx/cursors/<file>`.
- **They are handed to `LoadCursorFromFileA`**, a Windows file API, not to the game's PhysFS search path. So the path
  resolves against the process's current directory, normally the install root (*inferred*).
- The consequence (*inferred* from those two confirmed facts): **neither `tfh/gfx/cursors/` nor a mod's
  `gfx/cursors/` is read.** In TFH both folders exist and hold the same files, so nothing visible changes. **A mod
  cannot change the cursors in this build; only the install's own `gfx/cursors/` files can [file].**

**Loading [exe] (`Mouse_LoadCursors`, rva `0x74F110`; slot 6 of the windowed mouse's table, VA `0x1608570`).**
- It zeroes sixteen handles at the mouse's `+0xD4`.
- For each number 0..15:
  - where the number is in the list and its path is not empty: `LoadCursorFromFileA(path)`;
  - where that fails: `LoadCursorA(NULL, IDC_ARROW)` and the log line `Error loading cursor: <path>`
    (`directinput.cpp:937`);
  - where the number is not in the list: `IDC_ARROW`.
- So **a missing file becomes the system arrow** and numbers 13..15 are the arrow.
- `.ani` files are animated by Windows. The only cursor APIs the image imports are `LoadCursorFromFileA`,
  `LoadCursorA`, `SetCursor`, `ShowCursor` and `GetCursorPos`.

**Showing one [exe] (`Mouse_SetCursor`, rva `0x74F0E0`, slot 4).**

    if (number != current (+0x78) || number == 0) { current = number; SetCursor(handles[number]); }

So a non-zero number already shown is not set again, and 0 is set every time it is asked for. `Mouse_GetCursor` (rva
`0x732F00`, slot 5) returns `+0x78`, which starts at 0.

**Which mouse [exe].**
- Platform factory slot 3 (`Platform_MakeMouse`, rva `0x708850`) makes:
  - a DirectInput mouse (table `0x16084D0`), where `g_UseDirectInputMouse` (VA `0x1A857E0`) is 1;
  - otherwise the windowed mouse (table `0x1608570`).
- That global is in uninitialised `.data` and its only absolute reference is the read, so **the windowed mouse is
  always made** (*likely*; see *Not established*).
- The DirectInput mouse and the null mouse have the shared `ret 4` stub in slots 4 and 6: no cursors at all. The
  application's constructor (`0xA90B1C`) installs the null mouse (table `0x15FDDC0`), and the application's init
  (`App Init`, `0xA90D70`) replaces it with the windowed one.

**Visibility and Windows' own pointer.**
- `CEU3Application::CreateMainWindow` (rva `0x691460`, slot 5) registers the window class with **no class cursor**
  (`hCursor` null), creates the window and calls `ShowCursor(FALSE)`. The graphics device check
  (`GraphicsSettings_DetectDevice`) also calls `ShowCursor(FALSE)` after making its test window.
- `LoadEverything`, straight after loading, sets **1 (busy)** and calls `ShowCursor(TRUE)` twice.
- So the pointer is hidden until the cursors exist, then shows busy for the rest of the long load. The count balancing
  out at visible is *inferred*; the order of the device check against the window was not read.
- The window procedure (`Application_WindowProc`, rva `0x691610`) answers **`WM_SETCURSOR` and `WM_ACTIVATEAPP`** with
  `Mouse_SetCursor(Mouse_GetCursor())` and returns 0 without `DefWindowProc`. Through the test above, that calls
  `SetCursor` again only when the number is 0.
- With no class cursor, Windows never puts its own arrow back over the client area.

**After a device reset [exe].**
- `CGraphics::IsDeviceReady`'s reset arm sets `CGraphics +0x6BCDC` (`device_was_reset`).
- `CInGameIdler::Update` and `CFrontEnd::Update` each test it once a frame, hand `Mouse_GetCursor()` back to
  `Mouse_SetCursor` and clear it.
- Because of the "already current" test, that only re-shows cursor 0. *What looks wrong and is the original's.*

**No Direct3D hardware cursor.** A sweep for `IDirect3DDevice9` `SetCursorProperties`/`SetCursorPosition`/`ShowCursor`
calls (+0x28/+0x2C/+0x30 through an object loaded from `[x+0x64]`) found none. It did find the device's `Reset` (+0x40)
at four sites, including the known `0xA75B9C` (positive control). The one +0x2C hit (`0x6EE38B`) is through a
`CFrontEnd` member, not the device.

## 2. When the cursor is set at all

- **Before the cursors are loaded:** the null mouse ignores everything, and the pointer is hidden.
- **Loading:** 1 (busy), from just after the cursors load to the end of `LoadEverything`.
- **Front end and other screens:** the number is not re-chosen each frame. It is what the last setter left (section
  4), normally 0, which `CFrontEnd::Enter` sets every time the front end becomes the screen.
- **In a game:** `CInGameIdler_UpdateCursor` runs **every frame**, unconditionally. `CInGameIdler::Update` calls it at
  `0x656660`, after `CInGameIdler_HandleInput`, with no exit or branch in front of it. So in a game the cursor is
  chosen fresh each frame. A busy cursor set by a save lasts only until the next frame. There is no reset to 0 between
  frames.

## 3. The map's choice: `CInGameIdler_UpdateCursor` (rva `0x253990`), branch by branch [exe]

- **Register and frame:** the idler arrives in ECX (kept in ESI); the frame runs from `0x653990` to five bare `ret`s,
  the last at `0x653FF7`.
- **Selection:** `sel` is the in-game selection, a CList at `+0x1304` with its count at `+0x130C`. `kind` is the first
  selected thing's slot 1:

  | kind | what |
  | --- | --- |
  | 0 | army |
  | 1 | fleet |
  | 2 | air |
  | 3 | province |
  | 4 | port |
  | 6 | building |
  | 7 | battle |
  | 8 | air base |

  (`FINDINGS-selection.md` A.3; no class answers 5.)
- **`player`** is the country this machine plays (slot 23, `GetPlayer`).
- **Before every call** to `UpdateCursor`, `Update` writes 0 to the map graphics owner's `+8` (the owner is
  `CEU3Application +0x124`, reached through slot 15).

The tests, in order; the first that answers wins:

1. **Dragging** (`CInGameIdler_IsDragging`: the button is held and the pointer has moved 2.0 map units or more): **3**
   `dragselect`.
2. **Nothing selected, or the left button pressed but not yet a drag** (`count <= 0` or `drag_armed +0x1300`):
   - where **no deployment is being placed** (slot 31 null): **0** `normal`;
   - otherwise, where `province_under_pointer` (`+0x1DD0`) is null, or the graphics owner's per-province entry
     (`+0x1DF0[id]`) is null: **no call is made, so the cursor keeps the last number**;
   - otherwise the deployment's slot 10, `CanDeployIn`, asked of that province (the entry's `+0xC`): **10**
     `deploy_valid` if yes, **11** `deploy_not_valid` if no.
   - So the deployment cursors appear only with nothing selected.
3. **A province selected** (kind 3): **0**. Where exactly one thing is selected and it is still marked selected
   (`CMapProvince +0xC`), the province's id is first written to the graphics owner's `+8` (what reads it was not
   followed). **A port selected** (kind 4, or 5): **0**.
4. **The pointer is over an interface element** (the gui's `hovered_object`, `CGui +0x98`, which
   `CGuiObject::OnPointerOver` sets): **4** `selected`.
5. **The selected units are under AI command:** there are unit rows (`+0xD28 > 0`), and the first row's unit, or any
   unit above it in the order of battle (`+0x1E0`, followed to the top), has an `ai_agent` (`+0x198`): **12**
   `objective`, whatever is under the pointer.
6. **What is under the pointer** (`hovered`, `+0x1DD4`):
   - nothing: **4** where kind is 0, 1 or 2 (a unit is selected), else **0**;
   - **one of the player's own units** (kind 0-2 and `+0x128` = player): **4**;
   - another country's unit: the **target** is the province it stands in (`+0x130`);
   - a province (kind 3): the **target** is that province (the selectable is at `+8` of `CMapProvince`);
   - anything else (a port, building or air-base picture, or a battle marker): **4**;
   - a null target: **4**.
7. **A fleet selected** (kind 1) and there are unit rows. `from` = the province of the first row's unit.
   - **Target at sea** (`is_land` clear): `SeaConnected(target, from, player)` → **6** `friendly_move`, else **5**
     `no_move`.
   - **Target on land:** **5** unless it has an owner (`+0x330`), a port (`+0x354`), a naval base built above level 0
     (`+0x300 -> +0x20`) and `SeaConnected`. Then **6** where the player controls it (`+0x338`); otherwise the fleet's
     `CUnit::CanMoveTo` (slot 35) gives **6** if yes, **5** if no.
8. **An army selected** (kind 0) that **stands at sea** (its own province's `is_land` clear, i.e. it is on ships):
   **8** `embark` where the target has an owner, a port, a naval base built above 0, and
   `CCountry::MayEnterProvince(player, no canal test, target)` agrees; else **5**.
9. **Everything else:** an army on land, an air unit, a fleet with no unit rows, or a building, battle or air base
   selected.
   1. The player controls the target: **6**.
   2. `CCountry::IsEnemyTag(player, target's controller)`, i.e. at war with it, or either side is `REB`: **7**
      `attack_move`.
   3. The player has military access with the controller (`CDiplomacyStatus +0x4C`): **6**.
   4. **An army over a sea zone:** **8** where a fleet in the zone (`+0x2B8`, slot 16 true) belongs to the player and
      `CNavy::CanCarry` that army (the first selected); else **5**.
   5. **All the rest**, against the target's owner:
      - an alliance (`+0x14`), military access, a truce (`CDiplomacyStatus::HasTruce`), or a dependency either way
        (`+0x18`); or military access with the controller: **6**;
      - otherwise **5** where the target has an owner;
      - **6** where it has none. So an air unit over a sea zone is 6.

**What looks wrong and is the original's** (keep it):
- **The pointer over a battle marker, a building, a port or an air base shows 4**, not a move cursor, whatever is
  selected.
- **An army at sea gets 8 only for a port it may enter**; a beach (no port) is 5.
- **With a battle, building or air base selected**, the map still shows 6 or 5 by diplomacy (step 9), as if a unit
  were selected.
- **The AI-command test (12) uses only the first row's unit.**
- **With a deployment being placed and nothing under the pointer**, the last number stays.
- **With units selected, the pointer over the interface is 4**; with nothing selected it is 0.

## 4. Every other setter

**How they were found.**
- A chunk-resumed sweep of `.text` (trap 9): every `mov R,[B+0xE4]` followed within 13 instructions by a call through
  R's slot 4, 5 or 6 (77 candidates, each classified from its function's entry).
- The same for `[B+0x64]`, the idler's `input` (7 candidates).
- Every `+0x1790` read followed by `+0xE4` (22).
- **Positive control:** the sweeps found all of `UpdateCursor`'s setter sites and `LoadEverything`'s.
- Numbers pushed as registers were resolved by looking back through the function; each is 0 or `Mouse_GetCursor`'s own
  answer.
- The mouse is also reached through `CFrontEnd +0x210`, `CBackEndIdler +0xB8`, a screen's slot 64 (+0x100, which
  returns the application), `+0xDC` in the lobby code, and `[0x174DAA8]` (the application, in the window procedure).
- `image.functionStart` gave non-entries for four setter sites (`0x6EF761`, `0x70A5C6`, `0x6714C8`, `0x716873`); their
  functions were taken from the record's entries and `retsBefore`.

| where | call | number | when |
| --- | --- | --- | --- |
| `CEU3Application::LoadEverything` | `0x63089F` | 1 | just after loading the cursors; stays for the rest of the load |
| `CFrontEnd::Enter` | `0x6EFAFD` | 0 | each time the front end becomes the screen |
| `CFrontEnd::Update` | `0x6EE0AD` | current | after a device reset |
| `CFrontEnd::Update` | `0x6EE0D7` / `0x6EE12F` | 1 / 0 | around a refresh of the menu's map (`+0x84` flags, `MapGraphics_RefreshByFlags`) |
| `CFrontEnd::LaunchGame` | `0x6F07F6`, `0x6F11DD` | 1 | launching a game |
| `CFrontEnd::OnExitButton` | `0x6F1B4B` | 1 | quitting to the desktop, before `PostQuitMessage` |
| `ApplyCustomGameSettings` | `0x41D620` / `0x41E329` | 1 / 0 | while the settings are applied |
| `CGameSetup::Prepare` | `0x707BCA` | 0 | the lobby view opening |
| `CGameSetup::Update` | `0x70B0B7`, `0x70B5B2`, `0x70BE28` | 0, 1, 0 | lobby states |
| `CGameSetup::OnPlayerCountryChanged` | `0x714794` / `0x7147C7` | 1 / 0 | |
| `CGameSetup::BeginSaveTransfer` | `0x716A7E` | 1 | |
| `CTutorialScreen::OnTutorialButtonPressed` | `0x71D8A0` / `0x71D958` | 1 / 0 | |
| `CMultiplayerMenuView::OnSessionInfo` | `0x6FEEBB`, `0x6FF1DA`, `0x6FF73A` | 0 | |
| `CMultiplayerMenuView_Connect` | `0x7007E4` | 0 | |
| login screen (`0x7CC280`, `LoginNameEditbox`) | `0x7CC2C8`; `0x7CC926`, `0x7CCA56`, `0x7CCBBB` | 1; 0 | the last two are 0 by look-back only |
| `0x7CCC50` (beside it) | `0x7CD6C9` | 0 | |
| host (`0x7CD6F0`, `HostEditBox`) / join (`0x7CDBF0`) | `0x7CD72E` / `0x7CDC30` | 1 | |
| in-game lobby (`0x695F70`, `LOOKING_FOR_HOST`) | `0x696A5F` / `0x6971F0` | 1 / 0 | |
| Nudge screen (`0x69D370`) | `0x69DE3A` | 0 | |
| `CBackEndIdler::OnExitButton` | `0x60BB26` / `0x60BB42` | 1 / 0 | around `ResetGameStateToStartDate` |
| `ProcessSessionEndRequests` | `0x654728` / `0x654743` | 1 / 0 | the same |
| `CInGameIdler::AutosaveWrite` | `0x650019` / `0x65063C`, `0x65066A` | 1 / 0 | around the write; `0x65063C` is in its error handler (*likely*) |
| `SaveGameFromDialog` | `0x6713AA` / `0x67157D`, `0x6715BC` | 1 / 0 | the same |
| `CInGameIdler::Update` | `0x655E53` | current | after a device reset |
| `Application_WindowProc` | `0xA9168A` | current | `WM_SETCURSOR`, `WM_ACTIVATEAPP` |

One reader besides the re-applying ones: `0x69C101` (in `0x69BE90`, which pumps the session) takes another path where
the number is 1 (`0x60BD40`; not followed).

**Never set (confirmed by the sweeps above):**
- **2 `cant_move` and 9 `exploration`.** The immediates found were 0, 1, 3-8, 10, 11 and 12.
- Further checks: `SetCursor` and `LoadCursorFromFileA` each have one reference in the image (`findRefs --address` on
  their IAT slots), and both are inside the mouse. Positive control: the same search lists `ShowCursor`'s three known
  calls.

## 5. For a reimplementation, in short

- Load the thirteen files by number [exe list, files from the install], falling back to the system arrow.
- Before a game starts: show 1 during loading, launching and saving, and 0 otherwise.
- In a game, each frame, run section 3 exactly. Set nothing only in its one no-set case.
- Treat "set" as "show this cursor". The original's skip-when-unchanged test matters only to Windows.

## Not established

- **Whether `g_UseDirectInputMouse` is ever written through a computed pointer.**
  - Method: the relocation table was searched for absolute references to `0x1A857C0`..`0x1A85800`. There is one, the
    read.
  - Positive control: the same scan finds its neighbours `0x1A857CC`, `0x1A857D8` and `0x1A857E4` dozens of times.
  - What it cannot see: a base below the global plus a displacement. A live read of the global, or the mouse's table at
    `CEU3Application +0xE4`, would settle it.
- **The current directory.** That it is the install root, so `gfx/cursors/` means the install's, is inferred from how
  the game is launched, not read.
- **Whether `CGui +0x98` is set over every interface element.** `OnPointerOver` sets it only where the element's
  `+0x3C` is above -2 and its slot 23 agrees, and slot 23 was not read. So a picture that does not take the pointer may
  leave the map cursor showing.
- **What the graphics owner's `+8` does** with the id of the one selected province (probably the map's highlight). Its
  readers were not followed.
- **Whether `hovered` and `province_under_pointer` are still computed while a full-screen view is open**, which decides
  the cursor over such a view.
- **The order** of `GraphicsSettings_DetectDevice`'s `ShowCursor(FALSE)` against the window's.
- **What `0x60BD40` does** when the cursor is busy (`0x69C101`).
- **The conditions in the other setters** (section 4): their number and function were read, but not each surrounding
  test. The two register arguments in the login screen (`0x7CCA56`, `0x7CCBBB`) were read as 0 by a linear look-back
  only.
- **What the cursor pictures look like.** They are the install's files, not the executable.
