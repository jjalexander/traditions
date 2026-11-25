# Cultures (2000) combat: animation and graphics

This is read-only research for traditions. The addresses are Cultures.exe virtual addresses (GOG build, image base 0x400000), read from the disassembly (scratch analysis, not kept).

**Tags**

- **[V]** verified in code
- **[D]** read from installed data
- **[M p.N]** manual page
- **[I]** inferred; the code does not settle it

**Sources**

- Animation CIF line numbers refer to the text dump of `z_animation_descriptions.cif` (scratch analysis, not kept).
- The real per-frame bob, size and hotspot dumps, made with the repo's readers, are at (scratch analysis, not kept) (all attack, wait and walk sets, with head and cap art presence). Note: its `mode=0` column comes from the repo parser's wrong default (section 8), not from the data.
- Sprite contact sheets of the spears, dust, arrows (bobs 0..87) and of the hearts and blood splat (bobs 100..160): (scratch analysis, not kept).
- Skeleton frames (sprites 250..262, with their sizes) and the skeleton contact sheet: (scratch analysis, not kept).
- Sibling reports in this folder: `behaviour.md`, `damage.md`, `ranged.md`, `orders.md`. This file reuses their offsets and corrects them where noted (section 10).

Units: **1 sim tick = 83 ms** (0x41b7b4, `timeGetTime` step 0x53). "ms" below means real milliseconds from `timeGetTime`.

---

## 0. Summary (what an implementation needs)

| Item | Rule | Evidence |
|---|---|---|
| Frame clock | `ticks_per_frame = max(1, 12 / Speed)`. Every combat animation has Speed 12, so **1 frame per sim tick** | [V] 0x401c77 → 0x401000; stepper 0x414b5d. [D] all attack sets have `Speed 12`. |
| Loop vs once | AnimationType `Mode` defaults to **1** (play once, hold the last frame). Only `Mode 0` loops. Attack sets and the Viking soldier wait sets have no `Mode` line, so they **play once** | [V] parser default 0x4019c5 `mov word [esi+0x32],1`; stepper 0x414b97 (`Mode == 0` → wrap to frame 0, otherwise state 2 and keep the last frame). |
| Start timing | The brain requests the animation in tick T (frame 0 is shown from T). Frame f is entered in tick T+f. The animation ends in tick T+Frames and the brain runs again in that same tick | [V] creature update 0x4118dd: anim tick 0x413d74 runs before the brain 0x45a4e4; the request is started at 0x411afc → 0x413fee; 0x41418b steps first, then fires events. |
| When the blow lands | On entry to the frame that carries the event: swordsman frame **9** of 11 (code 134), spearman frame **2** of 9 (code 136), archer arrow release frame **8** of 26 (code 135) | [D] CIF Event lines; [V] 0x41418b → 0x414bb2 / 0x414bef fire the events of the frame just entered (tick-in-frame == 0). |
| Frame-0 events | Never fire on a fresh play-once animation; they fire only when a `Mode 0` animation wraps | [V] 0x41418b calls the stepper before the event query. |
| Bob of frame f | `BobOffset + Bobs[f]` in `BobLibrary`. Shadow: the same index + `ShadowBobOffset` in `ShadowBobLibrary`. Head and cap: the **same bob index** in `Overlay_Head_NN` / `Overlay_Cap_NN` | [V] 0x401ad4 (Bobs stored with BobOffset added), 0x414ca9, 0x414ce1, 0x413c51 / 0x413671.. |
| Attack direction | One of 6 sectors from `atan2` on doubled-x hex coordinates (section 3.1). Separately, the slot lookup maps a vertical facing (N, S) to the NE and SW animation | [V] 0x423d6c; slot lookup 0x402e12. |
| Turning before a swing | One 60° step per **4 ticks** (`TurnSpeed 64`: the accumulator gains 64 per tick and steps at 256). Each step shows the walk animation of the new direction | [V] 0x45321e → 0x414615 → 0x414082 → 0x41733b / 0x417370; 0x4140c2. |
| Hit reaction (victim) | No body animation. A **blood splat** particle and a **head/cap dip** (head and cap layers drawn up to 4 px lower for 12 ticks). "ManHit" sound if damage > 6. No recoil, stagger or knockback | [V] 0x45bd82..0x45bdee, 0x4130ea, draw 0x4137e8..0x41380d. |
| Blood | Particle type 3. It lasts **2000 ms** of real time (render-frame deltas, each clamped to 200 ms) and shows `particles_packed` bob `140 + min(23, int((1 - remaining/2000) * 24))`, drawn 4 px above the victim's ground point, remapped with the **victim player's** colour table, translucent (alpha 0x80) in draw modes 2 and 4. The splat art is bobs 140..159; 160 is empty; 161..163 were not dumped | [V] 0x431f55, 0x430e4e, 0x4313b2..0x43146b; [D] sprite dump 0..160. |
| Death | No dying animation on the creature. It is removed in the same tick. A `human_skeleton_NN` landscape object (NN = rand%10 + 1) is placed on the death cell. An existing object with FlagSet bit 2 (skeletons included) is removed first; any other object blocks the corpse. The skeleton **plays 13 frames once, 1 frame per 2 ticks** (24 ticks to reach the last frame), then holds the last frame **forever** | [V] 0x411203 → 0x4112fe; 0x41e17d / 0x41e190; one-shot landscape animator 0x42c585 / 0x42c646 / 0x42c4e7 (called every tick from 0x41b200); [D] landscapedefs 9457-9597. |
| Arrows and spears | Projectile particles, 32 facings: arrows are `particles_packed` 56..87, spears 0..31. Eskimo-owned projectiles are drawn as a **radius-2 circle** (snowball) | [V] 0x431533..0x43156e, 0x4314fd..0x43152c → 0x48ace0 (Bresenham circle); ranged.md 2.2-2.3. |
| House destroyed | `min(120, w*h/200)` dust clouds (the `particle_stars` animation, particles 32..47), each living 1000 + rand(0..2000) ms, at random points over the house sprite | [V] 0x41858a → 0x431ef6 → 0x431e13; particle manager +0x36 = `particle_stars` (0x430d97). |
| Animals | No animal attack, hit or death animation exists. The hunter kill turns the animal into a `good_cadaver_*` goods object (not combat) | [D] creatures.cif: the 14 AttackDefense lines are all human soldiers; [V] behaviour.md section 7. |

---

## 1. The animation record and its parser [V 0x40196d..0x401d41]

Animation records are 0x104 bytes in the array `[0x4bcf78]`. The keys are 4-character tags compared as big-endian dwords; the dispatch is at 0x4019dc.

| CIF key | Tag | Offset | Notes |
|---|---|---|---|
| Name | `name` | +0x00 (0x31 chars) | Looked up **case-insensitively**. creatures.cif writes `BaseCharacter_attack_infantry_E`; the animation file has `BaseCharacter_Attack_Infantry_E`. |
| BobLibrary | `\0lib` | +0x48 (lib id) | Also fills +0x4c[27] (head libs, `Overlay_Head_%2.2d`, 0x4aa4c8) and +0xb8[16] (cap libs, `Overlay_Cap_%2.2d`, 0x4aa4b4) for each overlay library that exists (0x401b2a..0x401bcb). |
| BobOffset | `bobf` | temporary | Added to every `Bobs` entry when it is stored (0x401ad4). |
| Bobs | `bobs` | +0xfc → word[Frames] | Absolute bob numbers. |
| Frames | `fram` | +0x38 | Allocates `Bobs`. |
| Speed | `sped` | +0x34; +0x36 = `max(1, 12/Speed)` | 0x401c77, 0x401000. |
| Mode | `mode` | +0x32, **default 1** | 0 = loop; anything else = play once (stepper). |
| Replays | `repl` | +0x3a byte, default 0 | Copied to creature+0x32 at start (0 → 1) (0x414061..0x414075). |
| StartDirection | `sdir` | +0x3e, default 100 = none | Turn to this direction first (0x41401a..0x41404f). |
| EndDirection | `edir` | +0x3f, default 100 | At the end the facing nibble is set to it (0x413e7f..0x413e94). |
| ShadowBobLibrary / ShadowBobOffset | `slib` / `\0sos` | +0xf8 / +0x40 | Shadow bob = bob + ShadowBobOffset (0x414ce1). |
| CarryGoodRemapTables | `cgrt` | +0x42, +0x44 | Two remap-table ids for the person colour rows (repo: `apply_person_carry_rows`). |
| Event | `evnt` | +0x100 → 6-byte entries {frame, code, sound}; count +0x3c | An optional third number is stored too (0x401c13). |
| EventSound | `evns` | entry[last].sound | **Attaches to the Event written immediately before it** (0x401a45..0x401a65 writes `[events + 6*n - 2]`). |

**Animation state** (8 bytes; the creature's copy is at creature+0xe) [V 0x414b2a, 0x414b5d]:

- +0 state: 1 playing, 2 finished
- +2 animation index
- +4 tick within the frame
- +6 frame index

Stepper 0x414b5d, once per tick while flag 4 (playing) is set:

```
tick += 1
if tick == ticks_per_frame:
    tick = 0; frame += 1
    if frame == Frames:
        if Mode == 0: frame = 0                       # loop
        else: state = 2; frame = Frames-1; return 0   # finished, hold last frame
return 1
```

Events (0x41418b): after stepping, if `tick == 0`, every Event whose frame equals the current frame fires in list order. Code 101 plays its EventSound (0x41289c). Codes 120..140 go through tables 0x414317 / 0x4142bf to action events 0..21 on the creature (0x45ae9e).

Some codes fire only while `creature+0x32 == 1` (the last replay): 120, 121, 123, 124, 125, 128, 132, 137, 138, 139. The combat codes 134 (→15), 135 (→16), 136 (→17) and 140 (→21) fire unconditionally. The full map is in behaviour.md section 6.

Edge case [V, harmless today]: on the finishing step `tick` is reset to 0 while `frame` stays at the last frame, so an event on the last frame would fire a second time. No combat animation has an event on its last frame.

**End of an animation** (0x413e52..0x413eb9):

1. Decrement replays. If any are left, restart (0x41412b).
2. Otherwise clear flag 4 and apply EndDirection.
3. If a timed wait (flag 8) is still counting, keep counting with the last frame shown.
4. Otherwise clear `creature+1` and return "finished", which lets the brain run in the same tick.

---

## 2. Combat animation sets

### 2.1 Which set a creature plays (the "id 2000" convention) [D creatures.cif; V 0x452c10, 0x402dcd]

- Creature types hold up to N animation slots. Each is an 18-byte entry at type+0xb0: a flag byte (1 = `AnimationX`, i.e. directional), 6 animation indexes at +0xb2.., and the slot id at +0xbe (0x402dcd).
- Every soldier type declares `AnimationX "<E>" "<SE>" "<SW>" "<W>" "<NW>" "<NE>" 2000 0`. **Slot 2000 is the soldier's attack.**
  - The same slot holds the primary work animation for civilians (CutTree, Prick, ...).
  - The hunter's SpearThrow is slot 2002.
- The combat tasks play slot 2000 with `0x452c10(0x7d0, &target_cell)`:
  1. It stores the target cell in task+0x10a/0x10c (read back by the hit handler through 0x452ccc).
  2. It picks `0x402dcd(2000, 0, facing)`, where facing = the low nibble of map-object byte +0x1c (0x41269f).
  3. It requests "play animation" (request 4, 0x4145e9).
- Direction order of the six names: E, SE, SW, W, NW, NE = directions 0..5.
- Vertical directions: 10 (N) → 5 (NE), 11 (S) → 2 (SW) (0x402e12..0x402e28).

| Soldier type (job) | Slot-2000 set | Walk type → wait animations |
|---|---|---|
| soldier_a/b/c, swordsman I-III (82-84) | BaseCharacter_Attack_Infantry_* | BaseCharacter_Walk_infantry → wait_Infantry_1, wait_Infantry_2 |
| spearman_a/b/c (85-87) | BaseCharacter_Attack_Pikeman_* | BaseCharacter_Walk_pikeman → wait_Pikeman_1, _2 |
| archer_a/b/c (79-81) | BaseCharacter_Attack_Archer_* | BaseCharacter_Walk_Archer → wait_Archer_SW |
| indian archer (40) | Attack_Archer_Indianer_* | Walk_Archer_Indianer → wait_Archer_Indianer_SW |
| indian spearman (42) | Attack_Pikeman_Indianer_* | Walk_pikeman_Indianer → wait_pikeman_Indianer_1, _2 |
| indian soldier (41) | Attack_Infantry_Indianer_* | Walk_infantry_Indianer → wait_infantry_Indianer_1, _2 |
| escimo spearman (43) | Attack_Pikeman_Eskimo_* | Walk_pikeman_eskimo → wait_pikeman_eskimo_1, _2 |
| escimo archer (44) | Attack_SnowBall_Eskimo_* | BaseCharacter_Walk (the civilian walk; its wait animations are the civilian ones, so no event 140) |

Walk types: z_walkdata_descriptions lines 295-392 (`TurnSpeed 64`, `WalkSpeed 24`, `WaitTicks 10` for all of these).

### 2.2 Attack sets: frames, bob order, events [D]

All attack sets have Speed 12 (1 frame = 1 tick = 83 ms), no `Mode` line (play once), and no Start or EndDirection. The CIF line given is that of the E variant.

| Set (CIF line, E) | Library | BobOffset SW / W / NW / NE / E / SE | Frames | `Bobs` (relative) | Events (frame code [sound]) | Length |
|---|---|---|---|---|---|---|
| Attack_Infantry (5921) | Base_Charakter_packed | 5491 / 5507 / 5523 / 5539 / 5555 / 5571 | 11 | 8 9 10 11 12 13 14 0 2 4 6 | 8: 101 "Infantry" (swing sound); **9: 134 hit** | 11 ticks = 913 ms |
| Attack_Pikeman (6079) | Base_Charakter_packed | 5682 / 5699 / 5716 / 5733 / 5750 / 5767 | 9 | 9 10 11 12 13 15 0 2 4 | **2: 136 hit**; no sound | 9 ticks = 747 ms |
| Attack_Archer (6593) | Base_Charakter_packed | 6168 / 6198 / 6228 / 6258 / 6288 / 6318 | 26 | 12 14 16 18 19 19 19 20 21 ... 29 0 0 0 1 3 5 7 9 11 | **8: 135 release arrow**; 9: 101 "Archer" | 26 ticks = 2158 ms |
| Attack_Infantry_Indianer (7615) | Base_Charakter_2_packed | 7243 / 7259 / 7275 / 7291 / 7307 / 7323 | 16 | 9..15 0..8 | 10: 101 "Infantry"; **11: 134** | 16 ticks |
| Attack_Pikeman_Indianer (7385) | Base_Charakter_2_packed | 6970 / 6987 / 7004 / 7021 / 7038 / 7055 | 17 | 9..16 0..8 | **2: 136** | 17 ticks |
| Attack_Pikeman_Eskimo (7168) | Base_Charakter_packed | 6873 / 6890 / 6907 / **6970** / 6936 / 6953 | 17 | 9..16 0..8 | **2: 136** | 17 ticks |
| Attack_Archer_Indianer (7760) | Base_Charakter_2_packed | 7541 / 7571 / 7601 / 7631 / 7661 / 7691 | 41 | 12..19, 19×6, 20..29, 0×6, 1..11 | **14: 135**; 15: 101 "Archer" | 41 ticks |
| Attack_SnowBall_Eskimo (10749) | Base_Charakter_2_packed | 7948 / 7986 / 8024 / 8062 / 8100 / 8138 | 39 | 0..38 | **23: 135** | 39 ticks |

Notes [D]:

- **Swing order.** The infantry and pikeman sets start mid-sequence (bob 8 or 9, the wind-up), then wrap to bob 0 and use only the even bobs 0, 2, 4, 6 for the recovery. The blow is on the frame where the arm is fully extended: infantry frame 9 = bob 4, pikeman frame 2 = bob 11.
- **Unused bobs.** Pikeman bobs 1, 3, 5..8 and 14 and infantry bobs 1, 3, 5, 7 exist in each direction block but are never shown by the attack.
- **Eskimo NE offset.** Eskimo NE at 6970 is out of the SW..SE progression; its frames are a valid NE pose (hotspot -6,-20 at f00).
- **SnowBall overlap.** The SnowBall blocks are spaced 38 apart but have 39 frames, so each direction's last frame is the next direction's first bob. This is authoring, reproduced as-is.
- **Sounds.** Infantry00..04.wav (5 variants) and Archer00.wav (soundfx.cif lines 120-127). The pikeman thrust has **no sound event**.
- **Colour rows.** CarryGoodRemapTables per set:
  - infantry: "hair blond bright" "colors grey bright"
  - pikeman and eskimo pike: "skin pale 1" "colors grey bright"
  - archer: "skin pale 1" "hair blond bright"
  - indian infantry: "colors grey bright" "hair blond"
  - snowball: "skin pale 1" "colors grey bright"

  These recolour the weapon and clothing rows exactly as for carry walks.

**Hotspots.** They are per bob and come from the BMD records. Swing frames change size a lot, so the per-frame hotspot must be used. Examples (Attack_Infantry_E: frame, bob, size, hotspot):

- f00: 5563, 37x36, (-9,-25)
- f04: 5567, 23x41, (-9,-30)
- f05: 5568, 35x47, (-22,-36)
- f07: 5555, 45x39, (-32,-28)
- f09 (hit): 5559, 30x32, (-9,-21)

Attack_Pikeman_E is 56-68 px wide with hotspot x from -8 to -28. Every frame of every set has body art and shadow art ((scratch analysis, not kept): 0 frames with `body=false`).

**Head and cap overlays on attack frames** [D, (scratch analysis, not kept) `heads[]` / `caps[]`]:

| Sets | Head art | Cap art |
|---|---|---|
| Viking infantry, pikeman and archer attacks (same as their walks) | heads 0-5, 13, 14 plus the class head (26 infantry, 23 pikeman, 22 archer) | caps 3, 4, 5 (soldier hats) |
| Indian sets | 11, 12, 20, 21 (+25 infantry, +24 archer) | none |
| Eskimo pike | 9 (NE: 9, 11, 12, 20, 21) | none |
| SnowBall | head 9 only | none |

A missing overlay record is silently skipped (0x484760).

### 2.3 Soldier wait animations: idle, and the point where engagement is checked [D lines 6618-6750, 7189-7800; V 0x413f89, 0x408968]

| Set | Frames | Bobs | Mode | Start/EndDirection | Event 140 frames |
|---|---|---|---|---|---|
| wait_Infantry_1 | 28 | 0..27 | **1 (once)** | 1 / 1 (SE) | 6, 14, 23 |
| wait_Infantry_2 | 20 | 0 0 0 1 1 2 2 2 1 1 (×2) | 1 | 1 / 1 | 6, 14 |
| wait_Pikeman_1 | 28 | 4..10, 10×5, 9..0, 0×3, 1 2 3 | 1 | 2 / 2 (SW) | 5, 10, 15, 20, 25 |
| wait_Pikeman_2 | 35 | ... | 1 | 2 / 2 | 5, 10, 15, 20, 25 |
| wait_Archer_SW | 28 | 0..9, 9×5, 8..0, 0×4 | 1 | 2 / 2 | 6, 14, 23 |
| wait_Infantry_Indianer_1 / _2 | 28 / 20 | | **0 (loop)** | none | 6, 14 |
| wait_Pikeman_Indianer_1 / _2 | 28 / 35 | | 0 | none | none / 6, 14, 20, 25, 30 |
| wait_Archer_Indianer_SW | 28 | | 0 | none | 6, 14, 23 |
| wait_Pikeman_Eskimo_1 / _2 | 28 / 35 | | 0 | none | none |

How an idle wait plays out [V]:

1. `wait(6)` = request 6 → `0x413f89(72, 0xffff)`.
2. It picks a wait animation with `rand % count` (0x408968, sim RNG 0x41be55). The wait lasts exactly **72 ticks** (counter creature+0x34, decremented every tick at 0x413ea4, including while turning).
3. If the animation has a StartDirection different from the facing, the soldier **turns first**, 4 ticks per 60° step (section 3.2). Then the animation plays.
4. **A Viking soldier's wait animation plays once** (Mode 1). The last frame is held for the rest of the 72 ticks, and the facing snaps to EndDirection when the animation ends.
5. Indian and Eskimo waits loop (Mode 0).

Consequence for engagement timing, a correction to behaviour.md section 4.1:

- Event 140 (the idle "enemy within AttackRange?" check) fires only during the first pass of a Viking wait animation:
  - wait_Infantry_1: at about `turn + 6`, `+14` and `+23` ticks of each roughly 78-tick idle cycle (72-tick wait plus the countdown of 6 brain ticks)
  - wait_Infantry_2: at `turn + 6` and `+14`
- It does **not** fire every 8-12 ticks continuously.
- Looping (Indian) waits do re-fire on every loop.
- Visually, an idle Viking soldier turns to face SE (swordsman) or SW (spearman, archer), plays one fidget and stands still.

### 2.4 Hunter animations reused by combat code paths [D]

These are listed here because they share the projectile and event machinery:

- Work_Prick: 27 frames; 12: 101 "BluntSpear"; 16: 127 kill.
- Work_SpearThrow: 57 frames; bobs 0..26, then 26 held for 30 frames; 12: 126 throw.

---

## 3. Facing and turning

### 3.1 Direction toward a target [V 0x423d6c(x1,y1,x2,y2,60)]

Doubled-x hex coordinates: `X = 2x + (y & 1)`, `Y = 2y`. The vector is `dX = X2 - X1`, `dY = Y2 - Y1`.

```
if dY == 0:  deg = (dX >= 0) ? 90 : 270
else:        deg = (90 + trunc(atan2(dY, dX) in degrees)) mod 360   # 0x423dd1..0x423e0e (ftol truncates)
dir = ((deg - 60 + 360) mod 360) / 60                                 # integer division → 0..5 = E,SE,SW,W,NW,NE
```

- E covers `atan2` in [-30°, +30°); SE covers [30°, 90°); and so on, measured in the doubled space with screen y pointing down.
- Called from 0x45321e ("face the cell"), which issues request 7 (turn) only if the creature is not already on that cell.
- [Repo gap] `heading_direction` in viewer_economy.odin is a sign test. It agrees for neighbouring cells but not for a target several cells away. Example: dX = 10, dY = 2 gives E in the original and SE in the repo. That matters for archers.

### 3.2 Turning [V 0x414082 → 0x41733b, step 0x417370, frame 0x4140c2]

- The target direction goes into the high nibble of map-object +0x1c, the speed (walk type +0xb6 = `TurnSpeed`, 64) into +0x1e, and the accumulator +0x1f = 0.
- Each tick: `acc += speed`. While the sum is below 256, keep it. At 256, rotate one 60° step toward the target (shortest way, 0x423c7b) and reset acc to 0.
  - With 64 the step happens on the 4th tick, so **4 ticks per step** and at most 12 ticks for a 180° turn.
- On every step the creature shows the **walk animation of the new direction** (0x4140c2 → `0x408928(dir)` → 0x414159). It is not advanced while turning, so walk frame 0, or the frame it was on if that walk was already playing.
- A draw-time variant (0x413709..0x41374a): for walk types with byte +0x44 set, once the accumulator reaches 128 the drawer already shows the next direction's standing bob (walk type +0x50 + 2·dir).
- An attack therefore looks like: turn steps (0-12 ticks) → swing.
- After the swing, the next Viking wait animation turns the soldier back to SE or SW before fidgeting.

---

## 4. Timeline of one melee exchange (swordsman)

The idle and engagement logic is from behaviour.md; the visuals and timing are from here.

| Tick | Attacker (swordsman) | Victim |
|---|---|---|
| W | Waiting: picks wait_Infantry_1; turns to SE if needed (4 ticks per step) | |
| W+t+6 | wait frame 6, event 140: enemy within AttackRange → stop, Soldier_Guard | |
| next brain tick | 0x45321e: turn toward the enemy cell (4 ticks per step, walk frame per direction) | |
| T | slot-2000 request: Attack_Infantry_<dir> frame 0 (bob +8) | |
| T+8 | frame 8: sound "Infantry" (one of 5 wavs) | |
| T+9 | frame 9: event 134 → hit on the captured cell plus its 6 neighbours | life drops; blood splat starts (2000 ms); head and cap dip for 12 ticks; "ManHit" if damage > 6; minimap marker 0x4406e8 |
| T+10 | frame 10 (last) | |
| T+11 | animation finished; brain runs: Soldier_Guard pops; Waiting → turn back to SE → wait animation | dip ends at T+9+12 |
| on death | | creature removed at once; skeleton landscape placed on its cell (if the cell is free or holds a FlagSet-2 object): frame 0 at once, +1 frame every 2 ticks, last frame (12) at +24 ticks, held forever |

**Spearman.** The blow is at T+2 and the animation is 9 ticks.

**Archer.** The arrow leaves at T+8 (bow sound T+9). It flies `max(3, floor(2d/3) + 1)` ticks (ranged.md 2.2) and hits on landing, so the victim's blood appears at T + 8 + flight. The animation runs to T+26.

---

## 5. Being hit [V 0x45bd1c life.damage, 0x45bd60..0x45bdee]

When damage > 0, in this order:

1. If the victim's cell is on screen (0x4367c6): minimap / "under attack" marker `0x4406e8(x, y, 2)`.
2. Blood particle: `0x431f55(x, y, 0, -4, victim_player)` (0x45bd87..0x45bd97; the player byte is creature+3).
3. **Hit dip**: `0x4130ea` sets creature+0x40 = 12. It is decremented once per creature tick (0x41195d..0x411967).
   - While t = creature+0x40 > 0, the drawer adds `dy = ((6 - |t - 6|) * 2) / 3` (integer division) to the y of the **head and cap layers only** (0x4137e8..0x41380d; the body and shadow use the unmodified y).
   - Sequence for t = 12 → 1: 0, 0, 1, 2, 2, 3, **4**, 3, 2, 2, 1, 0 px, downward on screen.
   - It reads as a flinch or nod. It is in sim ticks, about 1 s in total.
   - The global [0x4bcb3c] (head y offset, a debug key ±3 at 0x43e42c / 0x43e46c, normally 0) is added too.
4. "ManHit" sound (0x4b5858; soundfx ManHit00..02, volume 30) via 0x41289c, only when `0x45a4c4(...) != 0 && damage > 6` (0x45bdd0..0x45bdee). The first condition was not resolved; it is probably whether the type has voice samples. **[I]**
5. Then the life change and the death or flight logic (damage.md, orders.md).

- There is **no hit or recoil animation, no knockback and no "hurt" state animation**. A civilian victim instead switches to `Civilian_Flight` (task 49), which plays its ordinary walk (behaviour.md 4.5).
- There is no hit effect on buildings except the fire overlays by condition stage and, on destruction, dust plus the ruin (ranged.md 5.4-5.5; section 7 here).

### 5.1 Blood particle details [V]

- **Spawn** (0x431f55):
  - particle type 3 (0x43158b(3); refused silently if the 500-slot pool is full)
  - world position = the cell centre (0x43234e), lifted by the terrain height (0x41ce00 → 0x40befb, / view+0x70)
  - +0x38 = 0 (x offset), +0x3c = -4 (y offset, px)
  - lifetime +0x30 = +0x34 = `2000 + rand_incl(0)` = **2000**
  - +0x40 = victim player
- **Update** (0x430e4e(dt)):
  - Called once per main-loop / render iteration (0x4524b3), with `dt` = the `timeGetTime` difference (0x452552..0x452564), **clamped to 200 ms** (0x430e58..0x430e64). Type 3: `remaining -= dt`; when it goes negative the particle is freed (0x4311dd).
  - **The blood lifetime is real time, not sim ticks.** It keeps fading while the game is paused if the render loop runs; not checked. **[I]**
- **Draw** (0x4313b2..0x43146b):
  - `idx = trunc((1.0 - remaining/total) * 24.0)`, capped at 23; bob = `0x8c + idx` = **140..163** in `particles_packed`.
  - That is 24 frames over 2000 ms, about 83 ms each. Bobs 140..159 hold the splat: a dark red centre with sprays that grow, then thin to droplets. 160 is empty and 161..163 were not dumped, so probably the last ~330 ms show nothing **[I]**.
  - Remap: the colour table of `0x42a3a5(victim_player)`, i.e. the victim player's colour slot. The sprays are player-colour indices (`[[0x4bcac0]+0x70] + slot*40 + 4`).
  - Draw modes 2 and 4 (view+0x34) use the translucent blitter 0x487e70 with alpha **0x80**. The other modes use the opaque 0x487b60.
  - The same `== 2 or 4` test also switches the creature blitter (0x41391f), so it is probably the surface pixel format (e.g. 16-bit vs 8-bit) rather than a gameplay option **[I]**. In a true-colour port the translucent path is the likely match.
  - Position: the screen point of the cell plus (0, -4).

---

## 6. Death presentation [V 0x411203; 0x41e17d, 0x41e190; 0x42c4e7, 0x42c646]

**Removal.** `0x411203(id, leaveCorpse = 1)` removes the creature in the same tick. No dying animation is played on the creature (no AnimationType for one exists in the data).

**Corpse object.**

- `type+0x1d0` (`Corpse`) if set. Only animals have one.
- Otherwise `sprintf("human_skeleton_%2.2d", sim_rand() % 10 + 1)` (0x4112fe, string 0x4aaf68). See orders.md for the one campaign exception.
- Placement gate (call site 0x411324..0x411345):
  1. If the cell's current landscape type has FlagSet bit 2 (`type+0x29 & 2`, 0x41e89b), that object is removed first (0x41e25a).
  2. Then the corpse is placed only if the cell is now free (`0x41e17d`: `0x41d163 == 0xffff`).
  - Skeletons have FlagSet 2, so **a new death on a skeleton's cell replaces the old skeleton**.
  - An object without bit 2 (which ones these are was not enumerated) means **no corpse**.
- `0x41e190` places it. Because the type has FlagSet bit 8 (+0x29 & 8), it registers the cell with the **one-shot landscape animator** `[0x4bcf64]` (0x41e203..0x41e21c → 0x42c585).

**Animator.**

- Entries hold the cell plus `due = counter + 2`.
- `0x42c4e7` runs every sim tick (0x41b1fa/0x41b200 in the tick loop): `counter += 1`, then each due entry runs 0x42c646.
- 0x42c646: if the cell's frame (bits 10..14 of the cell landscape word, 0x41eab1) == `Elements - 1` → fire AddNextLandscape kind 4 (0x41e34f) and drop the entry. Otherwise `frame += 1` (0x41ead6) and `due = counter + 2`.
- **So the frame advances once every 2 ticks (166 ms).**

**Skeleton definitions** [D landscapedefs 9457-9597]:

- `human_skeleton_01..10`, all `Mode 0`, `FlagSet 2 4 8 16`, `Elements 13`, `BobLibs "misc_landscape_packed" "misc_landscape_masked"`, `RemapName "grau"`, `ShadingFactor 220`.
- FirstBob: 250, 305, 350, 405, 320, 365, 420, 335, 380, 435 (ten collapse sequences).
- The 13 frames show a standing skeleton crumbling into a pile (bobs 250 → 262 go from 21x43 to 29x21, (scratch analysis, not kept); viewed as a contact sheet).
- None has `AddNextLandscape`, so 0x41e34f finds no kind-4 successor (0x41e380 `edi == 0`) and does nothing. The object **stays on its last frame permanently**; there is no decay timer [V for the animator; whether some other sweep ever removes skeletons was not found].
- Timeline: frame 0 at death, frame 12 at +24 ticks (about 2.0 s), held forever.

**Animals.** Hunted animals become `good_cadaver_*` goods objects (Mode 31, eaten or taken piece by piece through kind-2 successors). This is not combat.

---

## 7. Projectiles and other effects

### 7.1 Arrows and spears [V; details in ranged.md 2.1-2.3]

- Type-0 particles, stepped once per **sim tick** (0x430dfb → 0x431808), unlike blood and dust.
- Sprite = `int(angle * 0.159155 * 32 + 47.5) mod 32`, plus 56 for kind 2 (arrow). Arrows are bobs 56..87 and hunter spears 0..31 in `particles_packed` ((scratch analysis, not kept)).
- Flight z follows a parabola `((2t-1)^2 - 1) * arc`.
- **Snowball** (0x4314cb..0x431531):
  - Condition: the shooter still exists with the same serial and the shooter's owner tribe (0x412cf0) == 3 (Eskimo).
  - Drawn as a **Bresenham circle of radius 2** (0x48ace0, `d = 3 - 2r`) in palette colour byte [0x4bdd1d] (a runtime-chosen GUI colour, probably white **[I]**), instead of a sprite.
  - The test does not check the kind, so an Eskimo hunter's spear also draws as a snowball [V by the absence of a kind check].
  - If the shooter dies mid-flight, the projectile falls back to the arrow sprite.
- There are no other projectile bobs in the data.

### 7.2 Dust (house destroyed) [V 0x41858a..0x4185d3 → 0x431ef6 → 0x431e13]

- Count: `min(120, w*h/200)` over the house sprite rectangle.
- Each puff: type-2 particle at `(cx - w/2 + rand_incl(w), cy - h/2 + rand_incl(h))` (0x431ef6), lifted by terrain height.
  - Animation = particle manager +0x36 = **`particle_stars`** (0x430d97). CIF line 10695: `particles_packed` 32..47, 16 frames, Speed 12, Mode 0. Despite the name, the art is a grey dust cloud.
  - Started at a random step `rand_incl(Frames * ticks_per_frame)` (0x431ec3..0x431ee7).
  - Lifetime `1000 + rand_incl(2000)` ms (0x431ea4..0x431eaf).
- Type-2 particles step their animation **once per render iteration** (0x4311e7..0x4311f3, inside 0x430e4e). Their animation speed therefore depends on the frame rate. **[V] for the call site; the original's frame rate cap was not determined.**
- The "BuildingDown" sound and the ruin object belong to the house dimension (ranged.md 5.5).

### 7.3 Effects that do not exist

No combat code spawns sparks, sword clashes, smoke on hit, floating damage numbers, health bars over units or a death scream.

- Life is shown only by the selection heart, 0x413a9f..0x413b05 (spec_heart.md).
- The `particle_stars` dust is not used on creature hits; its only spawn path is 0x431e13 (callers 0x431cc0, 0x431d2e, 0x431f42), and the hit path calls 0x431f55.

---

## 8. What the repo has today

Files are in `src/cultures/` at HEAD afbe131.

| Area | Repo state | Gap for combat |
|---|---|---|
| Animation parse (`animation.odin`) | Parses every key, including Event, EventSound, Replays, Start and EndDirection. | 1. **`mode` defaults to 0**; the original defaults to **1**, so attack and Viking wait sets would be treated as looping. 2. **EventSound is kept as a separate list**, losing which Event it belongs to (the original attaches it to the preceding Event). 3. Replays is a list; the original keeps one byte. 4. No ticks-per-frame field; Speed is kept, but nothing computes `max(1, 12/Speed)`. |
| Creature slots (`creatures.odin`) | `Creature_Slot` reads `AnimationX ... 2000 0` (6 names) and `creature_slot(set, type, 2000, false)` finds it; names are resolved case-insensitively (`entry_name_equal`). | Usable as-is for attack slot 2000. AttackDefense and AttackRange are counted as unmodelled. |
| Walk types | `Walk_Type` keeps `turn_speed` ("unmodelled until turning exists"); WaitAnimation lists are not kept. | Wait selection (`rand % count`), StartDirection turning (4 ticks per step) and EndDirection are missing. |
| Frame selection (`viewer_economy.odin` `set_animation_frame`) | `frame % len(bobs)` from `elapsed / CREATURE_FRAME_SECONDS` (0.083 s, production.odin); `draw.frame = bob_offset + bobs[f]`. | Wraps instead of holding the last frame for play-once sets. No per-creature animation state (start tick, finished, events). No event dispatch: nothing fires on frame 9 / 2 / 8. |
| Facing | `heading_direction(dx, dy)` sign quantiser. | Needs the 0x423d6c sector formula for non-adjacent targets (section 3.1). |
| Drawing (`viewer_map.odin`, `person_overlays.odin`) | Body, shadow, head and cap from the same absolute bob, per-bob hotspots, person colours plus CarryGoodRemapTables rows (`creature_overlay_texture`, `apply_person_carry_rows`). | Works for attack bobs as-is. Most head libraries hold 7948 records, so bobs ≥ 7948 (the SnowBall set) have art only in Overlay_Head_09 (8252 records) and no cap art; the original skips missing records silently, as the repo does. Missing: the **hit dip** (head and cap y + `((6-|t-6|)*2)/3` for 12 ticks). |
| Particles | No particle system. | Needs: projectile (type 0, per tick, 32-direction arrows or spears, the snowball circle); blood (type 3, 2000 ms real time, bobs 140+idx, victim remap, alpha 0x80 option); dust (type 2, `particle_stars`, random lifetime). A pool of 500 with a cap of 100 projectiles; when the pool is full the shot resolves at once. |
| Landscape animation (`viewer_map.odin` `landscape_frame`, `resources.odin`) | Every element cycles `first_bob + (time/0.071 + phase) % elements`. Falling trees are timed `Elements * 0.071 s` and triggered by `Mode 0` (resources.odin `resource_work`). | Skeletons need the **one-shot** behaviour: frame 0 at placement, +1 every 2 sim ticks, hold the last frame, no successor. Under today's looping draw a skeleton would collapse over and over. The original's trigger is **FlagSet bit 8**, and its rate is 2 ticks (166 ms) per frame, not 71 ms (cross-dimension note in section 10). The 31 FlagSet-8 elements are: 15 `* falling` trees ("fruit tree 01a..d falling", "birch 01a/01b/02a/02b/02c falling", "pine 01a/01b falling", "pine 01a snow falling", "birchsnow 01a falling", "ahorn 01 a/b big falling"), "fire_tree", `human_skeleton_01..10`, and "banana_tree_big_falling", "maya_tree_1/2_falling", "pactus_tree_falling", "synphus_tree_falling". |
| Death and corpse | No death. | Place `human_skeleton_%02d` (rand%10+1) on a free cell. |

**Smallest set of changes to play combat visuals** (implementation guidance, not code):

1. Default `Animation.mode` to 1. Store EventSound on the preceding event.
2. Add a per-creature animation state: index, frame, tick, finished, replays left. Step it once per sim tick before the brain. Fire events on entering a frame. Hold the last frame on finish; loop only Mode 0.
3. Add a turn state (target direction, accumulator, speed from the walk type). Show the walk animation of the current direction while turning.
4. Add the direction formula of 0x423d6c.
5. Add particles: projectiles stepped per sim tick; blood and dust stepped per rendered frame in ms, with dt clamped to 200.
6. Add the hit-dip counter (creature+0x40 equivalent).
7. Add one-shot landscape animation for FlagSet-8 elements, keyed per cell.

---

## 9. Open questions (cannot be settled statically)

| Question | Why it matters | Observation that settles it |
|---|---|---|
| Does blood keep fading while the game is paused or at higher game speed? (It uses render-loop ms, not ticks.) | Blood timing at speed ×2 / ×3 | Pause right after a hit and watch whether the splat finishes. Compare its length at speed 1 and max (expect about 2 s real time at all speeds). |
| The colour drawn by the snowball circle (byte 0x4bdd1d) | Visual fidelity | Watch an Eskimo archer throw. |
| Draw modes 2 and 4 (view+0x34): which display setting makes blood translucent? (Probably the pixel format.) | Visual fidelity | Compare the splat in 8-bit and 16-bit display modes. |
| What frame rate the main loop runs at (it decides the speed of the type-2 dust animation) | Dust looks faster or slower | Record a building being destroyed and count dust frames per second. |
| What `0x45a4c4` tests before "ManHit" | Hit sound gating | Hit a woman and a child: is a hit sound played? |
| Does a Viking soldier's wait animation really play once and freeze? (Default Mode 1 is static only, and it contradicts behaviour.md.) | Idle look and the cadence of auto-engagement | Watch an idle swordsman for 10 s: one fidget, then frozen until the next wait starts about 6.5 s later. |
| Do skeletons ever disappear? (No remover found; the animator leaves them on their last frame.) | Map clutter over long games | Leave a battlefield for 30+ game minutes. |
| The exact visual during a turn when walk byte +0x44 is set (the next direction's standing bob from acc ≥ 128) | Small visual detail | Slow-motion capture of a soldier turning 180° before a swing. |

---

## 10. Cross-dimension notes and corrections

1. **Idle engagement cadence (behaviour.md 4.1, 9).** Viking soldier wait animations have no `Mode` line, so they play **once** (default Mode 1).
   - Consistency check [D]: all 548 `Mode` lines in the animation file are `Mode 0`. The authors wrote `Mode 0` exactly where looping was wanted (walks, Indian and Eskimo waits), which supports default = 1 = play once.
   - Settling observation: does an idle swordsman fidget once and then stand frozen for the rest of a roughly 6 s wait?
   - The rest of this note: they play once inside the 72-tick wait and hold their last frame. The event-140 checks therefore happen only at frames 6/14/23 (or 6/14, or 5/10/15/20/25 for pikemen) of each roughly 78-tick idle cycle, offset by the StartDirection turn. They are not a continuous 8-12 tick heartbeat. Indian and Eskimo waits loop (Mode 0) and re-check on every loop.
2. **Wait facing.** wait_Infantry has StartDirection and EndDirection 1 (SE); pikeman and archer waits have 2 (SW). Idle Viking soldiers turn to that direction (4 ticks per 60°) before each fidget. This adds 0-12 ticks before the first event-140 check after a fight.
3. **Particle types (ranged.md 2.1).** Type 3 is the **blood** particle (0x431f55 `push 3`) and type 2 is the animated dust / `particle_stars` puff (0x431e13 `push 2`). They are not birds or fish; birds use type 5 (`particles_birds_packed`, 0x431332).
4. **One-shot landscape animations (resources dimension).** The trigger is FlagSet bit 8 (landscape type +0x29 & 8, parser 0x4046d1). The rate is one frame per 2 sim ticks (0x42c6f9..0x42c703 `due = counter + 2`; the counter advances once per tick at 0x41b200). On the last frame the kind-4 successor is applied (0x41e34f). The repo's falling trees use Mode 0 and 71 ms per frame. The 31 FlagSet-8 elements are the `* falling` tree stages, "fire_tree" and the 10 human skeletons (full list in section 8).
5. **Damage timing.** With 1 frame per tick and the events above, damage.md's swing periods are 11 / 9 / 26 ticks of animation plus brain bookkeeping. For Waiting → Guard re-engagement, add the wait-turn, the event-140 frame offset and the Guard turn from this file.
