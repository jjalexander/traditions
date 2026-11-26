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

## First-hand check: the installed 8th Wonder of the World and the GOG manuals

Read 2026-11-26 from the user's GOG install (`D:\GOG Games\8th Wonder of the World`) and the
manuals there (`Manual.pdf`; `!Downloads\cultures_3_4_manuals.zip`, whose "Cultures 3" is
Northland and "Cultures 4" the 8th Wonder manual, byte-identical to `Manual.pdf`).

- **Archive and CIF format [O].** `DataX\Libs\data0001.lib`: u32 version 1, u32 directory count, u32
  file count; each directory is a u32 length, the name and a u32 depth; each file a u32 length, the
  name, u32 offset and u32 size. A CIF there starts u32 1021, u32 0, u32 1, the line count three
  times, the text size, u32 1001, u32 0 and the index size, then the index; the text block follows
  after u8 1, u32 1001, u32 0 and the text size. Both blocks use the Cultures 1 CIF cipher
  (`decrypt_cif_block`). The engine's own readers reject both (different headers). Scratch readers,
  not tracked.
- **[D] `data\logic\tribetypes\tribetypes.cif`** holds 41 tribe records: viking 1, frank 2,
  byzantine 3, saracen 4, egypt 7, weresnake 5, werewolf 6, then animal tribes.
- **[D] The five civilizations share one technology tree.** Each has 170 `jobEnablesHouse`, 19
  `jobEnablesJob`, 29 `needforjob` and 160 `toBuildHouseNeedJob` lines, and these are identical
  line for line between the Vikings and each of the other four. The tree names houses and jobs by
  logic type id, so each civilization runs it over its own buildings. What differs is the allowed
  set: `allowhouse` 53 Viking, 52 Byzantine and Egyptian, 51 Saracen, 26 Frank; `allowjob` 33-41.
- **[M] Single player is always the Vikings.** Both manuals describe the game as caring for "your
  tribe of Vikings"; the technology tree (F8) shows "your Vikings'" trades; Franks, Saracens,
  Byzantines and (8th Wonder) Egyptians appear as heroes and as other nations to trade with, fight
  or pay tribute to. The 8th Wonder manual gives the Egyptians one paragraph (an industrious tribe
  with fast, strong close-combat soldiers). Other tribes as seats come from map rosters and
  multiplayer.
- **[M] Family flags.** The 8th Wonder manual describes the same dwelling flags as Cultures 1: one
  square flag per family in the tribe's colour, empty for a single person, two rings for a married
  couple (the work signs: a round shield per worker, shoes for a carrier).

## Bearing on this engine

The later games replaced the Discovery of Vinland's computer-only tribes with fully playable
civilizations that carry their own trees, rather than completing the Maya and Native Americans.
Their trees are a model for how the series itself shaped a non-Viking tree, not data for these
tribes. That model is simple: one shared tree, keyed by building and trade type, with each
civilization limited to the buildings it has. Applied to Cultures 1, the Maya, Inuit and Native
Americans would take the Viking `JobsAllowsHouse` and `HouseNeedsHouses` lines mapped onto their
own equivalent houses (hunter to hunter, stock to stock), an alternative to the hand-made trees in
`tribe_tech_trees.md`. Implemented that way, with one tribal building drawing several Viking
houses where the tribe has no equivalent (`docs/JOB_SYSTEM.md`).
