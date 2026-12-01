# Where the tribes can pray

## Question

In the user's game on f_005 (port 8765, 302:59-359:57) the Mayan spearmaker made no spears:
he sat in his workshop and never fetched the wood the Mayan store held. Why?

## Findings

**What he did [O: the game-state API, polled every 6 s for 25 game minutes].**
- Settler 135, `weaponmaker_master` (job 34), worker of `weaponsmithery_spears_house`.
- He went Pray → Idle → Pray, with a talk and a nap between, never working.
- He prayed inside his own workshop. That is the prayer errand's no-site branch: with no prayer
  site, `task_need_start` makes him wait where he is, then the errand fails
  (`nearest_prayer_site` < 0, economy_needs.odin).
- His workshop stock stayed empty, though the store a few cells away held 56-63 wood and the
  Mayans held no spears (so the master's enough-stock rest did not apply).
- Players 0, 1 and 4 were gone by then: no headquarters stood anywhere on the map.

**Why he never works [V: research/needs/spec_needs_verify.md row 4].** Below his level's Motivate
(20), a level 4-5 man does not start work but goes to pray. With no site the prayer fails, he
idles, and the next decision tries to pray again. He works again only once a site exists or a
home visit with a lit Sacred Fire (oil) refills religion. The engine follows this
(`needs_work_gate`, docs/NEEDS.md R6).

**Prayer sites in the data [D: landscapedefs.cif and houses.cif in data_v.lib, read by a scratch
probe].** Only these elements carry `MotivateReligion`:

| Element | MotivateReligion |
|---|---|
| `temple` | 50 |
| `headquarter_house`, `headquarter_ship_house`, `headquarter_tent_house` | 50 |
| `graveyard` | 100 |
| `maya_chucmol_temple` | 100 |

- The tribes' temples take other elements, none of which carries it: `maya_temple` →
  `maya_cult`, `eskimoes_temple` → `eskimoes_Cult`, `indians_temple` → `indians_temple`.
- The stores take none either: `stock_tent` and `stock_house`.
- A tribe that starts with a supply tent and no headquarters, as the Mayans on f_005 do, has no
  prayer site of its own.

**Map sites [D: the maps' landscape placements].**
- f_005 has one `graveyard`, at 241,206; the Mayan base lies at about x 10-60, y 20-60.
- f_001 has one `graveyard`, at 131,34.
- f_010 has a `headquarter_ship_house` placement, at 253,181.
- The original counts landscape objects as sites as well as houses
  (research/needs/spec_needs.md §"Where he prays"). The engine's `nearest_prayer_site` looks only
  at houses, so it never offers a map's graveyard [V: economy_needs.odin].
- `nearest_prayer_site` takes any player's house. The Mayans could pray at the Vikings'
  headquarters while it stood [V: the code]. Whether the original also takes another player's
  site is [U].

## Open

- Whether the original's site search has a range, so whether the Mayans on f_005 would walk to
  the graveyard 200 cells away [U].
- How many of the Mayans' 66 idle settlers were held by religion at the time [U: the API does not
  show religion].
