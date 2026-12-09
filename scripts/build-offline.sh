#!/usr/bin/env bash
# Offline build of RunCat Neo for Apple Silicon (arm64). Needs macOS 26+ and Xcode 27.2+.
# No network access, git history or git tags are required.
#
# Usage:
#   scripts/build-offline.sh            # build Release, ad-hoc signed -> build/RunCatNeo.app + .zip
#   scripts/build-offline.sh test       # run the unit tests (DataSourceTests, ModelTests)
#   scripts/build-offline.sh verify     # only verify ThirdParty/ integrity
#
# Optional environment variables:
#   SIGN_IDENTITY   codesign identity (default "-" = ad-hoc). Use your company
#                   "Developer ID Application: ..." / "Apple Development: ..." identity if you have one.
#   TEAM_ID         DEVELOPMENT_TEAM to use with SIGN_IDENTITY (default empty).
#   BUNDLE_ID       override PRODUCT_BUNDLE_IDENTIFIER (default: keep upstream com.kyome.Neo.RunCat).
#   DIRECT_DISTRIBUTION  YES (default) = non-App-Store build (donation screen shows a sponsor link,
#                   no StoreKit purchase UI). Matches the upstream DMG release.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
MODE="${1:-build}"

SIGN_IDENTITY="${SIGN_IDENTITY:--}"
TEAM_ID="${TEAM_ID:-}"
DIRECT_DISTRIBUTION="${DIRECT_DISTRIBUTION:-YES}"
BUILD_DIR="$ROOT/build"

# --- 1. integrity of vendored dependencies -----------------------------------------------------
echo "==> Verifying ThirdParty/ against MANIFEST.sha256"
( cd ThirdParty && shasum -a 256 -c MANIFEST.sha256 --quiet ) \
  || { echo "ERROR: ThirdParty/ differs from the reviewed/approved snapshot." >&2; exit 1; }
echo "    OK"
[ "$MODE" = "verify" ] && exit 0

# --- 2. environment checks ---------------------------------------------------------------------
[ "$(uname -s)" = "Darwin" ] || { echo "ERROR: must run on macOS." >&2; exit 1; }
[ "$(uname -m)" = "arm64" ]  || echo "WARN: host is not arm64; the produced app is still arm64-only." >&2
command -v xcodebuild >/dev/null || { echo "ERROR: xcodebuild not found (install/select Xcode 27.2+)." >&2; exit 1; }
xcodebuild -version

# The LicenseList build plugin normally looks for DerivedData/SourcePackages (workspace-state.json +
# checkouts/). With vendored path dependencies that directory has no license files, so point the
# plugin at the pre-generated tree instead.
export PLL_SOURCE_PACKAGES_PATH="$ROOT/ThirdParty/LicenseSources"

COMMON_FLAGS=(
  -skipPackagePluginValidation       # LicenseList ships a build-tool plugin
  -skipMacroValidation
  -disableAutomaticPackageResolution # never try to reach a remote Git host
)

if [ "$MODE" = "test" ]; then
  cd LocalPackage
  exec xcodebuild test \
    -scheme LocalPackage-Package \
    -destination "platform=macOS,arch=arm64" \
    -derivedDataPath "$BUILD_DIR/DerivedData-test" \
    "${COMMON_FLAGS[@]}"
fi

# --- 3. build ----------------------------------------------------------------------------------
SIGN_ARGS=(
  CODE_SIGN_STYLE=Manual
  "CODE_SIGN_IDENTITY=$SIGN_IDENTITY"
  "DEVELOPMENT_TEAM=$TEAM_ID"
  PROVISIONING_PROFILE_SPECIFIER=
)
EXTRA_ARGS=()
[ -n "${BUNDLE_ID:-}" ] && EXTRA_ARGS+=("PRODUCT_BUNDLE_IDENTIFIER=$BUNDLE_ID")

rm -rf "$BUILD_DIR/DerivedData" "$BUILD_DIR/RunCatNeo.app" "$BUILD_DIR/RunCatNeo.zip"
xcodebuild build \
  -project RunCatNeo.xcodeproj \
  -scheme RunCatNeo \
  -configuration Release \
  -destination "generic/platform=macOS" \
  -derivedDataPath "$BUILD_DIR/DerivedData" \
  "${COMMON_FLAGS[@]}" \
  ARCHS=arm64 ONLY_ACTIVE_ARCH=NO \
  "DIRECT_DISTRIBUTION=$DIRECT_DISTRIBUTION" \
  "${SIGN_ARGS[@]}" \
  ${EXTRA_ARGS[@]+"${EXTRA_ARGS[@]}"}

APP="$BUILD_DIR/DerivedData/Build/Products/Release/RunCatNeo.app"
[ -d "$APP" ] || { echo "ERROR: $APP not found" >&2; exit 1; }
cp -R "$APP" "$BUILD_DIR/RunCatNeo.app"

echo "==> Result"
lipo -archs "$BUILD_DIR/RunCatNeo.app/Contents/MacOS/RunCatNeo"
codesign -dv "$BUILD_DIR/RunCatNeo.app" 2>&1 | grep -E "Identifier|Signature|TeamIdentifier" || true
/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$BUILD_DIR/RunCatNeo.app/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Print :CFBundleVersion"            "$BUILD_DIR/RunCatNeo.app/Contents/Info.plist"
ditto -c -k --keepParent "$BUILD_DIR/RunCatNeo.app" "$BUILD_DIR/RunCatNeo.zip"
shasum -a 256 "$BUILD_DIR/RunCatNeo.zip"
echo "Built: $BUILD_DIR/RunCatNeo.app"
