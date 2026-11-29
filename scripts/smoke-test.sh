#!/usr/bin/env bash
# Usage: scripts/smoke-test.sh <base-url>     for example https://app.example.com
# Retries for about two minutes, because a new deployment needs a moment.
set -euo pipefail

BASE="${1:?usage: smoke-test.sh <base-url>}"
BASE="${BASE%/}"

check() {
  local path="$1" attempts=20 code i
  for i in $(seq 1 "$attempts"); do
    code="$(curl -s -o /dev/null -w '%{http_code}' --max-time 10 "${BASE}${path}" || true)"
    if [[ "$code" == "200" ]]; then
      echo "OK   ${path}"
      return 0
    fi
    echo "wait ${path} (HTTP ${code}), attempt ${i}/${attempts}"
    sleep 6
  done
  echo "FAIL ${path}" >&2
  return 1
}

check /orders
check /notify/health
