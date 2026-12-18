#!/bin/sh
# Compiles the Foundation-only app logic (ios/LogicCheck/sources.txt) with the assert runners in ios/LogicCheck and runs them on macOS.
set -e
cd "$(dirname "$0")/.."
out="${TMPDIR:-/tmp}/betatrace-logic-check"
srcs=$(grep -v -e '^#' -e '^$' ios/LogicCheck/sources.txt | sed 's#^#ios/App/#')
xcrun swiftc -O -target arm64-apple-macos26.0 -o "$out" $srcs ios/LogicCheck/*.swift
"$out" ios/App/BetaTrace/Nutrition/foods.json
python3 scripts/check-foods.py ios/App/BetaTrace/Nutrition/foods.json
