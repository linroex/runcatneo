# Offline Build Guide

This fork can build RunCat Neo (arm64) on a machine with **no network access**, and without git history or tags.
All SwiftPM dependencies are vendored in [`ThirdParty/`](ThirdParty/README.md).

## Requirements

| Item | Requirement |
|---|---|
| Host | Apple Silicon Mac running macOS 26.0+ |
| Xcode | 27.2+ (must be pre-installed; it is not part of this repository) |
| Swift | 6.2+ (bundled with Xcode) |
| Network | Not required |
| git history / tags | Not required (the version comes from `RunCatNeo.xcodeproj`: `MARKETING_VERSION` / `CURRENT_PROJECT_VERSION`) |

## Quick start

```bash
git clone <internal-repo-url> runcatneo && cd runcatneo
scripts/build-offline.sh            # verify ThirdParty/, build Release arm64, ad-hoc sign
scripts/build-offline.sh test       # run DataSourceTests and ModelTests
scripts/build-offline.sh verify     # only verify ThirdParty/ integrity (works on any OS)
```

Output: `build/RunCatNeo.app` and `build/RunCatNeo.zip` (the SHA-256 of the zip is printed).

## Build options

Set these environment variables before running `scripts/build-offline.sh`.

| Variable | Default | Meaning |
|---|---|---|
| `SIGN_IDENTITY` | `-` (ad-hoc) | codesign identity, e.g. `Developer ID Application: Your Company (TEAMID)` |
| `TEAM_ID` | empty | `DEVELOPMENT_TEAM` to use together with `SIGN_IDENTITY` |
| `BUNDLE_ID` | upstream `com.kyome.Neo.RunCat` | Override `PRODUCT_BUNDLE_IDENTIFIER` |
| `DIRECT_DISTRIBUTION` | `YES` | `YES` = non-App-Store build (donation screen shows a sponsor link, no StoreKit purchase UI) |

Example with a company certificate:

```bash
SIGN_IDENTITY="Developer ID Application: Your Company (TEAMID)" \
TEAM_ID=TEAMID \
BUNDLE_ID=com.yourcompany.runcat \
scripts/build-offline.sh
```

## What the script does

1. Verifies every file under `ThirdParty/` against `ThirdParty/MANIFEST.sha256` and aborts on any difference.
2. Exports `PLL_SOURCE_PACKAGES_PATH=ThirdParty/LicenseSources` (needed by the LicenseList build plugin).
3. Runs `xcodebuild` with `-skipPackagePluginValidation -skipMacroValidation -disableAutomaticPackageResolution`,
   `ARCHS=arm64`, manual signing (ad-hoc by default) and `DIRECT_DISTRIBUTION=YES`.
4. Prints the architecture, signature, version and SHA-256 of the result, and zips the app.

If you build from the Xcode GUI instead, launch Xcode from a shell that has `PLL_SOURCE_PACKAGES_PATH` exported:

```bash
export PLL_SOURCE_PACKAGES_PATH="$PWD/ThirdParty/LicenseSources"
open RunCatNeo.xcodeproj
```

and override signing in the target's Signing & Capabilities tab (the project hardcodes the upstream author's `DEVELOPMENT_TEAM`).

## Things to know

### Signing and distribution
- The project hardcodes upstream's `DEVELOPMENT_TEAM = VJ5N2X84K8` with automatic signing. You do not have that
  certificate, so the script overrides signing. Do not remove those overrides.
- An **ad-hoc signed** app runs on the Mac that built it, but Gatekeeper blocks it on other Macs. For distribution inside
  the company, sign with a company certificate or deploy through MDM.
- Notarization needs Apple's servers and the upstream Developer ID, so the upstream `release.yml` (sign, notarize, DMG)
  cannot be reused as is. `.github/workflows/` is not used by this offline flow.
- The default bundle identifier equals the official app's. Set `BUNDLE_ID` if the official release might be installed too.

### Dependencies
- Versions are pinned by commit SHA in [`ThirdParty/README.md`](ThirdParty/README.md). `LocalPackage/Package.swift` uses
  `.package(path:)`; there is no `Package.resolved` any more (the original is `ThirdParty/upstream-Package.resolved`).
- No binary targets or XCFrameworks. Only plain Swift sources.
- Do not edit files under `ThirdParty/` by hand: the integrity check in step 1 fails. To change a dependency, update the
  `PINS` table in `scripts/vendor-thirdparty.sh`, run it **on a machine with GitHub access**, review the diff and
  re-run your CVE review.
- The only change to upstream sources is `ThirdParty/patches/swift-async-algorithms-local-collections.patch`.
- Dependabot (`.github/dependabot.yml`) no longer applies to this fork.

### Version information
- The app version is `1.3` (build `1.3.0`), set in `RunCatNeo.xcodeproj/project.pbxproj`. Nothing reads `git describe`.
- Record the commit you build with `git rev-parse HEAD` (or your pipeline's variable), since tags may be stripped.
- Upstream `ver 1.3.0` is commit `ca9986d`. Later upstream commits before this vendoring only touched docs and
  `.claude/` files.

### Network behavior of the built app
Building needs no network. At runtime the app may contact `runcat-dev.github.io` (Runner Gallery link) and GitHub /
Apple pages opened from menu items. These features are unavailable on a restricted network; the core status-bar
animation and system metrics do not need the network.

### Unit tests
`scripts/build-offline.sh test` runs the `LocalPackage-Package` scheme on `platform=macOS,arch=arm64`. Tests live only in
`DataSourceTests` and `ModelTests`; there are no UI tests.

## Troubleshooting

| Symptom | Cause / fix |
|---|---|
| `ERROR: ThirdParty/ differs from the reviewed/approved snapshot` | A file under `ThirdParty/` was modified, added or lost (for example by a pipeline that rewrites line endings, drops empty directories or filters file names with spaces). Compare with `git status` / `git diff`, then restore. |
| `SourcePackages not found` | `PLL_SOURCE_PACKAGES_PATH` is not visible to the LicenseList plugin (for example Xcode started from the Dock). Export it in the shell that runs the build. If it still fails, copy `ThirdParty/LicenseSources` to `build/DerivedData/SourcePackages` as a fallback. |
| Xcode tries to fetch from GitHub or says it cannot resolve a package | Dependencies must be `path:` based. Check that `LocalPackage/Package.swift` has no `url:` entry, and that you use `-disableAutomaticPackageResolution`. |
| `Signing for "RunCatNeo" requires a development team` | Signing overrides were not applied (building from the Xcode GUI). Use the script or set signing manually. |
| `xcodebuild: command not found` or wrong SDK | Select Xcode 27.2+: `sudo xcode-select -s /Applications/Xcode_27.2.0.app`. |
| The built app is blocked on another Mac | Ad-hoc signature. Sign with a company certificate or deploy via MDM. |
| License list in Settings is empty | `PLL_SOURCE_PACKAGES_PATH` was not set at build time. Rebuild with it exported. |

## Verification status

Verified on Linux with Swift 6.2 (no macOS SDK available):
- All 7 dependencies resolve locally without any fetch, and pinned commit SHAs match upstream `Package.resolved`.
- The patched `swift-async-algorithms` and `swift-collections` compile.
- The LicenseList plugin tool generates all 7 library licenses from `ThirdParty/LicenseSources`.

Not verified before the first macOS build: the full `xcodebuild` of the app, code signing, and propagation of
`PLL_SOURCE_PACKAGES_PATH` through `xcodebuild`. If the first build fails, start from the Troubleshooting table.
