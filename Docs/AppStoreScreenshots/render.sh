#!/bin/zsh
# Renders screenshots.html into 1290 × 2796 PNGs (6.9" iPhone App Store size).
set -euo pipefail

cd "${0:A:h}"
chrome="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
page="file://${PWD}/screenshots.html"
mkdir -p png

for n in 1 2 3 4 5; do
  "$chrome" --headless=new --disable-gpu --hide-scrollbars \
    --force-device-scale-factor=3 --window-size=430,932 \
    --screenshot="png/0${n}.png" "${page}#${n}" 2>/dev/null
done

"$chrome" --headless=new --disable-gpu --hide-scrollbars \
  --force-device-scale-factor=1 --window-size=2246,980 \
  --screenshot="preview.png" "$page" 2>/dev/null

sips -g pixelWidth -g pixelHeight png/*.png
