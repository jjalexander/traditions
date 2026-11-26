# How long the spouse a woman looks for stands still

**What is known.** Look for spouse (task 26) resets the target man's task stack and gives him task
50 Wait_for_time(50) (0x459a86..0x459aa9) [V, `fork_a.md`, Births]. The searcher walks to his cell
and re-paths while he stays valid and unmarried. The unit of the 50 is not traced [U]. The engine
reads it as 50 world ticks, 4.15 s (`spouse_freeze_seconds`) [I].

**What the engine does with 4.15 s** [O: autoplay, f_010, seed 1, 2026-11-26]:
- A woman usually needs far longer than 4 s to reach a man up to 50 cells away. He goes back to
  work, and she chases a working man across the map until he enters a house and the search fails.
- In the Native Americans' tribe (player 4), with the scripted computer player, all three women
  were on Look for spouse from minute 2 to beyond minute 14 with no marriage. The first wife came
  at minute 26.
- Brain v4 on the same map and seed: 1 marriage in player 4 after 10 minutes.

**With 60 s instead (experiment only, not adopted)**, at 10 minutes, seed 1:

| Computer player | Marriages, players 0-4 (4.15 s) | Marriages, players 0-4 (60 s) |
|---|---|---|
| brain v4 | player 4: 1 | 2, 3, 4, 2, 2 |
| script | player 4: 0 | 3, 3, 3, 2, 3 |

So the freeze's length sets how fast tribes marry, and through that their growth.

**Settle by.** Probe the original: order Look for spouse with the only single man 30-40 cells away
at work, and log how long his task stays 50 and whether the marriage happens. Or trace the unit of
task 50's argument in its executor.
