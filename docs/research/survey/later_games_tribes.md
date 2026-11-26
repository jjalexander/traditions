# Other civilizations in the later Cultures games

Read 2026-11-26 from public recreation projects, not from the later games themselves. These are
secondary sources; nothing here was checked against a running game.

## Sources

- Open Northland (github.com/s-nems/open-northland): a TypeScript reimplementation of the later
  series (8th Wonder of the World / Northland data). Files read: `packages/data/src/schema/maps/script.ts`,
  `docs/formats/PROGRESSION.md`, `docs/tickets/pipeline/tribe-home-build-chain.md`,
  `docs/tickets/sim/model-tribe-kind-explicitly.md`, `translations/glossary.csv`.
- OpenVikings (github.com/Ravo92/OpenVikings_cpp, OpenVikings_reversing): a C++ reconstruction of
  8th Wonder, with Cultures 2 and Northland as further targets. Not read in detail.

## Findings

- **Five full civilizations.** The map roster's `TRIBE_TYPE_HUMAN_*` codes name viking 1, frank 2,
  byzantine 3, saracen 4 and egypt 7; 5 and 6 are monsters (weresnake, werewolf). A roster row
  can make any of the five a human seat (`script.ts`).
- **Each has its own technology graph.** Open Northland counts a tribe as a civilization when it has
  `jobEnables` edges in `tribetypes.ini` (job and product discovery, `needfor*` experience gates,
  `toBuildHouseNeedJob` / `toBuildHouseNeedGood`; `PROGRESSION.md`). Caveat: the file it reads is
  the CulturesNation fan mod's `DataCnmd/tribetypes12/tribetypes.ini`, so how much of each graph is
  original is not separated there.
- **Own buildings.** Houses vary per tribe (`BuildingType.tribeVariants`); Saracen and Egyptian homes
  are authored as separate buildings per level, Viking, Frank and Byzantine homes as one upgrade
  chain (`tribe-home-build-chain.md`).
- **Eskimos survive as a minor tribe.** "Eskimo" is a `tribes.ini` name (glossary), and one campaign
  map spells them "S-KI-MOS". They are not among the five civilization codes.
- **No Maya or Native Americans** appear in the project's tribe names or code (code search for
  "maya" hits only unrelated words; "indian" has no hits).

## Bearing on this engine

The later games replaced the Discovery of Vinland's computer-only tribes with fully playable
civilizations that carry their own trees, rather than completing the Maya and Native Americans.
Their trees are a model for how the series itself shaped a non-Viking tree, not data for these
tribes.
