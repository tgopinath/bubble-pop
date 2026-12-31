#!/bin/sh
# Realtime Database rules tests on the emulator (demo project, never live).
# Needs Node 20+ and Java 21 (JAVA_HOME, default ~/.local/jdk-21/Contents/Home).
set -e
cd "$(dirname "$0")/../.."
if [ -z "$JAVA_HOME" ] && [ -d "$HOME/.local/jdk-21/Contents/Home" ]; then
  export JAVA_HOME="$HOME/.local/jdk-21/Contents/Home"
fi
[ -n "$JAVA_HOME" ] && export PATH="$JAVA_HOME/bin:$PATH"
node scripts/rules/build-test-rules.mjs
node --test scripts/rules/rules-lib.test.mjs
npx -y firebase-tools@15 emulators:exec --config firebase/firebase.json --only database --project demo-bubble-pop \
  "node --test firebase/test/rules.test.mjs"
