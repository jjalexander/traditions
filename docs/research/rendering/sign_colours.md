# Remap colours: palette words or the 8-bit remap

Why the purple (violet) faction's house signs looked brown, which draws in the original take a remap
table's palette words and which take its 8-bit remap, and what the engine does for each.

## Summary

- Each `RemapTable` record in `remaptables.cdf` holds two colour tables: a 256-byte remap into the
  system palette (`gg_system/palette.pcx`), and 256 palette words (B, G, R, 0), the colours of the
  table's own PCX **[D]**.
- Landscape elements of Mode 2, 29 and 90 that carry a remap are drawn through the **palette words**
  when the view's draw mode is 2 or 4 **[V]**. The other remapped draws that were read (every caller
  of the sign-table lookup 0x42a3a5, and the creature draw) use the 8-bit remap **[V]**. That draw
  modes 2 and 4 are the 16-bit display is inferred **[I]**. The original's 16-bit screenshot 74
  confirms the palette words for signs and for house bodies **[O]**. For the goods overlays on
  houses (also Mode 2) the evidence is the code path only.
  - Mode 29 is the house signs `sign01`-`03`.
  - Mode 2 is every house body and the goods and overlays drawn on houses: 106 elements, every one
    with a RemapName (`haus1`-`4`, `haus_Zelt`, `Waren_*` and others) **[D]**.
  - Mode 90 is one element, `milestone`, which has no RemapName, so nothing changes for it.
- For colour 5 the two sign tables differ. The `Sign_Player05` palette words (from `sign06.pcx`)
  are a violet ramp. Its remap points at brown and red system-palette entries, because `palette.pcx`
  has no violets **[D]**.
- What the engine does:

| Draw | Original | Engine |
|---|---|---|
| House signs (Mode 29) | palette words | faction colour (`house_sign_texture`) |
| Houses and their goods (Mode 2) | palette words | palette words (`landscape_sprite_rgba`) |
| Selection heart over a creature | 8-bit remap | faction colour, or white for no faction, deliberately (`prepare_selection_heart`) |
| Settler window heart | 8-bit remap | faction colour, deliberately (`draw_settler_window`) |
| List and minimised windows' hearts | 8-bit remap | not drawn by the engine |
| Build-mode overlay icons (Mode 91) | 8-bit remap | 8-bit remap, unchanged |
| Animals and other creatures with a RemapName | 8-bit remap | 8-bit remap, unchanged |
| People | their own colour table (palette words) | same build, player rows from the faction colour (`build_person_colors`, `factions = true`) |

- In the original a violet player's signs are violet but his hearts are dark red-brown. The engine
  departs from the original here by choice, in two ways:
  - Every player-coloured draw it has (signs, hearts, people's clothes) shows the same colour.
  - It does not use the original's ten player colours at all. It defines sixteen faction colours of
    its own, none of them white (`src/cultures/faction_colours.odin`). Each is a base RGB expanded
    into the three 16-entry rows of a colour table that carry the player colour: the shield ramp
    (sign entries 16-31, also the heart) and the people's two clothing ramps (`player<n>a` and `b`,
    sign entries 224-239 and 240-255). The rest of a faction's sign table is `sign_player00`'s.
    These row positions were read from the installed tables: every sign table differs from
    `sign_player00` only in entries 16-32 and 224-255, and orange also in 64-79 **[D]**.
  - A mission's `PlayerColor` picks one of the sixteen (0-15). Creatures of no faction (critters)
    get white, the original `sign_player06` table unchanged.
  - Build icons (Mode 91) are not drawn by the engine; animals belong to no player.

## Evidence

### How the CDF is loaded (0x407951) [V]

- The routine reads the table count into `[obj+0x6c]` and allocates 0x28 bytes per table at
  `[obj+0x70]`.
- For each table it reads the 30-byte name into `entry+8`, then calls the stream object reader
  0x483280 twice. The first object goes to `entry+0`, the second to `entry+4`. In the file these
  are the 256 remap bytes and the 256 palette words, each behind a u32: 55 and 50 in every table.
  0x483280 dispatches on that value minus 10, so it is probably an object type id, not a count
  **[I]**. The object layout was not read; that the drawers skip 4 bytes to reach the data is
  inferred from the `+4` at both use sites **[I]**.
- The names come from `remaptables.cif`. `Sign_Player00`..`09` load `sign01.pcx`..`sign10.pcx`
  **[D]**.
- A Remap16 row resolves to `entry[base]+4`, offset `selector*64 + 4` (0x407938). That is a row of
  the palette words, matching how people's colours are built (`CULTURES_CDF_FORMAT.md`).

### Which table the element draw passes (0x405a99) [V]

- 0x406011 to 0x40602b handles Mode 0x1d and 0x5b with a player argument: `0x42a3a5(player)` reads
  the colour byte `[0x4bce13 + player*0x33]`. `0x42b74f` turns it into `sign_playerNN`, and
  `0x4078ac` looks that name up in the list at `[obj+0x70]`, giving the table index. Other elements
  arrive with their own remap index, or 0xffff for none.
- The 8-bit drawer path (0x4060bc, drawer 0x487b90) pushes `[[entry+0]+4]`, the remap bytes, and
  the shade table `[obj+0x50] + shade*256`.
- At 0x40609d, Mode 2, 0x1d or 0x5a with view draw mode `[ebx+0x34]` 2 or 4 branches to 0x4060f1.
  `combat/animation.md` takes draw modes 2 and 4 to be the 16-bit pixel formats **[I]**. What
  writes view+0x34 was not traced. Drawer 0x487e70 also tests a 1-or-2 field of its surface
  (0x487f57-0x487f62), so the gate may be something else. The screenshot comparisons below settle
  the result empirically.
- 0x4060f1 pushes `[entry+4]`, the palette-words object, and the shade entry `[[obj+0x68] + shade*4]`
  into drawer 0x487e70. That drawer adds 4 to that argument (0x487f4b-0x487f58) before using it.
- Mode 0x5b (91, the build-mode icons `build_*_player01` and `build_*_grey`) also takes a player
  remap, but it is not in the list at 0x40609d, so it stays on the remap path.

### Every other use of the sign tables [V]

0x42a3a5 has 16 callers. Apart from the two element-draw calls above (0x406025, 0x406042), every
one takes the remap bytes, `[[list + index*0x28] + 4]`:

| Caller | Draw | Drawer |
|---|---|---|
| 0x413ac4 | selection heart over a creature (`spec_heart.md`) | 0x487b60 |
| 0x44d632, 0x44e283 | settler window heart at (101,35), modes 1 and 2 | 0x487b60 |
| 0x443014 | F7 list of characters, heart per row | 0x487b60 |
| 0x444475 | minimised settler window heart at (0x3f,0x2d) | 0x487b60 |
| 0x44ea7c, 0x44ec11 | settler window modes 3 and 4 hearts | 0x487b60 |
| 0x405913 | not identified **[U]** | 0x484760 |
| 0x41057a, 0x410b92, 0x4313d9, 0x4375cd, 0x437beb | not identified **[U]** | 0x487b60 |
| 0x41028e | reads the table into a local, no draw at the call | none |

- 0x487b60 stores its remap argument at `[surface+0x3c]` and calls 0x484760. In the 2-byte-pixel
  case (0x484f12 and the following code) each source byte goes through that remap, then through a
  table of 16-bit colours from 0x483b90, and the word is written to the surface (0x48500d-0x48501a).
  So these icons are coloured by the 8-bit remap in 16-bit mode as well **[V]**.
  - 0x483b90 is called with the sprite's own palette pointer, else the library's (`[+0x38]`), else
    the global `[0x4cf008]`. That it returns `palette.pcx` as 16-bit colours for `vg_gui_icons` is
    inferred from the heart's template match (`spec_heart.md`), not traced **[I]**.
- The heart (`vg_gui_icons` sprite 256) uses source indices 18-28 only. For colour 0 the remap and
  the palette words are identical there, so screenshot 74 cannot tell them apart; the code is the
  evidence. For colour 5 the remap gives about 79,15,0 at source 24 and the words 92,11,145.
- `spec_signs.md` §5 says the settler window draws the person's sign shield at (0x32,0x2d)
  (0x445b1c). That draw is in 0x445a0b, a control's draw method (vtable at 0x4a6054) whose text is
  debug strings such as "Base: %s", "no creature" and "not in use". It is a developer panel, not
  the settler window. The player's settler window shows the heart, not a shield **[V]**.

### Creatures (0x413582) [V]

- At 0x413890 a creature's own remap is looked up the same way and taken as the remap bytes
  (`mov eax,[edx+eax*8]` then `mov esi,[eax+4]`).
- At 0x4138fb-0x41392d: if the creature has a person colour table (`[+0x2f0]`) and the view draw
  mode is 2 or 4, it is drawn with 0x487e70 from that table. Otherwise (0x4139b5) it is drawn with
  the remap bytes and the shade table `[obj+0x50]`.
- So animals and other creatures with a RemapName use the 8-bit remap, as the engine already does.

### The installed sign tables [D]

Shield art (bobs 1-3 of `house_signs_packed`) uses source indices 16-31 for the shield face. For
colour 5, the remap and the palette words at a few of those sources (RGB, from a scratch probe
reading the installed CDF and `palette.pcx`, not kept):

| Source | Remap target and its RGB | Palette word RGB |
|---|---|---|
| 20 | 31: 55,7,0 | 55,5,83 |
| 23 | 27: 79,15,0 | 82,9,129 |
| 26 | 186: 112,60,26 | 127,43,176 |
| 30 | 166: 255,111,111 | 192,99,239 |

- For colours 0 (blue), 3, 4, 6, 8 and 9 the shield remap lands close to the palette words.
  Colour 0 matches exactly at sources 16-28.
- Colour 0 differs at the light shield sources 29-31: the remap is about 143,183,195 and the words
  139,183,255. It also differs at the post and plank, sources 85-92, which every colour shares:
  the remap is neutral grey, the words a yellowish grey (source 87: 95,95,95 against 103,99,75).
- Colour 1 (red) and colour 7 (orange) differ in the light end. The words for colour 1 are a pure
  red ramp, while the remap turns orange from source 26 on. These now follow the words too.

### The unlit branch (0x40604b) [V]

- Before the Mode test, if the element's word `+0x30` is non-zero and the element is not selected
  (`[ebp-0xc]`, the selection pulse level from 0x435c73, is 0), the draw goes to 0x487b60 with the
  remap bytes and no shade, whatever the Mode.
- Which landscapedefs field fills `+0x30` was not traced. The candidates are `HighColorShadingMode`
  and `RemapDisable` **[I]**. Neither is set on any Mode 2, 29 or 90 element: `RemapDisable` is 0
  on all of them (1 only on nine Mode 0 elements) and `HighColorShadingMode` appears only on two
  Mode 0 elements **[D]**. The three houses that match the palette words in screenshot 74 also show
  that houses do not take this branch **[O]**.

### Checks over every affected element [D]

- All 114 elements of Mode 2, 29 or 90 with a RemapName name a base RemapTable, so none turns
  absent for want of a table.
- Over all their frames (1,629,858 visible pixels) no pixel takes a magenta authoring word
  (red and blue 200 or more, green 80 or less), and none takes a word 120 or more away (summed over
  channels) from its remap colour. (Scratch probe, not kept.)
- The game smoke test (`--smoke-test game`, maps `f_005` and `c1_04`) reports 0 unresolved and
  0 unsupported frames both before and after the change.

### The house tables [D]

- Over each house's first frame, the mean per-channel difference between its remap and its palette
  words is mostly 6 to 11 (`haus_Zelt` tents 8.6-10.8, `haus1` and `haus2` houses 6.0-10.3). Goods
  overlays range from 1.0 to 14.2. A probe listed this for every Mode 2 element (not kept).
- The visible difference is the stonework: the remap turns it neutral grey, the words keep a blue
  grey.

### Check against the original's screenshot 74 [O]

- Screenshot 74 is a 1920x1080 capture of the original in 16-bit colour, showing player colour 0's
  base (`spec_signs.md`).
- **Signs.** A scratch script (not kept) found the signs by template matching on shield sources
  16-28 only, which are identical in both tables. At each match it compared the other pixels with
  both colourings, after RGB565 quantisation, using the mean absolute error per channel. Ten good
  matches: two round shields (bob 1) and eight hearts (bob 2). Shield fit error is 4.1 to 4.8 at
  every one.

| Pixels | Through the remap | Palette words |
|---|---|---|
| post and plank, sources 85-92 (71-73 px per sign) | 10.2 to 14.0 | 3.0 to 6.8 |
| light shield, sources 29-31 (12 px per heart) | 15.3 to 20.3 | 2.7 to 8.3 |

- **Houses.** A second scratch script searched for each house's first frame twice, once per
  colouring, with a fitted brightness gain. It compared both colourings at the best position, over
  all pixels and over the pixels where the two differ by 30 or more (summed over channels). Three
  houses were found, all at gain 1.00-1.01:

| House (remap) | Position | All pixels: remap / words | Differing pixels: remap / words |
|---|---|---|---|
| potter_house (`haus2`) | (919,150) | 11.5 / 7.2 | 17.7 / 8.8 |
| brewery (`haus1`) | (568,511) | 11.6 / 5.8 | 14.4 / 5.0 |
| weaponsmithery_armors (`haus1`) | (651,378) | 11.1 / 5.1 | 14.5 / 4.9 |

  - Seven others (stock_house, stock_tent, shoemaker_house, the bows and swords smithies,
    gold_miner_house, goldsmithery_house, headquarter_house) gave no real match: gain clipped at
    0.3 or 0.84, error 16-20. They are off screen, covered by the interface, or in another frame.
- At every match the palette words fit better, by a factor of about 2 to 3 on the differing pixels.
  So the original, in the display mode of that capture, draws signs and house bodies from the
  palette words.

## Engine check [O]

- **Signs.** A scratch program (not kept) loaded Ice Age (`f_009`, human `PlayerColor 0 5`)
  through the viewer and wrote the mission layer around house 5 at (66,204) at zoom 2. Before the
  change the shield was brown. After it, it is violet, the same hue as the settlers' clothes.
  Captures: `test-tmp/purple-signs-before.png`, `test-tmp/purple-signs-after.png`.
- **Houses.** The same program wrote the brewery of Ragnarok - The Last Stand (`f_001`, at
  (65,118)). `test-tmp/house-colours-compare.png` shows the brewery cropped from screenshot 74 at 2x,
  the engine before and the engine after. The original's stonework is blue-grey; before the change
  the engine drew it neutral grey, after it blue-grey like the original.
- **Heart.** A selected settler of Ice Age's violet player, at zoom 2: before, the heart was dark
  red-brown; after, violet like his house sign (`test-tmp/purple-heart-compare.png`). The settler
  window heart goes through the same `ingame_sprite` path with `words = true`; it was not captured.
- **Faction colours.** `test-tmp/faction-colours.png` shows sign bobs 1-3, the heart and both
  clothing ramps for no faction and each of the sixteen colours, drawn through
  `faction_sign_colours` and `faction_rows`. `test-tmp/faction-ingame-violet.png` shows Ice Age's
  violet player in game: clothes, signs and the selection heart in the same violet.
- The captures are local only and not tracked.
- No capture of the original shows a violet player. For colour 5 the evidence is the code path
  plus the colour-0 screenshot checks above, which use the same tables and the same drawer.

## Family banners and the unused shields

- **[V] Banners** (spec_signs_verify.md 8, 0x419166-0x419276): a dwelling that shows no worker
  sign draws one banner per family, in the house owner's colour, from `sign_y + 30 - 30m` with
  30 px per drawn family. The frame is `FirstBob + (tick + y/3 + 2x) % 8` (0x405ea0). The engine
  draws them like the signs: Mode 29, the faction sign table's palette words.
- **[I] Families.** The original keys a family by each slot's family byte. The engine has no such
  byte, so it groups a dwelling's residents itself (`house_family_flags`): spouses
  (`SetCreaturePartner`) share a family, any other adult starts one, and a child joins the first
  couple, else the first family. Man, woman and child as flags 1, 2 and 4 is the spec's inference.
- **[D] The banner art sits in the dark end of the player row.** Over the 8 frames, the indices
  in 16-31 the cloth uses peak at entries 2 and 3; the plain banner has almost nothing above
  entry 6, while the ring banners use 10-15 for the highlights. The original's tables are just as
  dark there for most colours (red, violet and yellow entries 2-3 are deep shades), so the plain
  banner reads darker than the shields in the original too. A sheet of the three banners in all
  16 faction tables beside the original's ten (scratch probe, not tracked) shows every faction
  nameable from its banner, orange and brown closest. The engine keeps the faction ramp as it is
  for banners; no lift.
- **What the banners mean [M]** (manual p.26): one flag per occupied home in the house. Plain is a
  single person, two linked rings a married couple, the rings doubled a couple with a child.
- **[D] Ring colour.** The rings (and the knob atop every sign post) are sign entries 64-79. Every
  original table has the same gold ramp there except `sign_player07`, whose orange shields get a
  green ramp instead, so the original already swaps the rings away from a clashing cloth.
- **Ring colour in the engine (engine design).** Each faction takes whichever of four ring ramps
  (the original's gold, the original's green, silver, blue) has the largest smallest redmean
  distance to its cloth over entries 1-6 of each row, where the banner art puts most ring and
  cloth pixels (`faction_ring_colour`). All four are lifted the same way (entry i is the source
  ramp at 4 + 11i/15) so the dark ring entries read on the equally dark cloth. With the current 16
  colours every faction gets silver (scores 207-296; gold scores 51 on orange and 84 on yellow)
  and the white no-faction banner gets gold (140). A test holds every faction at 120 or more.
- **Unused shields (engine design).** The original looks up `sign04` and `sign05` at startup but
  reads only sign01-03 (0x4147b9). The engine gives a student `sign04` (the long shield) and a
  visitor `sign05` (the striped banner), stacked with the workers' signs in place order. Because
  they count as signs, a dwelling with a student or visitor shows them in place of its banners,
  by the original's rule that banners appear only when no sign does.
- **[O] Captures** (local only, `test-tmp/`): `banners-c1_03_violet.png` (the colour-5 player's
  dwelling in Kampagne 1 mission 3 with its plain banner), `banners-c1_03_rings.png` (the same
  house with a forced two-ring and three-ring banner stacked above it) and
  `banners-c1_03_students.png` (a tower with two soldier shields and a forced student and visitor).
- **Houses carry no flags of their own.** No house element or landscape name in the data is a flag
  or banner, and the house art uses entries 16-31 for wood (see the house tables above), so there
  is nothing on the houses themselves to recolour.

## Open

- **[A]** The banner's animation clock: the engine uses the landscape animation clock
  (`landscape_animation_frame`) for `tick[0x4bcfb8]` (`docs/TO_MEASURE.md`).
- **[U]** What writes the view draw mode `[view+0x34]`, and so whether an 8-bit display would draw
  houses and signs through the remap instead. The engine models the 16-bit result the screenshots
  show.
- The sprite inspector (`viewer_sprites.odin`) still shows every library through a chosen remap's
  8-bit table. It is a developer view and was left as it is.
