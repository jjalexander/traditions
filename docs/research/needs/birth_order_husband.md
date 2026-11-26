# The birth order and the husband's pending order

**Finding.** When the player gives a wife "Give birth to a boy / girl", the same order is also
queued as her husband's next order, right away [O: the user, playing the original]. He goes home at
his next task boundary and waits there for her, even while she is still filling the pantry.

**What the static trace said.** `fork_a.md` (Births, step 2) traced only the housekeeping side:
- Task 36 (0x457bd5..0x457c51) gives the husband pending order 46 (0x45a383(0x2e,0)) once she has
  at least 4 pantry units and pushes task 46 herself [V].
- The player's ring handler for the order (0x42d1b3) was read only as far as setting her order
  (H+0x22: 4 boy, 5 girl). Whether it also calls 0x45a383(0x2e,0) for the husband was not traced
  [U: 0x42d1b3 past the order store].

The user's observation is that it does, so the engine now queues the husband's order at both
points. Queuing it twice is harmless: the pending order is a flag, and task 46 (0x459bf1, state 2)
already re-issues it while he is not on it.

**Both work to fulfil the order** [O: the user]. While the pantry holds fewer than the birth's 4
units, the husband brings food to it as well, instead of only waiting at home.

In the engine (`task_birth_help`, `economy_orders.odin`), he makes the same run as her task 37:
- one food unit from the nearest house holding food within his walk range, carried home;
- he does this at his first decision after the order, and again while he waits at home with the
  pantry short;
- after each run he goes back to the birth;
- with no source in reach he simply goes home and waits.

How the original's husband finds his source, and the size of each run, were not observed [U]: the
engine reuses her task 37's choice.

**They coordinate to have the child as fast as possible** [O: the user]. The user's example: the
husband stands by the store and fetches the last unit, while the wife waits at home with 3 units
in the pantry.

The engine's rule (`birth_should_fetch`, `economy_orders.odin`):
- **Food in transit counts.** Each spouse counts the food the other is already carrying home
  (`birth_food_needed`: the missing units less the runs under way).
- **One unit missing:** the one with the shorter run goes. The run is measured in cells from where
  they stand, to the nearest food within their walk range, then to the home (`birth_run_cost`).
  The other goes home and waits. The wife goes on a tie.
- **More missing, or the spouse already on a run:** both go.
- **Neither has food in reach:** the wife tries, and her housework fails as before.
- **Waiting at home:** whoever is waiting rechecks every step and goes out when the rule sends them.
- **The birth's wait** (both inside, `birth_wait_seconds`) starts only once both are home and the
  pantry holds its 4 units, so the one who got home first waits for the last unit.

The tie rule and the cost measure (cell steps rather than the walker's real path) are the engine's
choice [A].

**The engine.** `player_commands.odin`, `Command_Give_Birth`:
- sets her `birth_order`;
- sets the husband's `birth_call` when she has a husband.

At his next decision (`task_need_check`) he starts task 46. He walks home and waits in
`task_birth_home`. Two outcomes:
- She comes in (after the pantry run, if one was needed): both wait `birth_wait_seconds` and the
  baby is born (`task_birth_done`).
- She loses the order (no home or spouse left): he ends his task 46 and goes back to work [I].

**Settle by.** Read 0x42d1b3 after the order store, or watch the husband in the original with the
probe: give the order while her pantry is empty and log when his task changes to 46.
