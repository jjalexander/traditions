# traditions: project instructions

## Research into the original game

- Every research result about the original Cultures (disassembly reads, data and manual findings,
  probe measurements, verification passes) is written down in `docs/research/<topic>/`, indexed in
  `docs/research/README.md`. Nothing is kept only in a scratchpad or a conversation.
- Agents that cannot write files return their findings as text; the coordinating session writes
  them into `docs/research/` at once.
- Keep the evidence tags ([V] code at an address, [D] data, [M] manual, [O] observed with the probe,
  [I] inferred, [U] unknown, [A] guessed value). Guessed values also get a row in
  `docs/TO_MEASURE.md`.
- No proprietary game content in tracked files: no images or captures from the game, no long
  verbatim dumps of game data, disassembly or manual text. Short quotes of keywords, values or a few
  instructions are fine; otherwise describe and cite the file, address or page.
- System docs (`docs/COMBAT.md`, `docs/NEEDS.md`, `docs/PRODUCTION.md`, ...) describe what the engine
  does and link to `docs/research/` for the evidence.

## Delegating to subagents

- Mechanical, well-specified work goes to Haiku (`model: "haiku"`): copying or moving notes into
  `docs/research/`, fixing links and indexes, running the build, tests and game smoke test and
  summarising the result, code and doc searches, doc formatting, applying a given list of config or
  doc edits.
- Reading the original's disassembly or data to settle a mechanic, verification passes, and
  implementing game mechanics stay on the stronger models.
