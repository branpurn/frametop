# Frametop MCP 1.1

An **opt-in** MCP server so an AI client can see and, with permission, arrange the Frametop desktop, with a floating cursor the wearer can see. It does not start with the desktop. It never starts SteamVR, never owns the 3D mouse, and never runs a shell command the client invented.

The design is in [docs/rfc.md](docs/rfc.md). Together / full-body avatars are future work.

## What it is

- **`ft-aicursor`** — a background OpenVR overlay process (like `ft-roompoints`). One diamond reticle and a label pill per connected client, sort order 31 (above Together's 30, below the hands). Listens on `@ft_aicursor`. Idle fade is 30 s by default (`--idle-timeout` / `FT_AICURSOR_IDLE_S`; `0` disables it).
- **`ft-space3d`** — optional FrameSpace bridge. Listens on `@ft_space3d`. Connects to `@framespace_app` when FrameSpace is installed; otherwise it stays up and answers `available: false`. Program name is 10 characters (`pgrep -x`).
- **`ft-mcp`** — a Python MCP server (stdio by default, or Streamable HTTP on loopback). Talks to `@ft_screens`, `@frametop_float`, `@ft_pointer_helper`, `@ft_aicursor`, `@ft_space3d`, and `ft-clip`.
- **`ft-mcp-ctl`** — `revoke` / `allow` / `status`. Revoke hides every AI cursor at once and blocks mutating tools.

## One-command deploy on a Steam Frame

From this checkout, on the Frame or over SSH:

```
mcp/install.sh install   # build ft-aicursor and ft-space3d, install the units, leave HTTP off
mcp/install.sh on        # loopback Streamable HTTP + the cursor (opt-in)
```

`install` copies `frametop-space3d.service` but leaves it off. Start it when FrameSpace is installed:

```
systemctl --user start frametop-space3d
```

Stdio (no listening port) for a local client, with the cursor already installed:

```
mcp/install.sh install
systemctl --user start frametop-aicursor
mcp/.venv/bin/python mcp/ft-mcp
```

Turn it off: `mcp/install.sh off`. Take the units out: `mcp/install.sh uninstall`.

## Transports

**stdio** (default): the MCP client spawns `mcp/ft-mcp`. No socket is bound.

**Streamable HTTP** (opt-in):

```
mcp/.venv/bin/python mcp/ft-mcp --http 127.0.0.1:8765/mcp --init-token
```

`--init-token` writes `~/.config/frametop/mcp-token` (mode 0600) if it is missing. The token is never printed. HTTP refuses to start without a token. Bind host is loopback unless `--host` is passed.

`GET /healthz` is unauthenticated and returns `{"ok": true, "version": "1.1.0"}`. Everything else, including `/mcp`, needs `Authorization: Bearer <token>`.

## Permission tiers

Default: `observe,present,space3d,layout`. `clipboard` and `input` stay off until you pass `--tiers` or set them in `~/.config/frametop/mcp.json`. Space3d tools report `available: false` when FrameSpace is not running; they do not fail the server.

| Tier | Tools |
| --- | --- |
| observe | `status`, `panels`, `windows`, `head_pose`, `capture`, `play_space` |
| present | `cursor_*`, `notice` |
| space3d | `space3d_cursor_move`, `space3d_spawn`, `space3d_update`, `space3d_remove`, `space3d_list` |
| layout | `window_*`, `panel_place`, `panel_pin`, `spin_to`, `app_launch`, `url_open` |
| clipboard | `clipboard_get`, `clipboard_set` |
| input | `panel_click`, `panel_scroll`, `type_text`, `keys` |

`url_open` accepts `http://` and `https://` only. `app_launch` takes a desktop-file name, not a shell line. Mutating a panel glides the AI cursor there in the `acting` state. `panel_click` / `panel_scroll` do **not** steal the 3D mouse: they place the AI cursor and give that panel focus.

### `play_space` (observe)

Standing-universe floor (`y = 0`), Chaperone play-area rectangle (`size_x`, `size_z`, four corners), collision-bound polygon from `~/.config/openvr/config/chaperone_info.vrchap` (or `$FT_CHAPERONE_PATH`), current head pose/facing, and active panel 3D poses from `@ft_screens`. An optional live play-area from `ft-space3d` (`chaperone`) is merged when that helper answers; otherwise the file is enough.

### Space3d spawn (cursor-first)

`space3d_spawn` always glides the 3D cursor to the target first, waits `duration_ms`, then creates the primitive (or a local usd/gltf path when FrameSpace asset support is present). If `xyz` is omitted, placement is inferred: ~0.85 m along level facing, slightly below eye height, `y >= 0.25`, inside the Chaperone polygon with a margin, and clear of active panel boxes. Without FrameSpace, the glide uses `ft-aicursor` `room` and the spawn reports `available: false`.

Kill switch: `ft-mcp-ctl revoke`, `SIGUSR1`, or the flag file `~/.cache/frametop/mcp-kill`. Audit log: `~/.cache/frametop/mcp-audit.jsonl` (tool name and result, never typed text or clipboard contents).

## Client config (stdio)

Whatever the client, the command is this repo's venv Python running `mcp/ft-mcp` with no extra flags. Example:

```json
{
  "mcpServers": {
    "frametop": {
      "command": "/path/to/frametop/mcp/.venv/bin/python",
      "args": ["/path/to/frametop/mcp/ft-mcp"]
    }
  }
}
```

Streamable HTTP: URL `http://127.0.0.1:8765/mcp` and the bearer token from `~/.config/frametop/mcp-token` (read the file; do not paste it into a ticket).

## Build and tests

```
mcp/build.sh                          # ft-aicursor and ft-space3d (container)
python3 -m venv mcp/.venv && mcp/.venv/bin/python -m pip install --require-hashes -r mcp/requirements-mcp.txt
g++ -std=c++17 -O2 -Wall -Wextra -o /tmp/aicursor-test mcp/tests/aicursor-test.cpp && /tmp/aicursor-test
g++ -std=c++17 -O2 -Wall -Wextra -Werror -pthread -o /tmp/space3d-test mcp/tests/space3d-test.cpp && /tmp/space3d-test
python3 mcp/tests/aicursor_probe.py mcp/build/ft-aicursor-probe
python3 mcp/tests/space3d_probe.py mcp/build/ft-space3d-probe
python3 mcp/tests/test_protocol.py    # and the other mcp/tests/test_*.py; just test runs them
ruff check mcp/frametop_mcp mcp/ft-mcp mcp/ft-mcp-ctl mcp/tests
```

`just test` runs the C++ unit tests and the Python files under `mcp/tests/test_*.py`. The live overlay is not started. FrameSpace is not required: `space3d-test.cpp` and `test_space3d.py` run a local `SOCK_SEQPACKET` mock.

## Layout

```
mcp/aicursor/          ft-aicursor (protocol.h, world.h, image.h, draw.h)
mcp/space3d/           optional FrameSpace bridge (proto.h, client, primitives, world)
mcp/frametop_mcp/      the MCP server (chaperone.py, staging.py, playspace.py, space3d.py)
mcp/ft-mcp             stdio / HTTP launcher
mcp/ft-mcp-ctl         kill switch
mcp/docs/rfc.md        upstream RFC
mcp/systemd/           user units
```
