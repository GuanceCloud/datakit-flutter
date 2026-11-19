# Local iOS SwiftPM verification

Run from any directory on macOS:

```sh
bash /path/to/ft_sdk_flutter/scripts/verify_ios_spm.sh
```

Or choose a simulator and a Flutter installation explicitly:

```sh
bash scripts/verify_ios_spm.sh \
  --flutter /path/to/flutter/bin/flutter \
  --simulator-id YOUR_SIMULATOR_UDID
```

Prerequisites: Flutter 3.44+, Xcode 16+ with the iOS platform installed, an available
iOS simulator, Ruby, and the `xcodeproj` gem (tested with 1.27.0). Check the Ruby
dependency with `ruby -rxcodeproj -e 'puts Xcodeproj::VERSION'`. The script never
upgrades Flutter or changes global Flutter configuration. Flutter's normal
artifact and pub caches may be populated. Native package resolution requires
access to the pinned SDK Git repository.

The default run:

1. Snapshots the current local SDK sources and native example into a new
   temporary directory. Uncommitted source edits are included. Build products,
   user schemes, Flutter-generated files, Pods, and symlink caches are excluded.
2. Creates a minimal Dart host depending only on the main SDK and Session Replay
   plugins. It enables SwiftPM only in this copy and migrates Runner,
   FTPluginTests, FTTest, and TodayDemoExtension away from CocoaPods.
3. Uses Flutter to generate its real FlutterFramework and plugin packages.
4. Resolves and checks the exact native SDK version shared by the three package
   manifests. Any CocoaPods fallback fails verification.
5. Builds the Runner and widget extension in Release for iOS without signing.
6. Runs the existing FTPluginTests in Debug on a concrete simulator. Failed
   tests or zero passing tests return a nonzero exit code.
7. Checks dependency provenance and source preservation again.

This verifies native compilation, linkage, configuration bridges, and Session
Replay native unit behavior. It does **not** verify third-party native plugins,
the full example UI, end-to-end upload, or playback in a backend. The checked-in
CocoaPods example and its dirty files are not migrated or cleaned.

## Artifacts and diagnostic modes

The script prints its artifact directory and always retains it. It contains
the isolated checkout, per-step logs, toolchain versions, resolved-dependency
evidence, source fingerprints, `tests.xcresult`, `test-summary.json`, and
`summary.json`. Early failures only have the artifacts produced so far.
`summary.json` distinguishes `passed`, `prepared`, and `failed`.

- `--output-dir PATH`: use a **new** directory outside the source checkout
  whose parent exists; existing directories are rejected, never overwritten.
- `--prepare-only`: inspect project migration without downloads or builds;
  exit zero means preparation succeeded, not that SwiftPM tests passed.
- `--skip-release-build`: run simulator tests without the physical-iOS Release
  build; the summary records the reduced coverage.
- `--pub-offline`: resolve Dart dependencies from the pub cache only. This is
  not a fully offline mode: SwiftPM may still fetch the native SDK.

Each invocation starts with a fresh copied project and DerivedData. No previous
`/tmp` validation project is required. Simulator builds use one architecture
to avoid the Flutter 3.44.6 / Xcode 27 multi-architecture lipo issue.

## Tooling tests

```sh
ruby scripts/ios_spm/support_test.rb
bash -n scripts/verify_ios_spm.sh
```

No CI configuration is changed by this tooling.
