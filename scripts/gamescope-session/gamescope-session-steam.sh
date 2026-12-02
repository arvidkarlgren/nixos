#!/usr/bin/env bash
set -euo pipefail

if ! gamescopectl adaptive_sync_ignore_overlay 1; then
  echo "Failed to configure Gamescope adaptive sync" >&2
fi

exec steam -steamdeck -steamos3
