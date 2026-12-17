#!/bin/bash
# Optional integration test. Rust builds a small, local, test-only MSI.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
export STEPUP_TEST_MSI="$PWD/.build/StepUp Test.msi"
export STEPUP_LIVE_TEST=1
cargo run --quiet --locked --manifest-path Scripts/MSIFixture/Cargo.toml \
    --target-dir .build/msi-fixture -- "$STEPUP_TEST_MSI"
swift test
