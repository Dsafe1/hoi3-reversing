# Subfolders of `interface/`, `script/` and `localisation/`, and what a `.gui` or `.gfx` file may hold that the original does not know

*Read on 2026-11-22, statically, from the install's `hoi3_tfh.exe`, for a mod that has to serve two engines from one file
tree: files for the other engine are to live in subfolders named `openhoi`, and may declare windows the original has no code
for. Nothing was run. Addresses are **rvas** where a function is named and **VAs** where a line says VA (trap 1). Fragment:
`guifolders.json`. None of the sites read is near a `Patch_*` entry (trap 19).*

**Synopsis.** The original lists `interface` (for `.gfx` and `.gui`) and `localisation` (for `.csv`) with
`ListFilesWithExtension`, which reads one folder and drops directories, and it never lists `script` at all - so nothing in an
`openhoi` subfolder of any of the three is opened unless something names it. Inside a file it does read, the answer turns on
which fallback a loader has: **`ReportUnknownKey` steps over the unknown key's block** (a correction - the record had every
unknown block leaking into its parent), so an unknown kind directly inside `guiTypes` is passed over whole, while
`CGuiType::LoadKey`, the fallback of every gui element, logs and consumes nothing, so an unknown block *inside* a window is
read as the window's own keys. An unknown kind inside `spriteTypes` or `objectTypes` runs into a null write. A window nothing
asks for is an unused entry; an extra child of a window the game does make is built, shown and drawn with its parent.

## 0. Method

- `scripts/disasm.py` and `scripts/cfg.py` from function entries; `scripts/findRefs.py --callers`.
- Scratch scripts (session scratchpad, `guifolders/`):
  - `callsites.py` - every `E8`/`E9` rel32 branch to a target by byte scan of `.text` (no decode, so trap 9 does not apply),
    with the string literals pushed in the 0x90 bytes before each site.
  - `dirslots.py` - every load of `g_CDirectorySettings` (VA `0x1A85558`) and the slot displacements used in the 14
    instructions after it.
  - `typearms.py` - for each gui type table's slot 4, the rel32 branches its body makes to `CGuiType::LoadKey`,
    `CWindowType::LoadKey`, `ReportUnknownKey`, `ParseSkipValue` and the log record builder.
  - `oracle.py` - the kinds the shipped `.gui` and `.gfx` files use, per block, over the base game's, Their Finest Hour's
    and BlackICE's `interface` folders.
- **Controls for the negatives.** `callsites.py` finds `ListFilesWithExtension`'s 39 sites, the count
  `FINDINGS-unknownkeys.md` section 5 has, and `ReportUnknownKey`'s 55, the count its record has. `dirslots.py` finds
  `LoadEverything`'s reads of the interface slot (`+0xF0`, `+0x294`) and `WinMain`'s of the localisation slot. The PhysFS
  functions are named from the executable's own export table.
- **Checked by the collecting session** off the bytes before the merge: `ListFilesWithExtension`'s single call to
  `PHYSFS_enumerateFiles` (VA `0xA6BE02`) and its `PHYSFS_isDirectory` (VA `0xA6BF74`), with no call to itself;
  `ReportUnknownKey`'s last call, to `0xA7A700` (VA `0xA7A944`); `SkipBlock`'s tests of `+0x228` against 3 and its call
  to itself; and `ObjectType_CreateByToken`'s `xor eax, eax` at VA `0xA70A44` before the store at `0xA70A4A`.

## 1. `interface/`: one folder, no subfolders, for `.gfx` and `.gui` alike (confirmed)

`CEU3Application::LoadEverything` (`0x22FAC0`) copies two strings out of `g_CDirectorySettings` at its start: `+0xF0`, which
the constructor sets to `interface` (VA `0x44BB56`), and `+0x294`, the slot's override, which nothing in this build fills
(`FINDINGS-modlayer.md`, section 7). Both stages use them:

| stage | calls (VA) | extension |
| --- | --- | --- |
| `.gfx` | `0x631321` (override, where the slot's mode is not 0), `0x631370` (base, where it is not 1) | `.gfx` (VA `0x15CC7FC`) |
| `.gui` | `0x631CFC`, `0x631D45` | `.gui` (VA `0x15CC894`) |

Each is `ListFilesWithExtension(directory, list, extension)` (`0x66BCB0`). Its body, VA `0xA6BCB0`-`0xA6C1AF`, makes **one**
call to `PHYSFS_enumerateFiles(directory)` (VA `0xA6BE02`) and then, for each name returned:

1. keeps it only where its tail equals the extension, byte for byte (VA `0xA6BE28`-`0xA6BE90`);
2. drops it, with `Invalid filename found: `, where any byte is 0x80 or more (VA `0xA6BEA3`-`0xA6BEB5`);
3. builds `directory + "/" + name` and drops it where `PHYSFS_isDirectory` says yes (VA `0xA6BF74`-`0xA6BF7E`);
4. pushes the **bare name**.

It does not call itself and calls nothing that lists. So `PHYSFS_enumerateFiles("interface")` answers `openhoi` as a name,
step 1 drops it for not ending in `.gui`, and step 3 would drop a folder that did. The caller then opens `interface/<name>`
for each name listed (VA `0x63147B`-`0x6314D4`, `0x631683`-`0x631755` for `.gfx`; `0x632012`-`0x6320F7` for `.gui`) - a
Tokenizer, a `CParseContext` named `UNNAMED_SESSION`, and slot 3 (`CPersistent::Load`) of the graphics' or the gui's
`CPersistent` subobject.

**Nothing else lists the folder.** `PHYSFS_enumerateFiles` has three rel32 callers: `ListFilesWithExtension`,
`ListSubdirectories` (`0x66BA00`) and `PHYSFS_setSaneConfig`, which has no caller. `ListSubdirectories` has four callers -
three in `HistoryDatabase_LoadFiles` and one in `CVersion::ChecksumFolder` - and the checksum does not cover `interface`
(`FINDINGS-checksum.md`, section 3). The `.gfx` literal has two references and the `.gui` literal three: the two listings
each, and `ReloadInterfaceFile`.

**So `interface/openhoi/gameoptions.gui` is not opened, and neither is `interface/openhoi/x.gfx`.** The layer is PhysFS's
search path - the mod's user folder, the mod, `tfh`, the install - each name once, sorted by byte, read from its frontmost
copy (`FINDINGS-modlayer.md`, `FINDINGS-localisation.md` section 3).

**The one way in is by name.** `ReloadInterfaceFile` (`0x67E400`, the `reload` console command and the debug right-click
menu) parses a name holding `.gui` as given, or with `interface/` in front where the file system does not find it as given -
so `reload openhoi/gameoptions.gui` typed into the console would read the file into the gui. Other `.gui` files opened by
name: `interface/tutorial.gui` (the `tutorial` console command), and the reload registrations for `interface/menubar.gui`,
`interface/temp_frontend.gui` and `interface/options.gui`. `interface/colors.txt`, `messagetypes.txt`, `credits.txt` and
`sound.sfx` are opened by name as well.

## 2. `script/`: never listed (confirmed for the listing functions)

- **No call lists it.** None of `ListFilesWithExtension`'s 39 sites pushes `.lua`: the `.lua` literal (VA `0x15B7B54`) has
  13 references - `Lua_PhysfsLoader` (three), the `reload` console command (two), `ReloadInterfaceFile`,
  `CEU3Application::CreateChecksum` (six: `common`, `units`, `units/country`, through `CVersion::ChecksumFolder`), and a
  string helper beside `ReportLuaError`. The script slot of `g_CDirectorySettings` (`+0x1D0`, set to `script` at VA
  `0x44BB9E`) has no reader `dirslots.py` can see; its override (`+0x374`) is read by the getter `CAI.GetModDirectory`
  answers with (VA `0x8E9100`). The checksum does not cover `script`.
- **What opens a Lua file**: `RunLuaFile` with `script/autoexec.lua` for each new state (`FINDINGS-luahost.md`, section 1),
  and `require`. The engine's searcher, `Lua_PhysfsLoader` (`0x4F0FE0`), builds `script/` + name + `.lua`, then
  `script/country/` + name + `.lua`, then `common/` + name + `.lua`, and asks `PHYSFS_exists` of each (VA
  `0x8F1010`-`0x8F1113`). **The name is used as written**: no `.` is turned into a `/`.
- So `script/openhoi/x.lua` is opened only by `require('openhoi/x')` (or `dofile`, `loadfile`, `io.open` from a script that
  names it). `require('openhoi.x')` asks for `script/openhoi.x.lua` and, not finding it, falls to Lua's own path searcher
  over `package.path` - which does turn dots into separators, against the process's current directory, not the search path.
- **The oracle agrees**: BlackICE's `script` folder already has five subfolders (`combat_reports`, `country`, `utility`,
  `utility_data`, `utility_imgui`) under the original.

Not excluded: a call to `PHYSFS_enumerateFiles` through a pointer. It is a function of the image's own, called directly at
all three sites, and the export table is the only other handle on it.

## 3. `localisation/`: one folder, no subfolders (confirmed)

`WinMain` (`0x656470`) reads the localisation slot (`+0x10C`, set to `localisation` at VA `0x44BB68`; override `+0x2B0`) and
calls `ListFilesWithExtension(folder, list, ".csv")` at VA `0xA59118` and `0xA59162`; the `.csv` literal (VA `0x15FC254`)
has those two references and no other. Section 1's body applies: bare names of one folder, directories dropped. The files
are then read whole into one buffer in the order listed (`FINDINGS-localisation.md`, section 1).

**So `localisation/openhoi/x.csv` is not read.** A table put in `localisation/` itself *is* read, into the same buffer as the
rest; its keys are extra keys nobody asks for, and a key it shares with another table is settled by file name order - the
first text stands (`FINDINGS-localisation.md`, section 2).

## 4. Inside a `.gui` file

### 4.0 The two fallbacks, which decide everything below

The readers are the generic ones `FINDINGS-unknownkeys.md` describes: `CPersistent::Load` (`0x67C050`) loops peek / stop on
`}` or end of file / `ParseReadKeyValue` (`0x67ACB0`) / the object's `LoadKey`. `ParseReadKeyValue` copies the key token to
context `+0x20`, the `=` to `+0x124` and the one token after it to `+0x228`; for `foo = { ... }` that value token is the `{`.

**`ReportUnknownKey` (`0x67A7B0`) does step over a block.** Read whole, VA `0xA7A7B0`-`0xA7A958`: it queues `Unexpected` +
key on the context's message list (`+4`, count `+0xC` raised), sets the byte `+0x14`, and its last act is
`call 0xA7A700` - `CParseContext::SkipBlock`, new in the record:

```
0x00A7A717  cmp  dword ptr [ebx + 0x228], 3     ; the value just read is `{` ?
0x00A7A71E  jne  0xa7a79b                       ;   no: return
0x00A7A722  ... peek ...
0x00A7A762  cmp  eax, 4  / je 0xa7a784          ; `}`  -> consume it, return
0x00A7A767  cmp  eax, 0x13 / je 0xa7a784        ; end of file -> the same
0x00A7A76C  push ebx / call 0xa7acb0            ; ParseReadKeyValue
0x00A7A772  cmp  dword ptr [ebx + 0x228], 3     ; that pair's value a `{` ?
0x00A7A77D  call 0xa7a700                       ;   yes: itself
0x00A7A782  jmp  0xa7a722
```

Token 3 is `{` and 4 is `}` (`saveTokens.json`; `ParseSkipValue` tests the same `+0x228` against 3). It has two rel32
callers, itself and `ReportUnknownKey`. **This corrects `FINDINGS-unknownkeys.md`**: that file found `ParseSkipValue`'s one
caller and concluded that an unknown block is skipped nowhere else; for the loaders that reach `ReportUnknownKey` - 34 by its
own survey, the `.mod` descriptor's among them - the block *is* skipped, balanced. `confirmed` off the bytes; not provoked.

The queued message is not unread either. `CPersistent::Load` ends `cmp [parse+0xC], 0 / jne` (VA `0xA7C0F6`) and where the
count is not nought takes its tail: `Error: "<messages>" in file: "<file>" near line: <n>` on **channel `0x1000`**
(`persistent.cpp`:39), the list freed, and no `AfterLoad` (slot 5) for the object whose Load it was. No log in hand has a
line of channel `0x1000` - not this one, not `Invalid filename found`, not the one below - so whether it reaches a file is
**not established**.

**`CGuiType::LoadKey` (`0x6C8710`) does not.** Every gui type's slot 4 forwards its default there (`typearms.py`: windowType,
eu3dialogtype through `CWindowType::LoadKey`, iconType, guiButtonType/checkboxType, instantTextBoxType, textBoxType,
editBoxType, listboxType, scrollbarType, positionType, OverlappingElementsBoxType, 3dButtonType). Its own cases are `name`
(0x1A), `dontRender` (0xA2, returns without reading), `pdx_tooltip` (0x194), `pdx_tooltip_delayed` (0x195) and `scope`
(0x1AA). Its default arm, VA `0xAC8838`-`0xAC8A31`, builds a log record - `guitype.cpp` line 60, channel `0x1000`:

    Unknown gui statement '<key> = <value>' in <file> #<line>

and returns. Every call in the arm is a string or log helper; there is no call to `ReportUnknownKey`, `SkipBlock` or
`ParseSkipValue` anywhere in the function. `confirmed`.

### 4a. An unknown kind directly inside `guiTypes = { }`: stepped over whole (confirmed)

`CGui::LoadKey` (`0x67D700`) hands the block to `CGui_LoadGuiTypes` (`0x67DF60`), whose loop calls the gui's factory for each
key: `CEU3Gui::CreateTypeByToken` (`0x243670`) makes `eu3dialogtype` (token 0x1C1) itself and passes the rest to
`CGui::CreateTypeByToken` (`0x67D770`), a byte table and jump table over tokens 0x7C..0x176:

    guiButtonType  textBoxType  scrollbarType  windowType  radioButtonGroupType  scrollbargroupType  listBoxType
    editBoxType  3dButtonType  positionType  layout  iconType  dropDownMenuType  instantTextBoxType
    OverlappingElementsBoxType

(Not `checkboxType`: only a window takes one.) Any other token: `mov edi, [ebp+8] / call ReportUnknownKey / xor eax, eax /
ret 8` (VA `0xA7DA5A`). By 4.0 the block of `fooType = { name = "x" position = { x = 1 y = 2 } }` has been read to its
closing brace when the factory returns; the loop's `test esi, esi / je` (VA `0xA7DFE1`) then goes to the next sibling.
**Nothing is created, nothing before or after it is disturbed.**

What is left behind is one queued message. `CGui_LoadGuiTypes` is not a `Load`, so the message is reported by whichever
`Load` ends next on that context - the next sibling's, else the file's - on channel `0x1000`, and that object gets no
`AfterLoad`. Slot 5 of all twelve gui type tables and of the gui's own is the shared empty stub `0xABF890`, so nothing is
lost.

Two cautions. The skipper reads `key = value` pairs, so the unknown block should hold nothing but pairs and nested blocks (a
bare list was not followed). And the key must not be a word the factory does know.

The shipped files use ten kinds directly inside `guiTypes` and all ten are in the list (`oracle.py`), so no shipped file
exercises this path.

### 4b, 4d. An unknown block inside a known element: read as the element's own keys (confirmed)

`fooType = { name = "x" }` as a child of a `windowType`, or `foo = { a = 1 }` inside any element: `CWindowType::LoadKey`
(`0x6C55E0`) has 28 cases and sends the rest to `CGuiType::LoadKey` (VA `0xAC6A42`), whose default logs and consumes nothing
(4.0). The enclosing `Load` therefore goes on *inside* the unknown block:

- each inner key is taken as a key of the **enclosing element**: an inner `name = "x"` goes to `CGuiType::LoadKey`'s `name`
  case and **renames the window** (`ParseString` into `+8`); an inner `position`, `size`, `background` or `orientation`
  overwrites the window's; an inner key the element does not know logs again;
- the unknown block's `}` is met in key position and **ends the element's `Load` early**;
- what followed in the element is then read one level up. Under `guiTypes` each remaining child that is one of 4a's kinds
  becomes a **top-level type** of its own name (overwriting any top-level type of that name), until the element's real `}`
  ends the `guiTypes` block; the rest of the file is then read by `CGui::LoadKey`, which ignores every key but `guiTypes`
  without skipping, until the next `}` in key position ends the file's `Load`.

So one unknown block inside a window loses the rest of that window, usually the rest of the file, and can rename the window.
This is `FINDINGS-unknownkeys.md`'s mechanism exactly; it applies to gui elements because their fallback is the logging arm
and not `ReportUnknownKey`.

### 4c. An unknown scalar key inside a known element: passed over (confirmed)

`foo = 3` inside a window, a button, an icon: the pair is already consumed when `LoadKey` runs; the default arm logs
`Unknown gui statement 'foo = 3' in ...` on channel `0x1000` and returns. Nothing else is disturbed. (The same care as
everywhere: the key must not be a word that kind does know - `FINDINGS-guikeys.md` and `FINDINGS-guicontainers.md` section 3
have the lists.)

### 4e. A well-formed top-level `windowType` nothing asks for: an unused entry (confirmed for the load; likely for "nothing else")

- **At load** the type is built (0x2A4 bytes, plus one type object per child and their strings), reads its block, and is
  inserted under its name. Nothing is instantiated: a `CFixedWindow` is made only by `CGui::CreateWindow` (CEU3Gui slot 11,
  by name), by a parent window's constructor for its declared sub-windows, or by `CEU3Gui_CreateMinimap` (by name).
- **After the last file** `CGui::ResolveTypeParents` (`0x67D740`, VA `0x632264`) calls slot 7 of every top-level type, and a
  window's slot 7 does the same for its children. That is the one whole-tree pass: `TernarySearchTree_ForEach` has ten call
  sites - three its own recursion, `ResolveTypeParents`, and six slot-7 bodies (the window's, the scrollbar's, the list
  box's and three more gui type tables', VA `0x1606B30`, `0x1606B68`, `0x1606BA0`). For an unused window it only resolves
  its buttons' `parent` keys - and **a `parent` naming an element its container does not hold reads through a null**
  (`FINDINGS-guikeys.md`, section 1, inferred), used or not.
- **Names.** The tree is case-insensitive and holds every top-level kind together, so a new window's name must differ, case
  aside, from every top-level `positionType`, `iconType`, `windowType` and the rest in every loaded file.
- **Duplicates, corrected.** `FINDINGS-guilive.md` section 3 has "the later one wins". `CGui_LoadGuiTypes` brackets its loop
  with the registry's slot 3 (`NameTree_BeginBatch`, `0x6C47B0`: mode byte = 1) and slot 4 (`NameTree_FinishBatch`,
  `0x347A00`). While the mode is 1 each insert goes to `StringKeyNodeInsert` (`0x4D8E0`), which keeps a pending list **sorted
  by key** (bytes, with case; equal keys in file order). `NameTree_FinishBatch` clears the mode and inserts the list into the
  tree middle first - `step = (n+1)/2`, `start = n/2`, each pass inserting `start, start+step, ...`, then halving both, then
  a last walk in order - through `TernarySearchTreeInsert`, which overwrites an existing key. So **between files, and between
  `guiTypes` blocks, the later one stands; inside one block either of two same-named entries may stand**, by where the pair
  falls in the sorted batch (five entries, the pair at 1 and 2: insertion order 2, 1, 3, 0, 4 - the file's earlier entry
  stands). The loser is leaked, not freed. That the mode byte reads 0 in a running game, which the record took to mean the
  list path is unused, is because slot 4 clears it.
- **Limits.** None found: tree nodes and pending entries are `operator new` one at a time, the count is an int, and
  `ListFilesWithExtension`'s 1024 is a reserve on a vector that grows.
- **Cost.** Memory, and its share of the one pass above. Nothing is drawn, no sprite or font is looked up: the type holds
  strings until a window is made from it (the loaders read for `FINDINGS-guikeys.md` store names; not every kind's loader
  was read for this - *likely*).

### 4f. An extra child of a window the game does make: built, shown and drawn with its parent (confirmed)

`interface/settings.gui`: `menu_settings_ingame` holds `menu_settings_GAME` and three more tabs as child `windowType`s.

- **Built.** `CFixedWindow::CFixedWindow` builds every child its type declares, kind by kind, with no reference to who will
  ask: for buttons, VA `0xAC0822`-`0xAC08F5` walks the type's declared-name list and for each name makes the widget from the
  child type (`0xAC7090`), registers it (`0xAC1970`) and pushes it on the window's vector; the same for the other kinds, and
  for child windows `0xAC0C33`-`0xAC0C90` calls `CWindowType::CreateWindow` and adds the result to the sub-window map
  (`FINDINGS-guicontainers.md`, sections 2 and 3).
- **Drawn.** The constructor's resolve loop then attaches every declared child, in declared order, under the window's render
  node (`FINDINGS-guistatic.md`, section 6.1). An extra child draws in its declared place in that order.
- **Shown.** `CFixedWindow::Show` (`0x6C2690`) calls slot 13 on every child - the vectors, the registries, and each
  sub-window (VA `0xAC27C2`-`0xAC27E9`), which is that window's own `Show`, so it recurses. `Hide` mirrors it.
- **The positive control is in the shipped file**: `settings_label`, `settings_bg`, the four `*settings_label`s and
  `autosave_label` are never named by the executable and are on screen (`FINDINGS-settingswindow.md`, A.1).

So in the original an extra text box or button inside `menu_settings_GAME` appears whenever the Game tab does - a text box
with its file text, a button drawn and pressable with nothing attached to it.

**An extra nested `windowType` inside `menu_settings_GAME` is visible by default, with the tab.** `CSettingsScreen::Show`
shows the outer window (everything, recursively), hides the outer window's own sub-windows through window slot 28 (VA
`0xAC2DE0`: `Hide` on each entry of the map - the four tabs), and shows the current tab; a tab button hides the current tab
and shows its own (`FINDINGS-settingswindow.md`, A.2, A.4). Showing the Game tab shows everything in it, the extra window and
its children included; nothing would hide the extra window separately, because nothing knows its name. It goes away only
with the tab.

## 5. `.gfx` files

`CEU3Graphics::LoadKey` (`0x670EB0`) reads five top-level keys. `spriteTypes`, `lightTypes` and `objectTypes` go to
`Graphics_LoadTypeBlock` (`0x678170`, new in the record), 4a's loop with the graphics' factory and `StringHashInsert` at the
end; `fonts` and `bitmapfonts` to a sibling at `0x678210` (not read). **Any other top-level key goes to `ReportUnknownKey`**
(VA `0xA71135`) - queued and, with a block, stepped over; the record's "dropped in silence" is corrected.

**A `spriteType` nothing references** (confirmed for the load; the texture half from the record):

- it is built (0x1A0 bytes) and inserted in the sprite table (graphics `+0xA0`);
- after the last `.gfx` file `CGraphics_LoadTypeResources` (`0x6711B0`, new; VA `0x6319C7`) walks **every** object type and
  then **every** sprite type and calls slot 6, `LoadResources`, on each whose `+0x54` byte and `+0x50` (`loadType`) are
  nought - so the type's effect is registered (`gfx/FX/buttonstate.fx` where the file names none) whether or not anything
  uses it;
- its texture is loaded only on first use (`CSpriteType::AcquireTexture`), or at once and for good where the file says
  `norefcount = yes` - the record's account, not re-read;
- a second sprite of a name already there is pushed on the bucket's head beside the first; that the lookup then answers the
  newer one is *likely* (`StringHashFind` not re-read).

**An unknown kind inside `spriteTypes = { }`, `objectTypes = { }` or `lightTypes = { }`: a null write (confirmed for the
bytes, not provoked).** The graphics' factory (`0x4408E0`) makes `maskedShieldType`, `bitmapfont`, `EMFXActorType`,
`provinceType`, `flagType`, `provinceWaterType`, `projectionType`, `CounterType`, `weatherBillboardType` and `Masked3dFlag`
itself and passes the rest to `ObjectType_CreateByToken` (`0x670550`), whose unknown-token arm is:

```
0x00A70A3C  mov  edi, dword ptr [ebp + 8]
0x00A70A3F  call 0xa7a7b0                 ; ReportUnknownKey - the block is stepped over
0x00A70A44  xor  eax, eax                 ; result = null
0x00A70A46  mov  ecx, dword ptr [ebp - 0xc]
0x00A70A49  pop  edi
0x00A70A4A  mov  dword ptr [eax + 4], ebx ; result->token = token   <- eax is 0
```

`cfg.py` gives `0xA70A3C`'s only inward edges as the two range tests (and the tables' default entries), `0xA70A44` as its
fall-through, and `0xA70A46` as the tail every successful case jumps to. The store writes to address 4: an access violation
while the `.gfx` files load. Whether anything catches it was not looked for. Every kind the shipped `.gfx` files use inside
the three blocks is one a factory makes (`oracle.py`, three installs' worth), which is what this predicts and does not prove.

So the two files differ: an unknown kind is harmless at the top of `guiTypes` and fatal inside a `.gfx` type block.

## 6. What a mod may rely on

| | in the original | why |
| --- | --- | --- |
| `interface/openhoi/*.gui`, `*.gfx` | **safe: never opened** | the one listing of `interface` reads one folder and drops directories; the only other way in is a file named to the `reload` console command |
| `script/openhoi/*.lua` | **safe: never opened** unless a script requires it by path | nothing lists `script`; `require('openhoi/x')` would find it, `require('openhoi.x')` would not |
| `localisation/openhoi/*.csv` | **safe: never read** | the one listing of `localisation` reads one folder |
| a `.csv` in `localisation/` itself | read; harmless while its keys are its own | one buffer, first text of a key stands, by file name order |
| a new top-level `windowType` in a file the original reads | **safe**: an unused type | built and indexed, never instantiated; its name must be new, case aside, among all top-level types; no `parent` that does not resolve |
| an unknown *kind* directly inside `guiTypes` | **safe by the bytes, not provoked**: stepped over whole | `ReportUnknownKey`'s block skip; one line on channel `0x1000` |
| an unknown `key = scalar` inside a gui element | safe; one line on channel `0x1000` | the pair is consumed before the fallback runs |
| an unknown `key = { }` or unknown child kind inside a gui element | **not safe** | the block is read as the element's own keys and ends it early |
| an extra known child inside a window the game makes | parses, **and shows in the original** | the constructor builds every declared child and `Show` shows them all |
| an unknown kind inside `spriteTypes` / `objectTypes` / `lightTypes` | **not safe: null write at load** | `ObjectType_CreateByToken`'s unknown-token arm |
| an unknown top-level key in a `.gfx` file | safe by the bytes | `ReportUnknownKey` |
| a `spriteType` nothing references | safe | an entry and an effect registration; no texture until used |

None of `interface`, `localisation` or `script` is in the file checksum (`FINDINGS-checksum.md`, section 3), so none of this
changes it. A new file in `common/` does (`FINDINGS-unknownkeys.md`, section 3).

## 7. Not established

- Where channel `0x1000` goes. Three messages read here use it and no log in hand shows any of them.
- Whether anything catches section 5's fault.
- `ParseReadKeyValue` for a key with no `=` after it, and so `SkipBlock` over a block holding a bare list.
- `0x678210`, the `fonts` / `bitmapfonts` reader; `0x4408E0` beyond its token tests; `StringHashFind`'s answer for two
  entries of one name.
- Which mode a window's own child tree (`CWindowType +0x150`) is in while the window's block is read, and so how two
  same-named children of one window are settled.
- That no loader of a gui kind does more than store strings (4e's "no sprite or font is looked up") - read for the kinds
  `FINDINGS-guikeys.md` covers, not for all.
- Nothing here was tried in a running game.

## 8. Recorded

Fragment `guifolders.json`: seven new functions - `CParseContext::SkipBlock`, `Graphics_LoadTypeBlock`,
`CGraphics_LoadTypeResources`, `CGui::CreateTypeByToken`, `CEU3Gui::CreateTypeByToken`, `NameTree_BeginBatch`,
`NameTree_FinishBatch` - nine revised (`ReportUnknownKey`, `ParseSkipValue`, `CPersistent::Load`, `CGui_LoadGuiTypes`,
`CGuiType::LoadKey`, `CEU3Graphics::LoadKey`, `ObjectType_CreateByToken`, `StringKeyNodeInsert`,
`TernarySearchTreeInsert`), and two field comments (`CParseContext +0xC`, `CGui +0x3C`).
