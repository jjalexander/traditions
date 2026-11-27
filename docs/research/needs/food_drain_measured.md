# Where settlers' food goes (measured in the engine, 2026-11-28)

The user reported that food satisfaction drops too fast. This note checks the engine's food
costs against the original's rules and measures which cost dominates in a running game.

## The original's rules (spec_needs.md R1-R3)

- Needs tick: food -10 every 180 ticks (14.94 s) (0x45a3a7) [V].
- Walking: food -20 per completed cell step off road, -10 onto a road, halved for soldiers,
  merchants and anyone with shoes (0x4122e6, 0x41d3bf, 0x45baab) [V]. A step takes
  ceil(256 / WalkSpeed) ticks, 11 at WalkSpeed 24 [V, measured]. Continuous walking off road
  takes full food (10000) to the eating line (2500) in 375 steps, about 342 s.
- Work: food -(Energy 20 - strength) once per task 3 run (0x456aa4 -> 0x45b872) [V]; the engine
  charges it per workshop cycle, gatherer delivery, builder step and carrier unit delivered
  (`task_credit_work`), the [I] mapping of spec_needs.md R3.

## What the engine does (code check)

- `walkers.odin` adds one to `steps_done` per completed cell step, in the two places a step ends;
  `steps_done` is never reset, so `needs_charge_walk`'s difference charges each step once.
- The step time is `walk_step_seconds` = ceil(256 / WalkSpeed) ticks, x 6/4 speed onto a road
  (0x4172f1): the same as the original's.
- The amounts are config/needs.yaml's, all the original's [V] values.

## Measured (autoplay `--trace-sites`, the `AUTOPLAY minute N needs` lines)

f_010, five brain4 tribes, about 125 settlers, 20 game minutes, seed default:

| Cause | Food spent | Share |
|---|---|---|
| Walking (32,953 cell steps) | 538,130 | 84 % |
| Needs tick (80 ticks) | 98,820 | 15 % |
| Work | 15,033 | 2 % |

- That is about 13 cell steps per settler per minute, about 260 food a minute for the average
  settler: about 29 minutes from full food to the eating line. A settler who walks without
  pause (a hunter, a carrier) gets there in about 6 minutes, as the original's rule gives.
- Steps by what they were walked for (20 minutes): hunters 7,735, storage carriers 7,141,
  gatherers 5,202, fishers 3,608, housekeepers 3,589, builders 1,895, producers 907; need
  errands: equip 972, eat 758, birth 203, sleep 226, talk 329, step out 246, spouse search 97.
  No idle wandering and no step counted twice.
- 201 meals in 20 minutes; average food stays near 5,500.

## Conclusion

The drain is the original's: walking at 20 food a step is by far the largest cost, and the
engine walks at the original's step time and charges each step once. Nothing found charges
more than the original. A slower drain would be a design change (for example
`walking.cost_off_road` / `cost_road` or `passive.food_drain` in config/needs.yaml).

**Decision (the user, 2026-11-28): halve the walking cost**, to 10 off road and 5 on a road
(config/needs.yaml `walking`, and the built-in values). Walking now drains food and sleep half as
fast as in the original; the needs tick and work costs are unchanged. The same 20-minute run
afterwards: walking 278,270 food for 34,442 steps, needs tick 98,290, work 15,752; 99 meals
instead of 201; average food 5,661.

Not checked: whether the original's settlers walk as many steps per minute in the same
situation (probe P2 in spec_needs.md measures the per-step cost only, and was not run).
