#!/usr/bin/env bash
# Uploads the notes in content/ to the private "content" bucket on Supabase,
# where the app downloads them (through the pay function, which only gives
# paid phones the paid courses). Run it after changing notes: bump the
# course's version in content/version.json (and in its notes file) first.
# Needs the Supabase CLI linked to the project (npx supabase link).
set -euo pipefail
cd "$(dirname "$0")/.."
for f in content/*_notes.json content/version.json; do
  npx --yes supabase --experimental storage cp --remote --cache-control "max-age=0" \
    --content-type application/json --yes "$f" "ss:///content/$(basename "$f")"
done
echo "Uploaded. Now rebuild the app bundle: python tools/make_bundle.py"
