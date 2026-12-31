#!/bin/bash
# A real session on a GitHub Mac: the released Sunshine for macOS, a moving picture on
# the Mac's display, and the app in an iPhone or iPad simulator.
set -euo pipefail

DEVICE=${1:?iPhone or iPad required}
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
OUT=${RUNNER_TEMP:-/tmp}/session
HOST_LOG="$OUT/sunshine.log"
AUTH=e2e:e2e-only-password
API=https://127.0.0.1:47990/api
rm -rf "$OUT"
mkdir -p "$OUT"

PIDS=()
cleanup() {
  local status=$?
  screencapture -x "$OUT/mac-screen.png" 2>/dev/null || true
  # Reading the log afterwards is cheaper than following it.
  xcrun simctl spawn "${UDID:-booted}" log show --last 30m --style compact --info \
    --predicate 'process == "SecondDesk" AND NOT subsystem BEGINSWITH "com.apple" AND sender BEGINSWITH "SecondDesk"' \
    >"$OUT/app.log" 2>&1 || true
  for pid in ${PIDS[@]+"${PIDS[@]}"}; do kill -9 "$pid" 2>/dev/null || true; done
  exit "$status"
}
trap cleanup EXIT

wait_for() { # wait_for <seconds> <description> <command...>
  local limit=$1 what=$2 start=$SECONDS
  shift 2
  until "$@"; do
    if ((SECONDS - start > limit)); then echo "FAILED: $what (waited $limit s)"; tail -40 "$HOST_LOG"; exit 1; fi
    sleep 1
  done
  echo "ok: $what after $((SECONDS - start)) s"
}
api() { curl -fsSk -m 60 -u "$AUTH" "$@"; }
host_answers() { api "$API/config" >/dev/null 2>&1; }
reachable() { curl -fsS -m 5 "http://$ADDRESS:47989/serverinfo" >"$OUT/serverinfo.xml" 2>"$OUT/serverinfo.err"; }
connections() { grep -c 'CLIENT CONNECTED' "$HOST_LOG" || true; }

# This machine is thrown away afterwards. On it, let the host see the screen and type.
allow() {
  sudo sqlite3 "/Library/Application Support/com.apple.TCC/TCC.db" "INSERT OR REPLACE INTO access
    (service, client, client_type, auth_value, auth_reason, auth_version, indirect_object_identifier, flags, last_modified)
    VALUES ('$1', '$2', 1, 2, 0, 1, 'UNUSED', 0, 1583997993);" || true
}

# This machine is small. Everything heavy goes first and alone.
sudo mdutil -a -i off >/dev/null 2>&1 || true
UDID=$(python3 "$HERE/../select_simulator.py" "$DEVICE" --id)
TEST=(-project Moonlight.xcodeproj -scheme SessionTests -parallel-testing-enabled NO
  -destination "platform=iOS Simulator,id=$UDID"
  # iOS keeps keys only for signed apps. "-" is a local signature without an account.
  CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM=)
xcodebuild build-for-testing "${TEST[@]}" >"$OUT/build.log" 2>&1 \
  || { grep ' error:' "$OUT/build.log"; echo "FAILED: the build"; exit 1; }
echo "ok: built after $SECONDS s"

defaults write com.apple.iphonesimulator ConnectHardwareKeyboard -bool false
xcrun simctl boot "$UDID" || true
xcrun simctl bootstatus "$UDID" -b >"$OUT/boot.log" 2>&1
echo "ok: $DEVICE started after $SECONDS s"
# No introduction to swipe typing, which covers the keyboard once.
xcrun simctl spawn "$UDID" defaults write com.apple.keyboard.preferences DidShowContinuousPathIntroduction -bool true || true
# Wallpapers and photo analysis take most of this small machine. Freeze them.
(while sleep 5; do pkill -STOP 'WeatherPoster|GradientPoster|mediaanalysisd|photoanalysisd|BackgroundShortcutRunner'; done) &
PIDS+=($!)
sleep 120
ps -Aro %cpu,comm | awk 'NR <= 12 { n = split($0, part, "/"); print $1, part[n] }'

echo "::group::Start the host"
case $(uname -m) in arm64) ASSET=Sunshine-macOS-arm64.dmg ;; *) ASSET=Sunshine-macOS-x86_64.dmg ;; esac
curl -fsSL "https://github.com/LizardByte/Sunshine/releases/latest/download/$ASSET" -o "$OUT/../sunshine.dmg"
MOUNT=$(hdiutil attach -nobrowse -readonly "$OUT/../sunshine.dmg" | grep -o '/Volumes/.*' | tail -1)
rm -rf "$OUT/../host"
mkdir -p "$OUT/../host"
cp -R "$MOUNT"/*.app "$OUT/../host/"
hdiutil detach "$MOUNT" >/dev/null || true
xattr -cr "$OUT/../host"
HOST=$(find "$(cd "$OUT/../host" && pwd)" -path '*Contents/MacOS/*' -type f -perm +111 | head -1)
echo "host: $HOST"
allow kTCCServiceScreenCapture "$HOST"
allow kTCCServiceAccessibility "$HOST"
allow kTCCServicePostEvent "$HOST"
sudo killall tccd 2>/dev/null || true

sudo /usr/libexec/ApplicationFirewall/socketfilterfw --setglobalstate off || true

swiftc "$HERE/pattern.swift" -o "$OUT/../pattern"
"$OUT/../pattern" >"$OUT/pattern.log" 2>&1 &
PIDS+=($!)

cat >"$OUT/../sunshine.conf" <<EOF
sunshine_name = fixture
encoder = software
sw_preset = ultrafast
system_tray = disabled
file_state = $OUT/../state.json
credentials_file = $OUT/../state.json
log_path = $OUT/../sunshine-file.log
EOF
"$HOST" "$OUT/../sunshine.conf" --creds "${AUTH%%:*}" "${AUTH#*:}" >/dev/null 2>&1 || true
"$HOST" "$OUT/../sunshine.conf" >"$HOST_LOG" 2>&1 &
HOST_PID=$!
PIDS+=("$HOST_PID")
wait_for 60 "the host answers" host_answers
ADDRESS=$(ipconfig getifaddr en0)
wait_for 20 "the host answers on $ADDRESS" reachable
sleep 5
screencapture -x "$OUT/mac-start.png" || true
grep -iE 'encoder|permission|display|error|fatal' "$HOST_LOG" | tail -30 || true
echo "::endgroup::"

# What a person does on the PC: type the PIN.
(
  until [[ -s "$OUT/pin" ]]; do sleep 1; done
  id=$(api "$API/pin" | jq -r '.pairings[0].id')
  api -H 'Content-Type: application/json' -d "{\"pin\":\"$(cat "$OUT/pin")\",\"name\":\"e2e\",\"pairing_id\":\"$id\"}" "$API/pin" \
    >"$OUT/pin-answer.json" 2>&1
) &
PIDS+=($!)

# The host freezes for 25 seconds, which is longer than the stream survives.
(
  until [[ -e "$OUT/outage" ]]; do sleep 1; done
  connections >"$OUT/before-outage"
  kill -STOP "$HOST_PID"
  sleep 25
  kill -CONT "$HOST_PID"
) &
PIDS+=($!)

export TEST_RUNNER_SESSION_FOLDER="$OUT"
export TEST_RUNNER_SESSION_HOST="$ADDRESS"
# A simulator that hangs must not use up the whole job.
(sleep 1500; echo "FAILED: the session took too long"; pkill xcodebuild) &
PIDS+=($!)
status=0
xcodebuild test-without-building "${TEST[@]}" >"$OUT/xcodebuild.log" 2>&1 || status=$?
if grep -q 'failed to initialize for UI testing' "$OUT/xcodebuild.log"; then
  echo "the device was not ready for the test, again"
  status=0
  xcodebuild test-without-building "${TEST[@]}" >"$OUT/xcodebuild.log" 2>&1 || status=$?
fi
grep -E "Test [Cc]ase|: error:" "$OUT/xcodebuild.log" | tail -30 || true
cat "$OUT/pattern.log"
((status == 0)) || { echo "FAILED: the app did not get through the session"; tail -60 "$HOST_LOG"; exit 1; }

python3 -m venv "$OUT/../venv"
"$OUT/../venv/bin/pip" -q install pillow
for name in stream resumed returned; do
  "$OUT/../venv/bin/python" "$HERE/verify_pattern.py" "$OUT/$name-1.png" "$OUT/$name-2.png" \
    || { echo "FAILED: the picture ($name)"; exit 1; }
  echo "ok: the moving picture ($name)"
done
(($(connections) >= 3)) || { echo "FAILED: expected three connections, got $(connections)"; exit 1; }
echo "ok: reconnected after the outage and after leaving the app"
grep -A1 'press key 11 control=true' "$OUT/pattern.log" | grep -q '^control=false' \
  || { echo "FAILED: Ctrl+B did not arrive, or Ctrl stayed down"; exit 1; }
echo "ok: Ctrl+B arrived and Ctrl was released"
echo "All session checks passed."
