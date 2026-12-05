# Diagnostics

Developer tools that inspect a legal Cultures (2000) installation or compare
captures. They are not build dependencies: the Odin engine, `odin test
src/cultures`, and `--check` never invoke them, and nothing here bundles or
caches original data.

## `build_and_run.ps1` — build, then play

Builds the game with `-o:speed` into `bin/traditions-private.exe`, then starts it
with `--game "D:/GOG Games/Cultures" --api 8765 --truce-soldiers 30`. `-Game`,
`-Api` and `-TruceSoldiers` change those; any further arguments go to the game.

```powershell
tools/build_and_run.ps1
tools/build_and_run.ps1 -Api 8766 --seed 3
```

## `probes/` — installed-data inspection (Odin)

Small Odin programs that read the archives under `--game` and print findings or
write PPM images. See `probes/README.md` for the list, options, and examples.

## `compare_captures.py` — capture comparison

Compares one original game capture with one viewer capture. It prints the mean
absolute channel difference and the fraction of pixels that differ above a
threshold, overall and for named regions, and can write an
`original | current | difference` strip. Crops are applied before resizing, so a
1920x1080 original and an 800x600 render target can be compared directly.

```sh
python tools/compare_captures.py test-tmp/gui-network-original-800.png \
    test-tmp/gui-network-hotspot.png \
    --region text:286,30,360,40 --out test-tmp/comparison.png
```

Pillow is required (`pip install pillow`). The tool reads only files the caller
already produced.

## `extract_manual_images.py` — manual/PDF images

Extracts embedded images (and optionally whole pages) from the shipped manual so
it can be inspected for original captures. PyMuPDF is required
(`pip install pymupdf`). The Cultures manual contains painted art and house
renders but no in-game terrain frames; the tool is kept so the check can be
repeated.

## Reference material

`test-tmp/` holds local captures and probe output and is ignored by git. The
visual-parity checklist in `docs/VISUAL_PARITY.md` records which comparisons
have been made and what they established.
