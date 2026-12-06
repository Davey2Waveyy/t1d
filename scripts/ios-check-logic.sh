#!/bin/sh
# Compiles the widget's pure glucose logic with a tiny assert runner and runs it (macOS swiftc).
set -e
cd "$(dirname "$0")/.."
out="${TMPDIR:-/tmp}/betatrace-logic-check"
swiftc -o "$out" ios/App/Shared/GlucoseLogic.swift ios/LogicCheck/main.swift
"$out"
