# Sign colours: palette words, not the 8-bit remap

Why the purple (violet) faction's house signs looked brown, and what the original draws instead.

## Summary

- Each `RemapTable` record in `remaptables.cdf` holds two colour tables: a 256-byte remap into the
  system palette (`gg_system/palette.pcx`), and 256 palette words (B, G, R, 0), the colours of the
  table's own PCX **[D]**.
- In a 16-bit display the original draws landscape elements of Mode 2, 29 and 90 through the
  **palette words**. All other modes use the 8-bit remap **[V]**. The house signs `sign01`-`03` are
  Mode 29.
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
  0x483280 twice. The first object goes to `entry+0`: the remap count and 256 remap bytes. The
  second goes to `entry+4`: the palette count and 256 palette words.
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
- At 0x40609d, Mode 2, 0x1d or 0x5a with view mode `[ebx+0x34]` 2 or 4 (the 16-bit pixel formats,
  see `combat/animation.md`) branches to 0x4060f1.
- 0x4060f1 pushes `[entry+4]`, the palette-words object, and the shade entry `[[obj+0x68] + shade*4]`
  into drawer 0x487e70. That drawer steps past the object's count (`add eax, 4` at 0x487f54) and
  colours pixels from the words.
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

- For colours 0 (blue), 3, 4, 6, 8 and 9 the remap lands close to the palette words. Colour 0
  matches exactly at sources 18-28, so the earlier heart and sign template matches against
  screenshot 74 (player colour 0) could not tell the two apart.
- Colour 1 (red) and colour 7 (orange) differ in the light end. The words for colour 1 are a pure
  red ramp, while the remap turns orange from source 26 on. These now follow the words too.

## Engine check [O]

- A scratch program (not kept) loaded Ice Age (`f_009`, human `PlayerColor 0 5`) through the viewer
  and wrote the mission layer around house 5 at (66,204) at zoom 2.
- Before the change the shield was brown. After it, it is violet, the same hue as the settlers'
  clothes. Captures: `test-tmp/purple-signs-before.png` and `test-tmp/purple-signs-after.png`
  (local only, not tracked).
- No capture of the original showing a violet player exists, so the match against the original
  rests on the code path above. It is not a pixel comparison.

## Open

- **[U]** The selection heart (`vg_gui_icons` sprite 256 with `sign_playerNN`, drawn by the GUI
  and creature-overlay code, `spec_heart.md`) uses another drawer. Whether that drawer also takes
  the palette words in 16-bit mode is not checked. The engine still uses the remap for the heart, so
  a violet player's heart is still brown.
- **[U]** Other remapped landscape elements of Mode 2 and 90 would also need the palette words.
  Only Mode 29 (signs) was changed.
