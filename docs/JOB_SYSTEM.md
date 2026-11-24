# Job system

The engine recreates Cultures' trades: who may take which trade, how experience
earns a master certificate and bonus points, how the first master of a trade
opens the next trades and buildings for the whole tribe, school, workplaces,
needs by trade, and the job setup each mission script declares. Everything is
read from the player's installed game at runtime; nothing from the game is
copied into the repository.

Evidence tags used below and in the code comments:

- **[D]** read from the installed data,
- **[M]** stated by the manual (`Manual.pdf`, page numbers as printed in the footers),
- **[A]** our own approximation, where neither source says enough.

| File | Role |
| --- | --- |
| `src/cultures/jobs.odin` | Reads the job book from the four tables below and cross-references it. |
| `src/cultures/job_rules.odin` | The rules, each tagged with its evidence. |
| `src/cultures/job_session.odin` | One mission's job state, seeded from its script. |
| `src/cultures/mission_text.odin` | Mission text files, for the names scripts give settlers. |
| `src/cultures/viewer_jobs.odin` | Panels, keys and the settler's look in the game session. |

## Data read

| Table | Fields |
| --- | --- |
| `data_v/ve_graphics/creatures/z_creature_descriptions.cif` | Per `CreatureType`: `MasterJob` (the job number, unique), `JobLevel`, `EducatesJobType`, `AllowsJobType`, `ForbidsJobType`, `MasterType` flags, `NameText`. |
| `data_v/vg_logic/jobs/jobdescription.cif` | Per job level (`Job`): `Motivate` (two weights), `Energy`, `Condition`, `JobEducationValue`. |
| `data_v/vg_logic/tribes/tribes.cif` | Per tribe: `AllowedHouses`, `StartHouses`, `AllowedJobs` ranges, `JobsAllowsHouse <master job> "<house>"`, `HouseNeedsHouses "<house>" "<needed>"...`. |
| `data_v/ve_graphics/houses/houses.cif` | Per house: `Inhabitant` jobs, `NumberOfWorkers`, `NameText`. |
| `data_v/gg_text/ongame_creatures_eng.sal`, `ongame_houses_eng.sal` | Trade and house names, by `NameText` row. A leading `[ ` marks a trade's master form. |

Each creature type is one job, and a mission's `SetCreature` id is that job
number [D: every one of the 19,806 installed placements names a `MasterJob`].

## Rules

**Who takes a trade.** Grown men who are not soldiers [M 11.9: women take no
trade; D: read from `MasterType`, where 2 = human, 4 = male, 16 = child,
32 = baby, 128 = soldier, judged by which types carry each value].

**Which trades a man may take** is personal [M 11.10.3.1.3]. Every man may take
the civilian's `AllowsJobType` trades: woodcutter, contractor, huntsman,
fisherman, farmer, clay-worker, carrier and scout [D; M 11.10.3: the simple
trades open to anyone]. Each master certificate he holds adds the trades its
type allows, for example a master clay-worker may take stonemason, iron miner
or potter [D; M p.23: a master huntsman may become a shepherd or shoemaker, not
a wooden toolmaker]. The tribe's `AllowedJobs` ranges and the mission's
`ForbidJob` commands narrow the list.

**Certificates.** A trainee job leads to a certificate when it educates a job
whose type forbids the trainee job back [D: `EducatesJobType` and
`ForbidsJobType`]. That pairing picks out the 30 civil trades. The soldier
ranks educate the next rank without the back-reference, and merchant and scout
have no master form. A man holding a certificate keeps it for life and is
offered that trade in its master form, never its trainee job again [D, M 14.4.7.6].

**Experience.** A man gains experience only while he works at a workplace whose
`Inhabitant` list includes his job [M 11.10.3.1, 11.10.2: a worker without a
workplace does no work; D]. Every work unit of `WORK_UNIT_SECONDS` (10 s) [A]
adds his job level's `JobEducationValue` [D, our reading: the value is 20, 15
and 10 for the three trainee tiers and 5 for masters]. At
`EXPERIENCE_PER_CERTIFICATE` (1000) [A]:

- a trainee receives the certificate, becomes the master job, and earns one
  bonus point [M 11.10.3.1.2];
- a master, or a trade without a master form, earns another bonus point
  [M 11.7.2: bonus points come from working long enough at a trade].

A woodcutter trainee therefore needs 50 units (500 s); a toolsmith trainee
(level 4) needs 100. Soldiers and civilians learn nothing by working.

**Changing trade** before the certificate loses the experience; certificates and
bonus points stay [M 11.10.3.1 note]. The workplace is taken away, and the new
one can be assigned straight after [M 14.4.7.6].

**Bonus points** raise strength, stamina, rhetoric or piety, at most 10 each
[M 11.7.2]. Their effect on needs is not modelled, because needs are not
simulated.

**School** teaches any trade the tribe already has a master of, without the
usual prerequisite, takes up to `NumberOfWorkers` students (3) [D, M 11.11.4],
and gives no bonus point [M 11.10.3.2]. Study takes `STUDY_SECONDS` (120 s)
[A: the manual says "a short time"].

**The tribe's trades and buildings.** The first master of a job counts for the
whole tribe [M 11.10.3.1.3, 14.2.10]:

- a trade is open to the tribe from the start, or once the tribe has a master
  whose type allows it; the technology chart lights these;
- a house is available when the tribe allows it and it is a start house, or a
  master job has opened it (`JobsAllowsHouse`), or every house it needs is
  available (`HouseNeedsHouses`) [D, M 11.10.3.1.4].

`HouseNeedsHouses` names only the family houses. We read it as "the needed
house types are available". That matches the technology chart, whose lines into
the two family houses come from the clay-worker (who opens the potter's
workshop) and the wooden toolmaker (who opens the furniture workshop)
[M pp.70-71]. The other reading, that the needed houses must stand, is not
modelled; it lives in one predicate (`house_available`). Mission scripts may
forbid a house (this wins over every unlock) or allow one outright.

**Workplaces** take `NumberOfWorkers` people, or one when the field is absent
[D; M 16.3: every workshop without a count takes one worker]. Where the manual
and the data differ, the data is used: the weaving mill takes 3 [D] where the
manual says 1. A player may send a settler only to one of his own houses that
employs the settler's job and has room. Scripted assignments are kept as
written, because scripts send pupils to school and a woman to a fisher's tent;
only a fitting one earns experience.

**Needs** follow the job level: food and sleep always, conversation when the
level's second `Motivate` weight is set, religion when the first is [D; M
appendix requirement rows]. The manual lists no religion for the iron smelter,
whose level carries it [D]; the data is used.

**Looks.** A settler whose job changes is drawn as the new job's creature type,
with its own walk style and remap [D]. A trainee and master of one trade share
both, so earning a certificate does not change the static look. The manual's
master hat is not in these fields.

## Mission setup

`job_session.odin` reads a mission script's `StartUp` section:

| Command | Effect |
| --- | --- |
| `SetCreature <player> <job> <x> <y>` | A settler in that job. A settler placed as a master holds the certificate, and his tribe counts the job as mastered. |
| `Tribe <player> <id>` / `TRIBE` | The player's tribe. No script assigns player 0 a tribe; unassigned players use tribe 0, the Vikings [A]. |
| `ForbidJob`, `ForbidHouse`, `AllowHouse` `<player> ...` | Narrow or widen the player's trades and houses. House names are matched without case. |
| `SetCreatureWork <cx> <cy> <hx> <hy>` | Sends the settler on one cell to the house on another. A cell holding two people is ambiguous and left unassigned. |
| `SetCreatureName <x> <y> <id>` | Names the settler by a row of the mission's text file (`sn <id>` sets a row, each `s` takes the next). |

Player 0 is the human player [A: every `ForbidJob` and `ForbidHouse` in the
installed scripts names player 0]; only player 0's settlers take orders.

## Controls in the game session

With one of player 0's settlers selected, the job panel shows his trade,
progress toward his certificate (or next bonus point), certificates, workplace,
needs and bonus points.

| Key | Action |
| --- | --- |
| B | Change trade [M 16.1]: civilian, mastered trades in master form, then learnable trades, each advanced trade listed under the one it builds on. |
| E | Assign a workplace: take away the current one, fitting workplaces with room (nearest first), and schools when the tribe has a trade to teach. The manual's key is A, which pans the camera in this viewer. |
| Up / Down / Enter | Move and choose in an open list; its opening key closes it. |
| 1-4 | Spend a bonus point on strength, stamina, rhetoric or piety. |
| F8 | Technology chart for player 0's tribe: open trades and houses lit, the rest dark in brackets [M 14.2.10]. |

The panels' layout and labels are our own presentation; the original's
character window and Change Trade list are drawn from GUI art this engine does
not lay out yet.

## Verification

`--check` reproduces the data survey:

```
Jobs: 99 job types, 10 job levels, 5 tribes, 55 workplaces; 276 job references (0 unresolved), 222 house references (0 unresolved), 0 unresolved job levels
Job rules: 30 trades with a certificate, 8 open from the start, 32 opened by a job (32 by exactly one, 3 employed by no house); tribe 0 opens 37 of 39 allowed houses once every certificate is held; 82 people's jobs (0 without a look)
Mission jobs: 45 scripts, 2888 settlers (316 placed as masters), 361 scripted workplaces (341 fit the job, 5 cells unmatched, 5 ambiguous), 84 forbidden jobs, 102 forbidden houses, 8 allowed houses, 47 tribe commands, 0 ignored commands
```

It also names what does not resolve: the trades no house employs, the two
allowed houses no rule opens, and the scripts with unmatched or ambiguous work
cells (`m_003`, `m_014`, `m_015`, `m_018`). The mission numbers were recounted
by an independent script over the same files and agree.

`--smoke-test game` plays the panels with synthetic key presses:

- In Tutorial 1, Sven (a contractor, as the briefing says) is offered huntsman,
  takes it, and is redrawn with the huntsman's spear. The mission places no
  huntsman's tent, so no workplace takes him.
- In f_010, the woodcutter trainee the script sets to work earns his
  certificate after 500 s, his tribe gains a woodcutter master, and the
  workplace list takes his tent away and gives it back.

It writes `test-tmp/game-jobs*.png`. Synthetic tests in `jobs_test.odin`,
`job_rules_test.odin`, `job_session_test.odin` and `mission_text_test.odin`
cover the reader, every rule and the session.

## Limits

- **No construction.** The contractor (55), merchant (72) and scout (73) work
  in no house's `Inhabitant` list, so here they can take their trade but never
  practise it. Tutorial 1's goals (build a huntsman's tent, then make Sven a
  master huntsman) need building, which this engine does not do.
- **Work is continuous** while a settler is assigned to a fitting workplace:
  walking, production, stock and needs do not interrupt it.
- **Thresholds and timings are ours** [A]: `WORK_UNIT_SECONDS`,
  `EXPERIENCE_PER_CERTIFICATE`, `STUDY_SECONDS`.
- **Carriers at workshops.** The manual gives workshops a carrier slot, but no
  workshop lists the carrier job as an inhabitant, and no other field names it.
  Carriers work only at stores, the barracks and the headquarters.
- **`ForbidJob 0 17`** (Tutorial 1) names the carrier's master job. It is
  stored, and has no effect: the carrier trainee job (60) is forbidden too.
- **The house availability rules have one consumer, the F8 chart**, because
  there is no build menu.
- **Not modelled:** soldier promotion (barracks and gold), production
  quantities, the working-area centre, the effect of characteristics on needs,
  and the master hat.
