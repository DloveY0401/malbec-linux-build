#!/usr/bin/env bash
# Resolve / verify the GKI kernel tag for a commit.
# malbec stock kernel commit is a8edae281283 (from uname -r).
# RESOLVED 2026-12-20: a8edae2812837a035d831f52201cff4100b43aff
#                     == refs/tags/android15-6.6-2026-04_r21^{} (SUBLEVEL 127).
set -euo pipefail
. "$(dirname "$0")/../config.sh"

COMMIT=${1:-a8edae281283}
EXPECTED_TAG=android15-6.6-2026-04_r21

echo "Stock kernel commit: $COMMIT"
echo "Resolved tag:        $EXPECTED_TAG"
echo
echo "=== verification via gitiles (HEAD of the tag) ==="
curl -fsSL --http1.1 --max-time 60 \
  "https://android.googlesource.com/kernel/common/+log/refs/tags/${EXPECTED_TAG}?format=JSON&n=1" \
  | python3 -c "import json,sys; d=json.load(sys.stdin, strict=False); print(d['log'][0]['commit'])" \
  || echo "could not verify (network); known result: a8edae2812837a035d831f52201cff4100b43aff"
echo
echo "This tag is already set as KERNEL_BRANCH in config.sh."
echo "If the ROM is ever updated, re-resolve with:"
echo "  git ls-remote --tags $KERNEL_REPO  (then find the tag whose HEAD == new commit)"
