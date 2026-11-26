# Visual-parity checklist

This document records what has actually been compared against the original
Cultures (2000) installation, what the evidence was, and what remains
unverified. It is a review aid, not a claim of parity: a clean build, a passing
test, a low pixel difference, or a plausible-looking capture does not by itself
establish visual parity.

All comparisons use a legally obtained installation at runtime. No original
asset, capture, or generated cache is stored in this repository; the local
diagnostic captures referenced below live under `test-tmp/`, which git ignores.

## How comparisons are produced

* The viewer opens directly in the focused three-menu presentation (Main Menu,
  Singleplayer, Tutorial); this was checked by launching `traditions --game PATH`
  and capturing its window (`test-tmp/default-launch.png`, title "Main menu",
  status "1/3 Main Screen [focused menus]"). `--gui-all-screens` restores the
  36-screen inspector. Both capture
  paths use the same composition, so the numbers below are unaffected by the mode.
* GUI screens are composed at their declared 800x600 resolution into a raylib
  render target and blitted once, matching the original display path. The GUI
  smoke capture uses an 840x770 window so the derived scale is exactly 1.0 and
  the capture is pixel-exact; other modes use 1280x900.
* Map captures use `--smoke-test map` with `--map-center X,Y` and `--map-zoom Z`
  to frame the campaign settlement instead of the whole-map default view.
* Smoke captures run with pointer hover disabled so hovered-control artwork does
  not vary between runs, and they draw no viewer chrome: the chrome band and hint
  line used to overlap the bottom rows of the composed GUI layer, which put
  non-game pixels into the compared images.
* The reference GUI capture is a 1920x1080 original screen downscaled with
  LANCZOS to 800x600; the current capture is cropped with NEAREST from the
  840x770 window. Normalised comparisons are diagnostic aids, and are never a
  reason to tune metrics, colours, state selection, or layout by eye.
* Comparisons can be repeated with `python tools/compare_captures.py`, which
  prints the mean absolute channel difference and the changed-pixel fraction
  overall and for named regions, and writes an `original | current | difference`
  strip. It reads only captures the caller produced; see `tools/README.md`.

### Recorded comparison (GUI `MP Network Screen`)

```sh
python tools/compare_captures.py test-tmp/gui-network-original-800.png     test-tmp/gui-network-hotspot.png     --region title:240,10,320,40 --region text:286,30,360,40     --region ornaments:60,60,680,120
```

Overall: mean absolute difference 5.59, 3.80% of pixels changed above 24.
Title plaque 10.89 (bright coverage 1477 original vs 1487 current), label text
10.41 (1225 vs 1236), ornaments 2.78 (20 vs 16). The residual is concentrated in
resampled edges and text antialiasing, not in colour or placement.

### Recorded comparison (Main Screen)

```sh
./bin/traditions.exe --game "$GAME" --smoke-test gui     --gui-screen "Main Screen" --gui-pointer 400,300
python tools/compare_captures.py test-tmp/original-main-800.png     test-tmp/gui-main-current.png --region title:240,10,320,40     --region viking:0,180,180,420 --out test-tmp/gui-main-comparison.png
```

Overall mean absolute difference 5.51, 3.58% of pixels changed above 24; title
plaque 10.45 (bright coverage 910 reference vs 923 current), Viking region 6.80
(2290 vs 2880). The reference is `test-tmp/original-after-escape.png` cropped to
its 1440x1080 game area and LANCZOS-scaled to 800x600.

### Recorded comparison (hovered control)

```sh
./bin/traditions.exe --game "$GAME" --smoke-test gui     --gui-screen "MP Network" --gui-pointer 75,439
python tools/compare_captures.py test-tmp/gui-network-original-800.png     test-tmp/gui-network-hover-current.png --region shield:0,380,220,220
```

With the pointer fixed inside `MainMenu Multi` (declared rectangle
46,405,59,68) the record is: overall mean absolute difference 5.48, shield
region 10.91 (bright coverage 641 reference vs 1341 current), Viking region 7.60.
The reference is a 1.8x LANCZOS downscale of a 1440x1080 game area while the
current capture is 1:1, so per-region differences are dominated by resampling and
edge softness rather than by artwork or placement. The Viking region difference
also shows the captured menu and the viewer use the same static Pause1 pose.

Moving the fixed pointer from `MainMenu Multi` to `MainMenu Credits`
(62,474,49,54) changes only those two controls: overall difference between the
two viewer captures is 0.28, the Multi region drops from 225 to 17 bright pixels
and the Credits region rises from 46 to 77. Hover routing is therefore
per-control; the original reference capture only ever shows `Multi` hovered, so
other controls' hover artwork is verified by routing, not by an original
capture.

## Reference sources investigated

* **Original in-game terrain capture** (supplied by the player, kept locally as
  `test-tmp/campaign-c1-01-original.png`, 1680x1080): the first campaign
  mission's settlement. Used for terrain, landscape and packed-sprite
  comparisons; see the in-game section below.
* **Original menu captures** (`test-tmp/original-*.png`, 1920x1080): each has a
  1440x1080 4:3 game area between black bars, i.e. a 1.8x display of the 800x600
  GUI. `original-after-escape.png` and `original-hover.png` show the Main Screen,
  `original-single-player*.png` the MP Network Screen, and `original-menu*.png`
  the intro/splash. These are the only original captures available locally.
* **Shipped `Manual.pdf`** (80 pages): character paintings, cover art, a
  map-like painted vignette, and high-resolution house cut-outs, but no in-game
  terrain or animation frames. `tools/extract_manual_images.py` repeats the
  extraction for another edition or language.
* **Shipped FMVs** (`data_fmv/intro.bik`, `extro.bik`): pre-rendered cinematics,
  not engine output, so they cannot validate terrain, transitions or animation
  cadence.

No original multi-frame animation capture exists locally, which is why the
animated-sequence row remains **Partial** rather than being tuned by eye.

## Checklist

| Area | Compared against the original | Result |
| --- | --- | --- |
| GUI background (`GUI\Graphics\Background.bmp`) | `MP Network Screen` | **Pass.** Mean RGB of flat rock/grass/sky regions agrees within 1-2 levels, which is the resampling error. |
| GUI title plaque (`Shield_Top`, sprite 16 of `gui_rahmen_packed.bmd`) | same screen | **Pass.** Renders as the authored brown wood with visible grain and dark border. |
| GUI text (`Font White`, `Font Multi`, `Font Outline`) | same screen | **Pass.** Measured glyph bounding boxes agree with the reference within one pixel (`286-639` vs `286-640`, `315-586` vs `316-586`) and coverage counts agree within 1.5%. |
| GUI ornaments (`MainDisplay`, sprites 1-15) | same screen, ordinary state | **Pass for colour and artwork.** All five declared bitmap buttons resolve to the shipped dark stone ornaments in the declared positions. |
| GUI hover artwork | same screen, per-control pointer hover | **Pass for artwork.** The hovered control draws the coloured figure artwork that the reference capture shows, and the installed five-id groups (7, 8, 9, 8, 7) fix ordinary, hover, pressed order. The reference capture is a *single* hovered control (the pointer rested on `MainMenu Multi`), so a capture with a different hovered control is still needed to compare routing for every control. |
| GUI layout tiling and insets | title text, Internet/Local buttons | **Pass for placement.** Baselines and horizontal centring match; nine-part tiling samples only real sprite pixels. |
| Static and animated Viking sequences | framing, proportions, timing | **Partial.** Bottom-origin placement, type 18/sprite 460 selection and 71 ms advancement are consistent with the original code, but no original animation frame sequence was captured for a frame-by-frame comparison. |
| Packed and masked sprites | `gui_rahmen_packed.bmd`, the in-game ship house, landscape libraries | **Pass for packed colour and placement.** The in-game ship house matches the original capture at the measured offset: sail mean absolute difference 13.18 with 71.8% of pixels within +/-16, hull 24.47, and GUI ornaments agree at 2.78. Row reconstruction, span advancement, encoding-2 shading and encoding-3 coverage are verified by synthetic tests. The masked shadow path is inspected only; no original capture isolates a shadow. |
| Palette/remap resolution | GUI style palettes and display palette | **Pass for the 16-bit path.** Style palettes resolve their own pixels directly, matching the original artwork. The weighted nearest-colour table is the 8-bit display quantisation and is deliberately not applied to this RGB renderer. |
| Fonts (`Font8/10/16/20/24`) | title and button text | **Pass for metrics and colour**; per-glyph kerning beyond the width-plus-one rule is not separately compared. |
| Landscape placements and frame ranges | all 51 supported maps | **Structural pass.** Every unique placement name resolves (7893 names, 0 unresolved). 6 `ambient wind`/`ambient water` elements declare empty libraries and are treated as sound-only ambient emitters, not missing artwork. Shadow ranges that point past their masked library are not clamped or borrowed: the shadow is skipped and `--check` counts `768 placed elements without installed shadow art` (0 out-of-range frame references); see the shadow-range analysis below. |
| Mission script objects (`StartPos`, `SetHouse`, `SetCreature`) | `data_m/c1_01_a.cif` and the settlement it places | **Structural pass for placement.** All 782 installed `SetHouse` placements resolve through `houses.cif`'s `TempLandscape` to a landscape element (0 unresolved), and all 8335 `SetCreature` placements resolve by job number to a declared `CreatureType` and a walk animation (0 unmapped, 0 unresolved); `c1_03`'s 21 Indian soldiers, spearmen and archers draw from `Base_Charakter_2_packed`, whose records start at bob 2800 (BMD header offset 4), and are drawn like everyone else. A `SetCreature` id is the `MasterJob` job number its `CreatureType` declares, animals included (`180` is `rabbit`); the earlier `100 + index` reading matched only because the animal block is declared in an order close to its job numbers (see `CULTURES_MISSION_FORMAT.md`). `--check` prints these counts. Houses and creatures are drawn with the same packed/shadow sprite rules as landscape placements, inside the shared depth order. No original settlement capture exists, so sprite selection, shadow frame and creature facing are inspected, not compared. |
| Terrain projection, transitions, landscape, elevation | `data_m/c1_01.map` (campaign 1, mission 01) against an original in-game screenshot | **Pass for composition and colour.** The settlement, coastline, water, dirt paths, cliffs, landscape placements and scripts line up with the original capture; local terrain windows agree in mean RGB (grass 98,86,43 vs 86,83,30; stone 81,81,29 vs 88,89,32; water 100,92,49 vs 99,95,53). The per-pixel differences near 40 were measured at the old 19/34 starting projection, before the engine switched to the original's in-game projection 14/32/1.2; at 14/32 the ship and houses match the capture at one offset (see below and `CULTURES_HOUSE_FORMAT.md`, "The original's grid"). The original shows authored mud/rock boundary strips and no uncovered cell margins, which resolves the earlier margin-wedge question: the dark strips in our render are the same authored transition art. Deterministic counters for the default view: `transitions drawn/matched=266/1129, unmatched=12336, ambiguous=65, unsupported=0` (measured at the old 19/34 projection; the counters are view-scoped now that terrain is culled, so they change with the projection). |
| List, palette-button and board content | `Beginner Scenarios`, campaign `Select Mission` | **Superseded by the campaign-menu pass below.** That entry described the engine before the singleplayer campaign menu pass. The Beginner Scenarios rows (installed `(for beginners)` texts in reference order), their highlight and the listbox scrollbar now render, and the campaign board paints a declared segment; the parchment map thumbnail, the runtime campaign marker and the campaign briefing caption remain runtime map/campaign data. See `In-scope screen checklist` for the measured state. |
| Shadows | packed 8-bit and 32-bit paths | **Partial.** Encoding-2 RGB halving matches the demonstrated 32-bit path; the 8-bit shadow CDF table is implemented for the remapping path but has no side-by-side capture. |

## Mission script rendering (campaign 1, mission 01)

`data_m/c1_01_a.cif` is the first campaign mission: `MapFile "C1_01.map"`,
`StartPos 0 222 128`, `SetHouse 0 "HEADQUARTER_SHIP_HOUSE" 222 128 1`, a stock
house at 210,124 and home houses at 207,114 and 214,140. The map file itself has
no ship, houses or settlers, which is why a landscape-only view of `c1_01.map`
does not resemble the game's opening scene. See `CULTURES_MISSION_FORMAT.md` for
the script and id rules.

The viewer now draws the scripted settlement:

* houses resolve `houses.cif` `TempLandscape` to a landscape element and draw
  that element's first packed frame and its shadow frame at the placement cell,
* creatures resolve `CreatureType` to `WalkType` to `WalkDataType`, take the
  vertical south animation (falling back to south-west, south-east, then any
  declared entry), and draw that animation's first frame with the type's
  `RemapName`; people instead wear a colour table of their own (see
  "Person colour tables" in `CULTURES_CDF_FORMAT.md`),
* every world object (landscape placement, house, creature) is sorted into one
  depth order by cell, so a house is occluded by trees in front of it exactly
  like the original world pass,
* the default camera uses `StartPos` when a mission is present.

Current counters for this mission: 14 scripted houses (0 unresolved),
242 scripted creatures (0 unresolved), 110 unmodelled script commands
(`AddHouseStock`, `SetMilestone`, ...) that are counted but not interpreted.

Current capture: `test-tmp/campaign-c1-01-mission-view.png`
(`--map-center` derived from `StartPos`, zoom 1.0).

### House employee signs

Each settler working in a house as a worker or carrier is shown by a small
post with a shield in front of the house, drawn in his player colour
(`house_signs.odin`; house draw 0x418aa3, signs from 0x418d1d). The art is the
landscape elements `sign01`-`sign03` (bobs 1-3 of `house_signs_packed`), with
their own `sign_Player01` remap replaced by `sign_playerNN` for the worker's
`PlayerColor` NN (0x42b74f). A carrier (job 17 or 60) shows the round shield, a
soldier (MasterType 128) the octagonal one, everyone else a heart on a plank.
The house type's `SignOffset dx dy` places them at
`(32·dx + 16·(dy odd), 14·dy)` from the house's draw origin, and several
shields stack upward 25 px apart. The original gives students and visitors no
sign and never draws `sign04`/`sign05`; the engine, by design, shows a student
the long shield (`sign04`) and a visitor the striped banner (`sign05`). At the start of Ragnarok – The Last Stand (`f_001`) the 16 scripted
workers give 12 hearts and 4 round shields (HQ, stock tent, both stock
houses), the same houses as the original's screenshot 74
(`test-tmp/game-last-stand-base.png`). The shields are coloured from the
table's palette words, as the original's 16-bit drawer does for Mode 29
(0x4060f1), not from its 8-bit remap. In Ice Age (`f_009`) the human's colour 5
therefore shows violet, like that faction's clothes. Through the remap it would
be dark red-brown (`docs/research/rendering/sign_colours.md`). Houses and their
goods overlays (Mode 2) take their RemapName's palette words the same way, which
keeps their stonework blue-grey as in screenshot 74. The
player colours themselves are the engine's own, deliberately unlike the original:
sixteen faction colours, none white (`faction_colours.odin`), picked by the
mission's `PlayerColor` (0-15). Signs, hearts and people's clothes all show the
faction's colour; the original draws hearts through the 8-bit remap, so its violet
player's hearts are dark red-brown. Creatures of no faction get the original white.
Animals stay on the 8-bit remap, as in the original. A dwelling that shows no
sign shows one animated family banner per family living there
(`signresident01`-`03`, 0x419166-0x419276), stacked 30 px apart in the house
owner's faction colour: plain for a single person, two linked rings for a
couple, the rings doubled for a couple with a child (manual p.26). The rings are
silver on every faction's cloth and gold on the white no-faction banner, chosen
for contrast; the original's are gold, or green on its orange table. Families come from the script's `SetCreatureHome` and
`SetCreaturePartner`, so only missions that set homes show banners at the start
(Kampagne 1 missions 1 and 3; `test-tmp/banners-c1_03_violet.png`).

### Fence rails

The fence posts are the only Mode 30 landscape elements, `fencepale1` and
`fencepale2` (bobs 80 and 81 of `misc_landscape`, one frame each). There is no
rail element or rail bob: the element draw routine draws the rails as lines
before the post's sprite (0x405b14 in 0x405a99; the same block at 0x4053fe in
0x405399). A post links to three neighbouring cells, tested in this order, when
that cell's landscape object is also Mode 30 (0x41ea96, any of the two pales):

- east, (x+1, y) (0x42405c);
- south-east, (x + (y&1), y+1) (0x423eda with 1);
- south-west, (x - 1 + (y&1), y+1) (0x423eda with 2).

So every link is drawn once, by its upper or left post, and the next post along
covers the rail's far end. For each link the routine draws six 1 px lines
(`0x48a600(x0, y0, x1, y1, colour)`) from the post's anchor A to the neighbour's
B, both lifted by 6 px (0x405b36) and B also by the height difference: A→B and
A-1→B-1 (bottom rail), A-8→B-8 and A-9→B-9 (top rail), A-8→B and A→B-8 (the
cross brace). The colour is the palette entry nearest RGB (70, 70, 70)
(0x4632d6-0x4632ed; the nearest-colour search 0x483a30 weights table bytes 2, 1,
0 by 29, 65, 15, the luma weights for red, green, blue if the table is in RGBQUAD
order), put through the cell's shade table. Walls (`wall_*`, Mode 0) are
pre-drawn segment bobs with no neighbour test.

The engine builds each placement's links once at map load
(`build_fence_links`) and draws the six lines as thin quads from a white texel
packed next to the posts (`draw_fence_rails`), ending at the neighbour post's
own anchor; the rail colour is not shaded by the cell's light, like the
engine's landscape sprites. Below The Last Stand's base the fence runs 67-72,134
east, then SE, E, SE, then east again (`SMOKE GAME last stand fence post` lines
in the smoke log), the same five-east, SE, E, SE pattern as the fence in the
original's screenshot 74. The rail rows match it pixel for pixel: rails 2 px
thick 8 px apart with the brace between, colour (63, 63, 63), which is the
original's (57, 60, 57) once its 16-bit (RGB565) display truncates it
(`test-tmp/game-last-stand-fence.png`, zoom 1.0;
normalised cross-correlation of a straight panel against screenshot 74 is 0.72
and of the diagonal step 0.60, the posts standing 32 px rather than 36 px apart
in the engine's 32/14 projection).

## Terrain investigation log (campaign 1, mission 01)

Every hypothesis below was tested and reverted when it did not reduce the
difference honestly; none was kept because it looked better by eye.

1. **Uncovered geometry between cells** — false. Rendering with a magenta clear
   colour and scanning the viewport found zero magenta pixels, so the
   projected terrain covers the screen.
2. **Disabled blending** — false. Source-alpha blending is required; disabling
   it dims the terrain correctly but is not what produces the edge wedges.
3. **Index-0 atlas margin keyed out** — false. Keying index 0 changed only 29
   pixels in the inspected region.
4. **Magenta key colour** — false. The atlas palette's black is index 0, and the
   inspected transition cell contains no magenta pixels at all.
5. **Overscan of 1.03** — reverted. It changed the frame by less than 3% and
   had no principled source.
6. **UV inset of 1.5 pixels** — reverted. It did not reduce the difference and
   is not evidenced by the atlas data.

7. **Terrain atlas cells have transparent margins** - false for the terrain
   atlases themselves: ``text_002.pcx`` cell 0 contains no index-zero pixels at
   all, and cell 1 contains only a few authored magenta dots. Palette index zero
   is keyed to alpha on upload, so the transition atlases' index-zero padding is
   transparent rather than an opaque black wedge.

Remaining open question: transition atlases contain authored near-black and mud
strips along cell boundaries, and the viewer draws them. A pixel probe shows
those dark regions are authored art, not uncovered background, so coverage is
complete; whether the original draws the same strips at the same place cannot be
decided from the assets alone. One original in-game terrain frame is required.

## Landscape shadow-range analysis

`--check` reports 768 landscape declarations whose shadow frame range exceeds
the sprites in their masked library. All of them have
`FirstShadowBob == FirstBob` with a masked library shorter than the packed one:

| Element(s) | Masked library | Sprites |
| --- | --- | --- |
| `fire`, `fire2`, `fire3`, `fire_blue`, `fire2_blue`, `fire_big`, `fire_big_blue` | `house_smoke_masked` | 24 |
| `reed 02a`-`05b` (8 elements) | `steed_greens_masked` | 19 |
| `Rock_mountain_01`-`03` | `steed_objekte_masked` | 86 |
| `good_cadaver_bison_05` | `animal_bison_masked` | 100 |
| `potter pottery` | `house_potter_house_masked` | 1 |

18,097 of 1,445,634 placements are affected and only 220 are building
placements. Two readings remain possible: the packed frame number is written
into `FirstShadowBob` by design, or the shadow artwork genuinely stops earlier
and the original clamps or skips. The viewer keeps the references visible and
never clamps them; empty masked libraries mean "no shadow art" rather than an
overflow, and `--check` lists the references explicitly.

### Recorded comparison (scenario list and campaign select)

Two further original captures were supplied: the `Beginner Scenarios` screen and
the campaign `Select Mission` screen (both 1920x1080 with a 1440x1080 game area,
cropped and scaled to 800x600 for comparison).

```sh
./bin/traditions.exe --game "$GAME" --smoke-test gui     --gui-screen "Select Easy Map" --gui-pointer 700,300
./bin/traditions.exe --game "$GAME" --smoke-test gui     --gui-screen "Select Campaign" --gui-pointer 700,300
python tools/compare_captures.py test-tmp/gui-easy-map-original-800.png     test-tmp/gui-easy-map-current.png --region title:250,0,374,76     --region list:220,120,420,350
python tools/compare_captures.py test-tmp/gui-campaign-original-800.png     test-tmp/gui-campaign-current.png --region title:250,0,374,76     --region board:167,0,545,479
```

`Beginner Scenarios`: this was the engine state before the campaign-menu pass
(overall 15.58; title 14.30, bright 2269 vs 2259). The list region differed then
(10.60) because no rows, scrollbar or map thumbnail were drawn. The campaign-menu
pass below now draws the installed beginner rows, the selected-row highlight and
the listbox scrollbar, and the engraved map thumbnail inside the parchment comes
from that map's own preview picture (`data_m\<map>.pcx`).

`Select Mission`: overall 48.27; the title matches (13.75, bright 1937 vs 1935),
while the board region differs (62.70, bright 11190 vs 1976) because the original
draws the campaign map painting, its marker and a wrapped briefing caption. The
`GUI_PALETTEBUTTON` board rectangle is parsed and validated but its content is
campaign data, so neither the painting nor the caption is reproduced.

## In-game terrain capture (campaign 1, mission 01)

The player supplied one original in-game screenshot of the first campaign
mission, kept locally as `test-tmp/campaign-c1-01-original.png` (not committed).
It shows the same settlement as the viewer: ship house, stock house, home
houses, dock, Vikings, the water inlet and the grass/dirt/rock terrain.

Alignment was measured, not guessed: the ship's sail is 103x86 pixels in both
images, so the original's world zoom equals the viewer's 1.0, and matching the
ship (normalised cross-correlation 0.757) puts the viewer content at offset
(343,95) inside the original.

```sh
python tools/compare_captures.py test-tmp/campaign-c1-01-original.png     test-tmp/campaign-c1-01-mission-view.png --current-offset 343,95     --region sail:570,345,120,100 --region hull:640,430,160,90
```

The ship sprite agrees closely: sail mean absolute difference 13.18 with 71.8%
of pixels within +/-16, hull 24.47 (dark, detail-dense art). That is the first
comparison of a packed, palette-resolved BMD sprite against an original in-game
render rather than against the GUI.

Terrain in local windows agrees in mean colour but not per pixel:

| Window | Original mean RGB | Viewer mean RGB | Mean abs difference |
| --- | --- | --- | --- |
| grass near ship | 98,86,43 | 86,83,30 | 43.5 |
| stone below ship | 81,81,29 | 88,89,32 | 38.3 |
| water east | 100,92,49 | 99,95,53 | 42.9 |
| dirt west | 78,79,17 | 100,91,31 | 39.8 |

The per-pixel differences come from geometry, not from art: the original's map
looked slightly squashed, which displaced high-frequency terrain texture by a
few pixels even though the palette-resolved colours agree. That squash was
first kept as a user-approved exception (68x38 base projection). It turned out
to be the original's in-game projection (14 px per placement row, 32 px per
cell, vertices 64x28), which the game switches to whenever a map opens; the
engine now uses it (see `CULTURES_HOUSE_FORMAT.md`, "The original's grid"). The
measurements above and the (343,95) offset predate that change.

At 14/32 the game smoke's plain capture of the ship settlement
(`test-tmp/game-c1-01-base.png`, zoom 1.0 on cell 222,128) lines up with the
original capture at one offset for every object tested: (583,245), normalised
cross-correlation 0.985 for the ship, 0.952 for the house at the left edge and
0.923 for the stock house. The pier is the exception, matching 4 px lower in the
original (0.52); the engine still lifts objects by the nearest vertex's height,
whereas the original interpolates it (`0x41ce00`).

The capture also settles the earlier margin question: the original shows
authored mud and rock boundary strips along cell edges and no uncovered black
margins, so drawing the transition atlas art is correct; our dark strips are
that same authored art.

## Known visual differences that remain

* The reference GUI capture has one hovered control. Viewer captures are
  ordinary-state unless a pointer rests on a control (interactive) or an
  inspection state is forced with the `S` key.
* Style palette records are now selected per control state (Campaign declares
  distinct ordinary, mouse-over and pressed palettes; MainDisplay, Shield_Top,
  Arrow, Box and the Font styles repeat one file). The hovered control's
  palette has not been compared against an original hover capture.
* The `MoorH` custom field is a compiled cursor hotspot, not menu artwork: the
  executable maps that resource name to `data_l\MouseMH.cur` and feeds the
  resolved figure into the cursor object. No original menu capture shows a
  figure in its 92x81 region, and the viewer no longer paints one; the region
  still participates in pointer hover. After this correction the region's mean
  RGB agrees with the reference (about 50,75,66 versus 48,74,64) instead of
  showing a large light-grey figure.
* The Back arrow renders with the declared `Arrow` palette and sprite, but its
  exact state selection has not been compared against an original hover/press
  transition.
* Mission objects are static: no build animation, walking, facing changes or
  settlement state is simulated, and the creature frame is the first frame of
  its standing walk animation rather than a settled idle pose.
* Resolved: the "vertical squash" was the original's in-game projection 14/32/1.2
  (vertices 64x28), which the engine now uses instead of the 68x38 starting
  value; see `CULTURES_HOUSE_FORMAT.md`, "The original's grid". Terrain colour
  and composition match the supplied in-game capture, and there are no uncovered
  cell margins.
* Scenario list rows are drawn from the installed `data_m\*txt.cif` texts: the
  Beginner Scenarios list is exactly the installed rows whose declared name
  carries the `(for beginners)` marker (`f_003`, `f_005`, `f_008`, `f_010`,
  `f_011`), ordered by name. The original list membership is therefore derived
  from installed data, not compiled into the executable. The campaign board's
  paintings, its marker and the wrapped briefing caption come from runtime
  campaign state (the original chooses the active campaign segment); the viewer
  shows one declared segment at a time as explicit inspection state.
* Landscape animation now uses the same 71 ms animation clock as the GUI
  sequences instead of an arbitrary 8 Hz cadence, and map smoke captures pin
  that clock so they are byte-identical between runs; the original landscape
  cadence has not been measured against a capture.
* Derived remap tables have no side-by-side capture; the sprite inspector shows
  remap results but the original derived-remap visuals are not compared.

## Singleplayer campaign menu pass

This pass narrows the target to the singleplayer campaign menu and replaces the
original glyph faces with raylib's built-in default font.

* Font substitution: menu text is drawn with raylib's default font. The declared
  control font name still supplies the pixel size (`Papyrus20_NoBackground` ->
  20), sizes stay on multiples of ten like the viewer chrome (`Papyrus8` -> 10,
  `Papyrus16` -> 20, the `Headline` plaque face -> 30), and labels are centred
  vertically inside their declared control rectangle (a 60 px-high menu button
  puts its label top at +23, matching the reference rows; the title plaque's
  heading starts at the same y as the reference heading). Centring uses the
  glyph ink rather than raylib's padded text box, because centring the box
  leaves the plaque heading visibly low. The layout's common text origin (the
  sprite-less `BOB_UP_LEFT` inset) encoded the original FNT ascent and is not
  added, since raylib's font supplies its own vertical metrics. Glyph shapes,
  letter spacing and the original faces' baked shading are therefore not
  reproduced, and text-shape differences in the comparisons below are expected
  rather than defects.
* Text colour follows the reference artwork: white fill with a grey outline for
  ordinary labels and list rows, the orange ramp for the selected row, and the
  declared `Font Outline` pass drawn as an outline colour under the fill. The
  listbox's declared `Default` palette ramps from light edges to dark cores for
  graphics shading, which inverts text, so list rows resolve through the
  `Font White` / `Font Orange` ramps that every text control on the screen
  declares.
* Bitmap-button artwork is centred in its declared rectangle: the ordinary
  sprite is smaller than the rect while the pressed sprite fills it, so centring
  keeps every state on the same plaque (measured +5,+5 offsets otherwise). The
  shield ornaments now match the reference plaque positions.
* The campaign board is drawn from `Gui_Campaign1_packed.bmd` sprite 1 through
  the palette its segment buttons declare (`Campaign`), so the authored parchment
  is no longer recoloured by the field's own `Default` style. Full-board artwork
  is anchored at the declared origin rather than centred in its rectangle:
  template matching put the reference board at 167 (the declared x) and the
  centred version 3 px right, and anchoring at the origin moved the board region
  from 12.57 to 6.85 (matching ncc 0.922 at offset 0,0). Smaller custom fields
  keep centring their artwork in the rectangle, and template matching confirms
  the title plaque, list and header panel land at zero offset on both screens.

### In-scope screen checklist

| Screen | Declared content rendered | Comparison | Status |
| --- | --- | --- | --- |
| Singleplayer | background, Viking, title plaque, six menu buttons with hover/pressed artwork, shield ornaments, tooltip field | measured against the supplied capture (7.47 / 5.52%, title 29.93) | layout and artwork match; text shapes differ by design |
| Select Campaign | title plaque, parchment board, one declared segment painting, six menu buttons, shield ornaments, back arrow | measured (6.12 / 4.14%, board 6.85) | layout, board artwork and palette match; the runtime marker and briefing caption are recorded as runtime state, not drawn |
| Beginner Scenarios / Select Easy Map | title plaque, parchment header panel with the selected map's preview picture and name, five installed beginner rows, selected-row highlight, listbox scrollbar, tooltip field, menu buttons | measured (10.34 / 8.68%, header 10.85) | rows, order, names, previews, colours and pitch match; substituted glyphs are wider than the original face |
| Load Game | background, Viking, title plaque, save-slot controls, menu buttons | no supplied capture | renders with zero unresolved references; uncompared |
| Single Highscore | background, Viking, title plaque, highscore field/controls, menu buttons | no supplied capture | renders with zero unresolved references; uncompared |
| Single Tutorial | background, Viking, title plaque, parchment panel with Tutorial 1's preview and name, four tutorial rows, scrollbar, menu buttons | measured (6.62 / 4.92%, list 4.60, header 9.21) | rows, names, preview and pitch match the supplied captures |

### Per-region numbers

Regions are the same on every screen so the values stay comparable: title
`250,0,374,76`; shield `0,380,230,220`; board `167,0,545,479`; list
`220,120,420,350`; header panel `0,0,219,196`.

| Screen | Overall | Changed > 24 | Title | Shield | Board | List | Header |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Singleplayer | 6.95 | 5.07% | - | - | - | - | - |
| Select Campaign | inspector only since the game pivot | | | | | | |
| Beginner Scenarios | 9.14 | 7.05% | - | - | - | - | - |
| Main Menu | 6.37 | 4.77% | - | - | - | - | - |
| Tutorial | 5.97 | 4.27% | - | - | - | - | - |

Two residuals are structural rather than placement errors. The title region is
worst on every screen because raylib's face is thicker and brighter than the
original outlined face, and because the reference is a downscaled capture whose
text peaks near 181 rather than 255 (the reference list region holds one pixel
above the tool's brightness threshold while the native capture holds thousands).
The Beginner Scenarios header panel used to be the worst region because the
engraved map was missing; it now draws that map's own preview picture, which took
the header region from 32.99 to 10.85 and the screen from 12.39 to 10.34.

The plaque palette was checked rather than assumed: rendering
`gui_rahmen_packed.bmd` sprite 16 through the palettes reachable from the screen
gives `Shield_Top` (the declared style) as the closest to the reference crop
(mean absolute difference 40.26, against 50.47 for `Arrow`, 69.97 for `Campaign`,
77.02 for `Default Grey80`, 87.18 for `MapBox` and 101.64 for `Default White`).

Label positions were checked against the captures directly: menu button rows sit
at the same y as the reference rows (button top + 23), the Beginner Scenarios
rows keep the reference 30 px pitch, and the plaque headings start at the same y
as the reference heading (both ink bands begin at y 19-20) while their ink is
shorter because of the substituted face. The plaque title region still scores
worst because raylib's default face is thicker than the original outlined face;
that is the documented font substitution, not a placement error.

The listbox scrollbar is not a declared control. The original list routine draws
it from the shared GUI library, whose vertical track (`gui_rahmen_packed.bmd`
sprite 39, 7x319) and thumb (sprite 40, 6x150) match the line and grip visible
beside the installed list; the viewer draws those sprites 17 px right of the
declared list rectangle with the thumb length following the visible fraction.
Because the reference captures are downscaled from the game's 1440-wide output,
a 1-2 px scrollbar cannot be measured there; this placement is inferred from the
matching artwork geometry and is recorded as such rather than claimed exact.

The tooltip/briefing field is filled at runtime by the original: it shows the
description of the hovered scenario row. The viewer follows that rule (hover the
pointer over a row to see its description), and captures without the pointer over
the list show no tooltip text, matching the reference. The campaign screen's own
briefing caption is still open: the caption in the supplied Select Mission
capture ("Greenland. Before the ship can put to sea...") does not appear in any
installed `data_m/c1_txt/c1_fhll/text_*.txt` briefing body: every entry of
`data_l/data.lib`, `data_l/data_m.lib` and `data_l/data_v.lib` was scanned for
the strings `Greenland` and `efore the ship`, the executable was scanned for
`Greenland`, and the two on-disk state files (`Save/campaign.cif`,
`Save/save0000.sav`) were scanned for both phrases, all with no match. The
mission scripts still carry 2678 commands the reader does not model, which is the
most likely remaining place the caption is set from. The caption therefore comes from state the
installation does not expose as a readable text file (campaign progress or a
localised resource not present here), and it is recorded as an open, unresolved
data source rather than guessed.

Each declared campaign segment paints its own board fragment:
`--campaign-segment 0..12` writes a distinct capture for every segment (checked by
digest), all with `unresolved=0`. The original accumulates the fragments that
campaign progress has revealed, so the supplied capture shows more of the map
than a fresh campaign; the viewer therefore paints exactly one declared segment
as inspection state and never infers which segments are unlocked.

The parchment header panel at the top-left of the Beginner Scenarios, Tutorial and
campaign screens is declared artwork (`gui_rahmen_packed.bmd` sprite 22 through the
`MapBox` palette). Inside it the viewer draws the selected map's own preview
picture, `data_m\<map>.pcx` (175x130, exactly the declared Map Pic rectangle), and
the selected map's name bottom-aligned in the Map Info field, matching the
supplied captures. Row names are drawn with runs of whitespace collapsed, because
the installed texts carry doubled spaces ("Bone Valley  (for beginners)") that the
reference rows show as one.

The campaign marker (`GUI_FIELD_CUSTOM "Campaign Icon"`, sprite 15) is declared
but not drawn: its rectangle is only an anchor, and the original places the
marker on the mission the campaign has reached. Drawing it at the anchor adds a
white marker the reference capture does not show, so the viewer leaves it out
instead of inventing a position; the marker position stays runtime progress.

Known deltas still open in this pass: the campaign board's runtime segment marker
and briefing caption.
They stay in the campaign-menu-content task and are not claimed as matched yet.

### Row-selection evidence

`--scenario-row 0..4` selects each of the five installed beginner rows and writes
different captures; indices beyond the filtered list (20, 68) clamp to the last
visible row instead of scrolling past it, and `gui_listbox_first_row` is covered
by a synthetic test so a list longer than the visible rows scrolls the selection
into view.

### Screenshots 53-65 (Main Menu, Singleplayer, Tutorial)

The supplied capture set also contains the Main Menu (53-57), the Singleplayer
submenu (58) and the Tutorial screen (59-65). Cropping the game area
(240,0-1680,1080) and resizing to 800x600 gives the same comparison basis:

| Screen | Source shots | Overall | Changed > 24 | List region |
| --- | --- | --- | --- | --- |
| Main Menu | 53-57 | 6.89 | 5.22% | - |
| Singleplayer | 58 | 7.47 | 5.52% | 9.08 (buttons area) |
| Tutorial | 59-65 | 6.62 | 4.92% | 4.60 |

The Tutorial screen was the one screen still drawing the wrong list: its listbox
now lists the installed tutorial texts (`data_m\i_00N_txt.cif` -> "Tutorial 1" to
"Tutorial 4"), which took its list region from 12.6 to 4.60 and the screen from
12.36 to 9.09. Row tops match the reference exactly (169/204/239, 35 px pitch,
"Tutorial 1" selected in orange). Listbox rows therefore follow the map family the
screen belongs to: beginner texts for the Easy Map screen, tutorial texts for the
Tutorial screen, every installed text otherwise.

Remaining differences on these screens: the small arrow caps the original draws at
the ends of the list scrollbar (no declared artwork matches them; the track and
thumb are drawn) and the substituted glyph shapes. The parchment preview pictures
and the map names now match the captures (header regions 9.21 and 10.85; screens
6.62 and 10.34).

### Connected menu flow

`--smoke-test menus` drives Main -> Singleplayer -> Tutorial -> back -> back through
the declared action ids and writes `test-tmp/menu-flow-1..5.png` (Main, Singleplayer,
Tutorial, Singleplayer, Main); repeated runs are byte-identical. With the real mouse
on the running app, clicking "Single Player" reached `2/3 Singleplayer Screen`,
"Tutorial" reached `3/3 Single Tutorial Screen`, and two Back clicks returned to
Singleplayer and then Main (captured in `test-tmp/flow-live-*.png`). Hover artwork
was confirmed live (pointer over the Credits ornament changed only that rectangle),
and the pressed artwork is confirmed by the deterministic state captures
(`--gui-state 1` vs `--gui-state 2` differ by 33.91 mean absolute difference inside
the ornament rectangle, and 13.59 inside the Tutorial screen's Back arrow) plus the
unit test for `gui_control_state_for_pointer(..., pressed = true)`. The flow smoke
also leaves an idle/pressed capture pair (`menu-tutorial-idle.png`/`menu-press.png`),
but raylib's screenshot reads the previously presented frame, so those files are
inspection aids rather than an automated assertion.

### List hover and selection (screenshots 64 and 65)

Screenshot 64 shows the pointer hovering "Tutorial 4" while "Tutorial 1" is
selected: the hovered row keeps the white fill but its outline turns red, the
selected row is orange, the rest keep the grey outline. The same treatment applies
to every menu label (`GUI_BUTTON`): hovering "Single Player" on the Main Menu or
"Tutorial" on the Singleplayer menu changes 664 outline pixels to the red tone and
none without the pointer.
Screenshot 65 shows the same screen after clicking "Tutorial 4": the orange
selection moves to Tutorial 4 and the parchment panel shows Tutorial 4's own map
preview. The viewer now matches both states: rows resolve through the white/grey, white/red-outline and orange ramps
(`GUI_LISTBOX_FONT_STYLE`, `GUI_LISTBOX_HOVER_FONT_STYLE` + `GUI_LISTBOX_HOVER_OUTLINE`,
`GUI_LISTBOX_SELECTED_FONT_STYLE`), a click inside the listbox moves the selection,
and the preview and name follow it (preview region changes by 57.26 mean absolute
difference between Tutorial 1 and Tutorial 4, and the hover capture shows the hovered
row's outline in the red font tone (`Palette_Font_Red` entry 60 = 126,0,0) over the
white fill).

### New Scenario (Select Map)

The Singleplayer menu's "New Scenario" control (id 109) opens the declared Select Map
screen in the game presentation, listing the twelve free scenarios declared in
`mvp/freeplay/` (Ragnarok - The Last Stand, Between the Lines, Death Valley, The Last
Bastion, Heirs of Vinland, Thieves in snow, Lokis Revenge, Invasion, Ice Age, Bone
Valley, Niagara, Unlimited Expansion), each with its installed map (`f_001`..`f_012`)
and preview. Starting the first row loads `f_001` (32 houses, 119 creatures). No
supplied capture covers this screen, so it is inspected rather than compared.

### Beginner Scenarios (screenshot 40)

The Beginner Scenarios screen is now part of the game presentation: the
Singleplayer menu's "For beginners" control (id 111) opens it, it renders without
inspector chrome at 800x600, and its five rows come from `mvp/scenarios/` (Bone
Valley, Death Valley, Heirs of Vinland, Niagara, The Vikings are coming!), each
declaring the installed map (`f_010`, `f_003`, `f_005`, `f_011`, `f_008`) and its own
preview. Row text starts at the declared list top and the selected row's ink lands at
y 123-142 against the reference's 124-141; starting a row loads its map (Bone Valley:
60 houses, 637 creatures).

### Tutorial previews (screenshots 59-65)

Every tutorial row shows the tutorial family's preview picture
(`data_m/i_001.pcx`): the installed data contains only that one preview for the
family, tutorials 2 and 4 reuse the maps of 1 and 3 (`i_002.cif -> I_001.map`,
`i_004.cif -> I_003.map`), and screenshot 65 (Tutorial 4 selected) shows the same
two-island parchment as Tutorial 1. The viewer therefore reads each row's mission script
(`<row>_txt.cif` -> `<row>.cif`) and uses its declared `MapPicture`, so the tutorial
rows all resolve to `data_m/I_001.pcx` and other families to their own declared
picture (`f_010_e.cif` -> `data_m/F_010.pcx`); rows whose script has no
`MapPicture` fall back to `<map>.pcx`.

### Minimal game session

The Tutorial menu now starts a real mission instead of only highlighting a row:
`--smoke-test game` selects the Tutorial screen, requests the start of row 0 and
prints `SMOKE GAME map=data_m/i_001.map houses=1 creatures=79`, then returns with
`SMOKE GAME menu ok screen=Single Tutorial Screen` and writes
`test-tmp/game-start.png`. That capture shows the tutorial's coastline, the viking
ship that the mission places as a house, villagers, sheep and trees – the same
terrain, landscape and mission rendering the map inspector produces, without the
inspector HUD.

### Verification environment note

Windows verification is run on every change. Linux was verified with the WSL
toolchain (Odin 2026-11a) at commit `3f20589`: `odin build src -out:bin/traditions-linux`,
`--check` (exit 0, same counters as Windows) and `--smoke-test menus`
(`SMOKE MENUS ok transitions=4`). The two commits after that (`97298f5` and its
documentation) touch only `src/cultures/*.odin` GUI code and docs — `git diff
3f20589..HEAD -- src` adds no imports, build tags or platform branches — but they
have not been re-run on Linux because the WSL distribution disappeared from this
machine mid-session (`wsl -l -v` reports no installed distributions) and Docker is
not available. That gap is recorded rather than claimed as verified.

### Artwork-state and hover evidence

`--gui-state 0..4` on the Singleplayer screen writes five distinct captures, which
exercise the per-state artwork and palette tables end to end. A fixed pointer over
a bitmap button (`MP Network`, pointer 75,435) changes the capture, so hover
selection resolves the hover sprite and its `MouseOver` palette. On the
Singleplayer screen a pointer over the shield ornament (75,439) changes only that
control's rectangle (17.78 mean difference inside `46,405,59,68`, 0.15 over the
whole screen), which shows the hover state is routed to the control under the
pointer instead of repainting the screen. Repeated captures of the same screen are
byte-identical, so the recorded numbers are reproducible. The Singleplayer
screen's text buttons do not change with the pointer: their artwork is text only
(style `Default` -> `Font Multi`), and no supplied capture shows how the original
recolours a hovered text button, so no hover colour is invented for them.

### Build and verification commands (this pass)

```sh
odin test src/cultures
odin build src -collection:traditions=src -out:bin/traditions.exe -o:speed
./bin/traditions.exe --game <path> --check
./bin/traditions.exe --game <path> --smoke-test map
./bin/traditions.exe --game <path> --smoke-test sprites
./bin/traditions.exe --game <path> --smoke-test gui
./bin/traditions.exe --game <path> --smoke-test gui --gui-screen "Select Campaign"
./bin/traditions.exe --game <path> --smoke-test gui --gui-all-screens
```

Recorded on Windows (host) and Linux (WSL, `odin build` + `--check`):

| Check | Result |
| --- | --- |
| `odin test src/cultures` | 98 tests pass |
| optimised build | succeeds (Windows and Linux) |
| `--check` | exits 0; GUI 36 screens/565 controls/25 layouts/60 sprite parts/208 palette references; maps 51 supported, 8 unsupported, 0 corrupt; missions 29 scripts, 0 unresolved houses/creatures |
| `--smoke-test map` | exits 0; transitions drawn/matched 490/561, unmatched 3598, ambiguous 38, unsupported 0 (re-measured when transition lookups became limited to visible triangle sides; the counters are view-scoped) |
| `--smoke-test sprites` | exits 0 |
| `--smoke-test gui` | exits 0; all 36 screens report `unresolved=0` |
| missing `--game` | exits 2 |
| invalid `--game` path | exits 1 with a diagnostic |
| malformed `--map-center`, `--map-zoom`, `--gui-state`, `--gui-pointer`, `--campaign-segment`, `--scenario-row` | exit 2 (each checked individually) |
| `--campaign-segment 0..12`, `--scenario-row 0..4` | distinct captures; larger row indices clamp to the last visible row |

macOS is out of scope for this pass at the user's direction: no macOS host is
available, the pinned `macos-latest` CI job has never run because publishing the
repository is not approved, and the user directed that it be dropped. The Windows
and Linux results above are the verification basis for this pass; nothing here
claims macOS parity or macOS build success.

## Final review (singleplayer campaign menu pass)

| Criterion | Evidence | Status |
| --- | --- | --- |
| Screenshots 53-65 (Main Menu, Singleplayer, Tutorial) | measured 6.89 / 7.47 / 9.09 with the tutorial list at 4.60; tutorial rows 169/204/239 (35 px) | met |
| Native builds and tests on the host, Linux build plus `--check` reproduce the counters | `odin test src/cultures` 98 tests pass; optimised Windows build; WSL Linux build; both `--check` runs print the same GUI/map/mission counters | met |
| Readers keep strict synthetic tests and corpus diagnostics | tests cover archive, PCX, BMP, packed/masked BMD, FNT, GUI/layout CIF, language tables, maps, animations, remaps, terrain; `--check` reports supported, unsupported and corrupt counts | met |
| Interactive viewer shows the in-scope screens, navigates, cycles segments, moves rows with listbox scrolling | Left/Right screens, Tab segment, Up/Down row; `--campaign-segment 0..12` and `--scenario-row 0..4` write distinct clamped captures; `gui_listbox_first_row` is unit-tested | met |
| Draws from installation palettes/remaps, layout artwork, background and Viking; all text from raylib's default font | per-state palettes and hover sprites verified by capture; no FNT glyphs are drawn for menu text | met |
| Nonzero exit without `--game` or with an invalid installation | exit 2 without `--game`; exit 1 for an invalid path; 2 for malformed options | met |
| `--check` reports counts, unsupported variants and corrupt entries precisely | GUI 36 screens/565 controls/25 layouts/60 sprite parts/208 palette references; maps 51 supported, 8 unsupported, 0 corrupt; missions 29 scripts with 0 unresolved houses/creatures | met |
| Parity checklist with measured overall and per-region results, substitution stated, runtime content stated | per-screen and per-region tables above; raylib-font substitution documented; board segments, marker and caption labelled runtime state | met |
| Every listed difference carries an explicit reason | title/list residuals: substituted face and downscaled reference; header panel: runtime map image; marker and caption: runtime state; none is claimed as parity | met |
| macOS | dropped at the user's direction for this pass | out of scope |
| Focused menu mode | the app opens on the focused menus (verified by launching it and capturing the window: "Main menu", 1/3 Main Screen [focused menus]); `initial_viewer_mode` is unit-tested; `--gui-all-screens` restores 36/36 screens; separators ignored in `--gui-screen` filters | met |

Runtime-state items, recorded rather than guessed, as the objective allows:

1. The Select Mission briefing caption. Its text is not present in any readable
   installed file, so the viewer draws no campaign caption; the listbox tooltip
   (hovered scenario description) is the only caption the viewer fills, and it is
   drawn from installed scenario data.
2. The campaign marker position, which depends on campaign progress. The marker
   artwork is declared (sprite 15) but the viewer does not draw it, because the
   declared rectangle is only an anchor and the reference capture shows no marker
   there.

## Review rule

Before the visual-parity checklist can be called complete:

1. Each row marked **Partial** or **Blocked** needs a concrete comparison that
   is described here, with the capture and the reasoning.
2. Any deliberate difference needs a documented, user-approved exception. A
   difference that is merely unverified is not an exception.
3. Passing builds, tests, smoke runs, and zero unresolved references are
   prerequisites, not evidence of parity.
