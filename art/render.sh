#!/bin/sh
# Turns art/guests.html into assets/guests/*.png. Needs Google Chrome and uv.
set -e
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
"${CHROME:-/Applications/Google Chrome.app/Contents/MacOS/Google Chrome}" \
  --headless=new --disable-gpu --hide-scrollbars --user-data-dir="$tmp" \
  --default-background-color=00000000 --window-size=1280,1024 \
  --screenshot="$tmp/all.png" "file://$PWD/art/guests.html" 2>/dev/null
uv run -q --no-project --with pillow python - "$tmp/all.png" <<'PY'
import re, sys
from PIL import Image

sheet = Image.open(sys.argv[1])
names = re.findall(r'^  (\w+): ', open('art/guests.html').read(), re.M)
for i, name in enumerate(names):
    x, y = i % 5 * 256, i // 5 * 256
    guest = sheet.crop((x, y, x + 256, y + 256))
    assert guest.getbbox(), name
    guest.quantize(128, method=Image.Quantize.FASTOCTREE).save(
        f'assets/guests/{name}.png', optimize=True)
print(len(names), 'guests')
PY
rm -rf "$tmp"
