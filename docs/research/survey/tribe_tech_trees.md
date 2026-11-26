# Which tribes have a technology tree

Read from `data_v/vg_logic/tribes/tribes.cif` with the engine's `parse_tribes`
(scratch probe, not tracked), 2026-11-26.

| Tribe | id | AllowedHouses | StartHouses | Allowed, not at start | JobsAllowsHouse | HouseNeedsHouses | AllowedJobs ranges |
|---|---|---|---|---|---|---|---|
| Vikings | 0 | 39 | 9 | 30 | 26 | 2 | 0-99 |
| Vikings (second entry) | 1 | 39 | 9 | 30 | 26 | 2 | 0-99 |
| Maya | 2 | 14 | 14 | 0 | 0 | 0 | 0-39, 50-99 |
| Inuit (`Escimo_Colors`) | 3 | 6 | 6 | 0 | 0 | 0 | 0-39, 50-78, 90-99, 43 |
| Native Americans (`Indian_Colors`) | 4 | 11 | 11 | 0 | 0 | 0 | 0-39, 50-78, 90-99, 40-42 |

- **[D] Only the Vikings have a building tree.** Tribes 0 and 1 start with 9 houses and open the
  other 30 through `JobsAllowsHouse` (the first master of a job opens a house) and
  `HouseNeedsHouses`. Maya, Inuit and Native Americans list every allowed house as a start house
  and have no unlock or prerequisite lines, so all their buildings are available at once.
- **[D] Jobs.** The other tribes do have `AllowedJobs` ranges, each with one range of its own
  (Inuit job 43, Native Americans 40-42, Maya the whole 50-99 band). Whether their trades need
  certificates the way the Vikings' do is a job-table question (`docs/JOB_SYSTEM.md`), not answered
  here **[U]**.
- **[D] Houses and their trades** (houses.cif `Inhabitants`, via the job book; the house's
  `workers` value is a count, not a job):
  - Maya: farmer, woodcutter, stock (carrier), fisher, hunter, gold mine, goldsmith, barrack and
    tower (archers); home, three little homes and temple employ no trade.
  - Inuit: stock (carrier), fisher, hunter; home, temple and barracks employ no trade.
  - Native Americans: woodworker and "worker" (both woodworker), fisher, hunter, stock
    (carrier), berry collector, tower and war tent (job 40, the tribe's own archer); two homes and
    temple employ no trade.
- **[D] Trades are shared by every tribe.** Which master opens which trade (`Job_Type.allows`) is
  one table. The gold miner trade opens only from a stone collector master and the berry collector
  trade only from a farmer master. Neither the Maya (no stone collector house) nor the Native
  Americans (no farm) can produce those masters, so their gold mine, goldsmith and berry collector
  can be staffed only by settlers the script places. The missions do that: Maya gold miner and
  goldsmith masters in `c1_11`; Native American berry collectors (masters or trainees) in `c1_03`
  to `c1_09`, `c1_12` and `m_014` (scan of `SetCreature` jobs by the player's `Tribe`).
- **[M]** The manual describes the technology chart (F8, 14.2.10) only for the player's Vikings.
  In the installed missions the other tribes are only ever computer players (survey of `Tribe`
  commands: no script gives player 0 another tribe; `docs/JOB_SYSTEM.md`).

## Proposed trees (engine design, superseded, not implemented)

Superseded 2026-11-26 by the shared Viking tree drawn on each tribe's buildings
(`docs/JOB_SYSTEM.md`, "The other tribes take the Viking tree";
`src/cultures/tribe_houses.odin`). A scratch fixpoint on the installed data with
the variants added: tribes 2, 3 and 4 each open 37 of 39 houses, as the Vikings
do (tailor and merchant have no unlock line); the gold miner and berry collector
gaps below disappear, since each tribe now has the stone collector and farm
variants. The hand-made trees are kept for the record.

Written in the three line kinds `tribes.cif` already uses for the Vikings: start houses,
`JobsAllowsHouse <master> "<house>"` and `HouseNeedsHouses "<house>" "<needed>"...`. A house is
gated only on a master the tribe can produce: a trade open from the civilian list and employed by
one of its start houses (woodworker, hunter, fisher and farmer masters are level 1; the carrier
master is level 6 and gates nothing). Houses that employ no trade are unlock targets or
prerequisites, never gates. A scratch fixpoint (start houses → masters whose trade is open and
employed by an available house → unlocked houses, repeated) reaches every allowed house of each
tribe.

**Maya** (7 at start, 7 later)
- Start: home, little home A, woodcutter, hunter, fisher, farmer, stock.
- Hunter master → barrack. Farmer master → little home B. Woodworker master → gold mine.
- Tower needs barrack. Goldsmith needs gold mine. Temple needs goldsmith. Little home C needs
  little home B and goldsmith.

**Inuit** (4 at start, 2 later; six houses allow only two tiers)
- Start: home, fisher, hunter, stock.
- Hunter master → barracks. Fisher master → temple.

**Native Americans** (5 at start, 6 later)
- Start: home, woodworker, hunter, fisher, stock.
- Woodworker master → worker. Hunter master → war tent. Fisher master → berry collector.
- Second home needs home and worker. Tower needs war tent. Temple needs berry collector.

**Needed beside the trees (a new rule, not proposed silently):** the Maya gold mine and goldsmith
and the Native American berry collector open as houses but stay unstaffed unless the script places
their masters, because their trades open only from stone collector and farmer masters. Making them
staffable in free play needs a per-tribe trade opener (for example the woodworker master opens the
gold miner trade for the Maya, the fisher master the berry collector trade for the Native
Americans), applied in `tribe_trade_open` and in the settler certificate check.

