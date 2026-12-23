# RFC: Frametop MCP 1.0 (floating AI cursor)

Opt-in MCP so an AI client can inspect the Frametop desktop and, with permission, move windows and a **visible** cursor. This is a user-facing co-pilot, not the testbench (which fakes a wearer for development). Nothing here starts with the desktop. A later PR can put it in the image; v1.0 is this tree plus `mcp/install.sh`.

## Why

A model that can list panels and float a window still leaves the wearer guessing what it is touching. A small diamond, not a Together disc, that glides to the panel is the whole point of v1.0. Input that types or clicks is a separate, off-by-default tier.

## Non-goals (v1.0)

- No change to `ft-screens`, the pointer helper's laser, or the input seat.
- No Together room presence, no full-body avatar, no sharing the AI cursor with a room. (Future: a Together peer that *is* the connected client, same accent colour.)
- No `testbench/` changes. The testbench MCP drives fake hardware; this MCP talks to live Frametop sockets.
- No bind on a public address unless `--host` is passed. No token on stdout.

## Pieces

| Program | Role |
| --- | --- |
| `ft-aicursor` | `VRApplication_Background`. Overlays `frametop.aicursor.<id>` and `.label`, sort order **31**. Socket `@ft_aicursor`. |
| `ft-mcp` | FastMCP 1.30, stdio or Streamable HTTP. Python deps in `mcp/.venv` via `mcp/requirements-mcp.txt` (out of `uv.lock`, same pin style as the testbench). |
| `ft-mcp-ctl` | Revoke / allow. |

Socket name is in `conf/ftsock.h` as `FT_SOCK_AICURSOR`. Geometry for a point on a panel reuses `together/points/surface.h` (flat, curved, then composed with a head-pinned overlay's device-relative transform). Pictures go through `screens/overlaytex.h`.

## Protocol (`@ft_aicursor`)

One UTF-8 datagram, a line of words or a JSON object. Replies `ok`, `ok {json}`, or `error REASON`.

```
show ID [LABEL]
hide ID
move ID panel KEY X Y [ms N]
move ID room X Y Z [ms N]
state ID idle|moving|pointing|acting|thinking|waiting
label ID TEXT
color ID R G B
kill
unkill
status
quit
```

`--probe` joins no SteamVR; `status` is what would be drawn. Offline tests cover parse, glide, idle fade, kill, and `--probe`.

## Tools and tiers

Default enabled: `observe`, `present`, `layout`. Opt-in: `clipboard`, `input`.

Observe reads `@ft_screens` (`screens`, `get N`), `@frametop_float` (`spotlist`), `@ft_pointer_helper` (`head`). Capture uses grim/spectacle when present, never a `vrserver` preload.

Layout talks to `@ft_screens` and `@frametop_float` (`place`, `pin`, `spin to`, `float`, `dock`, `launch`). `url_open` is `http`/`https` only; `app_launch` is a desktop-file name.

Clipboard is `ft-clip`, including KeePassXC's password hint (no share). Input types through `@frametop_relay` (`type`, `kbkey`). Clicks in v1.0 place the AI cursor and `front N`; they do not aim the 3D mouse.

## Security

- HTTP: loopback, bearer token, constant-time compare, `/healthz` only without auth.
- Kill switch hides overlays immediately and rejects mutating tools.
- Audit JSONL: metadata only.

## Future work

- Together: the AI cursor as a room peer (or a distinct mark on `ft-roompoints`' sort order), not a second body until someone asks for it.
- A click injector that does not steal `@ft_pointer_helper`.
- Image build (`pack/Containerfile`) and a Frametop Settings toggle, still off by default.
