# Frametop MCP 1.0

An **opt-in** MCP server so an AI client can see and, with permission, arrange the Frametop desktop, with a floating cursor the wearer can see. It does not start with the desktop. It never starts SteamVR, never owns the 3D mouse, and never runs a shell command the client invented.

The design is in [docs/rfc.md](docs/rfc.md). Together / full-body avatars are future work.

## What it is

- **`ft-aicursor`** — a background OpenVR overlay process (like `ft-roompoints`). One diamond reticle and a label pill per connected client, sort order 31 (above Together's 30, below the hands). Listens on `@ft_aicursor`.
- **`ft-mcp`** — a Python MCP server (stdio by default, or Streamable HTTP on loopback). Talks to `@ft_screens`, `@frametop_float`, `@ft_pointer_helper`, `@ft_aicursor`, and `ft-clip`.
- **`ft-mcp-ctl`** — `revoke` / `allow` / `status`. Revoke hides every AI cursor at once and blocks mutating tools.

## One-command deploy on a Steam Frame

From this checkout, on the Frame or over SSH:

```
mcp/install.sh install   # build ft-aicursor, install the units, leave HTTP off
mcp/install.sh on        # loopback Streamable HTTP + the cursor (opt-in)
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

`GET /healthz` is unauthenticated and returns `{"ok": true, "version": "1.0.0"}`. Everything else, including `/mcp`, needs `Authorization: Bearer <token>`.

## Permission tiers

Default: `observe,present,layout`. `clipboard` and `input` stay off until you pass `--tiers` or set them in `~/.config/frametop/mcp.json`.

| Tier | Tools |
| --- | --- |
| observe | `status`, `panels`, `windows`, `head_pose`, `capture` |
| present | `cursor_*`, `notice` |
| layout | `window_*`, `panel_place`, `panel_pin`, `spin_to`, `app_launch`, `url_open` |
| clipboard | `clipboard_get`, `clipboard_set` |
| input | `panel_click`, `panel_scroll`, `type_text`, `keys` |

`url_open` accepts `http://` and `https://` only. `app_launch` takes a desktop-file name, not a shell line. Mutating a panel glides the AI cursor there in the `acting` state. `panel_click` / `panel_scroll` do **not** steal the 3D mouse: they place the AI cursor and give that panel focus.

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
mcp/build.sh                          # ft-aicursor (container)
python3 -m venv mcp/.venv && mcp/.venv/bin/python -m pip install --require-hashes -r mcp/requirements-mcp.txt
g++ -std=c++17 -O2 -Wall -Wextra -o /tmp/aicursor-test mcp/tests/aicursor-test.cpp && /tmp/aicursor-test
python3 mcp/tests/aicursor_probe.py mcp/build/ft-aicursor-probe
python3 mcp/tests/test_protocol.py    # and the other mcp/tests/test_*.py; just test runs them
ruff check mcp/frametop_mcp mcp/ft-mcp mcp/ft-mcp-ctl mcp/tests
```

`just test` runs the C++ unit test and the Python files under `mcp/tests/test_*.py`. The live overlay is not started.

## Layout

```
mcp/aicursor/          ft-aicursor (protocol.h, world.h, image.h, draw.h)
mcp/frametop_mcp/      the MCP server
mcp/ft-mcp             stdio / HTTP launcher
mcp/ft-mcp-ctl         kill switch
mcp/docs/rfc.md        upstream RFC
mcp/systemd/           user units
```
