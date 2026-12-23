"""stdio MCP list_tools / call_tool against RecordingBackend."""
import asyncio
import json
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
sys.path.insert(0, str(Path(__file__).resolve().parents[2]))

try:
    import mcp  # noqa: F401
    import jsonschema  # noqa: F401
    from frametop_mcp.backend import RecordingBackend
    from frametop_mcp.permissions import KillSwitch
    from frametop_mcp.server import create_server
except ImportError:
    mcp = None
    RecordingBackend = KillSwitch = create_server = None


def _text(result) -> str:
    content = getattr(result, "content", None)
    if content is None and isinstance(result, (list, tuple)):
        content = result[0] if result and not isinstance(result[0], str) else result
    if content is None:
        return str(result)
    parts = []
    for item in content:
        if getattr(item, "type", None) == "text":
            parts.append(item.text)
        elif isinstance(item, dict) and item.get("type") == "text":
            parts.append(item.get("text", ""))
    return "".join(parts)


def _is_error(result) -> bool:
    if getattr(result, "isError", None) is True:
        return True
    if isinstance(result, tuple) and len(result) > 1 and isinstance(result[1], dict):
        return bool(result[1].get("isError"))
    return False


class McpE2e(unittest.TestCase):
    def test_list_and_status_and_revoke(self):
        if create_server is None:
            self.skipTest("mcp/jsonschema not installed")
        backend = RecordingBackend({
            "pointer_ask": "ok 0 1.6 -1 0 0",
            "screens_ask": "ok always 1",
            "aicursor_ask": 'ok {"killed":false,"worn":true,"clients":[]}',
        })
        with tempfile.TemporaryDirectory() as tmp:
            kill = KillSwitch(Path(tmp) / "mcp-kill")
            server = create_server(backend, tiers=("observe", "present", "layout"), kill=kill)

            async def run():
                tools = {t.name: t for t in await server.list_tools()}
                self.assertIn("status", tools)
                self.assertIn("cursor_move", tools)
                self.assertNotIn("clipboard_get", tools)
                self.assertIs(tools["status"].inputSchema.get("additionalProperties"), False)

                status = await server.call_tool("status", {})
                self.assertFalse(_is_error(status))
                data = json.loads(_text(status))
                self.assertIs(data["ok"], True)
                self.assertIs(data["revoked"], False)

                kill.revoke()
                blocked = await server.call_tool("cursor_show", {"client_id": "c1"})
                self.assertTrue(_is_error(blocked))
                self.assertIn("revoked", _text(blocked))

                still = await server.call_tool("status", {})
                self.assertFalse(_is_error(still))

            asyncio.run(run())

    def test_url_open_rejects_javascript(self):
        if create_server is None:
            self.skipTest("mcp/jsonschema not installed")
        backend = RecordingBackend()
        with tempfile.TemporaryDirectory() as tmp:
            server = create_server(backend, tiers=("observe", "present", "layout"),
                                   kill=KillSwitch(Path(tmp) / "k"))

            async def run():
                result = await server.call_tool("url_open", {"url": "javascript:alert(1)"})
                self.assertTrue(_is_error(result))
                self.assertTrue(all(c[0] != "open_url" for c in backend.calls))

            asyncio.run(run())


if __name__ == "__main__":
    unittest.main()
