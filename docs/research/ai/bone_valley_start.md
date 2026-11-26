# Bone Valley at the start: what each faction gets, and from where

What the five factions of Bone Valley (`data_m/f_010.map`, script `data_m/f_010_a.cif`) start with,
and which differences come from the mission script rather than from the engine. This is the
reference for the all-computer test (docs/AI.md). Read with the autoplay harness, which prints
the script lines and each faction's Player_View at minute 0
(`--autoplay data_m/f_010.map`). The original game was not run.

Tags: **[D]** game data (the script, read by the engine's loader), **[O]** observed in the
engine's autoplay run, **[I]** inferred.

## 1. Script lines that treat players differently [D]

| Line | Players | Effect in the engine |
|---|---|---|
| `Tribe p t` | 2→2, 3→3, 4→4; none for 0 or 1 | Player 0 has no `Tribe` line and uses tribe 0 (the job session's default, docs/JOB_SYSTEM.md). Player 1 has none either, and also gets tribe 0, so both are Vikings. |
| `SetDiplomacy a b v` | all 20 ordered pairs | Every pair is set to 50 except `SetDiplomacy 2 0 30`. The Mayans start hostile to player 0, who is not hostile back (hostile = attitude ≤ 30, combat/SPEC.md 1.3). These lines replace every starting attitude, so the local player's own starting attitudes never show on this map. |
| `AI_UnitLimit p n` | 1: 40, 2: 40, 3: 30, 4: 30 | The original's birth cap for its computer players (computer_player.md §4.1). The engine has no births, so these lines do nothing. |
| `AddHouseStock` | 0: 6 lines, 1: 6, 2: 17, 3: 11, 4: 17 | Starting goods in the factions' houses, as the script gives them. |
| `ForbidJob`, `ForbidHouse`, `AllowHouse` | none | |

There is no `SetCreatureHome` or `SetCreaturePartner` line, so nobody starts with a home or a
spouse. [D: the harness lists both keywords and finds none; the loader's report gives homes = 0,
partners = 0, unmatched = 0, ambiguous = 0. O: every grown settler is homeless, below.]

## 2. Certificates at load [O, V in the engine's code]

The engine grants a certificate at load only to a person the script places with a master's job
(`begin_job_session`, `grant_certificate`). The tribe then counts that job as mastered. No other
path adds certificates, bonus points or goods for any player at load:
- certificates come only from work (`settler_work_done`) or school (`settler_study`);
- goods come only from `AddHouseStock` and production.

The original's free-certificate cheat C2 (computer_player.md §8) gives every certificate to every
creature of a computer player. It is not built, and no code path singles out a computer-owned
settler.

## 3. Inventory per faction at minute 0 [O]

From the Player_View. House kinds come from the house type's state bits, as the house window picks
its panel. A **food producer** is a workshop whose output includes food. No Viking house has food
in its output. [I: the Viking farmer makes grain, which no Viking house turns into food.]

| Player | Tribe | Dwellings | Workshops (food) | Stores | Schools | Barracks | Men | Women | Soldiers | Homeless | Idle men |
|---|---|---|---|---|---|---|---|---|---|---|---|
| 0 | Vikings | 4 residence tents | 7 (0) | 1 HQ tent | 0 | 0 | 10 | 4 | 8 | 22 | 5 |
| 1 | Vikings | 2 home houses | 7 (0) | 1 HQ | 0 | 1 | 10 | 4 | 8 | 22 | 10 |
| 2 | Mayans | 4 | 11 (3) | 1 | 0 | 0 | 7 | 5 | 19 | 31 | 7 |
| 3 | Eskimos | 3 | 5 (3) | 1 | 0 | 0 | 5 | 3 | 16 | 24 | 5 |
| 4 | Native Americans | 3 | 8 (3) | 1 | 0 | 0 | 6 | 3 | 13 | 22 | 6 |

Notes on the classification:
- Player 0's "workshops" include two towers.
- The Mayan, Eskimo and Native American barracks and war tent count as workshops by their state
  bits.

Houses and trades:

| Player | Houses | Trades (count) |
|---|---|---|
| 0 | residence tent ×4, woodworker, farmer, clayworker, stone collector tents, miner house, tower ×2, HQ tent | construction worker trainee 5, woodworker, stone collector, farmer, clayworker, iron miner trainees 1 each; archer_a 4, spearman_a 2, soldier_a 2; women 4 |
| 1 | home house ×2, woodworker, stone collector, farmer, clayworker tents, miner house, barracks, tower ×2, HQ | carrier trainee 1, woodworker, stone collector, farmer, clayworker, iron miner trainees 1 each, construction worker trainee 4; archer_a 4, spearman_a 2, soldier_a 2; women 4 |
| 2 | goldsmith, goldmine, tower ×3, temple, barrack, farmer, woodcutter, home, hunter, little homes A/B/C, fisher, stock | masters: carrier, woodworker, hunter, farmer, fisher, goldminer, goldsmith (1 each); spearman_a 2, spearman_c 2, archer_a 6, soldier_a 8, soldier_c 1; women 5 |
| 3 | fisher ×2, temple, barracks, hunter, home ×3, stock | masters: carrier 2, hunter 1, fisher 2; Eskimo spearman 16; women 3 |
| 4 | worker, fisher, hunter, home2 ×3, temple, tower ×2, war tent, berry collector, stock | masters: carrier 2, berry collector, woodworker, hunter, fisher (1 each); Indian archer 4, spearman 5, soldier 4; women 3 |

Tribal factions start with master workers in each food house. The Vikings start with trainees and
idle construction workers, and with no house that makes food.

## 4. How the tribes die without orders [O]

No-op computer players, 180 game minutes, seed 1 (docs/AI.md, frozen baseline):
- **27 of the 33 dead are soldiers.** The soldiers lost per faction are 4, 3, 7, 7 and 6.
  [I: the metrics do not say whether the 4 killed were soldiers. Under brain v0 nobody is killed
  and exactly 27 soldiers starve.]
- **The first deaths come at minutes 90 to 110** (player 1 at 163).

A soldier is a directly controlled type. He never fetches food: below the eating line he drinks
the beer he carries (NEEDS.md R5). Beer comes only from the barracks kit-out, which the engine does
not have. So every soldier's food runs down to death whatever the player does. The original's
computer player hides this with its soldier top-up cheat C4 (+5000 food every 60 s,
computer_player.md §8) [I: the reason the cheat exists].

The other deaths in the no-op run [I, from the counts above]:
- 3 Viking settlers killed (Mayans hostile to player 0);
- 1 Mayan killed;
- 2 Viking civilians starved.
