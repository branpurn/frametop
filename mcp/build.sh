#!/usr/bin/env bash
# Build the floating AI cursor (mcp/README.md) in the dev container on the Frame:
#   mcp/build/ft-aicursor   SteamVR overlays for each connected MCP client
# --probe (always linked) draws nothing, so the protocol can be tested with no headset.
set -euo pipefail
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
"$root/scripts/sync.sh" >/dev/null
exec "$root/scripts/frame.sh" -C mcp '; set -e; mkdir -p build
. ../scripts/openvr.sh
flags="-std=c++17 -O2 -Wall -Wextra -Wno-missing-field-initializers"
g++ $flags -DFT_PROBE_ONLY -o build/ft-aicursor-probe aicursor/ft-aicursor.cpp
gpu="gbm libdrm"
g++ $flags $OPENVR_CFLAGS $(pkg-config --cflags $gpu) -I../screens -o build/ft-aicursor \
  aicursor/ft-aicursor.cpp ../screens/overlaytex.cpp ../screens/rendernode.cpp \
  $OPENVR_LIBS $(pkg-config --libs $gpu)
strip --strip-unneeded build/ft-aicursor build/ft-aicursor-probe
echo "built build/ft-aicursor build/ft-aicursor-probe"'
