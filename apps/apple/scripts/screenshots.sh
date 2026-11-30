#!/usr/bin/env bash
# Builds the iPhone app for a simulator, runs it in demo mode and saves one screenshot per screen, in light and dark,
# Chinese and English, to apps/apple/build/screenshots. CI uploads that folder, so the screens can be reviewed without
# a Mac. Needs Xcode; run from anywhere: apps/apple/scripts/screenshots.sh
set -euo pipefail

here="$(cd "$(dirname "$0")/.." && pwd)"
out="$here/build/screenshots"
derived="$here/build/DerivedData"
bundle="app.pulseling"
rm -rf "$out" && mkdir -p "$out"

# The newest iPhone simulator this Xcode has (prefer a Pro model).
udid=$(xcrun simctl list devices available -j | jq -r '
  [.devices | to_entries[] | select(.key | test("iOS")) | .value[] | select(.name | test("^iPhone"))]
  | (map(select(.name | test("Pro$"))) + .) | .[0].udid')
name=$(xcrun simctl list devices -j | jq -r --arg u "$udid" '.devices[][] | select(.udid == $u) | .name')
echo "Simulator: $name ($udid)"

cd "$here"
set -o pipefail
xcodebuild build -project Pulseling.xcodeproj -scheme Pulseling \
  -destination "id=$udid" -derivedDataPath "$derived" -skipMacroValidation \
  CODE_SIGNING_ALLOWED=NO | xcbeautify --renderer github-actions

app="$derived/Build/Products/Debug-iphonesimulator/Pulseling.app"
xcrun simctl boot "$udid" 2>/dev/null || true
xcrun simctl bootstatus "$udid" -b
xcrun simctl status_bar "$udid" override --time "9:41" --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3
xcrun simctl install "$udid" "$app"

shot() { # lang appearance screen [extra args...]
  local lang=$1 look=$2 screen=$3; shift 3
  xcrun simctl ui "$udid" appearance "$look"
  xcrun simctl terminate "$udid" "$bundle" 2>/dev/null || true
  xcrun simctl launch "$udid" "$bundle" -demo YES -screen "$screen" -AppleLanguages "($lang)" -AppleLocale "$lang" "$@" >/dev/null
  sleep 3
  xcrun simctl io "$udid" screenshot --type=png "$out/$lang-$look-$screen${suffix:-}.png" >/dev/null
  echo "  $lang $look $screen${suffix:-}"
}

for look in light dark; do
  for screen in today pet dex data settings; do shot zh-Hans "$look" "$screen"; done
  for step in egg health reading; do suffix="-$step" shot zh-Hans "$look" onboarding -onboardingStep "$step"; done
done
for screen in today pet; do shot en light "$screen"; done

# Larger text (Dynamic Type) on the busiest screen.
xcrun simctl ui "$udid" content_size accessibility-large
suffix="-largetext" shot zh-Hans light today
xcrun simctl ui "$udid" content_size large

echo "Saved $(ls "$out" | wc -l | tr -d ' ') screenshots to $out"
