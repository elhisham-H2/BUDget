#!/bin/zsh -l
# Double-click to run the security tests, then a test copy of the web app.
# Everything runs on this Mac against a throwaway database. The live project isn't touched.
cd "$(dirname "$0")" || exit 1
mkdir -p exports && exec > >(tee exports/test.log) 2>&1

stop() { echo; echo "$1"; read -k 1 "?Press any key to close."; exit 1; }

command -v npm >/dev/null || stop "Node.js isn't installed. Get version 22 or later from https://nodejs.org"

# Use the newest Java on this Mac. The Firestore emulator needs version 25 or later.
newest=$(/usr/libexec/java_home -v 25+ 2>/dev/null) && export JAVA_HOME="$newest" PATH="$newest/bin:$PATH"
version=$(java -version 2>&1 | sed -nE 's/.*version "([0-9]+).*/\1/p' | head -1)
echo "Node $(node -v), Java ${version:-not found}"
(( ${version:-0} >= 25 )) || stop "JAVA NEEDED: install Java 25 or later from https://adoptium.net, then run this again."

[[ -d node_modules/firebase-tools ]] || npm ci || stop "The install failed. Copy the error above."
[[ -d web/node_modules ]] || (cd web && npm ci) || stop "The web install failed. Copy the error above."

npm test && echo "ALL TESTS PASSED" || echo "SOME TESTS FAILED. See above."

echo "Starting the test app at http://localhost:5174. Press Control+C to stop it."
export VITE_USE_EMULATORS=true
npx firebase emulators:exec --only auth,firestore --project demo-budget "cd web && npx vite build --outDir dist-test && npx vite preview --outDir dist-test --port 5174 --strictPort"
stop "The test app stopped."
