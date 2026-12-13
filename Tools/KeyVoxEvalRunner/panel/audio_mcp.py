"""Serve only the current listening batch to an isolated Codex process."""
import base64
import json
from pathlib import Path
import sys

clips = {Path(p).stem: Path(p) for p in sys.argv[1:]}


def response(message):
    method = message["method"]
    if method == "initialize":
        return {"protocolVersion": message["params"]["protocolVersion"],
                "capabilities": {"tools": {}},
                "serverInfo": {"name": "listening", "version": "1"}}
    if method == "tools/list":
        return {"tools": [{"name": "get_clip", "description": "Listen to the entire original passage by ID.",
                           "inputSchema": {"type": "object", "required": ["id"], "properties": {
                               "id": {"type": "string", "enum": list(clips)}}}}]}
    if method == "tools/call":
        clip = clips[message["params"]["arguments"]["id"]]
        data = base64.b64encode(clip.read_bytes()).decode("ascii")
        return {"content": [{"type": "audio", "data": data, "mimeType": "audio/wav"}]}
    return {}


if __name__ == "__main__":
    for line in sys.stdin:
        request = json.loads(line)
        if "id" in request:
            print(json.dumps({"jsonrpc": "2.0", "id": request["id"], "result": response(request)}), flush=True)
