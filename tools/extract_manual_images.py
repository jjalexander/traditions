#!/usr/bin/env python3
"""Extract images from the shipped Cultures manual (or any PDF).

Diagnostic aid only. It reads a PDF the caller already owns and writes PNGs, so
the manual can be inspected for original in-game captures. The Cultures manual
turned out to contain painted character art, house renders, a map-like vignette,
and the cover, but no in-game terrain frames; this tool is kept so the check can
be repeated for another edition or language.

Examples:
    python tools/extract_manual_images.py Manual.pdf --out test-tmp/manual
    python tools/extract_manual_images.py Manual.pdf --out test-tmp/manual --pages 1-20
"""

from __future__ import annotations

import argparse
import os
import sys

try:
    import pymupdf
except ImportError:  # pragma: no cover - developer tooling only
    sys.exit("PyMuPDF is required (pip install pymupdf)")


def parse_pages(text: str) -> set[int] | None:
    if not text:
        return None
    pages: set[int] = set()
    for part in text.split(","):
        part = part.strip()
        if not part:
            continue
        if "-" in part:
            start, end = part.split("-", 1)
            pages.update(range(int(start), int(end) + 1))
        else:
            pages.add(int(part))
    return pages


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("pdf")
    parser.add_argument("--out", default="test-tmp/manual")
    parser.add_argument("--pages", default="", help="page numbers or ranges, e.g. 1-20,25")
    parser.add_argument("--min-width", type=int, default=120)
    parser.add_argument("--min-height", type=int, default=60)
    parser.add_argument("--page-dpi", type=int, default=0,
                        help="also render whole pages at this DPI (0 disables)")
    options = parser.parse_args()

    os.makedirs(options.out, exist_ok=True)
    document = pymupdf.open(options.pdf)
    wanted = parse_pages(options.pages)

    seen: set[int] = set()
    extracted = 0
    for index in range(document.page_count):
        page_number = index + 1
        if wanted is not None and page_number not in wanted:
            continue
        if options.page_dpi > 0:
            pixmap = document[index].get_pixmap(dpi=options.page_dpi)
            pixmap.save(os.path.join(options.out, f"page-{page_number:03d}.png"))
        for info in document[index].get_images(full=True):
            xref = info[0]
            if xref in seen:
                continue
            seen.add(xref)
            pixmap = pymupdf.Pixmap(document, xref)
            if pixmap.n - pixmap.alpha != 3:
                pixmap = pymupdf.Pixmap(pymupdf.csRGB, pixmap)
            if pixmap.width < options.min_width or pixmap.height < options.min_height:
                continue
            path = os.path.join(options.out, f"page{page_number:03d}-{xref}.png")
            pixmap.save(path)
            print(f"{path} {pixmap.width}x{pixmap.height}")
            extracted += 1
    print(f"extracted {extracted} images from {document.page_count} pages")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
