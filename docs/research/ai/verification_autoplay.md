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
| verify5 | 2b0dd41 + staffable hold | the hold needs a tent a man could work |

## Results

### The warrior draw follows its shares

Shares are spearman 40, archer 25, swordsman 35 (`SCRIPT_KIT_SHARES`).

| Run | Draws (spear / archer / sword) | Armed (spear / archer / sword) | Players arming one kind only |
|---|---|---|---|
| verify | 422 / 135 / 35 | 101 / 85 / 106 | 17 of 36 |
| verify3 | 300 / 256 / 285 | 91 / 42 / 76 | 13 |
| verify4 | 305 / 244 / 273 | 148 / 53 / 67 | 12 |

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

- Births track kills; no species went over its placed count (the map ceiling).
- In verify4 the f_001 rabbit and bear species end at 2, the hunting floor (`breed_keep`). Those
  last two are never hunted, so they breed back.

### Pelts: breeding alone did not keep them coming

Every house costs a pelt, and only hunting brings pelts in.

| Run | Players ending with no pelt held | ... none fetchable | Pelts held, all players | Kills | Warriors armed | People |
|---|---|---|---|---|---|---|
| verify3 | 20 of 36 | 25 | 340 | 519 | 209 | 2560 |
| verify4 | 16 | 20 | 707 | 955 | 268 | 2520 |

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

## Open

- **16 of 36 players still end with no pelt in verify4**, all of f_005 seed 2 among them.
  Tents placed by `supply-pelts` often show 0/3 men and dead ground soon after. The cause is
  being investigated.
- **f_001 player 1** is a garrison with no civilians. It held its pelts for a tent nobody could
  work, holding back 1200 placements. Fixed in verify5: the hold now needs a tent someone could
  staff.
