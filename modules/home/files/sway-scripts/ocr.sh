#!/usr/bin/env bash
# Lightweight OCR text extractor for Sway (grim + slurp + magick + tesseract + wl-copy)

set -euo pipefail

REGION="$(slurp -b '#00000080' -c '#888888ff' -w 1)" || exit 0
[ -z "$REGION" ] && exit 0

grim -g "$REGION" - \
    | magick - -colorspace Gray -normalize -contrast-stretch 2% -sharpen 0x1.0 -resize 200% png:- \
    | tesseract - stdout -l eng --psm 6 2>/dev/null \
    | wl-copy

notify-send -a "OCR" "Text extracted" "Copied to clipboard."
