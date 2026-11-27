# A well's site digs its own water holes

**The original, as read and observed** (`wells_growth_planting.md` §2-§3 [V],
`well_on_snow_probe.md` [O]): a well needs ground water ≥ 10 on hex rings 1..3. Only shores and
wet sand have that. Elsewhere the player gives "Dig for water" orders (construction.md §9) and
idle builders dig water holes, one BuildRiver each. Each hole adds 10 to the water of the terrain
points round it, wrapping at 16. One hole on snow (water 0) is enough. The probe placed, built and
ran a well that way.

**The user's rule** (2026-11-27, chosen over the original): "Remove 'Dig for water'. Just add more
time to how long it takes to build the well, depending on how much digging would be necessary to
achieve the requirements for the well." The engine has no water orders, no digging builders and
no computer-player digging plan.

**The engine** (`economy_digging.odin`, `economy_construction.odin`):
- **Placement.** A well passes the water test where the ground is wet already, or where holes
  could make it wet (`well_dig_plan`). The plan takes the fewest holes that bring one terrain
  point to 10. That point's own cell must lie on rings 1..3, because the cells between points
  read only the mean of two:
  - water 0..5 needs 1 hole;
  - water 6..9 needs 2 holes (one wraps to 0..3, two give 10..13);
  - wet ground needs none.
- **Where holes go.** On the point's cell or one of its 6 neighbours, because those are the cells
  the point counts holes on (§2). The cell must meet the original's hole test 0x41f407 (unmarked,
  every neighbour unmarked or a hole). It must lie outside every house, outside the well's own
  BaseArea and out of water. It must not neighbour another point that is already at 10, which a
  hole would wrap dry. With no such plan the refusal is `No_Water`.
- **Time.** The site's BuildTime grows by one BuildRiver per hole, in build steps:
  - BuildRiver is 115 ticks, read from the trainee builder's animation [D]. The fallback without
    data is 120 [A], config `construction.dig_ticks`.
  - One build step is 12 ticks, so a hole adds ⌈115 / 12⌉ = 10 steps.
  - The total is rounded up to a multiple of the site's goods, because each good used adds
    BuildTime / n steps to the budget.
- **Holes.** When the site is finished the plan is made again from the ground as it is then, and
  its holes are dug. They are real `rtsm` water holes and the ground water is recomputed round
  them, so the finished well draws water like any other (`well_supplies`). If a house built
  meanwhile has taken every spot, the well stands dry. `counts.water_holes` counts the holes.

The rule has no counterpart in the original, so it has nothing to measure. The per-hole time is
the original's digging time.
