# First recreation slice: Tutorial 1, “Basic game-principles”

## Why this scenario

Tutorial 1 (`data_m/i_001.cif`) is the smallest suitable original vertical slice found so far. It has one human-controlled Viking tribe, no enemy settlement, no trade, and no combat. Tutorial 2 (`i_002.cif`) reuses the same `i_001.map`, so completing this terrain import also supports the next economy-focused scenario.

This is a target specification, not a claim that the current game can already complete the tutorial.

## Verified control and startup data

| Property | Original value |
|---|---|
| Display name | `Tutorial 1` |
| Subtitle | `Basic game-principles` |
| Map ID | `10037 0` |
| Map | `I_001.map`, version 12, 260×260 |
| Human players | One |
| Initial camera/start position | `(55, 114)` |
| Headquarters | `headquarter_ship_house` at `(55, 114)` |
| Named settlers | Ralf and Sven |
| Other starting settlers | Two additional settlers |
| Initial population | Four |

The startup script places these four settlers, then the ship headquarters:

| Settler | Position | `SetCreature` ID | Original creature definition |
|---|---|---:|---|
| Sven (name text 11) | `(51, 118)` | 55 | `constructionworker_trainee` |
| Ralf (name text 10) | `(49, 119)` | 55 | `constructionworker_trainee` |
| Unnamed in mission text | `(58, 120)` | 1 | `woman_01` |
| Unnamed in mission text | `(59, 119)` | 1 | `woman_01` |

The numeric value in `SetCreature` matches a `CreatureType`'s `MasterJob` in `z_creature_descriptions.cif`; it is not the section's ordinal in that file. The civilian construction workers can train into other jobs, consistent with Sven becoming the hunter.

Player 255 owns the ambient animals and wildlife:

| `SetCreature` ID | Original definition | Count |
|---:|---|---:|
| 180 | `rabbit` | 34 |
| 181 | `brownbear` | 7 |
| 190 | `fish 05` | 5 |
| 191 | `butterfly2` | 8 |
| 192 | `butterfly4` | 3 |
| 194 | `boar` | 12 |
| 195 | `moskitoes` | 6 |

Their coordinates are preserved in the original startup script and in `data/groups/tutorial_1.toml`. The recreated simulation now spawns these entities, moves them deterministically within configured ranges, and lets huntsmen reserve, pursue and kill rabbit, boar and brown bear prey. Food is carried normally and secondary drops enter the hunter's hut stock. Fish, butterflies and mosquitoes remain non-huntable ambient wildlife. Yields, movement and hunt timing are recreated approximations, not decoded original behavior; fishing, animal attacks and original animation/pathfinding remain open.

Initial headquarters stock:

| Good | Amount |
|---|---:|
| Food | 30 |
| Wood | 20 |
| Stone | 20 |
| Pelt | 20 |
| Clay | 20 |
| Grain | 10 |
| Boots | 10 |
| Tools B | 10 |

The script also places wildlife owned by player 255. Those numeric creature IDs, identities and coordinates are preserved in the staged startup data. Wildlife positions cannot be used in a playable scenario until the original terrain and coordinate-to-triangle-grid mapping are established.

## Mission sequence

The English text and mission definitions describe these five sequential stages:

1. **Hunting building:** build a huntsman's tent, with population four.
2. **Hunting mastery:** reach hunter mastery, with population four.
3. **Housing:** build a dwelling tent, retaining hunter mastery and population four.
4. **Move in:** house one settler/household, retaining the dwelling, mastery and population four.
5. **Family:** reach population five, retaining the housed goal, dwelling and mastery.

The English texts direct the player to make Sven the hunter, then marry and have a child. The script has an outer `MainGoal` mission followed by five named stages, `001002` through `001006`. Goals are sequential; later stages repeat only the prerequisites they explicitly check, not every earlier goal. For example, the huntsman's tent is checked in `001002`, while `001003` checks mastery and population without repeating the building predicate.

For this script specifically, the text and parameters support these opcode interpretations:

| Opcode form | Supported interpretation in Tutorial 1 |
|---|---|
| `AddGoal 6 0 "hunter_tent" 1` | Require one huntsman's tent |
| `AddGoal 6 0 "residence_tent" 1` | Require one dwelling tent |
| `AddGoal 14 0 12` | Require mastery in job 12, the hunter in this scenario |
| `AddGoal 18 0 1` | Require one housed settler/household (exact counting rule still to verify) |
| `AddGoal 8 0 4` / `AddGoal 8 0 5` | Require population four / five |

These are evidence-backed interpretations for this scenario, not yet a complete specification of mission opcodes 6, 8, 14 and 18 across all missions. In particular, the current simulation must not silently equate opcode 18 with a count of households until that counting rule is established. Other scripts must be checked before implementing a general opcode dispatcher. `Type 0`, `Type 3`, `AddResult 9` and `AddResult 1` similarly need cross-scenario analysis before their control-flow semantics are generalized.

The startup script also explicitly forbids many buildings and jobs. These restrictions are part of the scenario, not optional difficulty tuning: the first slice must import and enforce them rather than exposing the full Viking technology tree.

## Existing capability and recreation gaps

| Capability | Current base | Needed for faithful Tutorial 1 |
|---|---|---|
| Hunter/dwelling construction | Present | Original costs, placement and construction behavior |
| Hunter assignment and experience | Present | Match original job and mastery mechanics |
| Hunting food chain | Scenario prey hunting implemented; tree gathering retained as fallback | Verify original yields, hunter recipes and animal behavior |
| Housing | Present | Match original home assignment and capacity |
| Partners and children | Present | Match original marriage and birth prerequisites |
| Named settlers | Present | Preserve the scenario's identities and starting professions |
| Starting warehouse stock | Present | Original goods and exact initial inventory |
| Original terrain | Generated maps only | Import decoded geometry, terrain and landscape objects |
| Wildlife | All 75 placements staged; deterministic wandering and hunting implemented | Original terrain mapping, fishing, aggression and original movement/animation |
| Mission stages/objectives | Five semantic stages, HUD text and sequential tick integration test implemented | Attach only to the original-mapped terrain and complete a normal end-to-end run |
| Original camera/start location | Approximate | Scenario coordinates and original projection |
| Tutorial completion test | Real-tick staged predicate test present; synthetic building/mastery/child setup | Deterministic completion through ordinary play/autoplay, without injected outcomes |

## Implementation order

1. Finish associating map layers with original terrain semantics; import `i_001.map` into normal recreated game data and establish the coordinate mapping before attaching the staged tutorial group.
2. Preserve the extracted four settlers, wildlife, inventory and restrictions in recreated scenario data without requiring the proprietary installation at runtime. The staged group and mission data now do this, apart from the explicitly provisional Tools B mapping.
3. Keep semantic mission evaluation, HUD objectives and the five real-tick stage tests; add scenario-loading and headless objective regression coverage.
4. Verify original hunting yields and behavior against reference data/observation, replacing recreated approximations as evidence arrives.
5. Reproduce Sven's mastery, marriage and birth through ordinary play and add a deterministic end-to-end/autoplay completion test with no injected outcomes.
6. Use the same map for Tutorial 2 only after its mill, bakery, well, school and profession-transfer mechanics are separately verified.

The mission implementation should use meaningful recreated events and predicates internally. Retaining original script opcodes is useful for import diagnostics, but they should not become magic numbers scattered through simulation systems.
