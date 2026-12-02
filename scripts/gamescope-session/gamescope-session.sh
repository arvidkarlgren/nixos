#!/usr/bin/env bash
set -euo pipefail

export STEAM_GAMESCOPE_VRR_SUPPORTED=1
export STEAM_MULTIPLE_XWAYLANDS=1
gamescope -e -O HDMI-A-1 --xwayland-count 2 -- gamescope-session-steam
