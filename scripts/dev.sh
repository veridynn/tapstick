#!/bin/bash
# Builds and starts the development version in place of the running Tapstick.
# Arguments go to the app, e.g. `scripts/dev.sh --demo`.
set -euo pipefail
cd "$(dirname "$0")/.."
./scripts/build.sh
pkill -x Tapstick || true
open build/Tapstick.app --args "$@"
