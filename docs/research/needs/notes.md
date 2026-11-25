# Needs research: raw evidence log

These are working notes behind spec_needs.md. Addresses are Cultures.exe VAs in the disassembly (scratch analysis, not kept).
H is the human record (0x412170(creature), pool 0x4bcb4c). P is the person block, H+0x170. T is the
task block, P+4 (= H+0x174, the probe's "ai").

## Clock gates (0x41b518, called each world tick from 0x41b1ca)
- 0x41b528..0x41b569: three flags, t%12==0, t%180==0 (0xb4) and t%360==0 (0x168), are passed to
  0x4118dd(arg1=%12, arg2=%180, arg3=%360) for every creature (0x41b73a).
- 0x4118dd: arg2 gates the needs tick 0x45a3a7 (0x411908). arg3 gates the equipment wear 0x45bc44
  (0x411951). The decision/behaviour 0x45a4e4 runs every tick (0x4119b8).
- 0x41b56e: t%720 gates the player block (lost check 0x41b92d, etc.), not the creature loop.
- House wear 0x4198fe: t%720 (0x2d0), read from [0x4bcb58]+8.

## Field accessors
- 0x45a241(d): P+0x126 u16 += d, clamped 0..10000. Debug label 'energy' (0x4b20a0) = food.
- 0x45a277(d): P+0x128 u16 += d, clamped 0..10000. 'condition' (0x4b2090) = sleep.
- 0x45a1fb(i,d): P+0x130+i u8 += d, clamped 0..250. i=0 'motivation social' (0x4b204c),
  i=1 'motivation religious' (0x4b2030). 0x45a233(i) reads it.
- 0x45a2ad(d): P+0x12a u8 += d, clamped 0..200. It returns true when the result is 0.
  Callers: 0x45a402 (+2 regen), 0x45bdf8 (wounds), 0x45c129 (-1 starvation), 0x460f6c (+10, AI).
- 0x416ec5(k): H+0x25+k = characteristic k (0 strength, 1 stamina, 2 rhetoric, 3 piety).
  0x416e80 caps each at 10 and spends H+0x29 (bonus points). 0x416450 makes 6 random +1 rolls (rand&3).
- 0x45b6d7: jobdescription record for creature-type JobLevel (+0x18a) via 0x4087c5 on [0x4bcae8].
  The record is +0 Energy u16, +2 Condition u16, +4 Motivate[0] (religion) i8, +5 Motivate[1] (social) i8,
  +6 JobEducationValue u16.
- The creature-type record ([0x4bcf80] + type*0x1d4) holds +0x18e = MasterType bits
  (1 ?, 2 human, 4 male, 8 female, 16 child, 32 baby, 64 master, 128 soldier), +0x16e = MasterJob,
  +0x18c = Equipment mask, and +0x164 = a list-key mask (bit 0x100 is the "beer / no auto-eat" group).
  Predicates: 0x45a193 human, 0x45a4c4 male, 0x45ae7e female, 0x45a4a3 child, 0x45a1b3 baby,
  0x45bb00 soldier, 0x41264d merchant (job 72), 0x412605/0x435c1d scout (job 73 or 30).

## Init 0x45a058
- The block is 0x158 bytes.
- A baby starts with food 1500 and sleep 4000. Anyone else starts with food 3000 + rand%8000 and
  sleep 8000 + rand%2000.
- life 200, pending order P+0x11c = 0x35 (none), cooldown P+0x124 = 0.
- Humans: social = religion = 250, equipment P+0x138 = 0, age P+0x154 = 0, P+0x13a = rand%6.

## Needs tick 0x45a3a7 (every 180 ticks)
1. P+0x124--.
2. If not a baby: food -10, sleep -10.
3. If human:
   - if food > 50: life +2;
   - else 5 x (life -1 via 0x45c114, which handles death; it stops if he died).
4. Age P+0x154++.
5. Children and babies stop here.
6. Social and religion each drop 1, unless the settler is male and that need's Motivate is 0 ("frozen").
7. 0x45beec recomputes the four row bonus bytes P+0x12b..0x12e.

## Costs
- Work cycle 0x45b872 (called once from 0x456aa4, task 3 state 2):
  - food -= max(0, Energy - strength); sleep -= max(0, Condition - stamina);
  - social -= max(0, Mot[1] - rhetoric); religion -= max(0, Mot[0] - piety).
- Walking 0x4122e6, called when a step completes (0x413db3/0x413e24):
  - cost = 10 x (on road ? 1 : 2) (0x41d3bf, 0x41f5b2 map flag bit0 set and 0x30 clear);
  - 0x45baab halves it for a soldier, a merchant, or P+0x138 bit 4 (shoes); then food -= cost and
    sleep -= cost.

## Gains
- Home pantry meal +5000:
  - task 23 at 0x45796e (takes 1 unit via 0x419990(2,1,0));
  - task 35 at 0x457ee3, only when food < 7000 and the pantry is not empty.
- Berry bush +2000 (task 22, 0x457b6a, 0x454453(id,2,1)). Store or producer +2000 (0x45319e /
  0x4531f4).
- Beer (0x45a950): n = min((10000-food)/400, beer units in slot 3); food += 400n; beer -= n.
- Sleep outdoors (task 24 state 6, 0x457a8f): +1000; a soldier gets +10000, a scout +5000.
- Home visit (task 35):
  - sleep +5000, and +5000 more if furniture (house+0x6b);
  - social +250 if 0x4124b5 (spouse) and religion +250 if oil (house+0x6c);
  - then wait 10 (0x452dbb) inside, hidden.
- Walk home (task 32) arrival: social +250 if 0x416732.
- Animation event 130 (0x45b441):
  - talk (task param 0): +20 to the talker and +20 to the partner if 0x45b6b3;
  - pray (param 1): + the site's landscape type +0x42 byte (MotivateReligion: temple and HQ 50,
    graveyard 100). The religion animation has events at frames 100, 200 and 300, so one prayer
    gives 3 x 50.
- AI soldiers (0x460ed2, AI module): food +5000, sleep +5000, life +10.

## Decision 0x45a4e4 (each tick; nothing while P+0x124 > 0)
- Busy (stack slot 1, P+0x20, non-empty):
  - run the executor 0x4528b2, and return while it is busy;
  - when the stack has just emptied and no order is pending, switch on the last failed command
    (P+0x100, written by 0x452b3c):
    - 0x15: "hungry" message if food < 1000;
    - 0x1d: retry the other motivation;
    - 0x24: social retry, or task 0x1d;
    - default (not a soldier): 0x45b941(2), then push task 1.
- Idle:
  - a pending order;
  - growth: baby > 18 ticks becomes a child, child > 42 becomes an adult (message 7);
  - a job change;
  - food < 2500:
    - if type+0x164 has bit 0x100: beer, then message 0 if still < 2500;
    - else push task 21 (eat), with message 0 if food < 1000;
  - position check: task 34;
  - baby: task 41;
  - sleep < 2500: task 24;
  - child: task 40;
  - woman: homeless message 8; 0x45b845 true pushes task 36 (housekeeping), else social;
  - man: workplace checks, the urgent social check 0x45b845 (else 0x45b941), equipment shopping
    (every other decision; table 0x4b57e8 = (1,12),(2,13),(4,16)), work task 3 / merchant 5,
    default 0x45b941(2) or task 1.
- 0x45b941(exclude):
  - pick the need with Motivate > value; else the lowest-valued need with Motivate > 0; default
    index 0;
  - if that value < 60, push task 29 (0x1d) with param = index.
- 0x45b845: true iff social >= Mot[1] and religion >= Mot[0].

## Task ids (table 0x459f68, 1-based)
| Task | Handler | Meaning |
|---|---|---|
| 1 | 0x4568e4 | idle |
| 2 | 0x457b8e | restore look |
| 3 | 0x456950 | work |
| 21 | 0x4577ad | eat search |
| 22 | 0x457af9 | eat at berry, store or producer |
| 23 | 0x457904 | eat at home |
| 24 | 0x4579c4 | sleep |
| 29 | 0x45859b | talk or pray |
| 32 | 0x457642 | walk home |
| 35 | 0x457e48 | in the home |
| 36 | 0x457bb2 | woman housekeeping |
| 37 | 0x457c86 | bring food home |
| 38 | 0x458b8d | equip home |
| 40 | 0x458ef7 | child play |
| 41 | 0x458f31 | baby |

Task 24, civilian path: 2 -> 32 -> 35. If 32 or 35 fails, it falls back to state 4 (outdoor spot,
anim 1001, +1000).

Pop semantics (0x452b1a): success increments the parent's state. Failure (0x452b3c) sets the parent
state to 0xff, parent +0xc = the state it failed in, T+0xfc = the failed command.

## Women (task 36)
- Birth: needs a pending birth order (H+0x22) and a pantry >= 4 units.
- Otherwise rand%3: 0 or 1 -> task 38 (equip), 2 -> task 37 (food).
- Task 37 deposit (0x457d48): count x 2 units, x 2 again if crockery (house+0x6a).
- Task 38: picks the first missing of furniture (17), crockery (18) and oil (25), starting at
  random. At home 0x41a551 sets house+0x6a/b/c = 40; oil also sets house+0x64 |= 2 (fire lit).

## Wear
- House (0x4198fe, every 720 ticks): +0x6a/b/c -1 each down to 0. When oil reaches 0, clear
  +0x64 bit 2.
- Personal (0x45bc44, every 360 ticks), slot P+0x13b+i for flag 1<<i:
  - wooden tool (1) and shoes (4): -2, removed at <= 1;
  - iron tool (2): -1, removed at 0;
  - beer (8): no time wear.
- Pickup sets the slot to 200 (0x45ba91). 0x415fb3 (barracks kit) calls the same setter.

## Death and UI
- Starvation death: 0x45c114 -> the player's death counter ([0x4bcb58]+0x24 per player stride 0x1c),
  message 0x19 at the position, sound Jingle_Death, then 0x411203 removes the creature.
- Wounds: 0x45bd1c(damage, attacker): life -= damage; "ManHit" when male and damage > 6.
- Lost check 0x41b92d (every 720 ticks after tick 720): a player with zero people is eliminated
  (0x41b98c); for the local player that plays Jingle_Lost.
- UI mini view (0x4444c0): 40x2 bars at x 74, y 38/41/44/47. Food and sleep are value*100/10000;
  social and religion are value*100/250, shown only if 0x412099 and 0x412059.
- Full window rows (0x44dd70..): label (dim if the job record value is 0), bar at (22, y+10, 48x5),
  table 0x4b37e8.
- F7 "hungry" filter: food < 1000 (0x4435e3).
