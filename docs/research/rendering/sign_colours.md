# Sign colours: palette words, not the 8-bit remap

Why the purple (violet) faction's house signs looked brown, and what the original draws instead.

## Summary

- Each `RemapTable` record in `remaptables.cdf` holds two colour tables: a 256-byte remap into the
  system palette (`gg_system/palette.pcx`), and 256 palette words (B, G, R, 0), the colours of the
  table's own PCX **[D]**.
- Landscape elements of Mode 2, 29 and 90 are drawn through the **palette words** when the view's
  draw mode is 2 or 4. Every other case uses the 8-bit remap **[V]**. That draw modes 2 and 4 are
  the 16-bit display is inferred **[I]**. The original's 16-bit screenshot 74 confirms that its
  signs show the palette words **[O]**. The house signs `sign01`-`03` are Mode 29.
- For colour 5 the two tables differ. The `Sign_Player05` palette words (from `sign06.pcx`) are a
  violet ramp. Its remap points at brown and red system-palette entries, because `palette.pcx` has
  no violets **[D]**.
- The engine drew signs through the remap, so colour 5 came out dark red-brown. It now uses the
  palette words (`remap_table_rgb`, `house_sign_texture`). Purple signs are violet, the same colour
  as that faction's clothes **[O]**, in the engine capture described below.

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
  `0x4078ac` looks that name up in the list at `[obj+0x70]`, giving the table index.
- The 8-bit drawer path (0x4060bc, drawer 0x487b90) pushes `[[entry+0]+4]`, the remap bytes, and
  the shade table `[obj+0x50] + shade*256`.
- At 0x40609d, Mode 2, 0x1d or 0x5a with view draw mode `[ebx+0x34]` 2 or 4 branches to 0x4060f1.
  `combat/animation.md` takes draw modes 2 and 4 to be the 16-bit pixel formats **[I]**. What
  writes view+0x34 was not traced. Drawer 0x487e70 also tests a 1-or-2 field of its surface
  (0x487f57-0x487f62), so the gate may be something else. The screenshot comparison below settles
  the result empirically.
- 0x4060f1 pushes `[entry+4]`, the palette-words object, and the shade entry `[[obj+0x68] + shade*4]`
  into drawer 0x487e70. That drawer adds 4 to that argument (0x487f4b-0x487f58) before using it.
- Mode 0x5b (91) also takes a player remap, but it is not in the 16-bit list, so it stays on the
  remap path.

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

### Check against the original's screenshot 74 [O]

- Screenshot 74 is a 1920x1080 capture of the original in 16-bit colour, showing player colour 0's
  signs (`spec_signs.md`).
- A scratch script (not kept) found the signs by template matching on shield sources 16-28 only,
  which are identical in both tables. At each match it compared the other pixels with both
  colourings, after RGB565 quantisation, using the mean absolute error per channel.
- Ten good matches: two round shields (bob 1) and eight hearts (bob 2). Shield fit error is 4.1 to
  4.8 at every one. Mean error:

| Pixels | Through the remap | Palette words |
|---|---|---|
| post and plank, sources 85-92 (71-73 px per sign) | 10.2 to 14.0 | 3.0 to 6.8 |
| light shield, sources 29-31 (12 px per heart) | 15.3 to 20.3 | 2.7 to 8.3 |

- At every one of the ten signs the palette words fit better, by a factor of about 2 to 5. So the
  original, in the display mode of that capture, draws signs from the palette words.

## Engine check [O]

- A scratch program (not kept) loaded Ice Age (`f_009`, human `PlayerColor 0 5`) through the viewer
  and wrote the mission layer around house 5 at (66,204) at zoom 2.
- Before the change the shield was brown. After it, it is violet, the same hue as the settlers'
  clothes. Captures: `test-tmp/purple-signs-before.png` and `test-tmp/purple-signs-after.png`
  (local only, not tracked).
- No capture of the original shows a violet player. For colour 5 the evidence is the code path
  plus the colour-0 screenshot check above, which uses the same tables and the same drawer.

## Open

- **[U]** The selection heart and the settler window's shield (`vg_gui_icons` sprite 256 with
  `sign_playerNN`, `spec_heart.md`, `viewer_settler_gui.odin`) use other drawers. Whether those
  drawers also take the palette words is not checked. The engine still uses the remap for both, so a
  violet player's heart and window shield are still brown.
  - The heart's template match in `spec_heart_verify.md` (error 2.93) covers shield colours only,
    where the two tables agree for colour 0, so it does not decide this.
- Resident banners (`signresident01`-`03`) are not modelled at all.
- **[U]** Other remapped landscape elements of Mode 2 and 90 would also need the palette words.
  Only Mode 29 (signs) was changed.
