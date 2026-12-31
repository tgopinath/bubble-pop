#!/bin/sh
# End-to-end: two headless Godot clients play an online Turn battle against
# the Firebase emulators (Auth + Realtime Database with this repo's rules on
# the stand-in shared rules). Never touches the live project.
#   sh tests/e2e/run_e2e.sh            (GODOT=/path/to/godot to override)
set -e
cd "$(dirname "$0")/../.."
GODOT="${GODOT:-$HOME/Applications/Godot.app/Contents/MacOS/Godot}"
if [ -z "$JAVA_HOME" ] && [ -d "$HOME/.local/jdk-21/Contents/Home" ]; then
  export JAVA_HOME="$HOME/.local/jdk-21/Contents/Home"
fi
[ -n "$JAVA_HOME" ] && export PATH="$JAVA_HOME/bin:$PATH"
node scripts/rules/build-test-rules.mjs
OUT="$(mktemp -d)"
cat > "$OUT/clients.sh" <<EOS
set -e
EMU="online_db=127.0.0.1:9000 online_auth=127.0.0.1:9099 online_ns=demo-bubble-pop-default-rtdb"
"$GODOT" --headless --path . res://tests/online_e2e.tscn -- role=host dir=$OUT \$EMU online_guest=user://e2e_host_guest.json online_state=user://e2e_host_online.json > $OUT/host.log 2>&1 &
H=\$!
"$GODOT" --headless --path . res://tests/online_e2e.tscn -- role=guest dir=$OUT \$EMU online_guest=user://e2e_guest_guest.json online_state=user://e2e_guest_online.json > $OUT/guest.log 2>&1 &
G=\$!
HS=0; GS=0
wait \$H || HS=\$?
wait \$G || GS=\$?
grep -E "^(PASS|FAIL|RESULT)|result" $OUT/host.log | sed 's/^/[host]  /'
grep -E "^(PASS|FAIL|RESULT)|result|dropping" $OUT/guest.log | sed 's/^/[guest] /'
[ \$HS -eq 0 ] && [ \$GS -eq 0 ]
EOS
npx -y firebase-tools@15 emulators:exec --config firebase/firebase.json --only database,auth --project demo-bubble-pop "sh $OUT/clients.sh"
python3 - "$OUT" <<'EOP'
import json, sys
d = sys.argv[1]
h = json.load(open(d + "/host.json")); g = json.load(open(d + "/guest.json"))
checks = [
  ("both phones end on the same board", h["hash"] == g["hash"]),
  ("both played all %d moves" % h["seq"], h["seq"] == g["seq"] == 20),
  ("both agree on the scores %s" % h["scores"], h["scores"] == g["scores"]),
  ("both agree on the winner", h["winners"] == g["winners"]),
]
bad = 0
for what, good in checks:
  print(("PASS  " if good else "FAIL  ") + what)
  bad += 0 if good else 1
print("live data via: host %s, guest %s" % (h["mode"], g["mode"]))
print("E2E RESULT: %s" % ("OK" if bad == 0 else "FAILED"))
sys.exit(1 if bad else 0)
EOP
