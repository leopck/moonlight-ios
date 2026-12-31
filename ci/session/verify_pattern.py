#!/usr/bin/env python3
"""Check two decoder screenshots contain a moving, colourful test pattern."""

import argparse
from PIL import Image, ImageChops, ImageStat


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("first")
    parser.add_argument("second")
    args = parser.parse_args()
    first = Image.open(args.first).convert("RGB")
    second = Image.open(args.second).convert("RGB")
    if first.size != second.size:
        raise SystemExit("Screenshot sizes differ")
    stat = ImageStat.Stat(first)
    means = stat.mean
    deviations = stat.stddev
    if means[1] < 30 or means[2] < 25:
        raise SystemExit("Decoded picture does not contain the expected coloured green/blue pattern")
    if max(deviations) < 35:
        raise SystemExit("Decoded picture has too little pattern detail")
    difference = ImageStat.Stat(ImageChops.difference(first, second)).mean
    if sum(difference) / len(difference) < 1.0:
        raise SystemExit("Decoded picture is not moving")
    # testsrc2 contains saturated green and blue regions. This rejects a black
    # reconnect overlay or monochrome error screen without depending on timing.
    sample = first.resize((64, 36))
    coloured = sum(1 for r, g, b in sample.getdata() if max(r, g, b) > 100 and min(r, g, b) < 70)
    if coloured < 200:
        raise SystemExit("Decoded picture lacks the expected colour regions")
    print("decoded moving pattern: PASS (difference=%.2f)" % (sum(difference) / len(difference)))


if __name__ == "__main__":
    main()
