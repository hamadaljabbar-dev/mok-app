#!/usr/bin/env bash
set -e
cd "$(dirname "$0")/.."
node --experimental-strip-types --no-warnings --test tests/*.test.mjs
