# Skeptic verification of data.md (combat: data dimension)

Method: every address re-read in the disassembly (scratch analysis, not kept) (via a scratch script (scratch analysis, not kept)), tables read from the PE with
a scratch PE reader (scratch analysis, not kept), CIF dumps grepped directly ((scratch analysis, not kept): creature, house and tribe dumps,
the animation-descriptions dumps, the goods and landscapedefs dumps, the mission text dumps), text dumps (scratch analysis, not kept). Nothing in the repo was edited.

Legend: CONFIRMED / REFUTED (with correction) / UNCERTAIN.

## C1 CONFIRMED
- Keyword table: 0x4ad0e8 is the start (Name/'name'); AttackDefense/'atde' at 0x4ad1c0, AttackRange/'atra' at 0x4ad1c8.
- 0x40279d cmp 'atde' -> 0x40288e: byte +0x1c2 = 1st int, +0x1c3 = 2nd int. Record stride 0x1d4 from [0x4bcf80].
- 0x412133: movzx byte +0x1c2; if 0 -> add 10. 0x412156: byte +0x1c3.
- Note: for animals +0x1c0 is a dword written by another keyword (0x4026b3, food list pointer) and +0x1c4 a word (0x4026a0): the
  attack/range getters would read pointer/count bytes for animals. Harmless only because animals never use these paths.

## C2 CONFIRMED
- 0x402867: byte +0x1c4 = R, +0x1c5 = G. Getters 0x4120ff/0x412119.
- 0x423e23 re-read; the python model in the scratch distance script (scratch analysis, not kept) matches the asm line by line; run: 0 mismatches vs repo
  src/cultures/pathfinding.odin cell_steps (same formula).
- GUI 0x44ed9f..0x44eefc: icon 0xea + Defence + text 0x13a(314 "Defence ability"); icon 0xec + AttackRange + text 0x13b (315
  "Attack radius"); icon 0xeb + guard + text 0x13c (316 "Guard range").

## C3 CONFIRMED (+ omission)
- Melee 0x45b2e2..0x45b317: (100-def(victim)) * attack(attacker) idiv 100, then *100/100 (identity). Arrow 0x431a59..0x431b65 identical.
- No RNG call in either path.
- Per-tick check 0x4318d3..0x431903: slot byte [shooter]!=0 and dword [shooter+0x38] == word stored at launch (0x4316db).
- Omission/mislabel: 0x43197c is NOT a shooter state test. 0x412cf0 = word [0x4bce17 + 0x33*player] = the player's tribe (written
  by mission keyword 'trib' at 0x428207..0x42823b). Every kind-2 impact whose shooter's PLAYER has tribe 3 does nothing.
- Latent bug: serial stored as word, compared as dword -> shooters with serial >= 65536 never land arrows.

## C4 CONFIRMED (+ details)
- 0x45b134 / 0x43198c: attack/10. 0x41a723: rel[house_owner][attacker] -= 100 first (even for 0 damage), then 0x41a569(-dmg).
- 0x41a569: hp+delta <= 0 -> hp=0, return 0 -> caller 0x41833a(id,1) destroys. Increases clamp to max.
- 0x40427b: max = word[0x4aa628 + 12*set] * 100. Table counts: set0 4, set1 5, set2 6, set3 7, set4 10, set5 4 -> 400/500/600/700/1000/400.
- houses.txt ConstructionSet values match claim (set3 unused by shipped houses).
- Extra: 0x41a5d1..0x41a63e sets damage-state bits 4..8 of house+0x64: n = min(5, (max-hp)*6/max) (visual damage stages).

## C5 CONFIRMED (+ nuance)
- 0x45a2ad clamp 0..200, returns life==0; init 0x45a0f3 = 0xc8.
- 0x45bd1c: attitude -100 first; `cmp word dmg,0; je exit` at 0x45bd45.
- ManHit at 0x45bdd5 requires 0x45a4c4 (MasterType bit 4 = male) AND dmg > 6. Women never play it.
- GUI 0x450181: life*100/200.

## C6 CONFIRMED
- 0x41b528..0x41b569 builds flags tick%12, tick%180, tick%360, pushed at 0x41b72f..0x41b737; 0x4118e3 tests [ebp+0xc] = tick%180.
- 0x45a3a7: word +0x124 decremented if >0; non-baby (0x45a1b3 bit 5 clear): +0x126 -10, +0x128 -10 (clamped 0..10000);
  human gate 0x45a193; `cmp word +0x126, 0x32; jbe` -> 5x 0x45c114 (life -1, stops on death); else life +2.

## C7 REFUTED
- Correct: table 0x4b582c = 100,0,1,2,3,4,5; per cell house first, then creature; hit -> return; animals (MasterType bit 0 via 0x41203b)
  and children (0x412099) not hit.
- Wrong 1: MELEE tests the milestone (0x45621f(cell,90)) on EVERY one of the 7 cells (0x45b1f7, inside the loop), not just the centre,
  and after removing it the loop CONTINUES (falls to 0x45b255 inc), so one swing can remove a milestone and still hit something later.
- Wrong 2: ARROWS test houses and milestones ONLY on the centre cell (i==0: 0x4319c7 house, 0x431a9f milestone); for i=1..6 the code
  jumps straight to the creature test (0x4319c5 -> 0x431a1d). Arrow milestone removal ends the impact (0x431b98).
- Detail: "object id 90" is landscape def byte +0x28 (Mode) == 90 (0x41e85d); landscapedefs `Name "milestone"` has `Mode 90`.
  Owner = 0x41eab1 territory owner of the cell.
- Detail: 0x415b8c itself applies the hostility test and returns the first adult human of another player the attacker is hostile to;
  if that creature has MasterType bit 0 the whole cell is skipped.

## C8 CONFIRMED
- 0x41c0fa: a==b -> 3; invalid -> -1; v>=70 -> 2; v<=30 -> 0; else 1. 0x41c270 = a!=b && cat==0. 0x41c1f9 clamps 0..100 -> 0x41c14e.
- -100 at 0x45bd38 (creature, rel[victim.player][attacker.player]) and 0x41a737 (house). Manual "If someone is attacked, their
  attitude towards the attacker immediately changes to hostile" (14.2.7.1.1).

## C9 CONFIRMED
- 'dipl' at 0x4286c6 -> 0x42884c: validates both with 0x42a3d9 -> 0x41c14e(a,b,v).
- 0x41be60..0x41bf09: self 100; active (kind != 0) 50; inactive -1; kind1 vs kind2 either way -> 30.
- Missions: 238 SetDiplomacy lines in 34 files; values 30 (68), 50 (116), 70 (54).

## C10 UNCERTAIN
- Kind writes found: 0x471cff (player 0 single-player), 0x470a1d (=1), 0x46acc8 (=2, lobby), 0x46ac85, 0x467b85/0x470d9d (=0).
- Kinds 3 and 4 also exist (0x42dbe1/0x42dbe6 skip 3 and 4; 0x41bc51 treats 1 and 3 alike), so "1 = human, 2 = computer" is
  incomplete (3 is probably a remote human). The writer for single-player computer players was not found by me either; the player
  table is also bulk-serialised (0x429e7f), so kinds may come from the map/save block. Settle in game: start a campaign mission,
  open the diplomacy window before any SetDiplomacy-free AI and check whether the AI starts hostile.

## C11 CONFIRMED
- 0x41b7b4: timeGetTime delta >= 0x53 -> last += 0x53. 0x401000: 12/Speed (0 -> 1). 0x414bb2: events only when sub counter
  [anim+4]==0, matching current frame. All attack anims Speed 12. imul 0x2d0 at 0x42979e and 0x429939 (claim cites +7 bytes).

## C12 CONFIRMED
- 0x4141c1: code-101 (range 0..0x27 only, so 800 never reaches this switch) -> byte table 0x414317 -> 0x4142bf:
  134 -> action 15, 135 -> 16, 136 -> 17, 138 -> 19 (only when anim Mode==1), 140 -> 21, 101 -> sound path 0x4141df.
- 0x45ae9e requires runner action [cd+0x104]==3; jump table 0x45b65b: 15,17 -> 0x45b101; 16 -> 0x45b32d (kind 2 at the task target
  cell, skipped if target word +0x12 == 0x8ad0); 21 -> 0x45b614 (skip if creature byte bit 0x40; 0x4555ab(AttackRange[0]); if task 13
  not already on stack: reset + push 0xd); 19 -> 0x45b5da places landscape "fire_tree" (0x4b5834).
- 140 appears only in wait_* soldier anims (z_animation_descriptions).

## C13 CONFIRMED
- Infantry 11 fr ev 9; Infantry_Indianer 16/11; Pikeman 9/2; Pikeman_Indianer and _Eskimo 17/2; Archer 26/8; Archer_Indianer 41/14;
  SnowBall_Eskimo 39/23; all Speed 12. creatures.txt id-2000 mapping matches.

## C14 CONFIRMED (+ nuance)
- 0x4317a0: kind 2 -> (2d)/3 + 1 (unsigned), else 2d+3; min 3. Impact switch 0x43192e: kind 0 -> 0x45ae9e(8) on the shooter;
  kind 1 -> exit; kind 2 -> damage.
- "No slot free" = 0x43158b(0) fails, which includes the cap of 100 live category-0 projectiles (cmp [esi+4],0x64 at 0x431598).
  The immediate impact bypasses the serial check.

## C15 CONFIRMED
- 14 AttackDefense + 14 AttackRange lines, all on MasterType 2 4 128 types; values exactly as claimed.

## C16 CONFIRMED
- 0x402fb1 archer = bit7 && job in {40,44,79..81}; 0x402fdf 82..84; 0x403003 85..87; 0x40303e rank: 79/82/85->0, 80/83/86->1,
  81/84/87->2, 43->1, else 0. 0x45c0d9 rank+9 for MasterType 128. tribes OverlayRange 9/10/11 -> 3/4/5.

## C17 CONFIRMED
- Rows 0x4ab0c8: [g1,g2,n1,n2,job_out(w),job_in(w)]: 0 bow21+tunic15 ->79; 1/2 gold11 x2 79->80->81; 3 sword22+armour23 ->82;
  4/5 gold x2; 6 spear20+leather14 ->85; 7/8 gold x2; 9 beer26 x1. Goods ids by goods.cif Type: 20 spear, 21 bow, 22 sword,
  23 armor (iron), 14 Clothing A (leather armour), 15 Clothing B (tunic), 11 Gold, 26 beer.
- Discharge 0x415ecd..0x415f2b: 79..81 bow+tunic, 82..84 sword+armour, 85..87 spear+leather, 1 each; 0x412945 runs for every job.

## C18 CONFIRMED (+ nuance)
- r<=2: rings 1..r (0x455668..0x45577d), human+adult+other player+hostile; soldier (bit 7) returns immediately, else first civilian kept.
- r>2: 0x436ba5(player,pos,r,out,soldiers_only=1) then (…,0). Hostile players 0..5 only; best starts r+1; d<=r; nearest, first wins ties.
  0x436ba5 tests adult but has no explicit human test (relies on animals not being in player buckets 0..5).

## C19 REFUTED (partly)
- Task 14 (0x459885..0x459904): radius word house-type +0x1bc (default 25 at 0x4039a5, house record = esi-0xe0), 0x4555ab, direct
  kind-2 launch from the occupant (0x4598e8), occupant attack used at impact. Correct for civilians (attack 10).
- Task 47 (0x4592e0..0x459342) does NOT launch an arrow: on a find it stores the target cell and jumps to 0x459504 -> 0x458d41
  (push 0x7d0) = plays the occupant's own attack animation 2000; the hit comes from that anim's event (archers 135 = kind-2 arrow;
  a melee soldier's 134/136 would apply the 7-cell melee hit at the distant target cell). Task 47 is pushed for MasterType-128
  soldiers with a house (0x45ac33, 0x413527). It is not rate-limited by house+0x74.

## C20 CONFIRMED (+ scope)
- 0x4197bf sets +0x74 = 2 only on the finished-house path of 0x419755 (bit 4 of house byte clear); 0x41b771 iterates all houses
  when tick%12==0 (0x41b1cf). 0x41a84d decrements (not below 0). Only other byte +0x74 writer 0x43fac4 is a GUI object.
- Applies to task-14 shots only; each shooter then waits 4 ticks (0x452dbb(4)).

## C21 CONFIRMED (code part) / mode tie strengthened
- 0x459207: ext (0x412170) byte +0x24 == 1 gate before guard-radius search. Creature commands 20 and 21 (jump table 0x42d8b6
  entries at 0x42d906/0x42d90a -> 0x42d562/0x42d572) write +0x24 = 1 / 2: a two-state player toggle, consistent with
  Aggressive(289)/Defensive(290). Which value is which button and the default value were not resolved.

## C22 CONFIRMED
- 'aiat' -> 0x4291ca -> 0x45dac9 -> 0x45f126 type 2 (Attack); Defend 0x429697 -> 0x45da8e -> 0x45f0cd type 1. 0x46103f: memset 0x28,
  +8 type, +0x1c prio, +0x20 cond, +0x24 tick; clamp 0..100 done by 0x461214 in the wrappers. 8 reads each; missions: Attack 41x8,
  Defend 95x8 args.

## C24 CONFIRMED (+ nuance)
- 0x45f1ce type 4, +0xc category, +0x10 target; exec 0x45efd6: 0x41c14e(AI player, target, 0x41c251(cat)) (cat outside 0..2 -> -1).
- 0x45fd4f: level1 -> +0x6080 (count +0x607c), level2 -> +0x6858 (count +0x6854); 40-byte entries = 5 pairs; max 50 entries.
- Payment 0x436145..0x43619d: rel[arg2][arg1] = level==1 ? 50 : 70 unconditionally (can lower a 70+ to 50), then rel[arg1][arg2] is
  raised to 50 (level 1, if enemy) or 70 (level 2, if enemy/neutral). Both directions change.

## C26 CONFIRMED
- 0x41be55 -> 0x41b7ac -> 0x48d600 with state [[0x4bcb58]+0x14]: multiplier built as 16807, Schrage-style mod 2^31-1.
- 0x45917e: call 0x41be55; test al,3; jne -> 1-in-4 reposition branch.
- Note: a second generator instance at 0x4bdfa8 (0x46423c/0x464246) uses the same routine with separate state.

## C31 CONFIRMED (list incomplete)
- House keyword table 0x4aa678: Name..Ruin; no attack/range/garrison field.
- 0x41a10c/0x41a14e/0x41a180 act only when type +0x48 bit 0x80 and house finished; toggle house flag 0x20 + 0x417a42.
- State 128 houses: tower_house, stock_house, the three HQs, maya_stock, maya_barrack, maya_tower, eskimoes_stock, eskimoes_barracks,
  indians_stock, indians_war_tent, indians_tower. stock_tent and Viking barracks_house lack it.

## Extra findings
1. Melee milestone test on all 7 cells, scan continues; arrows test houses/milestones only on the centre cell (C7).
2. 0x412cf0 is the player's tribe, not a creature state: tribe-3 players' kind-2 projectiles do nothing (data.md line ~221 wrong).
3. Projectile serial word/dword mismatch bug; 100-projectile cap.
4. Task 47 plays the occupant's attack animation instead of launching; only task 14 is capped at 2 shots/s per house.
5. Tribute payment changes both directions.
6. Player kinds 3 and 4 exist.
7. ManHit is male-only.
8. House damage stages in +0x64 bits 4..8; construction set 3 = 700 HP.
9. Mode commands 20/21 write ext+0x24 = 1/2.
10. 0x415b8c returns only the first matching creature per cell; MasterType bit 0 then voids the cell.
