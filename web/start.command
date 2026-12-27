#!/bin/zsh -l
# Double-click to run the BUDget web app. Keep the window open while you use it.
cd "$(dirname "$0")" || exit 1

stop() { echo; echo "$1"; read -k 1 "?Press any key to close."; exit 1; }

command -v npm >/dev/null || stop "Node.js isn't installed. Get version 22 or later from https://nodejs.org"
major=$(node -p 'process.versions.node.split(".")[0]')
(( major >= 22 )) || stop "This needs Node.js 22 or later. You have $(node -v). Update it at https://nodejs.org"

if [[ ! -d node_modules || package-lock.json -nt node_modules ]]; then
  echo "Installing. This can take a minute the first time."
  npm ci || stop "The install failed. Copy the error above."
  touch node_modules
fi

echo "Starting BUDget. Press Control+C to stop it."
npm run dev -- --open || stop "BUDget stopped. If that was unexpected, copy the error above."
