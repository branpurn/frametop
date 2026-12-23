#!/usr/bin/env bash
# Install, turn on or off, or inspect Frametop MCP 1.1 on the Frame: ft-aicursor (the floating
# cursor), optional ft-space3d (FrameSpace 3D bridge), and, optionally, ft-mcp as a loopback
# Streamable HTTP service (mcp/README.md). Opt-in: nothing in the desktop session starts these.
# Usage: mcp/install.sh install|uninstall    # install leaves HTTP off; space3d unit installed, not enabled
#        mcp/install.sh on|off               # HTTP on loopback, and the cursor with it
#        mcp/install.sh restart|status|log [lines]
set -euo pipefail
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
. "$root/scripts/_env.sh"
. "$root/scripts/install-lib.sh"
frame="$root/scripts/frame.sh"
cursor=frametop-aicursor.service
space3d=frametop-space3d.service
mcp=frametop-mcp.service
units="$cursor $space3d $mcp"

states="for u in $units; do echo \"\$u: \$(systemctl --user is-active \$u)\"; done"

case ${1:-status} in
  install)
    [ "$FRAME_RELEASE" = 1 ] || "$root/mcp/build.sh"
    # FastMCP is pinned in requirements-mcp.txt, kept out of uv.lock (same as the testbench).
    "$frame" -C mcp 'set -e
python3 -m venv .venv
.venv/bin/python -m pip install -q --disable-pip-version-check --no-deps --only-binary=:all: --require-hashes -r requirements-mcp.txt'
    install_unit "$root/mcp/systemd/ft-aicursor.service" "$cursor"
    install_unit "$root/mcp/systemd/ft-space3d.service" "$space3d"
    install_unit "$root/mcp/systemd/ft-mcp.service" "$mcp"
    "$frame" --host "systemctl --user daemon-reload; systemctl --user try-restart $cursor
echo \"Frametop MCP 1.1: installed, \$(systemctl --user is-enabled --quiet $mcp 2>/dev/null && echo on || echo 'off (mcp/install.sh on)'); space3d \$(systemctl --user is-enabled --quiet $space3d 2>/dev/null && echo on || echo off)\"" ;;
  uninstall)
    "$frame" --host "systemctl --user disable --now $mcp 2>/dev/null; systemctl --user stop $cursor 2>/dev/null
systemctl --user disable --now $space3d 2>/dev/null || true
for u in $units; do rm -f ~/.config/systemd/user/\$u; done; systemctl --user daemon-reload
pkill -x ft-aicursor 2>/dev/null || true
pkill -x ft-space3d 2>/dev/null || true
pkill -f '[m]cp/ft-mcp' 2>/dev/null || true
echo removed" ;;
  on) "$frame" --host "systemctl --user enable --now $mcp; $states" ;;
  off) "$frame" --host "systemctl --user disable --now $mcp; systemctl --user stop $cursor 2>/dev/null; $states" ;;
  restart) "$frame" --host "systemctl --user restart $mcp; $states" ;;
  status) "$frame" --host "$states; journalctl --user -u $mcp --no-pager -o cat -n 4" || true ;;
  log) "$frame" --host "journalctl --user $(printf -- '-u %s ' $units)--no-pager -o short -n ${2:-30}" ;;
  *) echo "usage: $0 install|uninstall|on|off|restart|status|log [lines]" >&2; exit 2 ;;
esac
