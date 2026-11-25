> Full static trace; where it differs from left_out_mechanics.md, that file wins.

# Fork A: death (Q3), player elimination (Q12), births, families and marriage (Q11)

All work here is static. Addresses are VAs in the disassembly (scratch analysis, not kept). Tags: [V] read in code, [D] data, [M] manual,
[I] inferred, [U] unknown, [A] guessed value.

## Human record H: the family fields (new)

These offsets come from the init at 0x416409 and the destructor at 0x41650d. H is the record that
0x412170(creature) returns. P = H+0x170.

| Offset | Meaning | Evidence |
|---|---|---|
| H+0x02 | creature id (back-link) | 0x416437 |
| H+0x04 | **home** house id, or -1. 0x4121bb reads it; 0x41676b writes it | 0x41643b, 0x416777 |
| H+0x06 | **workplace** house id, or -1 (0x4121ce) | 0x41643f, 0x4167cf |
| H+0x0c | **spouse** creature id, or -1. 0x416732 = married; 0x416718 sets it only if free; 0x4124c9 reads it | 0x416443 |
| H+0x0e | **mother/child link**, or -1, symmetric: a mother holds her baby/child, the child holds its mother. 0x41673e sets it only if free; 0x416758 tests it; 0x416764 clears it; 0x4124f1 reads it | 0x416447, 0x4155df..0x4155ee |
| H+0x10..0x16 | 4 **acquaintance** slots (creature ids, -1 free) | 0x41646c |
| H+0x18..0x1e | **affection** value per slot, u16 | 0x416470 |
| H+0x20 | **wants to marry** flag. When set, slot 0 (H+0x10) holds the chosen one | 0x41647c, 0x416c74 |
| H+0x22 | **birth order**: -1 none, 4 = boy (job 4 `baby_male`), 5 = girl (job 5 `baby_female`) | 0x41644b, 0x41577f; creatures.cif MasterJob 4/5 [D] |
| H+0x25..0x28 | characteristics. The init rolls 6 random +1s (0x416450), so every new human record gets them | 0x416450 |

House occupancy (`house+0x1c`, 12 slots of {u8 role mask, u8 family no., u16 creature id}) [V 0x4186fe,
0x418785, 0x418931]:
- Role masks: 1 man, 2 woman, 4 child (resident roles, mask 7); 8/0x10/0x20/0x40 worker roles (mask 0x78).
- 0x4121e1 gives a creature's resident role: 1 for an adult male, 2 for an adult female, 4 for a child or
  baby.
- `house+0x4c` = number of families, recounted by 0x418931 on every change:
  - each resident woman starts a family, and her spouse and her child (H+0x0e) join it;
  - every other resident (a single man, a child without a resident mother) is a family of his own.
- Capacity (0x418a3f) comes from the house type's +0x4a: 0 → 1, 1 → 2, 2 → 3, 3 → 5 families. It applies
  only if the type's +0x48 bit 1 is set (a dwelling).
- Room test 0x418820(creature, role) is true when any of these holds:
  - the creature is already a resident;
  - the creature's spouse is a resident;
  - the role is child (4);
  - families < capacity.
  0x419c27 wraps it with the dwelling-type check.

## Q3 Death

### Rule

Both deaths call `0x411203(creature, 1)`:
- starvation: 0x45c114 → 0x45c1ca;
- wounds: 0x45bd1c → 0x45be8c.

It does the following, in order [V unless tagged]:

1. **Counters and messages.**
   - Starvation adds 1 to the player's death counter, `[0x4bcb58] + player*0x1c + 0x24` (0x45c144). The
     wound path does not touch it. Instead it credits the kill statistics 0x41c0c0(victim player,
     attacker player) (0x45be77) and worsens diplomacy towards the attacker (0x41c1f9(…, -100) at
     0x45bd40).
   - Either way, the local player gets message 0x19 at the position (0x45d1bf) and `Jingle_Death` (starvation).
   - 0x45ce9b(player, creature, 0xff) clears the creature's pending messages (0x411259) [I: id 0xff = "all"].
2. **A skeleton stays on the map.**
   - With the corpse flag set (always, on these two paths), the creature type's `Corpse` landscape (CT+0x1d0)
     is used (0x4112df) [V; field identity I].
   - Humans have no `Corpse` key [D creatures.cif: only animals have `good_cadaver_*`]. So the code picks
     **`human_skeleton_NN` with NN = rand%10 + 1** (string 0x4aaf68, 0x4112ed..0x411316).
   - It is placed at the creature's cell. An existing landscape there is removed first (0x41e89b → 0x41e25a),
     and the skeleton is placed if the cell allows it (0x41e17d → 0x41e190).
   - The skeleton elements have no `AddNextLandscape`, so they are **permanent** [D landscapedefs:
     `human_skeleton_01..10`, `FlagSet 2 4 8 16`, group `skeletons`].
   - Exception: mission type 2, number 6, player 4 gets no skeleton (0x4112c0..0x4112d6, campaign special).
   - `0x411203(creature, 0)` (the command 0x42d165, script removal) leaves no skeleton.
3. **Every other human forgets him.** 0x4113d8 loops over all humans and calls 0x416d1d(dead id):
   - it clears any acquaintance slot H+0x10..0x16 holding him;
   - if he was someone's chosen one (H+0x20 set and H+0x10 == dead), it clears that wish too.
4. **Creature cleanup.**
   - 0x4117f0 clears his selection or UI entry (creature+0x4a → 0x45d688);
   - 0x4118ab resets the task stack (0x455973);
   - it releases his home (H+4, role mask 7, via 0x41681d → 0x416777 → house 0x418785) and his workplace
     (H+6, mask 0x78, → 0x4167cf);
   - then it destroys the human record (0x4163ac → destructor 0x41650d).
5. **Destructor 0x41650d** [V]:
   - releases the home and workplace slots again (idempotent);
   - **spouse**: the spouse's H+0x0c is set to -1, so the widowed spouse is simply **single** again. She
     keeps her home, her child link and her role. She can be married again (Search_Partner accepts any
     unmarried adult);
   - **mother/child link**: the other side's H+0x0e is set to -1. An orphan keeps its home (its own H+4)
     and stays a child of that house. A mother who loses her child loses the link, which re-enables a
     birth (see Q11).
6. **Carried good and gear: lost.**
   - Nothing on the death path reads P+0x151/0x152 (carried good) or P+0x138.. (gear) [I: grep of
     every P+0x151 reader; none is on the removal path].
   - The person block is freed with the record. No good is dropped on the ground.
7. **Home and workplace after death.**
   - The home slot is freed and the family count recomputed (0x418931), so the dwelling has room again.
   - The surviving family (spouse, child) stays.
   - The workplace slot is freed. No replacement worker is assigned on this path [I].

### Implementable summary
- On death:
  - place a random `human_skeleton_01..10` (permanent) at his cell;
  - remove the walker; drop his carried good and gear (both lost);
  - free his home slot and workplace slot;
  - set the spouse's partner to none and the child's or mother's link to none;
  - remove him from everyone's acquaintance list;
  - starvation only: death counter +1.
- The widow, widower and orphans keep their homes. The widowed partner may remarry.

### Open points
- The skeleton's `FlagSet 2 4 8 16`: whether it blocks walking or building [U; landscape flag meaning].
- Whether a free workplace slot is refilled automatically [U; out of this scope].

## Q12 Player elimination

### Rule [V]

- Gate: the player block runs at `t % 720 == 0` (0x41b56e). There 0x41b92d acts only when the world tick
  `[0x4bcb58]+8 > 720` (0x41b932).
- For each of the 6 player slots (0x4bcdf0, stride 0x33) whose state is active (0x41b75a: state not in
  {0, 3, 4}):
  - it reads the player's latest statistics sample (0x42bdad → 0x42bd58: the per-player history at
    tick/12);
  - if there is no history, or the sample's first word (**population**) is 0, the player is eliminated
    (0x41b98c).
- **Population** is written by 0x42bed5 (`inc word [sample]`, 0x42bf20) for **every creature in the
  creature pool whose owner byte (+3) is that player**, before any human, age or sex test.
  - So babies, children, women, men, soldiers and scouts all count;
  - houses do not.
  - The player is gone only when he has no creature at all [V].
  - Whether animals ever carry a tribe's owner byte is [I: no; shepherds' sheep may].
- Elimination 0x41b98c:
  - state 1 → 3; state 2 → 4, and the AI controller is switched off (0x45da6c clears its active byte);
    [I: 1 = human, 2 = computer];
  - the local player gets message 0x1b about another player, if he has contact with that player
    (0x41c0b5 → table +0x1ac) (campaign 2/6 player 4 excepted);
  - in multiplayer (`[0x4bcdb1]`), if the eliminated player is the local player, 0x436776 ORs his bit into
    every fog word: he sees the whole map;
  - **nothing removes or transfers his houses or goods** in this path [V negative within 0x41b92d/0x41b98c;
    I overall]. His buildings stay as they are, unowned in effect.
- If the local player is among those eliminated, 0x41b92d returns true. The caller then shows the loss
  (0x440bf6(0, 0x223ab)) and plays the string at 0x4ab8f8 (`Jingle_Lost` per the earlier spec) (0x41b586..0x41b5a7).

### Implementable summary
- Every 720 ticks (59.76 s), once the clock is past tick 720: a player who owns zero creatures of any kind
  is eliminated.
  - An AI stops thinking.
  - The local player loses the mission.
  - The eliminated player's houses stay on the map untouched.

## Q11 Births, families, marriage

### Affection (talking leads to love) [V]
- Talk event (0x45b441 → 0x45b4d8..0x45b514). After the +20 conversation, if talker and partner are of
  **opposite sex** and the **partner is unmarried**, the talker calls `affection(partner)` 0x416c12.
  Only the talker's record changes [V for this call].
- `affection(other)` does nothing if the talker is married or already "wants to marry". Otherwise:
  - if `other` is in the 4 acquaintance slots: its value += 300. If the value reaches **9000**:
    - set H+0x20 (wants to marry) and H+0x10 = other;
    - send message **5** ("wants to marry") (0x416c9e).
    
    So 30 talks are needed, minus the decay below;
  - else, if a slot is free: store other with value 300;
  - else (all 4 slots taken): nothing.
- Decay 0x416bca, every needs tick (0x411921): for a single who does not want to marry, each acquaintance
  below 9000 loses 1. At 0 the slot is freed.
- While the flag is set, the man's idle decision re-sends message 5 at every idle decision (0x45ab0f).
  The woman's branch does not.
  - The message stays valid while the chosen one exists and is unmarried (0x45ccb3..0x45cd1f).
- Message 5 is "wants to marry". It is not the spec's "workplace problem".

### Marriage itself [V]
- `marry(a, b, celebrate)` 0x415163 requires:
  - both creatures exist;
  - the same player;
  - both adult (0x412099);
  - opposite sex;
  - both unmarried.
- Effects:
  1. H+0x0c is set on both sides (0x416718).
  2. **Home choice**:
     - if both have homes, the one closer to the **man's workplace** (0x423e23 distances); if the man has no
       workplace, a's home;
     - if only one has a home, that one;
     - if neither, none.
     - If a home was chosen, both leave their homes (0x41233f takes their families along) and both move
       into it (`set_home`).
  3. Each clears the other from its acquaintance list (0x416d1d).
  4. Both get the pending order **task 25 Goto_Partner** (0x45a383(0x19, 0)): each walks to the other and
     plays animation 1009 (0x3f1) when they meet (0x458f76..0x458fd0 → 0x459986).
  5. If `celebrate`: a visual effect at both positions (0x415634) and `Jingle_Marriage` for the local
     player.
  6. The player's marriage counter `+0x1c` is incremented (0x41542a).
- Callers:
  - **task 26 Search_Partner** (0x459ad7, celebrate 1);
  - the command dispatcher (0x42d188, celebrate 1);
  - the script loader `SetCreaturePartner` (0x42838e, celebrate 0).

### Who starts courtship [V]
- **Task 26 Search_Partner** (0x459962) is pushed (0x455894) from only two places:
  - the player's **"Look for spouse"** command (0x42d5dd) [M p.42 §14.4.7.9];
  - the **AI**: for each of its unmarried adult women, rand%100 ≤ 15 per AI pass (0x45fcf9..0x45fd16).
- So for the human player there is **no autonomous marriage**. Affection only produces the
  "wants to marry" message, and the player must press "Look for spouse".
- Task 26:
  1. **Find a partner** with 0x4558d3: a creature search with radius 0x32 (50) [A unit], nearest first
     [I]. The filter takes a same-player, adult, unmarried creature not inside a building:
     - a man looks for a woman (0x456733);
     - a woman looks for a man who is **not a soldier** (MasterType bit 0x80) (0x4567cd).
     
     **Affection is not consulted** [V filter].
  2. **Walk to the partner.** The target's task stack is reset and he gets task 50 Wait_for_time (50), so
     he stands still (0x459a86..0x459aa9). The walker re-paths while the target is valid and unmarried
     (serial at T+0x18).
  3. **On the same cell** (0x424250): `marry(self, target, 1)`, then animation 1009 (state 3).
  4. If none is found, or the target married meanwhile, the task fails.

### Homes [V]
- `set_home(creature, house)` 0x413214 requires the same tribe and room (0x419c27). Then:
  - it leaves the old home (0x412328);
  - it takes a slot with its role (1/2/4) (0x4186fe) and sets H+4;
  - **the whole family follows**: the spouse (if in another home) and the linked child are moved with
    `set_home` too.
- `leave_home` 0x41233f frees its own slot, then the spouse's and the child's if they lived in the same
  home (recursive). This is the "take away dwelling" command (0x42d1d0 → 0x413344).
- Who assigns homes:
  - the player's "Assign a dwelling" (0x42d1bd, and the creature-to-house click 0x415d96 → 0x415da9);
  - the script's `SetCreatureHome` (0x428417);
  - marriage (above);
  - birth (below);
  - the AI only: AI players auto-house homeless people (0x45eb04..0x45eb30).
  - The human player's homeless settlers never move in by themselves.
- **Homeless woman, message 8** (0x45aabf):
  - at each idle decision, a homeless adult woman runs 0x41799e: the first (array order) finished dwelling
    (house byte0 & 8) of her player with room for her (0x419c27) and within **30** (0x1e) of her
    position (0x423e23 distance, unit as that function);
  - if found, message 8 with that house (parameter 0xa where others use 0xbb8). It stays valid while she
    is homeless and such a house exists (0x45cc6f).
  - She does not move in herself [V: no set_home on that path]. Moving in after the player answers is [U].
  - The manual's "unoccupied for a long time" timer was not found [V negative in 0x41799e].
- **A child who grows up leaves home**: child → adult (0x45a712..) calls 0x416777 (frees the home slot,
  H+4 = -1) and clears the mother/child link on both sides (0x45a779/0x45a787). The new adult is homeless.

### Birth [V]
1. **The order (H+0x22)** is set by 0x415733(woman, boy) to 4 (boy) or 5 (girl), only if she is
   **fertile** (0x412adf):
   - alive, adult, female;
   - **no current child link** (H+0x0e == -1, so one child at a time until it grows up or dies);
   - married;
   - has a home whose byte0 bit 8 is set.
   
   Callers:
   - the player's "Give birth to a boy/girl" (0x42d1b3) [M p.43 §14.4.8.1-2];
   - the **AI** (0x45fc79..0x45fcf5), for a woman who has a home, is married and fertile, when the
     tribe's food statistic is below its limit (`[edi+0x7338]`) and her pantry holds ≥ 3 units:
     rand%100 ≤ 5 → girl; 6..40 → boy; else nothing this pass.
   - No other source: the human player's women never conceive unless ordered.
2. **Task 36** (housekeeping) with an order and a home (0x457bd5..0x457c51):
   - pantry < 4 units (0x419ae3(2,0)): she brings food (task 37), not the random choice;
   - ≥ 4 units and no spouse: the order is cleared;
   - ≥ 4 units with a spouse: she pushes **task 46 Have_Sex_At_Home** on herself, and the husband gets
     task 46 as a pending order (0x45a383(0x2e,0)). He starts it at his next task boundary [I].
3. **Task 46** (0x459bf1), both spouses:
   - state 0: Drop_Good (task 19);
   - state 1: Goto_Home (task 32);
   - state 2 (0x459cdd): if the spouse is inside the home (0x41a066 walks the house's occupant chain):
     the woman sets house+0x64 bit 4, then both wait 50 (0x452dbb(0x32)) [A: unit as task 35's wait].
     If the spouse is not inside, the woman re-issues his task 46 if he is not running it, and keeps
     checking.
     - No home or no spouse: the task fails.
   - state 3, **woman only** (0x459c0d), if she has a home and still no child link:
     - clear house+0x64 bit 4;
     - **take 4 food units** from the pantry (0x419990(2,4,0));
     - start the birth effect at the house position (0x431bc1, sex = order == 4).
     - Always clear H+0x22.
     - The man's state 3 just ends.
4. **The baby** (0x415506, run when the effect ends: event 0x320 at 0x431dae, or at once if no effect slot
   is free):
   - a creature with job 4 (`baby_male`) or 5 (`baby_female`) at the house position (0x41102b);
   - the player's birth counter `+0x20` +1; `Jingle_Birth` for the local player;
   - if the mother still exists (serial check +0x38) and has no child link: mother and baby link
     (H+0x0e both);
   - if the mother has a home, the baby takes a child slot there (role 4, always allowed) and H+4 = home.
   - It is a new human record, so it gets the 6 random characteristic points (0x416409) [V].
   - The effect is 10 particles with random offsets (0x431ca3..0x431cc8). Its flight time is [U, A: a few
     seconds].
5. Babies stay near **their home** (task 41 → 0x4550ce: the house position if they have one, else their
   own position), not near the mother. Growth to child and adult is as the earlier spec says. At adulthood
   the young adult leaves the home.

### Implementable summary (Q11)
- **Marriage.**
  - Talking between opposite-sex singles builds affection (+300 per talk on the talker, -1 per needs tick,
    4 slots; 9000 → "wants to marry" message). Affection never marries anyone by itself.
  - Marriage needs the player's "Look for spouse" (or AI, or script). The searcher walks to the nearest
    eligible single of the opposite sex (women skip soldiers); the target freezes; they marry on contact.
  - The couple moves into the home nearer the man's workplace, families included. Both walk to each other.
- **Homes.** Only the player (or script, marriage, birth, AI) assigns them.
  - A dwelling holds N families (types 0/1/2/3 → 1/2/3/5); a family = a woman + husband + child, or one
    lone resident; children always fit.
  - Assigning or evicting moves the whole family.
  - A homeless woman only suggests a dwelling within 30 by message 8.
  - Grown children move out.
- **Birth.**
  - The player orders a boy or girl for a married, homed woman without a current child.
  - She first fills the pantry to ≥ 4 units, then calls her husband home.
  - Both wait 50 inside; 4 units are consumed; a baby of the ordered sex appears at the house after a short
    effect, linked to the mother and living in the home.
  - One child per mother until it grows up (642 s) or dies.

## Probe recipes (static analysis could not settle these)

All on f_009 (Ice Age; has SetCreatureHome) or c1_01_a (SetCreatureHome and SetCreaturePartner). The
offsets are relative to H (= person - 0x170), so person-relative = H-off - 0x170.

1. **Skeleton and widow** (Q3).
   - `poke` a married man's food P+0x126 = 0 and life P+0x12a = 1, far from food.
   - Log his cell; then `cells` / screenshot that cell for the skeleton.
   - Log the wife's H+0x0c (P-0x164, u16) before and after: expect 0xffff.
   - Log the house's 12 slots house+0x1c..0x4b and house+0x4c (family count) before and after.
   - Check that a carried good (P+0x151) vanishes and no ground good appears.
2. **Birth timing** (Q11).
   - On a married, homed woman, `poke` H+0x22 (P-0x14e, u16) = 4 and pantry `setstock HOUSE 0 50`.
   - Log task ids (expect 36 → 46), house+0x64 bit 4, the pantry tenths (expect -40) and the creature count.
   - Measure: the wait-50 length in world steps, and the ticks from the pantry drop to the baby's creation
     (the birth-effect time).
3. **Affection** (Q11).
   - Log H+0x10..0x20 (P-0x160..P-0x150) of a single man and woman who talk.
   - Expect +300 per talk event on the talker only, -1 per 180 ticks, and the flag and message 5 at 9000.
   - Poke the value to 8800 to see the message.
4. **Search_Partner radius** (Q11).
   - Order "Look for spouse" with single women at known distances; find the farthest accepted.
   - Settles the 50 unit (cells or 0.4-cell units, cf. JobWalkRange).
5. **Elimination** (Q12).
   - In a skirmish, kill or remove (poke life) every creature of one AI player while its houses stand.
   - Expect the AI to stop at the next t % 720, and the houses to remain.
6. **Message 8** (Q11). With a homeless woman within 30 of a free dwelling, find what answering the message
   does (does `set_home` follow?).
