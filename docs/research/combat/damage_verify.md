# Skeptic verification of `damage.md` (combat: life and damage)

Method: each claim re-read from the disassembly (scratch analysis, not kept) at the cited addresses and their
callers/callees; .data tables read from Cultures.exe with a PE reader (scratch analysis, not kept) (no capstone needed
for raw reads); CIF dumps (scratch analysis, not kept), (scratch analysis, not kept),
(scratch analysis, not kept). `call 0x...` greps give the caller lists. (Pass 2: this file
replaces an earlier draft of the same verification; every point below was re-read this pass.)

Legend: CONFIRMED / REFUTED (with correction) / UNCERTAIN.

---

## C1 Life byte - CONFIRMED
- 0x412170: `0x41201b` (= `[type+0x18E] >> 1 & 1`, MasterType bit value 2 = human) == 0 -> return 0;
  else `pool[0x4bcb4c].lookup(word creature+0x48)` (0x424f65 = base + idx*stride).
- 0x412f1f = `call 0x412170; add eax,0x170; ret` (no null check: non-human gives 0x170).
- 0x45a058: memset(cd, 0xCD, 0x158), then 0x45a0f3 `mov byte [esi+0x12a],0xc8` (200).
- creatures.txt: MasterType 2 on all people types; animals MasterType 1.

## C2 Only life writer - CONFIRMED
- Every `0x12a]` operand in the disassembly: 0x45a0f3 (init), 0x45a2b2..0x45a2de (writer), and byte reads
  at 0x413ab3, 0x443002, 0x444466, 0x44d620, 0x44d68f, 0x44e274, 0x44e2dd, 0x44ea6d, 0x44ec02,
  0x450181. Word writes to +0x128 (rest) do not overlap +0x12A.
- 0x45a2ad: `movsx eax, word [esp+4]; add eax, life; jns; <0 -> 0; >0xC8 -> 0xC8; else al;
  return (life==0)`.
- `call 0x45a2ad` occurs exactly 4 times: 0x45a402 (+2), 0x45bdf8 (-dmg), 0x45c129 (-1), 0x460f6c (+10).
- Not checked: save-game load restoring the struct by block copy (would be a non-gameplay writer).

## C3 Damage formula - CONFIRMED
- Melee 0x45b2e2..0x45b317: `ebx = 100 - 0x412156(target)`; `eax = 0x412133(striker) * ebx`;
  `cdq; idiv 100`; `movzx eax,ax; imul 100; cdq; idiv 100` -> push -> 0x45bd1c.
- Arrow 0x431a59..0x431a79 (same; result kept in [ebp-4]); second *100/100 at 0x431b57..0x431b65.
- The only inputs are the two accessors; no RNG call (0x41be55) in the blow code paths read.
- Truncation: the result passes through `movzx ax` (16 bit) and 0x45a2ad takes `movsx word`.
  With def <= 100 the value is 0..attack, so no effect for shipped data (max def 60).

## C4 Field storage - CONFIRMED
- Keyword table base 0x4ad0f0 (first entry "Group"); entries 0x4ad1c0 "AttackDefense" -> 'atde',
  0x4ad1c8 "AttackRange" -> 'atra'. Dispatch 0x40279d `cmp eax,0x61746465` -> 0x40288e (byte +0x1C2,
  byte +0x1C3); 0x4027a8 `cmp eax,0x61747261` -> 0x402867 (byte +0x1C4, byte +0x1C5).
- Type array: 0x4022a3 `count*0x1D4`, alloc 0x4983e2, memset 0x4983f0 at 0x4022c5 -> fields default 0.
- 0x412133 `movzx ax, byte [+0x1C2]; test; jne; add ax,0xa` -> 10 when 0. 0x412156 +0x1C3 raw.
  0x4120ff +0x1C4, 0x412119 +0x1C5.
- creatures.txt has 14 AttackDefense lines (task text said 28: that count includes
  z_creature_descriptions).
- Caveat: "observation radius" for +0x1C5 is a label; its readers are 0x44eea7 (GUI) and 0x45921a.
- Union: 0x4028b5 writes a *word* at +0x1C0 (another keyword), overlapping +0x1C0..+0x1C1 only.

## C6 Target selection - REFUTED (one behavioural detail)
Verified:
- .data 0x4b582c = {100,0,1,2,3,4,5}; each melee iteration resets to the aimed cell
  (0x45b113..0x45b116) and steps once in direction table[i] (100 = stay).
- The aimed cell is the runner's stored target cell (0x452ccc at 0x45aed0), i.e. where the target
  stood when the swing was ordered, not where it is at the hit frame -> misses are positional.
- Melee per cell: house (0x41e78d, then 0x41e7c0) whose owner `[house+1]` is hostile ->
  alert 0x415fe9, 0x41a723(striker player, attack/10) (0x45b134..0x45b144 `idiv 10`), 0 ->
  0x41833a destroy; both end the blow (`jmp 0x45b654`).
- Creature: 0x415b8c walks the cell's object list and returns the first object with kind 0
  (`[obj+1]==0`), human (0x41201b), adult (0x412099: `MasterType & 0x30 == 0`), player != striker,
  `0x41c270(striker, victim)`; the caller re-checks MasterType bit 1 (0x41203b) and hostility, then
  damages and ends the blow (0x45b328).
- Arrow 0x4319a1..0x431af5: i==0 -> house test (0x41e7c0 first) and creature and milestone; i>0 ->
  `step(i-1)` from the aimed cell and only the creature test (0x4319c5 -> 0x431a1d); milestone
  test guarded by `cmp [ebp+0x14],0` at 0x431a9f.
Wrong:
- **A melee milestone hit does not end the blow.** 0x45b238..0x45b254 (`0x41c1f9(striker,
  owner,-100)`, `0x41e25a(cell)` removes it) falls straight into 0x45b255 `inc [ebp+8]` and continues
  the 7-cell loop. A swing can remove a milestone and still hit something on a later cell.
- "Hostile milestone" means: cell holds a landscape object whose def byte +0x28 == 90 (0x45621f ->
  0x41e85d; landscapedefs `Name "milestone"`, `Mode 90`), and the **cell's territory owner**
  (0x41eab1: bits 10..14 of the map cell word, 0 if the word is 0xFFFF or bit 15 set) is hostile to
  the striker. Note the fallback: unowned territory reports owner 0, so a milestone on unowned land
  is judged as player 0's.

## C7 Hostility - CONFIRMED
- 0x41c0fa(a,b): a==b -> 3; rec = 0x41c0b5(a); rec==0 or !0x42a3d9(b) -> -1; v=rec[0x194+4b];
  v==-1 -> -1; `cmp v,0x46; jb` -> v>=70 -> 2; else `cmp 0x1e,v; sbb; neg` -> 0 if v<=30, 1 if 31..69.
- 0x41c270(a,b) = (a!=b) && 0x41c0fa(a,b)==0. Callers pass (striker player, other player), so it is
  the striker's player's attitude toward the other player.
- 0x41c1f9 clamps v+delta to 0..100 before storing via 0x41c14e. 0x42a3d9 rejects b>=6/inactive ->
  player 255 creatures are never hostile targets. "Neutral/friendly" names for 1/2 are labels.

## C8 Animation-event trigger - CONFIRMED
- 0x41418b: `code-0x65` indexes byte table 0x414317 (40 entries) into jump table 0x4142bf.
  Read from the exe: 134 -> idx 14 -> 0x414276 `push 0xf`; 135 -> 15 -> 0x41427e `push 0x10`;
  136 -> 16 -> 0x41427a `push 0x11`; then 0x45ae9e(code) on CreatureData (0x412f1f).
- 0x45aeb8 `cmp dword [cd+0x104],3; jne 0x45b654`. Jump table 0x45b65b: 15,17 -> 0x45b101 (melee),
  16 -> 0x45b32d (arrow launch), 7 -> 0x45b0bf (type-0 spear), 6,8 -> 0x45b0d9.
- z_animation_descriptions (E shown; other directions alike): Attack_Infantry Frames 11, Event 9 134
  (+ Event 8 101 = sound); Attack_Pikeman Frames 9, Event 2 136; Attack_Archer Frames 26, Event 8 135;
  Pikeman_Eskimo Frames 17, Event 2 136. All Speed 12.

## C9 Animation timing - CONFIRMED (two general caveats)
- 0x401c6c 'sped': +0x34 = Speed, +0x36 = 0x401000(Speed) = `12 / Speed` (signed idiv), 0 -> 1.
- 0x4019c5 `mov word [esi+0x32],1` default Mode. Step 0x414b5d: status 1 only; sub++; sub==ticks ->
  sub=0, frame++; frame==Frames: Mode 0 -> frame 0, else status 2, frame restored to Frames-1, ret 0.
- 0x414bb2 returns no events unless sub==0 -> events of frame f fire on the update that reaches f.
- Caveats: a looping (Mode 0) anim wraps to frame 0 with sub 0, so frame-0 events fire on every wrap;
  0x41418b calls 0x414bb2 even on the update that ends a play-once anim (frame = Frames-1, sub 0),
  so last-frame events fire twice. No attack anim has a last-frame or frame-0 event.

## C10 Sim step - CONFIRMED (+ nuance)
- 0x41b7b4: 0x492fb0 (timeGetTime) - last >= 0x53 (83 ms) -> `inc [esi+4]; add [esi],0x53` (fixed
  accumulator, catches up), return 1. In multiplayer (0x4bcdb1) also gated by 0x42e088.
- 0x41b13b: per due window, steps = `[esi+0xC] + [esi+0x180]`, and +0x180 is zeroed after use
  (a one-shot extra-step count).
- 0x41a88e: `push 1; ... pop ebx`, 0x41a8fc `mov [esi+0xC], ebx` -> 1 for a new game.
- 0x41b3f8 speed setter cycles 0,1,2,5,10,20,50,100,250,500,1000 (up/down); high bit clear = direct.

## C11 Swing loop - CONFIRMED (states); period = inference
- 0x45934e dispatch on [task+8]: 0 -> 0x45944a (target in use, human, adult, hostile -> serial to
  runner+0x110 -> 0x459db1 state 1); 1 -> 0x4593c1 (same serial; 0x455799(radius = 0x4120ff)) found
  -> store cell at task+0x12/+0x14, 0x459050 -> 0x45321e turn; not found -> 0x452df3 follow +
  0x412cac(2,target), state 0); 2 -> 0x45911a (cell -> 0x459504 ... 0x452c10(2000, cell): runner
  +0x100 = 3, +0x106 = anim id); 3 -> 0x45936a (in use, same serial, hostile -> state 1, else 0xFF).
- 0x4118dd order: needs tick (0x45a3a7), anim update 0x413d74 (returns early while playing),
  runner 0x45a4e4. Period Frames+2 (13/11/28) depends on the turn taking one update when no rotation
  is needed - not re-traced in this pass. Rotation time when the bearing changes is unquantified.
  [O] count steps between two swing sounds of a stationary swordsman.

## C12 Range rings - CONFIRMED
- 0x455799: di=0..radius-1: step dir 4 outward (0x423eda), then for side 0..5 step di+1 times,
  checking each cell's object list for kind 0 with id == target. Exact rings 1..radius; own cell
  never checked; radius 0 always fails. A failed step (map edge) abandons the rest of that side
  without correcting position (edge artefact).

## C13 Arrow flight - CONFIRMED (+ extras)
- 0x431796 d = 0x423e23 (offset-hex distance); 0x4317a0 type 2: `(d+d) / 3` (unsigned div) + 1;
  else 0x4317d5 `2d + 3`; 0x4317e9 `cmp word,3; jae` -> min 3.
- 0x431818 `inc word [p+8]`; 0x4318c9 `cmp [p+8],[p+0xA]; jae` -> land.
- 0x4318d3..0x431903: shooter slot in use and `dword [creature+0x38] == movzx word [p+0xE]`; else
  free (0x4315fd) without damage.
- 0x43165a: 0x43158b(0) null -> immediate 0x43192e. 0x43158b returns null when the pool allocator
  fails **or** when 100 kind-0 projectiles are live (`cmp [esi+4],0x64`).
- Latent bug: serial stored as word (0x4316db `mov word [esi+0xe],ax`), compared against the full
  dword -> shooters with serial >= 65536 never land arrows. [O] whether long games reach it.

## C14 Eskimo projectiles - CONFIRMED (scope)
- 0x43192e: type 0 -> 0x431b9a before the tribe test; type 2: shooter in use, then 0x412cf0
  (`word [0x4bce17 + 0x33*player]`, player<6 and value<5 else 0xFFFF) == 3 -> exit. Applies to
  every type-2 projectile of any shooter whose *player* has tribe 3 (archers, snowballs,
  Civil_defense shots), regardless of creature type.

## C15 Regen / starvation - CONFIRMED (+ omission)
- 0x41b528..0x41b555: flags step%12==0, step%180==0, step%360==0 from the global step [esi+8];
  0x4118e3 `cmp byte [ebp+0xc],0` gates 0x45a3a7 to the step%180 flag and humans (0x41201b).
- 0x45a3a7: decrement word +0x124 if nonzero; if not baby (0x45a1b3 MasterType bit value 32):
  food -10 (0x45a241) and rest -10 (0x45a277) **before** the test (omitted by the claim); then
  0x45a193 (human) -> `cmp word [+0x126],0x32; jbe` -> 5x 0x45c114 (-1 each, stop on death)
  else +2.
- Starvation death also increments a per-player counter `[0x4bcb58]+0x24+0x1C*player`.
- Phase is global: all humans tick on the same step.

## C17 AI top-up - CONFIRMED (+ condition)
- 0x45dff0: p = step%12; p<6 and 0x45e07e(p) (AI object present, byte +4 != 0) -> 0x45f535(step/12);
  0x45f5c5: (step/12)%60==0 -> 0x460ed2. So player p's top-up happens on steps = p (mod 720).
- 0x460ed2: requires `[ai+0x3218] != 0` (meaning unknown); creatures in the player's id range
  (0x411440..0x411456), in use, player match, MasterType bit 7 (128) -> food +5000, rest +5000
  (0x1388), life +10.

## C19 Death - CONFIRMED (+ details)
- 0x45bdf8 returns 1 -> 0x45be8c `0x411203(id,1)`; starvation 0x45c1ca likewise. No delay.
- 0x411203: AI notify 0x45dec7, 0x45ce9b for humans; animals decrement a spawn-area counter. [Corrected by production/animal_trades.md §7: the counter is the region's huntable count (record +0xc), not a spawn area.]
  Body when arg==1 and not (`[0x4bcdc7]==2 && [0x4bcdcb]==6 && player==4`, a mission special case):
  landscape = type +0x1D0 (Corpse; set only for animals, `good_cadaver_*`); -1 -> sprintf
  "human_skeleton_%2.2d" (0x4aaf68) with `0x41be55() % 10 + 1`; if the cell's current landscape has
  0x41e89b true it is **removed first** (0x41e25a); placed if 0x41e17d(cell).
- 0x4117f0: release +0x4A slot, reset runner 0x4118ab, 0x41681d(+4, 7), 0x41681d(+6, 0x78),
  free human record 0x4163ac; 0x4113d8 clears references; slot freed 0x424eaa.
- Death draws one sim RNG value (determinism).

## C21 Hit side effects - CONFIRMED (omissions)
- 0x45bd38..0x45bd40: `0x41c1f9(victim player, striker player, -100)` -> victim's player's
  attitude to striker = max(0, v-100). This happens **even when dmg == 0**.
- **Omitted:** 0x45bd45 `cmp word dmg,0; je 0x45bee3` - with 0 damage nothing else happens.
- Then: on-screen hit effect (0x4367c6, 0x4406e8, 0x431f55); 0x4130ea `word [creature+0x40]=12`;
  local-player alert 0x4353a2; AI notify 0x45df57; ManHit (string 0x4b5858) if 0x45a4c4
  (MasterType bit value 4) and `cmp di,6; jbe` -> dmg > 6.
- Death branch: local-player message 0x45d1bf; kill statistic 0x41c0c0: striker player's record
  `[+0x1CC + 4*victim player]++` (victim player < 6).
- Survive: 0x455147 `WalkOn(+0x164) & 0x100`. Without: 0x413106 (skip if task 49 already on the
  stack; else reset 0x455973, stop 0x414756, push task 49), then 0x416152 rings 1..3 around the
  victim: same player, human, no 256, 0x4130f1 false ([creature+2] not in 1..3 and != 7) -> 0x413106.
  With 256: if task 24 on stack (0x452b78(0x18)) -> reset + stop.

## C24 Enemy damage paths - CONFIRMED
- Callers of 0x45bd1c: 0x431b71, 0x45b323 only. Callers of 0x431646: 0x45b356 (action 16 pushes 2
  at 0x45b340; action 7 pushes 0 via 0x45b0d2 -> 0x45b342) and 0x4598e8.
- Civil_defense 0x459885: house = runner+0x110; `cmp byte [house+0x74],0; jbe`; radius word
  housetype+0x1BC; target 0x4555ab; launch type 2; 0x41a84d decrements the arrow count; 0x452dbb(4)
  wait; state 2. Attack 10 holds because people without AttackDefense get 10 (who runs task 14 is
  inferred).
- Launch guard: 0x45b334 skips the launch when `word [0x452bcb()+0x12] == 0x8ad0` (sentinel, not
  investigated).

---

## Extra findings
1. Melee milestone removal does not end the swing (C6).
2. Milestone = landscape Mode 90; owner = cell territory bits 10..14; unowned land reads as player 0.
3. The blow targets the cell stored when the swing started, so a target that steps away is missed.
4. 16-bit serial truncation: shooters with serial >= 65536 never land arrows (C13).
5. 100 live kind-0 projectiles -> further arrows hit instantly (C13).
6. dmg==0 short-circuit after the attitude drop (C21).
7. Kill statistics: 0x41c0c0 (kills per victim player) and starvation counter (C15, C21).
8. Needs tick drains food/rest 10 each before the regen test (C15).
9. Death removes any removable landscape object on the cell before placing the skeleton.
10. AI top-up requires `[ai+0x3218] != 0`; phase step = player (mod 720).
11. Last-frame events of play-once anims fire twice; looping anims fire frame-0 events on wrap.
