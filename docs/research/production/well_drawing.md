# Water is drawn at the well by whoever needs it

**The original, as read** ([V], `wells_growth_planting.md` §3): every 360-tick house gate a
finished well on wet ground gets one Water by itself, up to the 5 its row holds, with no worker.
Carriers then take that Water like any good.

**The user's rule** (2026-11-26, chosen over the original): "someone who needs water should go
to the well and use it to obtain a bucket of water after working there for some time". The user
also reported that the wells were not producing water. The engine follows the user's rule. The
original's automatic filling is no longer modelled.

**The engine** (`economy_wells.odin`, `economy_tasks.odin`):
- A well's stock is marked `well` (`house_stock_for`, a house type with State 16). It holds no
  Water: the house gate fills nothing.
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
- `counts.well_water` counts the buckets drawn.

The 10 s is the engine's choice [A]. Nothing was measured in the original.

**Settle by.** Watch a bakery's carrier in the original: does he wait or animate at the well,
and for how long? Does the well's window show a growing stock while nobody fetches?
