#!/bin/zsh
# Export a trusted, published Tina tag on an Apple Silicon Mac with Xcode and gh.
# Usage: website/scripts/export.sh v3.18.1 [output-directory]
set -euo pipefail

root="${0:A:h:h:h}"
tag="${1:?Specify a release tag, e.g. v3.18.1}"
destination="${2:-$root/website/data}"
destination="${destination:A}"
[[ "$tag" =~ '^v[0-9]+\.[0-9]+\.[0-9]+$' ]] || exit 2
cd "$root"
revision="$(git rev-parse --verify "refs/tags/$tag^{commit}")"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
git archive "$revision" Sources Resources/Info.plist CHANGELOG.md | tar -x -C "$scratch"
cd "$scratch"
[[ "v$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)" == "$tag" ]] || exit 2
gh api --paginate 'repos/zbl-jerry/tina/releases?per_page=100' \
  --jq '.[] | select(.draft == false and .prerelease == false) | .tag_name' \
  | grep -E '^v[0-9]+\.[0-9]+\.[0-9]+$' > published.txt
grep -Fxq "$tag" published.txt || { echo "No published release $tag" >&2; exit 2; }
unset GH_TOKEN GITHUB_TOKEN
cp "$root/Tools/ExportWebsiteData.swift" Sources/Tina/main.swift

# Match the standalone app's target and C modules without building or signing an app.
sdk="$(xcrun --show-sdk-path)"
compat=()
if [[ -z "${DEVELOPER_DIR:-}" && -d /Library/Developer/CommandLineTools/SDKs/MacOSX26.sdk ]]; then
  sdk=/Library/Developer/CommandLineTools/SDKs/MacOSX26.sdk
  compat=(-Xfrontend -interface-compiler-version -Xfrontend 6.3.2)
fi
target=arm64-apple-macosx14.0
xcrun clang -std=c99 -target "$target" -isysroot "$sdk" -c \
  Sources/RecorderGIFCodec/RecorderGIFCodec.c Sources/RecorderGIFCodec/vendor/cgif/cgif_raw.c
# Explicit object names keep the full set of compiler outputs available to ld.
python3 - <<'MAP'
import json
from pathlib import Path
files = sorted(Path("Sources/Tina").rglob("*.swift"))
Path("outputs.json").write_text(json.dumps({str(p): {"object": f"{i}.o"} for i,p in enumerate(files)}))
MAP
swiftc -output-file-map outputs.json -Onone -enable-batch-mode -j "$(sysctl -n hw.logicalcpu)" -target "$target" -sdk "$sdk" \
  "${compat[@]}" -I Sources/VMStatisticsCompat -I Sources/HIDEventSystem \
  -I Sources/CoreAudioTapCompat -I Sources/RecorderGIFCodec \
  Sources/Tina/**/*.swift RecorderGIFCodec.o cgif_raw.o -o export-website
./export-website "$tag" "$revision"
mkdir -p "$destination"
cp catalog.json notes.json permissions.json "$destination/"
