#!/bin/sh
# Screenshots of online play at 360 px wide, against the Firebase emulators.
#   sh tests/e2e/run_tour.sh <out dir>      (opens a window; GODOT= to override)
set -e
cd "$(dirname "$0")/../.."
OUT="${1:-/tmp/bubble-online-shots}"
mkdir -p "$OUT"
GODOT="${GODOT:-$HOME/Applications/Godot.app/Contents/MacOS/Godot}"
if [ -z "$JAVA_HOME" ] && [ -d "$HOME/.local/jdk-21/Contents/Home" ]; then
  export JAVA_HOME="$HOME/.local/jdk-21/Contents/Home"
fi
[ -n "$JAVA_HOME" ] && export PATH="$JAVA_HOME/bin:$PATH"
node scripts/rules/build-test-rules.mjs
npx -y firebase-tools@15 emulators:exec --config firebase/firebase.json --only database,auth --project demo-bubble-pop \
  "\"$GODOT\" --path . --always-on-top --resolution 360x780 res://tests/online_tour.tscn -- out=$OUT online_db=127.0.0.1:9000 online_auth=127.0.0.1:9099 online_ns=demo-bubble-pop-default-rtdb online_guest=user://tour_guest.json online_state=user://tour_online.json"
