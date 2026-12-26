#!/usr/bin/env bash
# Builds the apps for simulators, runs them in demo mode and saves screenshots and short recordings to
# apps/apple/build/screenshots/<phase>. CI runs one phase per step and uploads after each, so a slow or failed phase
# never loses what the others made. Needs Xcode. Run from anywhere:
#   apps/apple/scripts/screenshots.sh build|phone|watch|clips      (no argument: all of them in order)
set -Eeuo pipefail

here="$(cd "$(dirname "$0")/.." && pwd)"
derived="$here/build/DerivedData"
bundle="app.pulseling"
phase="${1:-all}"
cd "$here"

note() { echo "::notice::$(date +%H:%M:%S) $*"; }
# Whatever stops a phase says where, in the log and in the phase's own folder (which is uploaded even on failure).
trap 'echo "::error::screenshots.sh line $LINENO: $BASH_COMMAND (exit $?)"; [ -n "${out:-}" ] && echo "line $LINENO: $BASH_COMMAND" >> "$out/FAILED.txt"' ERR
# A stuck simulator call must not hang the job: every simctl call that can block gets a time limit (perl's alarm,
# since macOS has no `timeout`).
limit() {
  local secs=$1; shift
  local rc=0
  perl -e 'alarm shift; exec @ARGV' "$secs" "$@" || rc=$?
  [ "$rc" = 142 ] && echo "::warning::timed out after ${secs}s: $*" >&2
  return "$rc"
}
# Install, and if it doesn't go through (a simulator still waking up), boot it again and try once more.
install() { # device app
  limit 300 xcrun simctl install "$1" "$2" && return 0
  echo "::warning::install failed, rebooting $1"
  limit 60 xcrun simctl shutdown "$1" 2>/dev/null || true
  boot "$1"
  limit 300 xcrun simctl install "$1" "$2"
}

# An iPhone on the newest iOS runtime installed (so Liquid Glass shows), preferring a Pro model (PHONE_PREFER: a
# regex on the name, "Pro Max$" for the App Store's 6.9-inch screenshots).
udid=$(xcrun simctl list devices available -j | jq -r --arg prefer "${PHONE_PREFER:-Pro\$}" '
  [.devices | to_entries[] | select(.key | test("iOS"))
   | {v: (.key | capture("iOS-(?<a>[0-9]+)-(?<b>[0-9]+)") | [(.a|tonumber), (.b|tonumber)]), d: .value[]}
   | select(.d.name | test("^iPhone"))]
  | sort_by(.v) | reverse | (map(select(.d.name | test($prefer))) + .) | .[0].d.udid')
# The newest Apple Watch, preferring an Ultra.
wudid=$(xcrun simctl list devices available -j | jq -r '
  [.devices | to_entries[] | select(.key | test("watchOS"))
   | {v: (.key | capture("watchOS-(?<a>[0-9]+)-(?<b>[0-9]+)") | [(.a|tonumber), (.b|tonumber)]), d: .value[]}
   | select(.d.name | test("^Apple Watch"))]
  | sort_by(.v) | reverse | (map(select(.d.name | test("Ultra"))) + .) | .[0].d.udid')
app="$derived/Build/Products/Debug-iphonesimulator/Pulseling.app"
watchapp="$derived/Build/Products/Debug-watchsimulator/PulselingWatch.app"
has_watch() { [ -n "$wudid" ] && [ "$wudid" != "null" ]; }

# The device's state, or nothing if simctl doesn't answer (never fails: callers decide what nothing means).
state() { { limit 30 xcrun simctl list devices -j 2>/dev/null | jq -r --arg u "$1" '.devices[][] | select(.udid == $u) | .state' 2>/dev/null; } || true; }
boot() { # device
  # A shutdown is asynchronous: booting while it's still "Shutting Down" fails and leaves it off.
  local i
  for i in $(seq 1 30); do [ "$(state "$1")" != "Shutting Down" ] && break; sleep 2; done
  xcrun simctl boot "$1" 2>/dev/null || true
  limit 600 xcrun simctl bootstatus "$1" -b >/dev/null || echo "::warning::$1 still booting after 10 min"
}
# Booted, or booted again: a simulator that dropped out mustn't eat the phase in retries.
ensure() { # device
  local st; st=$(state "$1" || true)
  [ "$st" = "Booted" ] && return 0
  # No answer at all: CoreSimulator itself is wedged; restart it before booting.
  if [ -z "$st" ]; then
    echo "::warning::simctl not answering, restarting CoreSimulatorService"
    killall -9 com.apple.CoreSimulator.CoreSimulatorService 2>/dev/null || true
    sleep 5
  fi
  echo "::warning::$1 is $(state "$1"), booting it again"
  boot "$1"
  limit 60 xcrun simctl status_bar "$1" override --time "9:41" --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3 || true
}
# Only one simulator at a time: two running plus screen recording starved the hosted runner before.
only() { # device to keep running
  for d in "$udid" "$wudid"; do [ "$d" != "$1" ] && [ -n "$d" ] && [ "$d" != "null" ] && limit 60 xcrun simctl shutdown "$d" 2>/dev/null || true; done
  boot "$1"
}

do_build() {
  note "build iPhone app (with the watch app and widgets)"
  echo "Simulator: $(xcrun simctl list devices -j | jq -r --arg u "$udid" '.devices[][] | select(.udid == $u) | .name')"
  xcodebuild build -project Pulseling.xcodeproj -scheme Pulseling \
    -destination "id=$udid" -derivedDataPath "$derived" -skipMacroValidation \
    CODE_SIGNING_ALLOWED=NO COMPILER_INDEX_STORE_ENABLE=NO | xcbeautify --renderer github-actions
  if has_watch; then
    note "build watch app"
    xcodebuild build -project Pulseling.xcodeproj -scheme PulselingWatch \
      -destination "id=$wudid" -derivedDataPath "$derived" -skipMacroValidation \
      CODE_SIGNING_ALLOWED=NO COMPILER_INDEX_STORE_ENABLE=NO | xcbeautify --renderer github-actions
  fi
}

# One screenshot of the phone app on `screen`; retried while the frame hasn't drawn (a near-empty PNG).
shot() { # out lang appearance screen [extra args...]
  local out=$1 lang=$2 look=$3 screen=$4; shift 4
  ensure "$udid"
  # Switching appearance takes seconds: only when it changes.
  if [ "$look" != "${last_look:-}" ]; then
    limit 60 xcrun simctl ui "$udid" appearance "$look" || true
    last_look=$look
  fi
  limit 20 xcrun simctl terminate "$udid" "$bundle" 2>/dev/null || true
  limit 60 xcrun simctl launch "$udid" "$bundle" -demo YES -screen "$screen" -AppleLanguages "($lang)" -AppleLocale "$lang" "$@" >/dev/null || true
  local file="$out/$lang-$look-$screen${suffix:-}.png" try
  for try in 1 2 3 4; do
    sleep "${wait:-4}"
    limit 30 xcrun simctl io "$udid" screenshot --type=png "$file" >/dev/null 2>&1 || continue
    [ "$(stat -f %z "$file")" -gt 150000 ] && break
  done
  echo "  $lang $look $screen${suffix:-} (try $try)"
}

do_phone() {
  out="$here/build/screenshots/phone"
  rm -rf "$out" && mkdir -p "$out"
  exec > >(tee -a "$out/log.txt") 2>&1
  note "phone screenshots"
  only "$udid"
  install "$udid" "$app"
  # Still not there (the reboot ate the install): once more on a simulator that's surely up.
  ensure "$udid"
  limit 30 xcrun simctl get_app_container "$udid" "$bundle" >/dev/null 2>&1 || install "$udid" "$app"
  # Warm-up: the first launch after install compiles shaders and would be captured half-drawn.
  limit 60 xcrun simctl launch "$udid" "$bundle" -demo YES -screen pet >/dev/null || true
  sleep 12
  # After the warm-up: set too early (right after boot) it doesn't stick.
  limit 60 xcrun simctl status_bar "$udid" override --time "9:41" --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3 || true

  # Launch time: from launch to the first fully drawn frame, warm, 3 times (a diagnostic: only with ALLSHOTS).
  local runs=3; [ "${ALLSHOTS:-true}" = "true" ] || runs=0
  # (A while loop: macOS's `seq 1 0` counts down and prints two lines.)
  local n=0
  while [ "$n" -lt "$runs" ]; do
    n=$((n + 1))
    limit 20 xcrun simctl terminate "$udid" "$bundle" 2>/dev/null || true
    sleep 1
    local start; start=$(python3 -c 'import time; print(time.time())')
    limit 60 xcrun simctl launch "$udid" "$bundle" -demo YES -screen today >/dev/null || true
    local fails=0
    for i in $(seq 1 40); do
      if ! limit 30 xcrun simctl io "$udid" screenshot --type=png "$here/build/launch.png" >/dev/null 2>&1; then
        fails=$((fails + 1)); [ "$fails" -ge 3 ] && break; continue
      fi
      [ "$(stat -f %z "$here/build/launch.png")" -gt 150000 ] && break
    done
    echo "  launch to first frame: $(python3 -c "import time; print(round(time.time() - $start, 1))") s"
  done

  # Again after the launch timing (it didn't always stick through it): 9:41 and a full battery on every shot.
  limit 60 xcrun simctl status_bar "$udid" override --time "9:41" --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3 || true
  for screen in today today-cake today-hide pet dex friends data settings friends-add friends-gift friends-profile; do shot "$out" zh-Hans light "$screen"; done
  # The rest (onboarding, the morning story, a battle, more dark mode) only with ALLSHOTS: they change less often.
  if [ "${ALLSHOTS:-true}" = "true" ]; then
    shot "$out" zh-Hans light dex-items
    for step in egg health reading hatch name; do suffix="-$step" shot "$out" zh-Hans light onboarding -onboardingStep "$step"; done
    for p in 0 1 2 3 4; do suffix="-$p" shot "$out" zh-Hans light story -storyPage "$p"; done
    for screen in battle-prep battle-skills battle battle-result friends-spar; do shot "$out" zh-Hans light "$screen"; done
    suffix="-decor" shot "$out" zh-Hans light today -decor "shell,rainbow-shell,kite-string"
    for screen in pet dex; do shot "$out" zh-Hans dark "$screen"; done
    suffix="-2" shot "$out" zh-Hans dark story -storyPage 2
    shot "$out" en light friends
  fi
  # Dark mode, English and larger text on the busiest screen every time.
  for screen in today friends; do shot "$out" zh-Hans dark "$screen"; done
  shot "$out" en light today
  limit 60 xcrun simctl ui "$udid" content_size accessibility-large || true
  suffix="-largetext" shot "$out" zh-Hans light today
  limit 60 xcrun simctl ui "$udid" content_size large || true
  echo "Saved $(ls "$out" | wc -l | tr -d ' ') phone screenshots"
}

do_watch() {
  has_watch || { echo "No watch simulator found"; return; }
  out="$here/build/screenshots/watch"
  rm -rf "$out" && mkdir -p "$out"
  exec > >(tee -a "$out/log.txt") 2>&1
  note "watch screenshots"
  only "$wudid"
  install "$wudid" "$watchapp"
  for screen in pet morning wish boss friends squad stand dimmed faces cheer; do
    limit 20 xcrun simctl terminate "$wudid" "$bundle.watchkitapp" 2>/dev/null || true
    limit 60 xcrun simctl launch "$wudid" "$bundle.watchkitapp" -demo YES -screen "$screen" -AppleLanguages "(zh-Hans)" -AppleLocale zh-Hans >/dev/null || true
    sleep 4
    limit 30 xcrun simctl io "$wudid" screenshot --type=png "$out/watch-$screen.png" >/dev/null 2>&1 || true
    echo "  watch $screen"
  done
}

# One phone screen at several moments after launch (a page that opens like a book is caught at the end).
series() { # out lang screen
  local out=$1 lang=$2 screen=$3 t
  limit 20 xcrun simctl terminate "$udid" "$bundle" 2>/dev/null || true
  limit 60 xcrun simctl launch "$udid" "$bundle" -demo YES -screen "$screen" -AppleLanguages "($lang)" -AppleLocale "$lang" >/dev/null || true
  local prev=0
  for t in 3 4 6 9; do
    sleep $((t - prev)); prev=$t
    limit 30 xcrun simctl io "$udid" screenshot --type=png "$out/$lang-light-$screen-$t.png" >/dev/null 2>&1 || true
  done
  echo "  $lang $screen"
}

# The landing page's screens (apps/site/public/app) in each language the app speaks besides Chinese, which the phone
# and watch phases already take: five phone screens and five watch screens each.
do_site() {
  out="$here/build/screenshots/site"
  rm -rf "$out" && mkdir -p "$out"
  exec > >(tee -a "$out/log.txt") 2>&1
  note "site screenshots"
  only "$udid"
  install "$udid" "$app"
  ensure "$udid"
  limit 30 xcrun simctl get_app_container "$udid" "$bundle" >/dev/null 2>&1 || install "$udid" "$app"
  limit 60 xcrun simctl launch "$udid" "$bundle" -demo YES -screen pet >/dev/null || true
  sleep 12
  limit 60 xcrun simctl status_bar "$udid" override --time "9:41" --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3 || true
  local lang
  for lang in en ja ko zh-Hant; do
    suffix="-1" shot "$out" "$lang" light story -storyPage 1
    for screen in today-cake today data battle; do series "$out" "$lang" "$screen"; done
  done
  has_watch || { echo "No watch simulator found"; return; }
  only "$wudid"
  install "$wudid" "$watchapp"
  for lang in en ja ko zh-Hant; do
    for screen in morning wish cheer boss dimmed; do
      limit 20 xcrun simctl terminate "$wudid" "$bundle.watchkitapp" 2>/dev/null || true
      limit 60 xcrun simctl launch "$wudid" "$bundle.watchkitapp" -demo YES -screen "$screen" -AppleLanguages "($lang)" -AppleLocale "$lang" >/dev/null || true
      # several moments: some screens animate in and some (the cheer) move on by themselves; the best is picked by eye
      local t prev=0
      for t in 2 3 4 6; do
        sleep $((t - prev)); prev=$t
        limit 30 xcrun simctl io "$wudid" screenshot --type=png "$out/watch-$lang-$screen-$t.png" >/dev/null 2>&1 || true
      done
      echo "  watch $lang $screen"
    done
  done
}

# A short recording; a warm-up run first so shaders and particle textures are compiled and it doesn't start white.
clip() { # out device bundle name seconds [args...]
  local out=$1 dev=$2 bid=$3 name=$4 secs=$5; shift 5
  limit 20 xcrun simctl terminate "$dev" "$bid" 2>/dev/null || true
  limit 60 xcrun simctl launch "$dev" "$bid" -demo YES -AppleLanguages "(zh-Hans)" -AppleLocale zh-Hans "$@" >/dev/null || true
  sleep 10
  limit 20 xcrun simctl terminate "$dev" "$bid" 2>/dev/null || true
  sleep 1
  xcrun simctl io "$dev" recordVideo --codec=h264 --force "$out/fx-$name.mp4" 2>/dev/null &
  local rec=$!
  sleep 2
  limit 60 xcrun simctl launch "$dev" "$bid" -demo YES -AppleLanguages "(zh-Hans)" -AppleLocale zh-Hans "$@" >/dev/null || true
  sleep "$secs"
  kill -INT "$rec" 2>/dev/null || true
  # Give the recorder 20 s to write the file, then stop waiting.
  ( sleep 20; kill -9 "$rec" 2>/dev/null ) & local guard=$!
  wait "$rec" 2>/dev/null || true
  kill "$guard" 2>/dev/null || true
  echo "  clip $name"
}

do_clips() {
  out="$here/build/screenshots/clips"
  rm -rf "$out" && mkdir -p "$out"
  exec > >(tee -a "$out/log.txt") 2>&1
  note "phone clips"
  only "$udid"
  install "$udid" "$app"
  limit 60 xcrun simctl ui "$udid" appearance light || true
  clip "$out" "$udid" "$bundle" evolve 9 -screen evolve
  clip "$out" "$udid" "$bundle" hatch 9 -screen onboarding -onboardingStep hatch
  clip "$out" "$udid" "$bundle" rarity 28 -screen rarity
  clip "$out" "$udid" "$bundle" pet 9 -screen pet -autoTap YES
  clip "$out" "$udid" "$bundle" battle 24 -screen battle-play
  # The demo tour: the app plays itself (egg, hatch, naming, morning, every tab, settings).
  limit 20 xcrun simctl terminate "$udid" "$bundle" 2>/dev/null || true
  xcrun simctl uninstall "$udid" "$bundle" && install "$udid" "$app"
  xcrun simctl io "$udid" recordVideo --codec=h264 --force "$out/tour.mp4" 2>/dev/null &
  local rec=$!
  sleep 2
  limit 60 xcrun simctl launch "$udid" "$bundle" -demo YES -tour YES -AppleLanguages "(zh-Hans)" -AppleLocale zh-Hans >/dev/null || true
  sleep 70
  kill -INT "$rec" 2>/dev/null || true
  ( sleep 20; kill -9 "$rec" 2>/dev/null ) & local guard=$!
  wait "$rec" 2>/dev/null || true
  kill "$guard" 2>/dev/null || true
  echo "  tour"
  if has_watch; then
    note "watch clips"
    only "$wudid"
    install "$wudid" "$watchapp"
    clip "$out" "$wudid" "$bundle.watchkitapp" watch-cheer 6 -screen cheer
    clip "$out" "$wudid" "$bundle.watchkitapp" watch-boss 9 -screen boss-fight
  fi
}

# Each phase leaves no simulator running: a booted one kept eating CPU while the next step uploaded.
trap 'limit 120 xcrun simctl shutdown all >/dev/null 2>&1 || true' EXIT

# Focused pass for the shared pet sheet, including a replay of interrupted strokes.
do_companion() {
  out="$here/build/screenshots/companion"
  mkdir -p "$out"
  only "$udid"
  install "$udid" "$app"
  shot "$out" zh-Hans light companion
  shot "$out" en dark companion
  shot "$out" zh-Hans light growth
  shot "$out" en light practice
  shot "$out" zh-Hans light rival
  shot "$out" zh-Hans light form
  shot "$out" en dark rival
  clip "$out" "$udid" "$bundle" companion 11 -screen companion -autoTap YES
  if has_watch; then
    only "$wudid"
    install "$wudid" "$watchapp"
    for screen in companion practice rival; do
      limit 20 xcrun simctl terminate "$wudid" "$bundle.watchkitapp" 2>/dev/null || true
      limit 60 xcrun simctl launch "$wudid" "$bundle.watchkitapp" -demo YES -screen "$screen" -AppleLanguages "(zh-Hans)" -AppleLocale zh-Hans
      sleep 6
      limit 30 xcrun simctl io "$wudid" screenshot --type=png "$out/watch-$screen.png"
    done
  fi
}

case "$phase" in
  companion) do_companion ;;
  build) do_build ;;
  phone) do_phone ;;
  watch) do_watch ;;
  clips) do_clips ;;
  site) do_site ;;
  all) do_build; do_phone; do_watch; do_clips ;;
  *) echo "usage: $0 [build|phone|watch|clips|site]"; exit 2 ;;
esac
