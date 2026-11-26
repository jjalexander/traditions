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
- **[M]** The manual describes the technology chart (F8, 14.2.10) only for the player's Vikings.
  In the installed missions the other tribes are only ever computer players (survey of `Tribe`
  commands: no script gives player 0 another tribe; `docs/JOB_SYSTEM.md`).
