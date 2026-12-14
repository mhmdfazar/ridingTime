#!/usr/bin/env bash
set -euo pipefail

if [ ! -d "flutter_sdk" ]; then
  git clone --depth 1 -b stable https://github.com/flutter/flutter.git flutter_sdk
fi

export PATH="$PWD/flutter_sdk/bin:$PATH"
flutter config --enable-web --no-analytics
flutter pub get
flutter build web --release --base-href="/"
