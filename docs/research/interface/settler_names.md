# Settler names: where they are stored, how they are drawn, and how missions and the player override them

Cultures Build 227 (GOG), read from `Cultures.exe` disassembly and `data_l/data_v.lib`, `data_l/data_m.lib`.
The original game was not run. Scratch scripts and dumps: (scratch analysis, not kept).

Tags: **[V]** code read at an address, **[D]** game data, **[M]** manual, **[I]** inferred, **[U]** unknown.

## Summary

Every human gets a name the moment its person record is created, births included. The name is drawn
at random (sim RNG, no duplicate check) from a list chosen by the owner player's **tribe** and the
creature's **sex**. The lists come from `VG_Logic\Humans\HumanNames.ini`. `SetCreatureName` and the
settler window's Rename button overwrite it later. A human never has an empty name: the worst case is
one of two placeholder strings.

## 1. Storage [V]

- The person (human) record is 0x2f8 bytes, cleared with memset at the start of the constructor
  0x416409.
- The name is a char buffer at **person+0x2c8**. It holds at most **35 characters**, with a forced
  terminator at **person+0x2eb**. Both writers copy with a 0x23-byte strncpy (0x498460) and then clear
  +0x2eb (0x4168e1/0x4168e9, 0x416905/0x41690a).
- Access from a creature: 0x412170 returns the person record when the creature is human
  (0x41201b, MasterType bit 2), via creature+0x48. **0x412194** returns `person+0x2c8`, or 0 for a
  non-human. **0x4121a4(str)** sets the name through 0x4168f5.
- Savegame (0x41661a): the record is written and read as 0x2c8 bytes, then 0x25 bytes of name
  (+0x2c8..+0x2ec). So the name persists across save and load.
- Only three code paths write the buffer: the generator 0x416851, the setter 0x4168f5 and savegame
  load. The other `+0x2c8` / `add eax, 0x2c8` hits are reads: settler window, messages and the
  graveyard entry at 0x414e51, which copies 36 characters.

## 2. Creation path [V]

`0x41102b` (create creature) → `0x4114fd` → at 0x41156d, for a human type, `0x416367(type, creatureId)`
→ `0x416409` (person ctor). The ctor does these steps in order:

1. memset the record; set +0 = 1, +2 = creature id, and the -1 fields.
2. **Six sim-RNG draws** (0x416450 loop, `rand & 3`) for the characteristic points +0x25..+0x28.
3. **0x416851(type)**: the name (section 3).
4. 0x41697b, then the appearance: the strings "Man"/"Woman" (0x4ab1b0/0x4ab1a8) and
   "%s_Male"/"%s_Female" feed the **graphics** lookup (0x4169e1, 0x416a34 → +0x2f0). They have nothing
   to do with the name.
5. 0x416ed1; +0x24 = 1.

Every creature creation goes through 0x41102b: births (0x41555f in the baby routine 0x415506), mission
`SetCreature` (0x428ee4 → 0x435b91 → 0x41102b), AI spawns (0x45efb6 → 0x435b91) and 0x42d15b. So
**every human, babies included, gets a generated name**. 0x418159 creates type 0xb4 for player 0xff,
an animal with no person record.

Growing up (baby → child → adult, 0x45ae7e and 0x412605) changes the type of the same creature. It does
not create a new person record, and 0x416851 has a single caller (0x416482, inside the ctor). So **the
name survives growing up** [V by exhaustion of callers].

## 3. The name pick [V]

**0x416851(type)**, where `flags = type_table[type*0x1d4 + 0x18e]` (MasterType):

- `flags & 4` (male): `str = names.Pick(player, 1)`.
- else if `flags & 8` (female): `str = names.Pick(player, 0)`.
- else: `str = "(?)"` (0x4ab1b4).

`player` is byte +3 of the creature (its owner). The string is copied with strcpy into a 100-byte
temporary, then strncpy'd with a 35-character limit into +0x2c8.

**0x40872b Pick(player, male)**, on the names object `[0x4bcacc]`:

- If `player >= 6` or the player slot is empty (0x42a3d9: dword `0x4bcdf0 + p*0x33` == 0), return
  `"#<NO NAME>"` (0x4aad10). No RNG draw.
- `tribe = byte [0x4bce17 + p*0x33]`. This is the player's tribe field, set by the mission command
  `Tribe p t` (0x42823b).
- **0x408761(tribe, male)**: `list = male ? obj[tribe*8 + 0] : obj[tribe*8 + 4]`.
  - If the list was never created: `"#<NO NAME>"`, no RNG draw.
  - Otherwise `index = rand() % list.count` (0x41be55, the sim RNG; Park–Miller, see
    `../combat/behaviour.md`), and the result is `list.Get(index)` (0x48cf40).
- **No duplicate avoidance.** Nothing records which names are in use. The list container
  (0x48cd40 ctor, 0x48d080 add, 0x48cf70 insert) appends in file order and counts every entry, repeats
  included (+8 = count). So repeated names in the file are more likely to be drawn.
- The names object holds 0x28 bytes: 5 tribes × (male, female) list pointers (ctor 0x40855f,
  destructor 0x408580 loops 5). There is no bounds check on `tribe`; a tribe ≥ 5 would read past the
  object [I].

**RNG cost per human:** 6 draws for the characteristic points, then **1 draw for the name**. The name
draw happens only when the type has a sex bit, the owner slot is valid and the list exists. A settler
renamed by `SetCreatureName` still made that draw at creation.

## 4. The data: `HumanNames.ini` [D] [V]

- Loader 0x4085b2, run once at startup (object built by 0x40855f). The path is
  `VG_Logic\Humans\HumanNames.ini` (0x4aacf0). In the archive it is
  `data_v\vg_logic\humans\humannames.cif` in `data_l/data_v.lib` (12,820 bytes, the usual encrypted CIF
  line format).
- Format: repeated sections `[NameGroup]` (0x4aace4). Each one has:
  - `Mode <tribe> <sex>` (0x4a5414 → "Mode"): sex 1 is the male list, 0 the female list
    (0x408621: non-zero → +0, zero → +4);
  - then any number of `Name "<text>"` lines (0x4a5410 → "Name"), each appended to that list (0x40865b).
- Contents: 10 groups, 619 `Name` lines in all.

| Tribe | Who [I from the names and other research] | Male (unique) | Female (unique) | Longest |
|---|---|---|---|---|
| 0 | Vikings | 173 (164) | 68 (66) | 9 |
| 1 | unknown; **identical lists to tribe 0** | 173 (164) | 68 (66) | 9 |
| 2 | Mayans (for example "Kokopotl") | 17 | 7 | 13 |
| 3 | Eskimos (for example "Nanuk") | 18 | 14 | 11 |
| 4 | Native Americans (descriptive names like "Black adder") | 55 | 26 | 35 |

- The longest Native American name is exactly 35 characters, the buffer limit.
- The tutorial names Ralf and Sven are also in the Viking male list.
- Tribe ids match the rest of the research (`../combat/ranged.md`: 0 Viking … 3 Eskimo, 4 Indian).
  Mission `Tribe` lines in the corpus use only 2, 3 and 4.
- The display language does not change the names: one file, no per-language variants.

## 5. Tribe is applied before any creature exists [V]

The mission StartUp parser 0x427eb6 makes **two passes** over `[StartUp]`:

1. The first loop (0x4281c1–0x428241) handles only `Tribe` ('trib' at 0x428207) and one other command.
2. It then rewinds (0x481610 at 0x42829b).
3. The second pass (0x4282b8…) runs every other command, `SetCreature` and `SetCreatureName` included.

In all 34 missions with `Tribe`, the line comes after the `SetCreature` lines in the file. Because of
the pre-pass, the placed settlers of a foreign tribe still get names from their own tribe's list.

## 6. `SetCreatureName` [V]

Handler at 0x428ac5 (second StartUp pass):

- `x, y` → `0x41c967(x, y)`, the creature on that cell. If there is none, the line is skipped.
- The next token decides the form (0x481f20 token-type test):
  - a quoted string (type 2) is taken literally (0x481cd0);
  - a number (type 3) is a text id: `0x472c93(6, id)`, text library 6 = the mission's `TextFile`
    [I: library number].
  - If the text is null, the line is skipped.
- Then 0x4121a4 → 0x4168f5: strncpy 35 characters into +0x2c8, terminator at +0x2eb. The generated name
  is simply overwritten.
- Corpus: 116 lines, all in the numeric form (see `../survey/job-data.md`).

## 7. Rename in the settler window [V]

- **Draw:** the name is drawn at (110, 28), text style 1, straight from 0x412194: mode 1 at 0x44e334,
  mode 2 at 0x44d6e2 (`settler_window_mode2.md`). There is no "no name" fallback in the window; the
  string is always filled.
- **Rename button** 11040 (icon 143, tooltip lib 281 "Rename viking"), started at 0x44d16b:
  - It works only in window modes 1/2 with a selected creature (0x433133).
  - It creates a text-edit object at panel+0xf4 (0x447f61 with argument 0xf, so a **15-character
    limit** [I]), pre-filled with the current name (0x448164).
  - While it is active, the window draws the edit text plus a white caret instead of the name.
- **Key handling** (0x44b62e, result of 0x447fb3):
  - Result 2 (Return [I]): if the creature still exists, `0x4121a4(editText)`, then the editor closes.
  - Result 3, or 0: close without change.
  - The rename is applied directly on the local machine, not as a network command [I].
- [M p.41]: "a cursor appears after the name; type and press RETURN" (`manual_settler_interface.md`).

## 8. Other uses of the name [V]

- Settler window title line.
- Feedback lines "<name> " + text (`settler_window_status.md`).
- `sprintf(lib0 119, name)` at 0x44db81/0x44e606.
- Graveyard entry (0x414e51, 36 characters).

## Implementation rules

1. Give every human a name when its person record is created: mission placement, `CreateCreatures`,
   AI spawns and **births**. Keep it when the creature grows up and when it changes job.
2. Store at most 35 characters. `SetCreatureName` and rename truncate to 35; the rename edit box
   accepts 15 [I].
3. Pick from `HumanNames.ini`:
   - list = `[tribe of owner][male if MasterType&4, female if MasterType&8]`;
   - `index = sim_rand() % count`, counting repeated entries;
   - no duplicate avoidance.
   - Load all 10 `[NameGroup]` sections; key `Mode tribe sex` with sex 1 = male, then `Name "..."`
     lines in order.
4. RNG order inside human creation: the 6 characteristic-point draws first, then the 1 name draw. Make
   no draw when the owner slot is invalid, the list is missing or the type has no sex bit.
5. Fallbacks:
   - `"#<NO NAME>"` for an invalid owner (player ≥ 6, empty slot, or owner 0xff) or a missing list;
   - `"(?)"` for a human type with neither sex bit.
   - Never show an empty name.
6. Apply mission `Tribe` lines before any StartUp creature is placed, as the original's pre-pass does.
7. `SetCreatureName x y n` overwrites the name with mission text id n. It also accepts a literal
   `"string"`. The creature still made its own name draw at creation.
8. Rename button: an edit box pre-filled with the name; Return commits, Esc cancels.
9. Save and load the name with the person.

## Open questions

- [U] Which civilisation tribe 1 is, and which tribe the human player's slot has by default when no
  `Tribe` line names it. Writers 0x467ba2, 0x46acd2 and 0x470808 store 1; 0x470a27 and 0x470da4 store
  0 (lobby and slot setup, not traced). Names are unaffected either way, because tribes 0 and 1 share
  identical lists.
- [U] When and how the sim RNG is seeded at mission load. Together with rule 4 this decides whether a
  replay reproduces the original's names exactly.
- [I] That 0x481f20 returns 2 for a string and 3 for a number, that text library 6 is the mission
  `TextFile`, that the rename edit limit is 15, and that edit results 2/3 mean Return/Esc.
- [U] Whether a rename in a multiplayer game is sent to the other machines. Code path 0x44b67b writes
  locally only.

## Engine check, 2026-11-26

Headless load of c1_03 (Native Americans), c1_11 (Maya) and f_009 (Inuit, three Viking
players) with the engine's job session, then 30 game minutes each (scratch probe, not kept).

- [O] Every placed human of every player has a name from its own tribe's list (Viking,
  Mayan, Inuit and Native American samples as in section 4); no `#<NO NAME>` or `(?)`.
- [D] One empty name: c1_03's `SetCreatureName 242 94 20` points at text 20 of
  `C1_03_A_txt.cif`, which exists but is empty (so is text 12). The engine shows the empty
  text, as the original's null test (section 6) would let an empty string through [I]; it
  breaks implementation rule 5. Whether the original shows an empty name here is [U].
- [O] No birth in 30 minutes on any of the three maps, so naming at birth is covered by
  code (`family.odin` calls `job_session_name_new_human`) but was not observed.
- Engine gap: names are drawn from a seed per settler index (`u32(source + 1) * ...` in
  `job_session.odin` and `family.odin`), not one running sim RNG, so the first settlers of
  player 0 get the same names on every map (Thorstein, Thrain, Otrygg, Soren in all three).
  The original's seeding is [U] (open questions), but its single running RNG would not
  repeat like this.
- Engine gaps against the implementation rules: no Rename button (rule 8; the settler
  window leaves its slot empty), `SetCreatureName` with a literal `"string"` is not read
  (rule 7; the corpus uses only text ids), and names are not saved (rule 9; there is no
  savegame yet).

## Tribe and chief names

Tribes have names of their own, separate from settler names: the mission's `NameTribe <p> <textId>`
and `NameChief <p> <textId>` lines (see `lobby_screen.md` and `../combat/data.md`, the mission-list
header reader 0x42b9e4). [O, the user, in the original's diplomacy screen] Bone Valley's white
faction is "The Sorensens", and the top yellow faction is "The Steinthors", led by
"Gunnar Steinthor".
