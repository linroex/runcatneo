# ThirdParty (vendored SwiftPM dependencies)

This fork builds without network access. Every SwiftPM dependency of `LocalPackage/` is vendored here, and
`LocalPackage/Package.swift` points at these directories with `.package(path:)`. Versions do not depend on git
history or tags.

## Pinned versions (identical to upstream RunCat Neo 1.3.0 `Package.resolved`)

| Directory | Upstream | Tag | Commit |
|---|---|---|---|
| `swift-async-algorithms` | apple/swift-async-algorithms | 1.1.7 | `13713a4ffdee8abd929f92568ee9462a46ae26e0` |
| `swift-collections` (transitive) | apple/swift-collections | 1.7.3 | `35a1edcb8ebd2bfe251d587f0b69e62af28f508c` |
| `swift-log` | apple/swift-log | 1.17.2 | `c7413d967b97aae67c46452bf7645bdb7b200e8e` |
| `LicenseList` | cybozu/LicenseList | 2.5.0 | `ee1e897acb2c8f3061fca4434cb702e8ddb7a72c` |
| `AllocatedUnfairLock` | Kyome22/AllocatedUnfairLock | 1.0.0 | `bf1fa2b1b6a449fd1f8adf2d846feb5fab7734ca` |
| `DeviceModel` | Kyome22/DeviceModel | 2.0.2 | `c4aceeb1056ac2280fd596ac8e7c86bd66a4d61c` |
| `SystemInfoKit` | Kyome22/SystemInfoKit | 8.0.0 | `e667b2297c8d39042965fe7aaf9e8cafbe79ba85` |

`upstream-Package.resolved` is the original `LocalPackage/Package.resolved` (kept for CVE audit tooling; it is no
longer used by the build). There are no binary targets, XCFrameworks or prebuilt artifacts.

## Differences from upstream sources

* Removed: `.git`, `.github`, nested `.gitignore/.gitattributes`, `swift-collections/{Documentation,Benchmarks,Utils}`,
  `LicenseList/Examples`, `LicenseList/.../Documentation.docc/Resources` (images / unrelated packages).
* Patched (`patches/swift-async-algorithms-local-collections.patch`): `swift-async-algorithms/Package.swift` always
  uses `../swift-collections` instead of the GitHub URL (upstream only does this when `SWIFTCI_USE_LOCAL_DEPS` is set).
* Added: `LicenseSources/` — a `workspace-state.json` + `checkouts/<pkg>/LICENSE*` tree that the LicenseList build
  plugin reads to generate the in-app "Open Source Licenses" list. `scripts/build-offline.sh` exports
  `PLL_SOURCE_PACKAGES_PATH` to point at it. Set the same variable if you build from the Xcode GUI.
* `MANIFEST.sha256` lists a SHA-256 for every file here; `scripts/build-offline.sh` verifies it before building.

## Updating / re-vendoring

On a machine that can reach GitHub: edit the `PINS` table in `scripts/vendor-thirdparty.sh`, run it, review the diff,
re-run your CVE check, commit. The script aborts if a tag does not resolve to the pinned commit SHA.
