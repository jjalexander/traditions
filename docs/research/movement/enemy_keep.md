# Workers keep clear of known enemies

**Source.** This is a design rule the user asked for ("Workers should stay clear of known enemy
locations"). It is not an observation of the original. The original's gatherers search for the
nearest resource within their walk range, and nothing traced so far tests for enemies there [U].

**Why.** Scripted computer players that put gatherer houses 21-40 cells from their base lost
33-63 settlers a game to attacks (docs/AI.md, "Where sites go"). Men walking out to work went
into the neighbours' land.

**The engine** (`economy.odin`, `economy_tasks.odin`, `economy_hunting.odin`, `viewer_combat.odin`):
- Once a game second, `economy_note_enemies` writes for each player the spots they know of:
  - each hostile soldier on the map (combat attitudes, `combat_hostile`), not one inside a house;
  - each hostile standing house.
- A target within `ENEMY_KEEP_SOLDIER` (12) cells of such a soldier, or `ENEMY_KEEP_HOUSE` (15)
  cells of such a house, is passed over by:
  - the gatherer's resource search (`nearest_resource`);
  - the huntsman's game and cadaver search (`hunt_find`);
  - the fisherman's shore search (`fish_find`);
  - the shepherd's sheep search (`sheep_find`);
  - the farmer's sowing search (`sow_find`).
- "Known" means what the player's own view shows: there is no fog of war, so every hostile soldier
  on the map counts.

**Not covered.**
- A worker already walking to a target keeps going when an enemy comes near it.
- Paths are not routed away from enemies.
- Carriers, builders and the needs errands do not check.

Both distances are the engine's choice [A]. The test is
`gatherers_keep_clear_of_known_enemies` in `economy_world_test.odin`.
