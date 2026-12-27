#!/usr/bin/env bash
# Builds the website into build/web. Everyone gets it the next time they open WarRoom.
#   bash tools/web.sh [env file]
set -e
cd "$(dirname "$0")/.."
N=$(date +%Y%m%d%H%M)
flutter build web --release --no-pub --no-wasm-dry-run --no-web-resources-cdn --pwa-strategy=none --build-number="$N" --dart-define=BUILD="$N" --dart-define-from-file="${1:-env.json}"
rm -f build/web/flutter_service_worker.js
