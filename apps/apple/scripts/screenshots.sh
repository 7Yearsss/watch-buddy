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

# An iPhone on the newest iOS runtime installed (so Liquid Glass shows), preferring a Pro model.
udid=$(xcrun simctl list devices available -j | jq -r '
  [.devices | to_entries[] | select(.key | test("iOS"))
   | {v: (.key | capture("iOS-(?<a>[0-9]+)-(?<b>[0-9]+)") | [(.a|tonumber), (.b|tonumber)]), d: .value[]}
   | select(.d.name | test("^iPhone"))]
  | sort_by(.v) | reverse | (map(select(.d.name | test("Pro$"))) + .) | .[0].d.udid')
name=$(xcrun simctl list devices -j | jq -r --arg u "$udid" '.devices[][] | select(.udid == $u) | .name')
runtime=$(xcrun simctl list devices -j | jq -r --arg u "$udid" '.devices | to_entries[] | select(.value[].udid == $u) | .key')
echo "Simulator: $name ($udid) on $runtime"

cd "$here"
set -o pipefail
phase() { echo "::notice::$(date +%H:%M:%S) $*"; }
phase "build iPhone app"
xcodebuild build -project Pulseling.xcodeproj -scheme Pulseling \
  -destination "id=$udid" -derivedDataPath "$derived" -skipMacroValidation \
  CODE_SIGNING_ALLOWED=NO COMPILER_INDEX_STORE_ENABLE=NO | xcbeautify --renderer github-actions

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
  # A frame that hasn't drawn yet is a near-empty PNG (~75 KB); real screens are well over 300 KB. Retry those.
  local file="$out/$lang-$look-$screen${suffix:-}.png" try
  for try in 1 2 3 4; do
    sleep 4
    xcrun simctl io "$udid" screenshot --type=png "$file" >/dev/null
    [ "$(stat -f %z "$file")" -gt 150000 ] && break
  done
  echo "  $lang $look $screen${suffix:-} ($(( $(stat -f %z "$file") / 1024 )) KB, try $try)"
}

phase "screenshots"
# Warm-up: the first launch after install is slow (shaders, caches) and would be captured half-drawn.
xcrun simctl launch "$udid" "$bundle" -demo YES -screen pet >/dev/null; sleep 12

# Launch time: from launch to the first fully drawn frame (a real screen is well over 150 KB as PNG), warm, 3 times.
for n in 1 2 3; do
  xcrun simctl terminate "$udid" "$bundle" 2>/dev/null || true
  sleep 1
  start=$(python3 -c 'import time; print(time.time())')
  xcrun simctl launch "$udid" "$bundle" -demo YES -screen today >/dev/null
  for i in $(seq 1 40); do
    xcrun simctl io "$udid" screenshot --type=png "$here/build/launch.png" >/dev/null 2>&1
    [ "$(stat -f %z "$here/build/launch.png")" -gt 150000 ] && break
  done
  echo "  launch to first frame: $(python3 -c "import time; print(round(time.time() - $start, 1))") s"
done

for look in light dark; do
  for screen in today pet dex dex-items friends data settings; do shot zh-Hans "$look" "$screen"; done
  for step in egg health reading name; do suffix="-$step" shot zh-Hans "$look" onboarding -onboardingStep "$step"; done
  for p in 0 1 2 3 4; do suffix="-$p" shot zh-Hans "$look" story -storyPage "$p"; done
done
for screen in today pet; do shot en light "$screen"; done

# The boss fight: before, mid-fight (a frozen beat), and the result.
for screen in battle-prep battle-skills battle battle-result friends-add friends-spar; do shot zh-Hans light "$screen"; done

# Larger text (Dynamic Type) on the busiest screen.
xcrun simctl ui "$udid" content_size accessibility-large
suffix="-largetext" shot zh-Hans light today
xcrun simctl ui "$udid" content_size large

# The watch app: its three pages and the watch-face complications, on the newest watchOS simulator.
wudid=$(xcrun simctl list devices available -j | jq -r '
  [.devices | to_entries[] | select(.key | test("watchOS"))
   | {v: (.key | capture("watchOS-(?<a>[0-9]+)-(?<b>[0-9]+)") | [(.a|tonumber), (.b|tonumber)]), d: .value[]}
   | select(.d.name | test("^Apple Watch"))]
  | sort_by(.v) | reverse | (map(select(.d.name | test("Ultra"))) + .) | .[0].d.udid')
if [ -n "$wudid" ] && [ "$wudid" != "null" ]; then
  echo "Watch simulator: $(xcrun simctl list devices -j | jq -r --arg u "$wudid" '.devices[][] | select(.udid == $u) | .name')"
  phase "build watch app"
  xcodebuild build -project Pulseling.xcodeproj -scheme PulselingWatch     -destination "id=$wudid" -derivedDataPath "$derived" -skipMacroValidation     CODE_SIGNING_ALLOWED=NO COMPILER_INDEX_STORE_ENABLE=NO | xcbeautify --renderer github-actions
  xcrun simctl boot "$wudid" 2>/dev/null || true
  phase "watch screenshots"
  xcrun simctl bootstatus "$wudid" -b
  xcrun simctl install "$wudid" "$derived/Build/Products/Debug-watchsimulator/PulselingWatch.app"
  for screen in pet morning wish boss friends dimmed faces; do
    xcrun simctl terminate "$wudid" "$bundle.watchkitapp" 2>/dev/null || true
    xcrun simctl launch "$wudid" "$bundle.watchkitapp" -demo YES -screen "$screen" -AppleLanguages "(zh-Hans)" -AppleLocale zh-Hans >/dev/null
    sleep 4
    xcrun simctl io "$wudid" screenshot --type=png "$out/watch-$screen.png" >/dev/null
    echo "  watch $screen"
  done
else
  echo "No watch simulator found; skipping watch screenshots"
fi

# Short recordings of the big moments and effects (evolution, capture, petting, the watch cheer).
clip() { # device bundle name seconds [args...]
  local dev=$1 bid=$2 name=$3 secs=$4; shift 4
  # Warm-up run first: the effects compile their Metal shaders and particle textures on first use, and a cold first
  # launch would be recorded as a white screen.
  xcrun simctl terminate "$dev" "$bid" 2>/dev/null || true
  xcrun simctl launch "$dev" "$bid" -demo YES -AppleLanguages "(zh-Hans)" -AppleLocale zh-Hans "$@" >/dev/null
  sleep 10
  xcrun simctl terminate "$dev" "$bid" 2>/dev/null || true
  sleep 1
  xcrun simctl io "$dev" recordVideo --codec=h264 --force "$out/fx-$name.mp4" 2>/dev/null &
  local rec=$!
  sleep 2
  xcrun simctl launch "$dev" "$bid" -demo YES -AppleLanguages "(zh-Hans)" -AppleLocale zh-Hans "$@" >/dev/null
  sleep "$secs"
  kill -INT "$rec"; wait "$rec" || true
  echo "  clip $name"
}
phase "clips"
xcrun simctl ui "$udid" appearance light
clip "$udid" "$bundle" evolve 9 -screen evolve
clip "$udid" "$bundle" capture 6 -screen capture
clip "$udid" "$bundle" pet 9 -screen pet -autoTap YES
clip "$udid" "$bundle" battle 24 -screen battle-play
if [ -n "${wudid:-}" ] && [ "$wudid" != "null" ]; then
  clip "$wudid" "$bundle.watchkitapp" watch-cheer 6 -screen cheer
  clip "$wudid" "$bundle.watchkitapp" watch-boss 9 -screen boss-fight
  xcrun simctl launch "$wudid" "$bundle.watchkitapp" -demo YES -screen cheer >/dev/null; sleep 3
  xcrun simctl io "$wudid" screenshot --type=png "$out/watch-cheer.png" >/dev/null
fi

# A screen recording of the demo tour (the app plays itself: egg, hatch, morning card, every tab, settings).
record() { # lang appearance
  local lang=$1 look=$2
  xcrun simctl ui "$udid" appearance "$look"
  xcrun simctl terminate "$udid" "$bundle" 2>/dev/null || true
  xcrun simctl uninstall "$udid" "$bundle" && xcrun simctl install "$udid" "$app"
  xcrun simctl io "$udid" recordVideo --codec=h264 --force "$out/tour-$lang-$look.mp4" 2>/dev/null &
  local rec=$!
  sleep 2
  xcrun simctl launch "$udid" "$bundle" -demo YES -tour YES -AppleLanguages "($lang)" -AppleLocale "$lang" >/dev/null
  sleep 46
  kill -INT "$rec"
  wait "$rec" || true
  echo "  tour $lang $look"
}
phase "tour"
record zh-Hans light
record zh-Hans dark

echo "Saved $(ls "$out" | wc -l | tr -d ' ') files to $out"
