# Verification autoplays: warrior draw, kit reach, breeding, pelts (Nov 2026)

What our engine's computer players do after the warrior-draw, kit-reach, wild-animal breeding and
pelt-reserve changes, measured in headless autoplay. This file covers our engine, not the original;
every figure is **[O]** (observed in autoplay). The rules themselves are in docs/AI.md ("The next
warrior", "Pelts are kept for a huntsman's tent") and docs/PRODUCTION.md (breeding).

## Method

- Build: `odin build src -collection:traditions=src -out:bin/ap-speed.exe -o:speed` (README,
  headless games).
- Matrix: maps `data_m/f_001.map`, `f_005.map`, `f_010.map` x seeds 1-3, 300 game minutes each,
  `--ai script --truce-soldiers 30 --trace-sites`, the nine games in parallel. 36 player-games.
- Traces were read with scratch scripts (not kept): per player the kit draws, stalls and the step
  before each stall, warriors armed by kit, animals per species per minute, and at minute 299 the
  pelts held/fetchable, people and warriors armed.
- Runs (the trace folders are under `test-tmp/`, not tracked):

| Run | Code | What changed |
|---|---|---|
| verify | before the fixes | weighted draw and breeding in, no hunting floor, no reach check |
| verify2 | 1753351 | hunting floor (breed_keep 2), mate range 12, stall rule, dead-food rule |
| verify3 | 46c5c23 | nested unlocks followed by the reach check, review fixes |
| verify4 | 2b0dd41 | pelt reserve and supply-pelts |
| verify5 | 816d1af | the hold needs a tent a man could work |
| verify6 | e6cb2b7 | hunting judged at the huntsmen's 40-step reach, builders' goods only, pelt brake, herd target, no teardown with pelts |
| verify7 | 8669c3e | review fixes: enemy keeps, owed tent sites, brake releases men |
| verify8 | 96d9109 | a species' last animals not deleted when boxed in |

## Results

### The warrior draw follows its shares

Shares are spearman 40, archer 25, swordsman 35 (`SCRIPT_KIT_SHARES`).

| Run | Draws (spear / archer / sword) | Armed (spear / archer / sword) | Players arming one kind only |
|---|---|---|---|
| verify | 422 / 135 / 35 | 101 / 85 / 106 | 17 of 36 |
| verify3 | 300 / 256 / 285 | 91 / 42 / 76 | 13 |
| verify4 | 305 / 244 / 273 | 148 / 53 / 67 | 12 |
| verify8 | 401 / 307 / 334 (38 / 29 / 32 %) | 335 / 60 / 51 | see Open |

- In verify the swordsman was almost never drawn: its kit was out of reach and the draw was not
  reach-aware.
- From verify3 on, all three are drawn. The archer comes out above its 25 share and the spearman
  below 40. A kit set aside after a stall drops out of the first pass, and the spearman's chain
  (joiner) stalls most often.
- Kits blocked late in the game: 0 in verify3 and verify4. Once the reach check covered nested
  locks, no player waited with a kit out of reach.

### Breeding keeps every species alive

| Run | Species extinct at minute 300 | Born | Killed |
|---|---|---|---|
| verify | snow rabbits, ice bears (f_001, f_010) | | |
| verify3 | none | 534 | 520 |
| verify4 | none | 948 | 956 |
| verify7 | snow rabbits, f_001 seed 1 (the last two deleted, boxed in, no kill) | 1458 | 1504 |
| verify8 | none | 1456 | 1502 |

- Births track kills; no species went over its placed count (the map ceiling).
- In verify4 the f_001 rabbit and bear species end at 2, the hunting floor (`breed_keep`). Those
  last two are never hunted, so they breed back.

### Pelts: breeding alone did not keep them coming

Every house costs a pelt, and only hunting brings pelts in.

| Run | Players ending with no pelt held | ... none fetchable | Pelts held, all players | Kills | Warriors armed | People |
|---|---|---|---|---|---|---|
| verify3 | 20 of 36 | 25 | 340 | 519 | 209 | 2560 |
| verify4 | 16 | 20 | 707 | 955 | 268 | 2520 |
| verify5 | 16 | 20 | 707 | 927 | 282 | 2528 |
| verify6 | 12 | 18 | 1139 | 1531 | 400 | 2641 |
| verify7 | 12 | 17 | 1061 | 1501 | 447 | 2653 |
| verify8 | 11 | 17 | 1062 | 1499 | 446 | 2653 |

- In verify3 the herds stood full on f_005, about 200 animals, yet 20 players ended with no pelt.
- At f_005 seed 2, minute 120, every tribe's hunter's tent had seen no game for up to 7199 s
  (0/3 men). Meanwhile 12-35 animals grazed 41-80 steps from each store.
- That long-dead tent counted as room for a hunter. It therefore barred every new tent
  (`ai_food_room`), and with no pelt nothing else was affordable.
- verify4 adds three rules:
  - the long-dead room exception;
  - `supply-pelts`, a tent by the nearest huntable animal;
  - the pelt reserve.
- The result: kills nearly doubled, pelts held doubled, and warriors armed rose by 28%. People
  fell by 1.6%, within run-to-run noise. 16 players still end with no pelt (see Open).

- An investigation of verify4's zero-pelt players (traces and code, each finding checked by a
  second reader) found:
  - **Tents went dead too soon.** A tent was judged dead with no game within 15 steps of its
    anchor, while hunters search 40 from the door. About 50 f_005 tents went dead 3 minutes
    after they were finished, and their crews were cut to one man while still bringing pelts in.
  - **build-food blocked supply-pelts.** A failed build-food search round the store started the
    tent row's retry wait, which kept supply-pelts off for hours.
  - **Tent sites starved.** Affordability counted pelts in workshop input rows, which builders
    never fetch, so tent sites stood unfinished at 24/32 and counted as hunting.
  - **The hold engaged too late**, at the last pelt.
  - **Teardowns lost pelts.** A torn-down tent dropped 8-16 pelts on the ground.
  - **Lone animals.** The target was a single animal, which walked off while the tent was built.
- A code review of the fixes found more:
  - game in an enemy's keep counted as huntable;
  - a tent site still owed its pelt counted as hunting;
  - men already in pelt workshops kept drawing pelts;
  - two kit material checks still counted input rows.
- All are fixed (docs/AI.md, "Pelts are kept for a huntsman's tent"). From verify3 to verify8:
  - zero-pelt endings fell from 20 to 11;
  - kills almost tripled;
  - pelts held tripled;
  - warriors armed doubled;
  - people rose by 3.6%.
- In verify7 one species died out through a different route. The last two snow rabbits on f_001
  seed 1 were deleted with no free step (0x411a5e), boxed in beside a building, with no kill.
  verify8 keeps a species' last two from that deletion (docs/PRODUCTION.md), and no species died
  out.

## Open

- **11 of 36 players end verify8 with no pelt.**
  - 3 are the f_001 garrison: player 1 has no civilians and cannot hunt.
  - The other 8 end with nobody hunting and no hold. Either no herd lies within 80 walk steps of
    the store, the tent row is waiting out a failed search, or nobody can work a tent. Not
    investigated further.
- **The kits armed lean to the spearman** (335 / 60 / 51 in verify8), though the draws follow
  the shares.
  - The spearman's kit is the cheapest to complete.
  - When a drawn kit is not complete, `ai_arm_recruits` arms with any complete kit in a fixed
    order, swordsman, spearman, archer, and the spearman's kit is the one most often complete.
  - The draw itself is the user's weighted random, which they chose.
- **The trace's game bands count fish.** On f_010 they overstate the land game. Left as is, so
  the runs stay comparable.
