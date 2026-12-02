# Dead houses: how long they stand, refills, and teardown only with a replacement (Dec 2026)

Our engine, not the original: every figure is **[O]** (observed in autoplay) unless tagged. The
rules are in docs/AI.md ("Exhausted houses are torn down", "Only with a replacement"). The
method and run list are in `verification_autoplay.md`.

Superseded (Dec 2026): a dead house no longer waits for a replacement. It is targeted for salvage,
emptied, torn down, and only then is a new site searched for (docs/AI.md, "Exhausted houses are
torn down", "Salvage, then a new site"). The runs below measured the old replacement-first rule;
the new order is unmeasured.

## Dead gatherers' huts were slow, not stuck

`shepherd_sites_verify16.md` listed gatherers' huts that stood dead with one man at minute 300
and guessed that demolish-exhausted never tore them down. The minute-by-minute `ground` lines of
verify19 say otherwise:

- 64 dead gatherers' huts (miners, stone, clay and gold collectors, woodcutters; hunters and
  fishers left out) came down, 1-84 minutes after they went dead, the median about 20.
- The 8 still standing at minute 300 had gone dead 5-51 minutes before, within that range.
- Nothing blocks the teardown; it waits while the last man carries the house's goods out one at a
  time, with breaks to eat and sleep. A probe game (f_005 seed 3, after main's merge) showed a
  dead woodcutter's tent going from 19 wood to 3 in 16 minutes [O: the ground trace's new
  `out<good>=` and worker task fields].

## Dead houses were filled up again

In the same probe game, two dead woodcutter's tents held 2 and 3 of 3 men for minutes after they
went dead. `demolish-exhausted` gives one man back a turn; `keep-staffed woodworker_tent 3`, which
`default.per` runs while a clearing spot waits, sent men back in [O; the rule's reading: I, from
`default.per` and `ai_keep_staffed`, which counted `places` and not whether the ground was live].
Now no rule sends a man into a dead house (`ai_staffing_held`).

## Teardown only with a replacement

The user: a building should only be torn down if a suitable replacement has been found [O: the
user]. In verify19, 130 of the 188 dead houses that came down (all kinds, hunters and fishers
too) had, the minute before or the minute they went, no other house of their kind with live
ground and no site of their kind. Every replaceable house is meant: gatherers, shepherds,
fishers and hunters.

- A replacement (`ai_replaced`): another house of its kind with live ground, a site of its kind,
  or a site placed now by `ai_place` in the near and wider rings, which puts it by its good,
  sheep, game or fish like any site of the row.
- It is looked for from the moment the house is dead. A site placed then stays the replacement,
  and so does the house it becomes.
- Without a replacement the house stands; once its goods are out its last man is given back.
- `ai_food_room` no longer counts a dead fruit farm's free place as room: it would bar the fruit
  farm's own replacement.
- Unit test `a_dead_house_comes_down_only_with_a_replacement` (computer_script_place_test.odin):
  a dead fruit farm with 12 bushes 42 steps away gets a replacement site among them and comes
  down; without bushes it stands and its collector goes. The same for a shepherd's house with
  and without sheep.
- In the placement test fixture the shepherd's replacement went up 13 steps from the flock, at
  the near rings' edge: the near rings (20 steps round the store) are searched first, the wider
  ones only when the near ones have no site, as for every row.

## Matrix check (base20, verify20-23)

Runs as in `verification_autoplay.md` (9 games, 36 player-games, 300 minutes). base20 is f2cfbbe,
the code before the rule, rerun so the comparison shares main's merge.

| Run | Dead houses down | ... with a replacement | Dead houses with 2+ men for 4+ min | Dead non-hunter houses at minute 300 (empty / manned) |
|---|---|---|---|---|
| base20 | 185 | 61 | 34 (longest 53 min) | 0 / 9 |
| verify20 | 66 | 66 | 0 | 91 / 7 |
| verify22 | 56 | 56 | 0 | 93 / 4 |
| verify23 | 55 | 55 | 0 | 94 / 4 |
| verify24 | 64 | 64 | 0 | 86 / 3 |
| verify25 | 134 | 68 (66 salvaged) | 0 | 40 / 11 |

| Run | Players ending with no pelt held | ... none fetchable | People | Warriors armed | Kills | Pelts held |
|---|---|---|---|---|---|---|
| base20 | 11 | 17 | 4577 | 697 | 1529 | 1145 |
| verify20 | 9 | 16 | 4535 | 464 | 1365 | 1381 |
| verify21 | 9 | 16 | 4511 | 464 | 1362 | 1367 |
| verify22 | 11 | 17 | 4628 | 495 | 1342 | 1285 |
| verify23 | 11 | 16 | 4535 | 491 | 1340 | 1363 |
| verify24 | 14 | 18 | 4707 | 591 | 1405 | 1144 |
| verify25 | 10 | 15 | 4583 | 708 | 1512 | 1289 |

Warriors armed in the runs before (verify16-19, same rules but for the shepherds'): 664, 632,
645, 615 (shepherd_sites_verify16.md). So verify20-23's 464-495 was a real fall, not
run-to-run swing; verify24's 591 is just below that range.

- **The rule holds.** From verify20 on, every dead house that came down had a live house or site
  of its kind, and no dead house kept two men for more than a minute.
- **The cost: shells.** Houses with no replacement stand empty, about 90 at minute 300. Each
  holds its cell and nothing else; its last man has gone to other work.
- **Warriors armed fell by a third** in verify20 (464 against 697). Causes found in the traces
  and fixed one at a time:
  1. pursue-kit counted a dead house of the trade it needed as standing and waited on it
     (verify21: armed unchanged).
  2. A replacement search that found no site started the row's retry wait, which blocks every
     rule of the row: the miner's row waited out 636 of its samples against 239 in base20, and
     supply-pelts acted 68 times against 98. The search now waits on its own (`a.replacing`,
     120 s per house). verify22: 495 armed.
  3. A dead house's free places counted as room for its trade, and recruiting skips a man while
     a house of his trade has room (`ai_recruit_for` → `ai_open_places`) [V]. A dead land house
     now has no free places. verify23 changed in one game of nine (491 armed). This had been
     read as the cause of f_010 seed 3's player 0 drafting nobody with 16-35 free men; that
     reading was wrong. His barracks held spears, bows and swords but no leather armour,
     tunic or iron armour (barracks goods 14, 15, 23), so he had no whole kit.
  4. **The dead woodcutter's tent.** A tribe with no wood hut may place one it cannot pay for
     (`ai_first_wood_hut`), but a dead tent standing counted as one. A tribe whose last tent
     went dead after its wood was spent could neither pay for a new one nor use the exception.
     verify23: f_005's players 1 and 4 went 161-200 minutes with no wood to fetch in five of
     six games, against 3-33 in base20. A dead one no longer counts. verify24: players 1 at
     16-31 minutes, armed 591, people 4707.
  The retry wait (464 to 495) and the wood hut (491 to 591) moved the totals; the pursue-kit
  and free-places fixes showed no measured gain.
- **Left in verify24:**
  - f_005 seed 2 player 4, 200 minutes without wood (base20: 4). His woodcutter's tent went
    dead at about minute 105, when his fetchable wood had already fallen to 0 (10 held, all in
    workshops' input rows). The replacement placed then, at 338,40 by the exception above, was
    a site nobody could pay for. It counted as the replacement, so the old tent came down at
    once, and the site stood at 0 of 32 to the end. In base20 the tent went dead earlier, at
    about minute 95, with 21 wood to fetch, and the first-wood-hut site placed after the
    teardown was built by minute 115. base20's rules would have done the same at minute 105,
    so the difference is the timing [I].
  - Hunter's tent sites: 93 in base20, 66 in verify23, 76 in verify24 (all sites 678 against
    552 in verify23). A dead hunter's tent stands until a tent site is found, and the site
    must be paid for in wood and a pelt; that path probably carries part of the remaining gap
    [I, not traced].
  - In f_010 seed 3 player 0's two dead hunter's tents, a hunter sat inside from about minute
    170 to 264-272 with whole pelts that did not move (`Inside carry=-1`, 1.6 and 2.0 pelts).
    Traced in `hunters_without_store.md`: player 0's only store had fallen to player 2's attack
    at minute 81, the AI never builds another, and a hunter carries goods out only to a store.
    The same store losses (f_010 player 0, seeds 2 and 3, minutes 88 and 81) are verify24's
    6 and 0 warriors against base20's 44 and 47.
  - **The refund the Inuit lived on.** On f_010 player 3 (Inuit) starts without wood. His first
    woodcutter's site (`ai_first_wood_hut`) waited at 0 of 32 until his fished-out tents came
    down at about minute 45, and their demolition refund built it (base20, all three seeds:
    61-140 minutes without wood). Under the rule the dead fishers' tents stand, as no water
    with fish is left, so the site stays at 0 of 32 and he has no wood all 300 minutes, in all
    three seeds. He arms nobody in either run; his people were 55, 49 and 54 against 36, 43
    and 35. The user allowed salvage (below).
  - f_010's games were the same in verify22, 23 and 24; f_010 players 0 in seeds 2 and 3 arm
    6 and 0 against 44 and 47: both lost their only store to player 2 early and never rebuilt
    it (`hunters_without_store.md`).
- Games diverge from about minute 4, so single players differ run to run; the totals and the
  invariants above are what compare.

## Salvage (verify25)

The user allowed a dead house without a replacement to come down when its refund is wanted
[O: the user]. `ai_salvage_wanted`: the house's demolition refund (half each of its building
materials) holds a material a site of his still owes and his stock cannot cover. It still waits
for its goods to be carried out, as before.

- Warriors armed 708 (base20 697), people 4583 (4577), kills 1512 (1529), players ending with
  no pelt 10 (11). The fall since verify20 is gone.
- 134 dead houses came down: 68 with a replacement, 66 for their refund (fishers', hunters',
  clay and stone collectors', miners' houses). Shells standing at minute 300: 40 empty (86 in
  verify24).
- f_010 player 3 (Inuit) without wood: 136, 47 and 64 minutes (base20: 61, 65, 140; verify24:
  300 in each seed). Minutes without wood to fetch, all players: 3307 (base20 3372, verify24
  4044).
- No dead house kept two men for more than a minute. 11 dead non-hunter houses had a man at
  minute 300 (base20 9, verify24 3); these are last men still carrying goods out, which the
  invariant above does not count against [I, not checked one by one].
- Unit test: `a_dead_house_comes_down_only_with_a_replacement`, its last case: a dead fruit
  farm with no bushes anywhere comes down when a farm's site owes 4 wood he does not hold.
