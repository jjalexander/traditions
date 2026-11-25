# Skeptic verification of `ranged.md` (ranged combat and buildings)

Method: every claim re-read from the disassembly dump (scratch analysis, not kept) (via the asm script (scratch analysis, not kept)), .data/.rdata read with
the PE reader script (scratch analysis, not kept) (float constants, tables, keyword table), CIF dumps (creatures, houses and tribes dumps (scratch analysis, not kept), and the z_animation_descriptions CIF dump (scratch analysis, not kept)), the manual text dump (scratch analysis, not kept) 16.2. Raw-dword scan of
the image for 0x431646, 0x45bd1c, 0x43192e, 0x41a723, 0x41a569: zero hits (no function pointers).

## C1 Logic tick - CONFIRMED (nuances)
- 0x41b7b4: `timeGetTime - last >= 0x53` -> `last += 0x53`, `[esi+4]++`, return 1 (multiplayer: may stall via 0x42e088).
- 0x41b13b: per 83 ms window runs `[esi+0xc] + [esi+0x180]` sim steps (0x41b181..0x41b3dc, `inc [esi+8]` = step counter); up to 12 windows of catch-up per call (0x41b3e6 `cmp ..,0xc`).
- Order inside one step: creatures 0x41b1ca->0x41b518, houses on step%12==0 (0x41b1d7 -> 0x41b771 -> 0x419755 per house), every 120 / 3600, ..., projectiles 0x41b252 -> 0x430dfb -> 0x431808.
- 0x41b7f2 is called from 0x43a216 with `[game+8]` (the step counter) and formats `%d:%2.2d:%2.2d` after /12, /60, /60: 12 steps = 1 displayed second.
- "Ticks" in the report are sim steps; at speed >1 several steps run per 83 ms window.
- Repo conflict real: src/cultures/animation.odin `ANIMATION_FRAME_SECONDS :: 0.071` vs 83 ms in code. Unresolved: an in-game stopwatch of a 26-frame archer cycle at speed 1 settles it.

## C2 Animation timing / event frames - CONFIRMED
- 0x401000: `12 / Speed`, 0 -> 1; 0x401c6c ('sped') stores Speed at +0x34, result at +0x36.
- 0x414b5d: sub-counter +4 ++, == +0x36 -> frame +6 ++.
- 0x41418b: event-101 indexes 0x414317; jump 0x4142bf: 126 -> 0x414266 `push 7`, 134 -> `push 0xf`, 135 -> `push 0x10`, 136 -> `push 0x11`.
- CIF: Attack_Archer_E Frames 26 Speed 12 Event 8 135 (line ~6593); Archer_Indianer_E Frames 41 Event 14 135; SnowBall_Eskimo_E Frames 39 Event 23 135. creatures.txt: archer_a/b/c, indian archer, escimo archer map id 2000 to these.
- Frame numbers are 0-based: the arrow leaves 8 steps after the animation's first frame.

## C3 Flight - CONFIRMED
- 0x431796 d = 0x423e23(shooter cell, target cell). kind 2: `(2d)/3 + 1` (unsigned div), arc `d*0.15 + 0.3`; else `2d+3`, arc `d*0.6 + 0.3`; 0x4317e9 min 3.
- Constants read from the image: 0x4a56f8 = 0.15, 0x4a56f0 = 0.6, 0x4a56e8 = 0.3, 0x4a56d8 = 24.0, 0x4a53f0 = 0.5, 0x4a53d8 = 1.0.
- z0 = (-H(shooter) - 24) / view[0x70] (`fsub 24; fdivp`), z1 = -H(target)/view[0x70].
- 0x431808: n++, t = n/ticks, lerp x,y,z; then `((t-0.5)*2)^2 - 1` * arc added to the lerped z. Exact.

## C4 Pool / cap / serial - CONFIRMED (+ caveats)
- 0x430cb8/0x430cba: 0x1f4 slots x 0x60. 0x431598 `cmp [esi+4],0x64` refuses type 0 at 100 (hunter spears count too).
- 0x43165a..0x43166a: allocation failure -> 0x43192e immediately with the same args.
- 0x4318d3..0x431903: shooter slot alive and `dword [creature+0x38] == word [p+0xe]` else freed without impact.
- Caveat: stored serial is a word (0x4316db) compared with a dword: any shooter whose serial >= 65536 never lands an arrow.
- Caveat: 0x4315b6 increments the per-type count before 0x424e2e allocates; on pool exhaustion the count is not rolled back (count leak, original bug).

## C5 Impact - CONFIRMED (+ nuances)
- 0x431946 kind dispatch; loop 0x4319a1..0x431af5, cell reset to the target each iteration, i>0 steps dir i-1 and jumps straight to the creature test.
- i==0: 0x41e7c0 then 0x41e78d; hostile owner -> 0x415fe9, 0x41a723(attack/10), destroy, return. Non-hostile house falls through to the creature test of the same cell.
- 0x415b8c: first map object with type 0, human (0x41201b), adult (0x412099), player != shooter, hostile -> return.
- i==0 only: Mode-90 object (0x45621f(cell,&0x5a)), cell territory owner 0x41eab1 hostile -> 0x41c1f9(shooter, owner, -100), 0x41e25a, return.
- House test is a map-cell flag test (0x41d377 / 0x41d39b), not "finished": construction sites are hit too.

## C6 Damage / life - CONFIRMED
- 0x431a59..0x431a79 and 0x45b2e2..0x45b302: `attack*(100-def)/100` (idiv), then a `*100/100` identity. Getter 0x412133 `add ax,0xa` when byte +0x1c2 == 0; 0x412156 plain byte +0x1c3.
- 0x45a2ad: movsx delta + life; <0 -> 0; >0xc8 -> 0xc8; returns life==0. Life starts 0xc8.

## C7 Hit side effects - REFUTED (details)
- 0x45bd38..0x45bd40: att(victim.player -> attacker) -100: correct, and it happens even for 0 damage (0x45bd45 returns after it).
- ManHit (0x45bdc8..0x45bdee) needs **0x45a4c4 = victim MasterType bit 4 (male)** and dmg > 6. Report omits "male".
- Flee: taken when 0x455147 is false = victim type WalkOn lacks 0x100 (soldiers and scout_trainee have it), then 0x413106 (task 0x31=49) and 0x416152 rings 1..3 (cmp 4) same player, no WalkOn 0x100, not moving.
- Help call 0x415fe9 is issued by the impact routines, not by 0x45bd1c: arrow centre = hit cell (0x431b45), **melee centre = the striker's own cell** (0x45b2d4 creature.pos(esi)). Also issued on house hits (0x431b0b, 0x45b285) with the house owner as victim player.
- 0x415fe9: 0x424031(4,6) (6 steps in dir 4) then rings 7..29 (`cmp 0x1e`), own-player soldiers (MasterType 128) with task 13 or 1 on stack and 0x4130f1 false -> 0x455208.

## C8 No RNG - CONFIRMED
- Of 124 call sites of 0x41be55/0x464246/0x46423c/0x48d600/0x48d680/0x41b7ac/0x499fe5, only 0x45917e falls inside the combat ranges checked (fire, flight, impact, melee handler 0x45ae9e..0x45b6f8, 0x45bd1c, 0x41a723, 0x41a569, 0x415fe9, 0x4555ab, 0x436ba5, Civil_defense, Guard_House, destruction, alarm).
- 0x45917e: `rand & 3 == 0` and the cell is shared (0x4563d3) and a free cell is walkable -> walk away **instead of** scanning for targets that evaluation. So 1 in 4 idle-guard evaluations on a shared cell skip the scan (small random engagement delay).
- 0x48d600 multiplier builds 16807 (x*7*25*16 + x)*6 + x.

## C9 Field reach - CONFIRMED
- creatures.txt: archer_a/b/c AttackRange 8/12/18 12; indian archer 12 12; escimo archer 8 12. Manual 16.2 same for the Viking types.
- 0x402867: first int -> +0x1c4, second -> +0x1c5. Soldier_Guard 0x45916d: r = 0x4120ff; 0x4591da 0x4555ab(r); none and `[X+0x24]==1` -> 0x412119 radius scan and walk (0x459207..0x459259).

## C10 Target choice - CONFIRMED (+ gap)
- 0x4555ab: r > 2 -> 0x436ba5(pass soldier=1) then (pass 0); r <= 2 -> rings 1..r, first hostile adult human soldier returns at once (0x455732), else first hostile adult recorded.
- 0x436ba5: players 0..5 hostile to the searcher; best = r+1, `d < best` strict -> nearest, ties go to the first found.
- Gap: the sector pass (0x436cdc..0x436d1f) tests type-0 object, adult (0x412099) and, in pass 1, MasterType 128, but **never tests "human"** (0x41201b). An adult animal owned by a hostile player 0..5 would be a pass-2 target (and the arrow then misses: 0x415b8c needs human). Whether players own animals in sector lists is not checked.
- Ordered attack 0x45944a..0x4594ac: alive, human, adult, hostile.

## C11 Projectile / damage sources - CONFIRMED
- `call 0x431646`: 0x4598e8, 0x45b356 only. `call 0x45bd1c`: 0x431b71, 0x45b323 only. `call 0x43192e`: 0x43166a, 0x431919. No raw pointer to any of them in the image.

## C12 Building radius / wait - CONFIRMED
- 0x45931b (Guard_House) and 0x4598bf (Civil_defense): word [0x4186e5(house) + 0x1bc]. Parser: esi = type+0xe0 (0x40397a); keyword 'expr' (0x403bec) -> 0x403c85 `mov [esi+0xdc]` = type+0x1bc; default 0x4039a5 = 0x19 (25). Keyword table 0x4ad1b8/0x4aa718 maps ExplorationRadius -> 'expr'.
- houses.txt: tower_house 20, stock_house 15, headquarter_house 15, stock_tent 20, barracks 15.
- Wait: 0x452dbb(4) -> 0x414564 pending type 6 -> 0x411adb `imul ax,0xc` -> 0x413f89 -> 0x413ea4 dec per step. 48 steps.

## C13 Civilian shots - CONFIRMED
- 0x4598b2 `cmp byte [house+0x74],0`; 0x4598e8 0x431646(self, cell, 2); 0x41a84d dec (not below 0); 0x4598f4 wait 4.
- 0x419755 (house update, from 0x41b771 every 12 steps) sets `byte [house+0x74] = 2` (0x4197bf) for every house not flagged under construction (flag 4).

## C14 Stationing - UNCERTAIN (one qualifier unsupported)
- Verified: 0x415d09..0x415d56 soldier -> house type State & 0x80 -> 0x402fb1 (MasterJob 40, 44, 79..81) -> 0x419c75 -> 0x41334c.
- 0x419c75 archer path ends at 0x419dcb: 0x40412d (State&2, job in Inhabitant list, 10 words) and 0x418907 (role-8 count excluding self >= type+0x60 -> full). 0x41334c gives role 8 (0x413474). type+0x60 is keyword 'work' (computed from the compare chain at 0x403ec1..0x403eea = 0x776f726b) = NumberOfWorkers (table entry 0x4aa730). Carriers (17/60) in a storage house take the same 0x418907 branch: capacity shared.
- **Not supported: "finished".** Neither 0x415d09.., 0x419c75's archer path, nor 0x41334c tests house flag 8 for an archer (only the school/barracks predicates 0x419e1a/0x419e3d test it). Entering (0x4126d6) does require flag 8, so an archer assigned to an unfinished tower could only wait outside. Whether the GUI lets you target an unfinished tower was not checked.

## C15 Alarm - CONFIRMED
- 0x41a10c: type State&0x80, house flag 8; flag 0x20 set -> 0x41a033 + 0x417a42(id,0), else 0x417a42(id,1); `xor byte [esi],0x20`.
- 0x417a42: centre 0x418a7a; 0x419e3d (barracks) aborts; centre cell then rings 1..29 (`cmp 0x1e`), cells with 0x41c911 == centre; human, owner's player, 0x455147 false, not already on task 14 -> 0x455854 (clear, +0x110 = house, push 14 with house serial). No age/sex filter.

## C17 All-clear - CONFIRMED (code level)
- 0x41a033 walks house+0x50 list -> 0x4118ab (clear flag 8, 0x412732 for 0x40, +0x42/+0x46 = 0xffff, 0x455973 clears tasks).
- 0x417a42(on=0) only resets creatures still in the inside list (0x41a066), which is empty by then.
- Civil_defense states 0x459909 / 0x459885 test only house id, alive, serial; no flag-0x20 test.

## C18 Attacking houses - CONFIRMED
- 0x45967a..0x45972e: hostile, serial saved, walk to 0x418a7a entry (0x45344b, 0x452d4f), attack cell = house+0xc; 0x45956c: ranged -> 0x412cac(0x10, pos) ; 0x412e93..0x412ef7 stop when `d(current, house pos) < type+0x1c4` (`jae` = keep walking).
- 0x4595ab..0x459626: re-validate, 0x452c10(0x7d0, cell).
- attack/10: 15,25,35 -> 1,2,3; 20,25,30 -> 2,2,3; 50,60,70 -> 5,6,7; civilian 10 -> 1.

## C19 Condition - CONFIRMED (+ list detail)
- 0x40427b: `100 * word[0x4aa628 + 12*type.0x1ba]`; table first words 4,5,6,7,10,4.
- 0x41a569: `cond+delta <= 0` -> 0, return false; else clamp to max.
- 0x419428..0x419451 `max / buildsteps (type+0xb8)` integer per step; 0x458243 push 0x14.
- houses.txt set 4 = barracks_house, temple, headquarter_house, headquarter_ship_house, **headquarter_tent_house** (a "tent" but 1000).

## C21 Destruction - CONFIRMED (nuances)
- 0x41858a..0x4185d3 `min(0x78, w*h/0xc8)`; 0x41a7d0, 0x41e5bd; ruin if type+0xfc != -1 and flag 8 (0x418600..0x418621); **BuildingDown (0x4ab290) plays on every arg=1 destruction, ruin or not** (0x418629..0x41864c); storage stock deleted only if finished storage (0x418654..0x418674); 12 slots at +0x1e -> 0x412328(id, 0xff); 0x41a033 ejects.
- Counter 0x41c0dd is in 0x41a723 (only on destruction by damage); "Burn house" (0x41833a direct) does not increment it.
- Owner write: 0x4183f5 in the constructor; no exhaustive scan of other owner-byte writes done here.

## C23 Eskimo projectiles - CONFIRMED (+ draw scope)
- 0x431949 kind 0 branches before 0x43197a..0x431984 (`0x412cf0 == 3` -> return). 0x412cf0 = word [0x4bce17 + 0x33*player] (player < 6, value < 5). tribes.txt TribeId 3 = eskimoes_* houses.
- Draw 0x4314cb..0x43152c has no kind test: projectiles of **any kind** (spears too) from a live, same-serial shooter of tribe 3 are drawn via 0x48ace0; if the shooter dies mid-flight the normal sprite is used.

## C24 Barracks - CONFIRMED (+ gap)
- Table 0x4ab0c8 (8 bytes: good1, good2, n1, n2, newjob word, reqjob word): 0 = 21,15 x1 -> 79; 1,2 = Gold(11) x2 -> 80,81; 3 = 22,23 -> 82; 4,5 Gold x2; 6 = 20,14 -> 85; 7,8 Gold x2; 9 = beer 26 x1, job 0xffff, bit 8; 10 = none, job 0; 11 = none, job 0xffff.
- 0x415e03: 0x419e3d finished barracks, 0x41a066 inside; option 10 returns 21+15 / 22+23 / 20+14 for jobs 79..81 / 82..84 / 85..87 then 0x412945; option 11 0x455973; stock 0x419ae3 >= n then 0x419990.
- Gap: the executor never reads the required-job word (table+6): rank prerequisites are enforced by the GUI only.

## C26 Occupants as targets - UNCERTAIN
- 0x4126d6 needs 0x41e7c0(own cell) and house flag 8, sets 0x48, links via 0x419f73 (inside list only). No map/sector unlinking seen in these two. 0x4555ab ring scan, 0x436ba5, 0x415b8c test no 0x40 flag. Arrow i==0 and every melee cell test the house first. The chain is plausible but whether the object stays in cell/sector lists (or is moved elsewhere on entering by the walk code) is not proven. In-game test needed.

## C27 Hex distance - CONFIRMED (now fully read)
- 0x423e23: dx = x1-x0, dy = y1-y0, absolute values; if |dy| odd: (y1 odd and dx < 0) or (y1 even and dx > 0) -> |dx| -= 1; d = |dy| + max(0, |dx| - |dy|/2).
- 0x423eda fully read. Odd row: 0 (x+1), 1 (x+1,y+1), 2 (y+1), 3 (x-1), 4 (y-1), 5 (x+1,y-1). Even row: 0 (x+1), 1 (y+1), 2 (x-1,y+1), 3 (x-1), 4 (x-1,y-1), 5 (y-1). Dir 10 = y-2, 11 = y+2. = E, SE, SW, W, NW, NE with odd rows shifted east.
- Return value is 1 when a coordinate **wrapped** around the map edge (x to 0 / width-1, y likewise), not a plain failure; ring scans abandon the side on a wrap. 0x423e23 ignores wrap.

## Extra findings
1. Step order: creatures update before projectiles in the same step (0x41b1ca before 0x41b252), so a projectile fired at step L gets n=1 in step L and lands at step L + ticks - 1.
2. 16-bit serial truncation in projectile landing check (C4).
3. ManHit is male-only (C7); melee help call centres on the striker (C7); help calls also fire on house hits.
4. Help call skips rings 1..6 entirely (verified bounds).
5. Sector target pass lacks a human test (C10).
6. Guard RNG skips the target scan on 1/4 of evaluations when standing on a shared cell (C8).
7. Stationing does not check that the house is finished (C14).
8. Eskimo alternate projectile draw applies to all kinds incl. hunter spears (C23).
9. Barracks executor ignores rank prerequisites (C24).
10. Neighbour step reports map wrap; maps wrap toroidally in 0x423eda (C27).
11. House-attack walk stops at d < radius while target search accepts d <= radius.
12. Arrow house test hits construction sites (map-cell flags, not "finished").
