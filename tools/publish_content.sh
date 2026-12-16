#!/usr/bin/env bash
# Uploads the notes in content/ to the private "content" bucket on Supabase,
# where the app downloads them (through the pay function, which only gives
# paid phones the paid courses). Run it after changing notes: bump the
# course's version in content/version.json (and in its notes file) first.
# Needs the Supabase CLI linked to the project (npx supabase link).
set -euo pipefail
cd "$(dirname "$0")/.."
# The CLI can't overwrite, so each file is removed and uploaded again.
# version.json goes last: phones only fetch notes once the version changes.
sb() { npx --yes supabase --experimental storage "$@" --remote --yes; }
for f in content/*_notes.json content/version.json; do
  dst="ss:///content/$(basename "$f")"
  sb rm "$dst" >/dev/null 2>&1 || true
  sb cp --cache-control "max-age=0" --content-type application/json "$f" "$dst"
done
echo "Uploaded. Now rebuild the app bundle: python tools/make_bundle.py"
