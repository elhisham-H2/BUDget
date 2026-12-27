#!/bin/zsh -l
# Double-click to build the web app & put it online at https://budget-connected.web.app
# This updates the database's security rules first, then the website. It never changes anyone's data.
cd "$(dirname "$0")" || exit 1

stop() { echo; echo "$1"; read -k 1 "?Press any key to close."; exit 1; }

command -v npm >/dev/null || stop "Node.js isn't installed. Get version 22 or later from https://nodejs.org"
[[ -f web/.env.local ]] || stop "web/.env.local is missing. Copy web/.env.example & fill in the Firebase web settings."
[[ -d node_modules/firebase-tools ]] || npm ci || stop "The install failed. Copy the error above."
[[ -d web/node_modules ]] || (cd web && npm ci) || stop "The web install failed. Copy the error above."

npm run test:calc && (cd web && npm test) || stop "A test failed, so nothing was put online."
# Never put a test copy online.
export VITE_USE_EMULATORS=false
(cd web && npm run build) || stop "The build failed, so nothing was put online."

# This fails when nobody is signed in, the sign-in has expired, or it's the wrong Google account.
if ! npx firebase hosting:sites:list --project budget-connected >/dev/null 2>&1; then
  echo; echo "Sign in to Google in the browser window that opens. Use the account that owns the Firebase project."
  npx firebase login --reauth || stop "You weren't signed in, so nothing was put online."
fi

mkdir -p exports
npx firebase deploy --only firestore:rules --project budget-connected 2>&1 | tee exports/deploy.log
(( pipestatus[1] == 0 )) || stop "The security rules weren't updated, so the website wasn't changed. Copy the error above."
npx firebase deploy --only hosting --project budget-connected 2>&1 | tee -a exports/deploy.log
(( pipestatus[1] == 0 )) || stop "The rules are updated, but the website didn't go online. Copy the error above."
stop "BUDget is online at https://budget-connected.web.app"
