# Diagnostics

Developer tools that inspect a legal Cultures (2000) installation or compare
captures. They are not build dependencies: the Odin engine, `odin test
src/cultures`, and `--check` never invoke them, and nothing here bundles or
caches original data.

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

## Reference implementations (Python, superseded)

`cultures_archive.py`, `cultures_graphics.py`, `cultures_map.py`,
`cultures_animation.py`, `cultures_ui.py`, and `cultures_footprints.py` are the
original exploratory readers, with `test_cultures_*.py` alongside them. They are
kept as reference evidence for the format documents; the supported
implementation is the strict Odin reader in `src/cultures` and the Python
scripts are not invoked by the build, the tests, or the executable.

## Reference material

`test-tmp/` holds local captures and probe output and is ignored by git. The
visual-parity checklist in `docs/VISUAL_PARITY.md` records which comparisons
have been made and what they established.
