#!/usr/bin/env bash
# Packs only what has changed since the version before: update-from-<version>.zip, to be unpacked over that version.
# tools/update_zip.sh v0.7.14; run in the root of the repository, at that version. Makes nothing if there is none before it.
# Files no longer needed stay with the player; they do no harm, and are named here.
set -euo pipefail
tag=$1
before=$(printf '%s\n' "$(git tag -l 'v*')" "$tag" | sort -uV | grep -Fx -B1 -- "$tag" | head -n1)
if [ "$before" = "$tag" ]; then echo "no version before $tag"; exit 0; fi
root=$PWD
zip="update-from-${before#v}.zip"
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
changed() { git -c core.quotePath=off diff --no-renames --name-only --diff-filter="$1" "$before" HEAD -- ForeverOverlayMap LICENSE THIRD-PARTY-LICENSES; }
changed d > "$work/list"
if [ ! -s "$work/list" ]; then echo "nothing has changed since $before"; exit 0; fi
mkdir "$work/new"
tar cf - -T "$work/list" | tar xf - -C "$work/new"
for f in LICENSE THIRD-PARTY-LICENSES; do # inside the folder, as in the full zip
  if [ -f "$work/new/$f" ]; then mkdir -p "$work/new/ForeverOverlayMap"; mv "$work/new/$f" "$work/new/ForeverOverlayMap/"; fi
done
rm -f "$zip"
(cd "$work/new" && zip -X -r -q "$root/$zip" ForeverOverlayMap)
unzip -tq "$zip"
echo "$(wc -l < "$work/list" | tr -d ' ') files changed since $before"
changed D | sed 's/^/no longer needed: /'
