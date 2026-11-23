#!/usr/bin/env python3
"""Compare a capture against an original game capture.

Diagnostic aid only: this script is not part of the Odin build, the tests, or
the viewer. It never reads the installation; it compares two images that the
caller already produced. The repository keeps it so the comparisons documented
in docs/VISUAL_PARITY.md can be repeated exactly.

Examples:
    python tools/compare_captures.py original.png current.png
    python tools/compare_captures.py original.png current.png \
        --original-crop 240,0,1680,1080 --current-crop 20,148,820,748 \
        --region text:286,30,360,40 --region shield:520,120,200,120 \
        --out test-tmp/comparison.png
"""

from __future__ import annotations

import argparse
import sys

try:
    from PIL import Image, ImageChops
except ImportError:  # pragma: no cover - developer tooling only
    sys.exit("Pillow is required for tools/compare_captures.py (pip install pillow)")


def parse_box(text: str) -> tuple[int, int, int, int]:
    parts = text.split(",")
    if len(parts) != 4:
        raise argparse.ArgumentTypeError("crop boxes are x,y,width,height")
    try:
        x, y, width, height = (int(part) for part in parts)
    except ValueError as error:
        raise argparse.ArgumentTypeError(str(error)) from error
    if width <= 0 or height <= 0:
        raise argparse.ArgumentTypeError("crop width and height must be positive")
    return x, y, width, height


def parse_region(text: str) -> tuple[str, tuple[int, int, int, int]]:
    name, separator, box = text.partition(":")
    if not separator or not name:
        raise argparse.ArgumentTypeError("regions are name:x,y,width,height")
    return name, parse_box(box)


def load(path: str, crop: tuple[int, int, int, int] | None) -> Image.Image:
    image = Image.open(path).convert("RGB")
    if crop is not None:
        x, y, width, height = crop
        if x + width > image.width or y + height > image.height:
            sys.exit(f"{path}: crop {crop} exceeds the {image.width}x{image.height} image")
        image = image.crop((x, y, x + width, y + height))
    return image


def mean_abs_difference(a: Image.Image, b: Image.Image) -> float:
    difference = ImageChops.difference(a, b)
    total = 0
    for value in difference.getdata():
        total += value[0] + value[1] + value[2]
    return total / (3 * a.width * a.height)


def bright_pixels(image: Image.Image, threshold: int) -> int:
    luminance = image.convert("L")
    return sum(1 for value in luminance.getdata() if value >= threshold)


def changed_fraction(a: Image.Image, b: Image.Image, threshold: int) -> float:
    difference = ImageChops.difference(a, b).convert("L")
    changed = sum(1 for value in difference.getdata() if value > threshold)
    return changed / (a.width * a.height)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("original")
    parser.add_argument("current")
    parser.add_argument("--original-crop", type=parse_box, default=None)
    parser.add_argument("--current-crop", type=parse_box, default=None)
    parser.add_argument("--current-offset", default=None,
                        help="dx,dy where the current image sits inside the original (skips resizing)")
    parser.add_argument("--region", type=parse_region, action="append", default=[],
                        help="named region inside the compared area; repeatable")
    parser.add_argument("--threshold", type=int, default=24,
                        help="channel difference counted as changed (default 24)")
    parser.add_argument("--bright", type=int, default=200,
                        help="luminance counted as bright text coverage (default 200)")
    parser.add_argument("--out", default=None, help="write a side-by-side plus difference image")
    options = parser.parse_args()

    if options.current_offset:
        dx_text, _, dy_text = options.current_offset.partition(",")
        try:
            dx, dy = int(dx_text), int(dy_text)
        except ValueError:
            sys.exit("--current-offset expects dx,dy")
        current = load(options.current, options.current_crop)
        full = load(options.original, None)
        if dx < 0 or dy < 0 or dx + current.width > full.width or dy + current.height > full.height:
            sys.exit("--current-offset places the current image outside the original")
        original = full.crop((dx, dy, dx + current.width, dy + current.height))
    else:
        original = load(options.original, options.original_crop)
        current = load(options.current, options.current_crop).resize(original.size, Image.NEAREST)
    print(f"original {options.original}: {original.width}x{original.height}")
    if options.current_offset:
        print(f"current  {options.current}: placed at {options.current_offset} inside the original")
    else:
        print(f"current  {options.current}: resized to {current.width}x{current.height}")
    print(f"mean_abs_difference {mean_abs_difference(original, current):.2f}")
    print(f"changed_above_{options.threshold} {changed_fraction(original, current, options.threshold) * 100:.2f}%")

    for name, (x, y, width, height) in options.region:
        if x + width > original.width or y + height > original.height:
            print(f"region {name}: outside the compared area")
            continue
        region_original = original.crop((x, y, x + width, y + height))
        region_current = current.crop((x, y, x + width, y + height))
        print(
            f"region {name}: mean_abs_difference {mean_abs_difference(region_original, region_current):.2f} "
            f"changed_above_{options.threshold} {changed_fraction(region_original, region_current, options.threshold) * 100:.2f}% "
            f"bright original={bright_pixels(region_original, options.bright)} "
            f"current={bright_pixels(region_current, options.bright)}"
        )

    if options.out:
        difference = ImageChops.difference(original, current)
        canvas = Image.new("RGB", (original.width * 3 + 16, original.height), (24, 24, 24))
        canvas.paste(original, (0, 0))
        canvas.paste(current, (original.width + 8, 0))
        canvas.paste(difference, (original.width * 2 + 16, 0))
        canvas.save(options.out)
        print(f"wrote {options.out} (original | current | difference)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
