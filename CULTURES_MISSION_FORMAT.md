# Cultures mission scripts (`data_m/*_a.cif`)

Each installed map `data_m/<name>.map` may have a sibling script `<name>_a.cif`
inside the same `data_m.lib` archive. The script is a textual CIF document
(section kind `Control`, fields of space-separated tokens) that names the map
file and places the objects the map file itself does not contain.

Only the fields needed to draw a mission's starting settlement are modelled.
Every other field is counted, never reinterpreted:

| Field | Arguments | Modelled |
| --- | --- | --- |
| `MapIdentifier` | `<id> <variant>` | counted only |
| `MapFile` | `"<file>.map"` | required; drives map association |
| `StartPos` | `<player> <x> <y> [more ints]` | yes |
| `SetHouse` | `<player> "<house type>" <x> <y> [state] [more ints]` | yes |
| `SetCreature` | `<player> <creature id> <x> <y> [more ints]` | yes |
| `AddHouseStock`, `SetMilestone`, … | — | counted as unmodelled |

The job session (`docs/JOB_SYSTEM.md`) also reads `Tribe`/`TRIBE`, `ForbidJob`,
`ForbidHouse`, `AllowHouse`, `SetCreatureWork` and `SetCreatureName` from the
`StartUp` section, by rescanning the kept CIF lines; this reader still counts
them as unmodelled.

Installed scripts use arity variants that were validated against the corpus
before they were accepted:

- `StartPos 0 222 128`,
- `StartPos 3 354 204 1` (one extra integer),
- `SetHouse 0 "HEADQUARTER_SHIP_HOUSE" 222 128 1`,
- `SetHouse 2 "indians_stock" 229 126 1 1` (state plus one extra integer),
- `SetCreature 0 55 214 133`.

Trailing integers are kept on the placement (`state`, `has_state`,
`trailing_arguments`); no meaning is assigned to them. Any other shape is
rejected with `Mission_Error.Invalid_Command` rather than guessed. Extra
placement data is never silently dropped: the number of unmodelled fields is
reported per mission.

## House artwork

`SetHouse` names a house type from `data_v/ve_graphics/houses/houses.cif`
(`House` sections with `Name`, `GroupName`, `State`, `TempLandscape`,
`BuildLayer`, `Overlay`, `Ruin`, …). The drawing element is the section's
`TempLandscape`, looked up in
`data_v/ve_graphics/landscape/landscapedefs.cif`. A script house whose type or
landscape element cannot be resolved is reported, not substituted.

Houses are drawn as static landscape sprites: the landscape element's packed
library frame and its masked shadow frame at the placement cell. Nothing about
construction, ownership, or building state is simulated.

## Creature artwork

`SetCreature`'s numeric field is a job number: it names the `CreatureType` in
`data_v/ve_graphics/creatures/z_creature_descriptions.cif` (99 declared types)
whose `MasterJob` it equals, not a section index. `MasterJob` is unique across
the table, and every one of the 19,806 `SetCreature` lines in the 67 installed
scripts names one. Tutorial 1 places two id-55 men, which its texts call
contractors and name Ralf and Sven: `MasterJob 55` is
`constructionworker_trainee`, while section 55 is `soldier_c`. Animals follow the
same rule (`180` is `rabbit`, `181` `brownbear`); an earlier reading of them as
`100 + section` matched only because the animal block is declared in an order
close to its job numbers.

The mapping is implemented as `mission_creature_type_index(set, id)`; a number
no type declares is counted as unmapped, and a table declaring a job number
twice is rejected.

Each `CreatureType` lists `WalkType "<walk name>" <walk id>` entries; the first
entry is the standing/idle walk style used for a preview. The walk name is
resolved through `data_v/ve_graphics/creatures/z_walkdata_descriptions.cif`
(`WalkDataType` sections), which declares the actual animations:

- `WalkAnimation` — six names ordered **E, SE, SW, W, NW, NE**,
- `WalkVerticalAnimation` — two names ordered **N, S**.

A preview prefers the vertical south animation (facing the default camera),
then south-west, then south-east, then any declared entry. Animation names
themselves are never guessed from suffixes: the walk table is the only source
of the mapping. The animation's first frame is drawn, together with the
creature's shadow frame when the library provides one. `RemapName` selects the
same named remap path used by the sprite viewer.

## Corpus report

`--check` prints one line for mission coverage:

```
Missions: 29 scripts, 782 placed houses (0 unresolved),
8335 placed creatures by job number (8335 drawable, 0 unmapped, 0 unresolved,
0 without installed art), 2678 unmodelled script commands
```

Unresolved houses, unresolved creature artwork, and unmapped ids are reported
individually and counted; parse failures increment the corrupt-file count. A creature
whose walk frames lie outside its library is named per mission (`UNSUPPORTED MISSION
CREATURE ART`) and counted as without installed art. `c1_03`'s 21 Indian soldiers,
spearmen and archers were counted so until the engine honoured the BMD first bob
(header offset 4, 2800 in `Base_Charakter_2_packed`).

## Viewer

`--smoke-test map` and the interactive map viewer draw the mission's placed
houses and creatures on top of terrain, transitions, and landscape. The default
camera uses the mission's `StartPos` cell when a script is present, so the first
campaign mission opens on its ship-house settlement.
