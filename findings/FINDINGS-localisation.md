# How the localisation tables are read, and which of a key's texts stands

Read out of the executable on 2026-11-19, for an OpenHOI3 bug: BlackICE's events that give a technology progress
showed "Gain Tech." where the original names the technology and the amount. BlackICE's `zDD-tech.csv` gives
`TECH_INVEST` twice - `$TECH$ $DIRECTION$ $VALUE$`, then `Gain Tech.\n` - and the rebuild kept the last. Addresses are
**rvas** against an image base of `0x400000` (trap 1) where a name is given, and virtual addresses where they say VA.

## 1. Every table is read as one text

In `WinMain` (`0x656470`), VA `0xA590FF`-`0xA59646`:

1. `ListFilesWithExtension(<folder>, list, ".csv")` (`0x66BCB0`) twice - a directory slot's base folder and its override
   (VA `0xA59118`, `0xA59162`); the second list keeps only names the first lacks (`std::find`, `0x394A40`). Nothing in
   this build sets the override, so the second is empty (the record's `ListFilesWithExtension`).
2. A vector of full paths: the second list's names with their folder, then the first's (VA `0xA59230`-`0xA593FA`).
3. For each path, in order: the file is opened (`VirtualFile_Open`, `0x66C1B0`), read whole through its slot 2, and
   **appended to one buffer** (`0x6BA620`), with a `\n` appended after it where its last byte is not one
   (VA `0xA595AE`-`0xA59608`).
4. `0xA86A20 (VA)` - `LoadTextTablesFromBuffer` - with the buffer (VA `0xA59783`): it logs, makes a 0x54-byte table with
   `TextTable_Construct` (`0x6862B0`, VA `0xA86C3A`) and puts it in the global at VA `0x1B16684`, destroying the one
   before with `TextTable_Destroy` (`0x6868C0`).

So **the order of the files is the order they are listed in**, and a key given in two files is settled by the same
rule as one given twice in a file.

## 2. The first text stands

`TextTable_Construct`'s loop over the buffer's lines (`internationalizedtext.cpp`; VA `0xA864CA`-`0xA867E1`):

    a line whose key begins with '#'  -> the comment path (VA 0xA864EF)
    entry = find or make the key's entry                                      ; 0x686DA0, VA 0xA8654E
    if the longest of the entry's texts is above nought:                      ; VA 0xA86555-0xA8657B
        log 'Duplicate text-key "<key>".'  and take the next line             ; VA 0xA865BE, jmp 0xA867E1
    text = text number i of the parsed lines ([ebp-0x34] is the row i) where there are
           that many, else the empty string at +0x20                          ; VA 0xA8665C-0xA8666E
    "\n" in it turned into a line break as it is copied                       ; VA 0xA8668E-0xA866A6
    empty  -> log 'Empty key "<key>" found.'                                  ; VA 0xA8672C
    else   -> stored on the entry                                             ; 0x684A40, VA 0xA8671A

**A key keeps the first non-empty text it is given in the language read; every later line of it is logged as a
duplicate and dropped.** A line with no text in that language gives none, so a placeholder `KEY;;;...;x` - the `x`
column notwithstanding - leaves the key to a later line. *Not read*: where the two logs go - no log of the player's has
either line.

**Corrected 2026-11-30** (section 5): this said the text was "the line's column for the language ([ebp-0x34]), else
the line's field at +0x20", read as a column per line with the English for a short one. `[ebp-0x34]` is the **row's
number**: by the time this loop runs the text is already cut into a vector of keys and a vector of one language's texts,
and row i pairs key i with text i, or with `+0x20` - an empty string, not the English - where there are fewer texts.
The rule above stands; what a short line does is section 5's.

**A key is matched case and all.** `TextTable_FindOrMakeEntry` (`0x686DA0`) answers `+0x24` of the table for an empty
key; otherwise it asks `StringHashSet_Find` (`0x686F70`) of the table's set at `+0x48`, and where the key is not there
makes its entry (`0x686CE0`) and asks again; it answers the entry's `+0x1C`. `StringHashSet_Find` is already recorded
as **exact and case-sensitive** - the same length and the same bytes. So `MANPOWER` and `manpower` are two keys with two
texts, and the base game has 17 such pairs (six with different English: `MANPOWER`, `WAR_EXHAUSTION`, `ALLIES`,
`OPTIONS`, `industry`, `NONE`), none of them a duplicate.

## 3. PhysFS lists a folder's names sorted by byte

`ListFilesWithExtension`'s names come from `PHYSFS_enumerateFiles` (`0x785900`, VA `0xA6BE02`): a list allocated, then
`PHYSFS_enumerateFilesCallback` (`0x7848B0`) with `enumStringListCallback` (`0x783740`). That callback asks
`findInStringList` (`0x7836B0`) and **drops a name already listed**, else inserts it at the position found, moving the
rest along (`memmove`, VA `0xB837E5`). `findInStringList` is a binary search with an **inlined `strcmp`** - byte by byte,
unsigned (`sbb eax, eax; sbb eax, -1`), case and all - returning 1 where the name is there and the insertion position
otherwise (VA `0xB836C7`-`0xB8373A`).

So a folder is listed as **every name over the whole search path once, sorted by byte with case**, each read from its
frontmost copy - not layer by layer. With section 2, of two tables giving one key the one whose name sorts first gives
its text, whichever layer either is in.

## 4. What it changes

- BlackICE's `TECH_INVEST` is its first line, `$TECH$ $DIRECTION$ $VALUE$`: an event giving a technology progress names
  it and the amount, as seen in the running original.
- Over BlackICE's 132 tables, 130 keys are given more than once with text and 101 of them with different English: ship
  names, decision titles, flag texts. Over Their Finest Hour's 45, 4 keys more than once and none with different
  English. Neither install has a key given in two layers' tables under different names whose first text depends on the
  layer order - BlackICE replaces the whole folder, so all its tables are one layer.

## 5. The language, and how the lines are cut

Read 2026-11-30, for OpenHOI3's `gui.language` (its worklist's item 78).

**The language is the settings' `gui` `language`, read once.** `GuiSettings_LoadKey` (`0x741E80`, slot 4 of the
`gui` block's table) takes the thirteen words `l_english` .. `l_finnish` to 1 .. 13 at the settings' `+0x6C`
(English, French, German, Polish, Spanish, Italian, Swedish, Czech, Hungarian, Dutch, Portugese - so spelled -
Russian, Finnish); **any other word leaves the value as it was**, which is the default English. `has_set_language`
is a ParseBool. WinMain hands `+0x6C` to `LoadTextTablesFromBuffer` as its second argument (VA `0xA59756`-`0xA59783`),
which hands it to the parser - so **the tables are read in one language, at start, once a run**.

**`TextTable_ParseLines` (`0x7334C0`) cuts the joined text** into a vector of keys and a vector of texts:

    for each line, from the text's start:
        end  = the next line break;   ';' = the next semicolon - wherever it is
        key  = from the line's start to that ';'                  -> pushed, always
        if that ';' is before end:
            field 1, 2, ... = from after each ';' to the next ';', wherever it is
            field number <language> -> pushed as the text (empty if no ';' is left)
            stop at the first ';' that is at or after end
        stop reading where the last search found no ';' left

So the language's field is **its number among the line's fields** - the key's is nought - and three things follow
that a reader going line by line would not do [exe]:

- **A field not closed on its line runs on**: a line `KEY;a;b;c;d;e` read in Spanish (5) has `e` closed by the next
  `;` in the text, which is on the next line - the text is `e`, the line break and the next line's key. Their Finest
  Hour's own tables have 128 lines short for Spanish, 129 for Italian and more for each language after; none for
  English, French, German or Polish.
- **A line that ends before its field pushes a key and no text**, and so does a line with no `;` at all - a blank
  line is one, and its key is the line break and the next line's key. **TextTable_Construct pairs the two vectors by
  place** (section 2), so every key after such a line takes the text of the line before it, to the end of all the
  tables. No line of Their Finest Hour's or BlackICE's tables has no `;`, and none is blank (a scan of every line,
  2026-11-30; BlackICE's tables are filled in English alone, so in any other language each of its keys has no text).
- A key is never trimmed: a space before the `;` is part of it.

**Render's sixteen bytes are the settings' `+0x6C`..`+0x7B`**, the language first. The record had them as "colour
settings" (the type CTextRenderColours); `0x684E20` compares them as four dwords with the text entry's own, very likely
a cache of the rendered text by language - *inferred*, glanced at only. They choose nothing a table gives: each entry
holds the one language's text.

**What a key with no text shows: its name** - the maintainer's word on 2026-11-30, from the running original. An
entry made for a key nobody gave a text holds no part (`0x686CE0` builds `+0x1C` from an empty list), and Render's
builder (`0x683A20`) joins the parts it has, which pointed to nothing; so the name comes from a path not read -
GetText's own handling of a missing key, or Render's of an entry with no part. A negative from the bytes overturned by
the running game: the reading stopped one call short.

**Not read**: how the font draws the bytes of a language not written in Windows-1252 - Polish, Czech, Hungarian and
Russian's texts are read as bytes like the others.
