# Water is drawn at the well by whoever needs it

**The original, as read** ([V], `wells_growth_planting.md` §3): every 360-tick house gate a
finished well on wet ground gets one Water by itself, up to the 5 its row holds, with no worker.
Carriers then take that Water like any good.

**The user's rule** (2026-11-26, chosen over the original): "someone who needs water should go
to the well and use it to obtain a bucket of water after working there for some time". The user
also reported that the wells were not producing water. The engine follows the user's rule. The
original's automatic filling is no longer modelled.

**The engine** (`economy_wells.odin`, `economy_tasks.odin`):
- A well's stock is marked `well` (`house_stock_for`, a house type with State 16). The house gate
  fills nothing. Its Water row (5) holds only the buckets that drawers leave (below). Storage
  carriers never collect them, so they stay at the well.
- A finished well whose ground is wet (`well_has_water`: the wettest point on hex rings 1-3 is
  at least 10) supplies Water to anyone (`well_supplies`). `nearest_supply` therefore finds it
  for a bakery's or a brewery's carrier, whatever its stock.
- At the well the carrier works `well_draw_seconds` (10 game seconds, `config/economy.yaml`
  `wells.draw_seconds`) at the door. He then leaves with one Water for the house that wants it.
  If the ground has dried meanwhile, he goes home empty.
- One person draws at a well at a time (the user's rule, 2026-11-27: "Multiple people should not
  be able to use the same well at the same time"). Anyone else who arrives meanwhile waits at the
  door until the well is free (`well_busy`, `House_Stock.drawer`). A drawer who dies or is called
  away frees it.
- A draw brings up two buckets (the user's rule, 2026-11-27: "they extract 2 units of water, one
  which they will use and one which will remain in one of the well's buckets available for
  everybody who needs water"). The drawer carries one. The other goes into the well's Water row,
  unless the row is full (5), in which case it is lost.
- Whoever comes for water while a bucket waits there takes it at the door, like any good, in the
  usual take-out time and without drawing or waiting for a drawer. If someone takes it first, he
  draws.
- `counts.well_water` counts the draws.

The 10 s is the engine's choice [A]. Nothing was measured in the original.

**Settle by.** Watch a bakery's carrier in the original: does he wait or animate at the well,
and for how long? Does the well's window show a growing stock while nobody fetches?
