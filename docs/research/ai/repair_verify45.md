# Computer players' repair: verify45 and verify46

Our engine, not the original [O]. Verification autoplays of computer-player repair (f_001, f_005 and
f_010 x seeds 1-3, 300 minutes, truce until 30 soldiers), against verify44 (hunters take carcasses
first). The original's AI sends 2 builders to a finished house that needs repair
(computer_player.md §3.3) [V]; docs/AI.md, Repair, has the rule as built.

## What the runs held besides repair

verify45 and verify46 also hold the tribes' temples as prayer sites (32326a5) and staffing by trade
and mastery (8185e08). A bisect on f_001 seeds 1-2 at those two commits ended as verify44 did:
player 0 had 114 and 141-143 people at minute 299, player 1 had 22 [O]. On f_001 the repair commit
alone changes the outcome.

## verify45: repair with no enemy check

| | verify44 | verify45 |
|---|---|---|
| People, all players | 2088 | 1443 |
| Warriors armed | 541 | 376 |
| f_001 player 0 people, seeds 1/2/3 | 114 / 141 / 138 | 0 / 0 / 0 |

On f_001 the garrison (player 1) hit player 0's houses in minutes 3-10. Player 0's builders went to
repair them from minute 17. Player 1's attack orders rose from 216 to 1987 and player 0 was dead by
minute 41 in every seed [O: f_001_1, end script line, minute lines].

## verify46: no repair in an enemy's keep

A house whose door lies in a known enemy's keep (`economy_near_enemy`: 12 cells of a hostile
soldier, 15 of a hostile house) gets no builder.

| | verify44 | verify46 |
|---|---|---|
| People, all players | 2088 | 1843 |
| Warriors armed | 541 | 453 |
| f_001 player 0 people, seeds 1/2/3 | 114 / 141 / 138 | 0 / 0 / 116 |
| f_010 player 4 people, seeds 1/2/3 | 146 / 104 / 186 | 0 / 166 / 185 |
| f_010 player 0 people, seeds 1/2/3 | 0 / 171 / 0 | 0 / 166 / 97 |

Repair orders per player and game: 0-20.

## Why f_001 still goes wrong (seed 1)

- The run first departs from the no-repair run at minute 17, when a builder leaves the hunter's
  site for a repair [O: first differing log line].
- Player 1's soldiers have no food. Without repair they die spread over minutes 34-60, its war
  ends near minute 55, and by then player 0 has soldiers: player 1 never attacks again.
- With repair they die bunched in minutes 33-36 (39 to 22 people). Its war ends at minute 35, a new
  one starts at minute 38 with new rally points, player 0 has armed nobody yet, and is dead by
  minute 60.
- Player 0's tower guards did not change in minutes 30-37 (Guard steps equal in both runs), so the
  bunched deaths are not his archers' doing [I: most likely the soldiers' food timing, shifted by
  the early divergence; not traced further].
- Also holding repairs while a hostile soldier stands within 25 cells of the house (an experiment,
  not kept) still left player 0 dead in seeds 1 and 2, with 4-6 repairs a game.

## The stonemason's tent with no stone (found on the way)

In the user's live game, and in autoplay f_005 seeds 1-3, player 2 (Native Americans) replaces its
spent stonemason's tent at 31,314 with one at 9,362 (site placed at minute 66 in seed 1). The map's
nearest stone placement lies 37 cell steps from that anchor [D: f_005.map placements]. The AI's land
memory marks it dead from the time it stands, it never takes a worker, and holding 0.6 stone it is
never torn down [O: ground lines, minutes 112-299].

Traced in f_005 seed 1 (a temporary print at the site placement, and the ground line's
`door= nearest= reach=` fields, kept in autoplay):
- At placement (minute 65) the search counted exactly the 3 placements it needs within 30 walked
  steps of the anchor: stone at 25,364, 23,366 and 14,384 [O]. None of them is on the map at the
  start, so something laid them during play.
- By minute 110 none is left: from the door (8,365) the nearest stone is 31 cell steps off and no
  stone lies within the men's walked reach of 40 [O].
- The old tent at 31,314 died the same way: a stone 15 cell steps from its door, none in its walked
  reach [O].
- Refunds and surplus piles are laid as the good's pile elements, which the land search leaves out
  (`player_view_land_spots`) [V: construction_drop_goods, economy.odin pile_elements]. What laid
  these three, and whether a pile's later stages are pile elements too, is [U]. The fix waits for
  that answer.
