# Hunters sitting in dead tents with pelts: the player had no store (Dec 2026)

Our engine, not the original: every figure is **[O]** (observed in autoplay) unless tagged. Runs
as in `verification_autoplay.md`; `teardown_replacement.md` raised the question.

## What was seen

In verify24, f_010 seed 3, player 0 (Vikings) had two dead hunter's tents, each with one hunter
`Inside carry=-1` holding whole pelts:

- 237,142: dead from about minute 120. Pelts fell from 14.6 to 1.6 by minute 170, then held at
  1.6 until minute 270.
- 209,146: dead from about minute 170. It held 2.0 pelts to minute 264.

Both men left between minutes 266 and 274, as the pelts fell to 0.6 and 0.0. Over the nine games
of verify24 these were the only tents where a man sat inside with a whole pelt for 10 minutes or
more. verify25 has one more: f_010 seed 2, player 3, hunter_tent 21,18. That one is normal: 12
scattered single minutes (44, 57, 97, ...), each the 180 s wait before a hunter carries goods out
(TASK_CARRY_OUT_AFTER_SECONDS), with deliveries in between.

## Why they sat there

1. **Player 0 had no store.** Its menu line reads `stores=1` up to minute 80 and `stores=0`
   from minute 81 to the end. Its only store was its starting headquarters
   (`headquarter_tent_house`).
2. **It was lost to an attack** [I: from the timing]. At minute 80 player 2 was at war with
   player 0 (`war: target=0`), and its attack counter rose from 0 to 68, then 116 at minute 81;
   `near_enemy=24` on player 0's line. No trace line names the destroyed house.
3. **A hunter carries goods out only to a store with room** [V: `task_carry_out_idle` and the
   Hunter branch of `task_decide`, economy_tasks.odin, both through
   `nearest_storage_with_room`]. With no store, each search fails and he waits inside
   (`task_wait_inside`), every TASK_RETRY_SECONDS, for as long as the store is missing.
4. **The AI keeps the last man while the tent holds a whole good** [V: `ai_tear_down_food`,
   computer_script_ai.odin]. With no replacement, `ai_holds_goods` returns before
   `ai_release_last_worker`. The goods can never be carried out, so he stays. (Since Dec 2026 the
   tent is targeted for salvage instead, `ai_salvage_food`: it keeps all its men and comes down
   only once empty, so with no store it still stands.)
5. **The pelts were not lost.** With no store, only builders could have taken them: a pelt is a
   building material, and builders fetch from any house that holds one (`nearest_supply`). The
   last falls, at minutes 264-272, came while a residence tent and a big home were being built
   (the trace's `sites 0:` lines) [I: the fetch source is not traced]. Player 0's fetchable
   pelts read 3, the tents' whole pelts (`4:23/3`).

## The root: a lost store is never rebuilt

`config/ai/default.per` has no rule that builds a store [D: no store or stock row in it]. The
only code that places a store is the outpost rule (`ai_outpost_store`), off by default
(`Outposts = 0`) [V: computer_script.odin]. A computer player whose only store falls stays
without one for the rest of the game. In these runs it then never got enough wood together for
a store tent anyway (`1:2/0`, 0-7 held): the wood its woodcutter made went to other sites.

Players that lost every store, and when:

| Run | Player-game (minute) | Attacker at war with him then |
|---|---|---|
| base20 | f_005 seed 1 P0 (252), f_010 seed 3 P0 (213) | P3, P2 |
| verify24 | f_010 seed 2 P0 (88), f_010 seed 3 P0 (81) | P2, P2 |
| verify25 | none | |

- verify24's two are its largest losses of warriors against base20: f_010 player 0 armed 6
  and 0 in seeds 2 and 3, against 44 and 47 in base20, where the store fell late or not at all.
  `teardown_replacement.md` had left this loss untraced.
- When the store falls depends on how the war goes, which differs run to run once games diverge.
  The teardown rule did not take the store; this is a separate gap.

## Fix: a lost store is rebuilt

The user chose to have a lost store rebuilt [O: the user]. `build-store` (on
`store-count == 0`, first among the building rules) places the cheapest store row, paid for or
not and past the pelt reserve (`ai_storeless_store`; docs/AI.md, "A lost store is rebuilt").

- **Replay.** verify24's code (b8e74bb) with only this commit added, f_010 seeds 2 and 3, 300
  minutes (trace folder `test-tmp/probe24s`):

  | Seed | Store lost | Store site placed | Store standing again | Player 0 armed (verify24 / replay) | Player 0 people |
  |---|---|---|---|---|---|
  | 2 | minute 88 | 88 | 91 | 6 / 37 | 232 / 191 |
  | 3 | minute 81 | 82 | 86 | 0 / 29 | 149 / 191 |

  No later store loss in either game.
- **verify26** (current code with the rule) played out the same as verify25: no player lost
  every store, so the rule never acted. Only the load-time lines differ.
- Not done: letting a dead house's last man go when no store could take its goods. Our stores
  have no limit: `stock_room` gives every store STORE_ROOM (2^40) of each good below Type 27,
  and only cadavers (Type 27) are refused, which never lie in a house [V: economy.odin,
  economy_storage.odin]. So a store with no room for a house's product cannot happen; having
  no store is the only case, and the rebuild ends it within minutes.
