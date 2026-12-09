#!/usr/bin/env bash
# Vendors every SwiftPM dependency into ThirdParty/ so the app builds with no network access.
#
# Run this ONLY on a machine that can reach GitHub, then commit the result.
# It clones each dependency at the exact tag pinned in ThirdParty/upstream-Package.resolved,
# aborts if the tag does not resolve to the pinned commit SHA, strips VCS metadata
# and non-source payloads (docs/benchmarks/CI files), applies local patches, and
# regenerates the SHA-256 manifest used by scripts/build-offline.sh.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DEST="$ROOT/ThirdParty"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

# name | repo | tag | pinned commit (from Package.resolved)
PINS=(
  "swift-async-algorithms|apple/swift-async-algorithms|1.1.7|13713a4ffdee8abd929f92568ee9462a46ae26e0"
  "swift-collections|apple/swift-collections|1.7.3|35a1edcb8ebd2bfe251d587f0b69e62af28f508c"
  "swift-log|apple/swift-log|1.17.2|c7413d967b97aae67c46452bf7645bdb7b200e8e"
  "LicenseList|cybozu/LicenseList|2.5.0|ee1e897acb2c8f3061fca4434cb702e8ddb7a72c"
  "AllocatedUnfairLock|Kyome22/AllocatedUnfairLock|1.0.0|bf1fa2b1b6a449fd1f8adf2d846feb5fab7734ca"
  "DeviceModel|Kyome22/DeviceModel|2.0.2|c4aceeb1056ac2280fd596ac8e7c86bd66a4d61c"
  "SystemInfoKit|Kyome22/SystemInfoKit|8.0.0|e667b2297c8d39042965fe7aaf9e8cafbe79ba85"
)

mkdir -p "$DEST"
for pin in "${PINS[@]}"; do
  IFS='|' read -r name repo tag sha <<<"$pin"
  echo "==> $name $tag"
  git clone -q --depth 1 --branch "$tag" "https://github.com/$repo.git" "$WORK/$name" 2>/dev/null
  actual="$(git -C "$WORK/$name" rev-parse HEAD)"
  if [ "$actual" != "$sha" ]; then
    echo "ERROR: $name $tag resolves to $actual, expected $sha" >&2
    exit 1
  fi
  rm -rf "$DEST/$name"
  mkdir -p "$DEST/$name"
  git -C "$WORK/$name" archive HEAD | tar -x -C "$DEST/$name"   # tracked files only, no .git
  # Keep the tree free of VCS/CI metadata (nested .gitignore files would silently
  # drop files when this directory is committed).
  find "$DEST/$name" \( -name .gitignore -o -name .gitattributes -o -name .gitmodules \) -type f -delete
  rm -rf "$DEST/$name/.github"
done

# Replace symlinks with real files so the tree survives zip/Windows/pipeline copies that drop symlinks.
while IFS= read -r -d '' link; do
  target="$(readlink -f "$link")"
  rm "$link" && cp "$target" "$link"
done < <(find "$DEST" -type l -print0)

# Binary doc images and the separate Benchmarks/Utils packages are not needed to build.
rm -rf "$DEST/swift-collections/Documentation" \
       "$DEST/swift-collections/Benchmarks" \
       "$DEST/swift-collections/Utils"

# LicenseList: example apps (binary icon, nested Package.resolved/xcodeproj) and DocC images.
rm -rf "$DEST/LicenseList/Examples" "$DEST/LicenseList/Sources/LicenseList/Documentation.docc/Resources"

# Local patches (see ThirdParty/README.md)
patch -p1 -d "$DEST" < "$DEST/patches/swift-async-algorithms-local-collections.patch"

# LicenseList build plugin input: SourcePackages-like tree (workspace-state.json + checkouts/*/LICENSE*).
# Only license texts are needed; the plugin never reads anything else from checkouts.
LS="$DEST/LicenseSources"
rm -rf "$LS"
mkdir -p "$LS/checkouts"
{
  echo '{'
  echo '  "object" : {'
  echo '    "artifacts" : [],'
  echo '    "dependencies" : ['
  first=1
  for pin in "${PINS[@]}"; do
    IFS='|' read -r name repo tag sha <<<"$pin"
    lic="$(find "$DEST/$name" -maxdepth 1 -type f -iname 'licen[sc]e*' | head -n1)"
    [ -n "$lic" ] || { echo "ERROR: no license file in $name" >&2; exit 1; }
    mkdir -p "$LS/checkouts/$name"
    cp "$lic" "$LS/checkouts/$name/$(basename "$lic")"
    [ $first -eq 1 ] || echo '      ,'
    first=0
    printf '      { "packageRef" : { "identity" : "%s", "kind" : "remoteSourceControl", "location" : "https://github.com/%s.git", "name" : "%s" } }\n' \
      "$(echo "$name" | tr '[:upper:]' '[:lower:]')" "$repo" "$name"
  done
  echo '    ]'
  echo '  },'
  echo '  "version" : 6'
  echo '}'
} > "$LS/workspace-state.json"

# Integrity manifest of everything vendored (post-patch).
( cd "$DEST" && find . -type f ! -name MANIFEST.sha256 -print0 | LC_ALL=C sort -z | xargs -0 shasum -a 256 > MANIFEST.sha256 )
echo "Done. $(wc -l < "$DEST/MANIFEST.sha256" | tr -d ' ') files vendored."
