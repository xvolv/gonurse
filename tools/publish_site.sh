#!/usr/bin/env bash
# Publishes the promo website (promo/) to the public repo xvolv/gonurse-apk,
# served by GitHub Pages at https://xvolv.github.io/gonurse-apk/.
# Only the site files go there (not the raw screenshots or notes).
set -euo pipefail
cd "$(dirname "$0")/.."
SITE=../gonurse-apk
[ -d "$SITE/.git" ] || git clone https://github.com/xvolv/gonurse-apk.git "$SITE"
rm -rf "$SITE/img"
cp promo/index.html promo/style.css promo/site.js promo/config.js \
   promo/icon.png promo/favicon.png promo/og-image.png "$SITE/"
cp -r promo/img "$SITE/img"
touch "$SITE/.nojekyll"
cd "$SITE"
git add -A
git diff --cached --quiet && { echo "Site unchanged."; exit 0; }
git commit -q -m "Update the GoNurse website"
git push -q
echo "Published: https://xvolv.github.io/gonurse-apk/"
