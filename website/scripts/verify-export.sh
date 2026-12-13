#!/bin/zsh
# Verify the checked-in product data against the published tag on an Apple Silicon runner.
set -euo pipefail
cd "${0:A:h:h:h}"
tag="$(node -p 'require("./website/data/release.json").tag')"
[[ "$tag" =~ '^v[0-9]+\.[0-9]+\.[0-9]+$' ]] || exit 2
revision="$(git rev-parse --verify "refs/tags/$tag^{commit}")"
test "$revision" = "$(node -p 'require("./website/data/release.json").sourceCommit')"
candidate="$(mktemp -d)"
trap 'rm -rf "$candidate"' EXIT
website/scripts/export.sh "$tag" "$candidate"
node website/scripts/sync.mjs "$candidate" "$tag" "$revision"
for file in release catalog notes permissions; do
  cmp "website/data/$file.json" "$candidate/$file.json"
done
echo "Verified four release files for $tag at $revision"
