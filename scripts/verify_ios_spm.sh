#!/usr/bin/env bash
set -euo pipefail

usage() {
  printf '%s\n' 'Usage: bash scripts/verify_ios_spm.sh [options]' \
    '  --simulator-id UDID     Use an available iOS simulator (default: prefer booted).' \
    '  --flutter PATH          Flutter executable (default: flutter on PATH).' \
    '  --output-dir PATH       NEW artifact directory outside the source checkout.' \
    '  --prepare-only          Prepare isolated project; do not fetch/build/test.' \
    '  --skip-release-build    Run simulator tests without the unsigned Release build.' \
    '  --pub-offline           Resolve Dart packages from the local pub cache only.' \
    '  --help                  Show this help.'
}

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
SOURCE_ROOT="$(cd "$SCRIPT_DIR/.." && pwd -P)"
HELPER="$SCRIPT_DIR/ios_spm/support.rb"
FLUTTER_BIN=flutter
SIMULATOR_ID=''
OUTPUT_DIR=''
PREPARE_ONLY=0
SKIP_RELEASE=0
PUB_OFFLINE=0
while (($#)); do
  case "$1" in
    --simulator-id|--flutter|--output-dir)
      if (($# < 2)) || [[ -z "$2" || "$2" == --* ]]; then printf 'Missing value for %s\n' "$1" >&2; exit 2; fi
      case "$1" in
        --simulator-id) SIMULATOR_ID="$2" ;;
        --flutter) FLUTTER_BIN="$2" ;;
        --output-dir) OUTPUT_DIR="$2" ;;
      esac
      shift 2 ;;
    --prepare-only) PREPARE_ONLY=1; shift ;;
    --skip-release-build) SKIP_RELEASE=1; shift ;;
    --pub-offline) PUB_OFFLINE=1; shift ;;
    --help|-h) usage; exit 0 ;;
    *) printf 'Unknown option: %s\n' "$1" >&2; usage >&2; exit 2 ;;
  esac
done

command -v ruby >/dev/null || { printf 'Ruby is required.\n' >&2; exit 1; }
ruby -rxcodeproj -e '' || { printf 'Install the xcodeproj Ruby gem (tested: 1.27.0).\n' >&2; exit 1; }
if [[ -n "$OUTPUT_DIR" ]]; then
  OUTPUT_DIR="$(ruby "$HELPER" destination "$SOURCE_ROOT" "$OUTPUT_DIR")" || exit 2
  mkdir "$OUTPUT_DIR"
else
  TEMP_PARENT="$(cd "${TMPDIR:-/private/tmp}" && pwd -P)"
  case "$TEMP_PARENT/" in "$SOURCE_ROOT/"*) printf 'Temporary directory must be outside the source checkout.\n' >&2; exit 2 ;; esac
  OUTPUT_DIR="$(mktemp -d "$TEMP_PARENT/ft-flutter-spm-verification.XXXXXX")"
fi
OUTPUT_DIR="$(cd "$OUTPUT_DIR" && pwd -P)"
CHECKOUT="$OUTPUT_DIR/ft_mobile_agent_flutter"
APP="$CHECKOUT/example"
DERIVED_DATA="$OUTPUT_DIR/DerivedData"
mkdir "$OUTPUT_DIR/logs"
STAGE=prepare
FINAL_STATUS=failed

finish() {
  local status=$?
  trap - EXIT
  set +e
  if [[ "$FINAL_STATUS" == failed && "$status" -eq 0 ]]; then status=1; fi
  if [[ -f "$OUTPUT_DIR/source-before.json" ]]; then
    ruby "$HELPER" fingerprint "$SOURCE_ROOT" "$OUTPUT_DIR/source-after.json"
    if ! cmp -s "$OUTPUT_DIR/source-before.json" "$OUTPUT_DIR/source-after.json"; then
      printf 'Source checkout changed during verification; inspect source fingerprints.\n' >&2
      status=1
      FINAL_STATUS=failed
    fi
  fi
  if ! ruby -rjson -e 'path, state, stage, code, skip = ARGV; data = {status: state, stage: stage, exit_code: code.to_i, release_build_skipped: skip == "1"}; File.write(path, JSON.pretty_generate(data) + "\n")' \
    "$OUTPUT_DIR/summary.json" "$FINAL_STATUS" "$STAGE" "$status" "$SKIP_RELEASE"; then
    status=1
    FINAL_STATUS=failed
  fi
  printf '\nSPM verification: %s (exit %s)\nArtifacts: %s\n' "$FINAL_STATUS" "$status" "$OUTPUT_DIR"
  exit "$status"
}
trap finish EXIT

run_step() {
  STAGE="$1"; shift
  printf '\n[%s]' "$STAGE"
  printf ' %q' "$@"
  printf '\n'
  "$@" 2>&1 | tee "$OUTPUT_DIR/logs/$STAGE.log"
}
in_app() { (cd "$APP" && "$@"); }
in_ios() { (cd "$APP/ios" && "$@"); }

ruby "$HELPER" fingerprint "$SOURCE_ROOT" "$OUTPUT_DIR/source-before.json"
run_step prepare ruby "$HELPER" prepare "$SOURCE_ROOT" "$CHECKOUT" "$SCRIPT_DIR/ios_spm/host.dart" "$OUTPUT_DIR/native-sdk.json"
printf 'Isolated project: %s\n' "$APP/ios/Runner.xcodeproj"
if ((PREPARE_ONLY)); then FINAL_STATUS=prepared; exit 0; fi
STAGE=toolchain
[[ "$(uname -s)" == Darwin ]] || { printf 'Full verification requires macOS and Xcode.\n' >&2; exit 1; }
for tool in xcodebuild xcrun git; do command -v "$tool" >/dev/null || { printf '%s is required.\n' "$tool" >&2; exit 1; }; done
FLUTTER_BIN="$(command -v "$FLUTTER_BIN")" || { printf 'Flutter executable not found.\n' >&2; exit 1; }
"$FLUTTER_BIN" --version --machine > "$OUTPUT_DIR/flutter-version.json"
ruby "$HELPER" flutter-version "$OUTPUT_DIR/flutter-version.json"
xcodebuild -version > "$OUTPUT_DIR/xcode-version.txt"
xcrun simctl list devices available -j > "$OUTPUT_DIR/available-simulators.json"
if [[ -n "$SIMULATOR_ID" ]]; then
  SIMULATOR_ID="$(ruby "$HELPER" simulator "$OUTPUT_DIR/available-simulators.json" "$OUTPUT_DIR/simulator.json" "$SIMULATOR_ID")"
else
  SIMULATOR_ID="$(ruby "$HELPER" simulator "$OUTPUT_DIR/available-simulators.json" "$OUTPUT_DIR/simulator.json")"
fi
SIM_ARCH="$(uname -m)"
run_step precache "$FLUTTER_BIN" precache --ios
if ((PUB_OFFLINE)); then
  run_step pub-get in_app "$FLUTTER_BIN" pub get --offline
else
  run_step pub-get in_app "$FLUTTER_BIN" pub get
fi
run_step configure in_app "$FLUTTER_BIN" build ios --config-only --debug --simulator --target lib/spm_verify.dart
run_step resolve in_ios xcodebuild -resolvePackageDependencies -project Runner.xcodeproj -scheme Runner -derivedDataPath "$DERIVED_DATA"
run_step dependency-check ruby "$HELPER" verify "$CHECKOUT" "$DERIVED_DATA" "$OUTPUT_DIR/dependencies.json"
if ((!SKIP_RELEASE)); then
  run_step release-build in_ios xcodebuild -quiet -project Runner.xcodeproj -scheme Runner -configuration Release \
    -destination 'generic/platform=iOS' -derivedDataPath "$DERIVED_DATA" \
    CODE_SIGNING_ALLOWED=NO ARCHS=arm64 FLUTTER_TARGET=lib/spm_verify.dart build
fi
run_step tests in_ios xcodebuild -quiet -project Runner.xcodeproj -scheme FTPluginTests -configuration Debug \
  -destination "platform=iOS Simulator,id=$SIMULATOR_ID" -derivedDataPath "$DERIVED_DATA" \
  -resultBundlePath "$OUTPUT_DIR/tests.xcresult" -parallel-testing-enabled NO \
  ONLY_ACTIVE_ARCH=YES "ARCHS=$SIM_ARCH" CODE_SIGNING_ALLOWED=NO FLUTTER_TARGET=lib/spm_verify.dart test
STAGE=test-results
xcrun xcresulttool get test-results summary --path "$OUTPUT_DIR/tests.xcresult" > "$OUTPUT_DIR/test-summary.json" 2> "$OUTPUT_DIR/logs/test-results.log"
ruby "$HELPER" tests "$OUTPUT_DIR/test-summary.json"
run_step final-dependency-check ruby "$HELPER" verify "$CHECKOUT" "$DERIVED_DATA" "$OUTPUT_DIR/dependencies.json"
FINAL_STATUS=passed
STAGE=complete
