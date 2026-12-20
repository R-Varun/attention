"""Exercise the signed app, its real stdio adapter and a temporary in-memory book."""
import json
from pathlib import Path
import select
import subprocess
import time
import uuid

BIN = Path(__file__).resolve().parents[1] / "dist/Attention.app/Contents/MacOS"
TOKEN = str(uuid.uuid4())
PORT = ["--sample-port", TOKEN]


def send(message):
    server.stdin.write(json.dumps(message) + "\n")
    server.stdin.flush()


def rpc(method, **params):
    identifier = str(uuid.uuid4())
    send({"jsonrpc": "2.0", "method": method, "id": identifier, "params": params})
    assert select.select([server.stdout], [], [], 7)[0], "MCP timeout"
    result = json.loads(server.stdout.readline())
    assert result["id"] == identifier, result
    return result["result"]


def call(name, error=False, **args):
    result = rpc("tools/call", name="attention_" + name, arguments=args)
    assert result["isError"] == error, result
    text = result["content"][0]["text"]
    return text if error else json.loads(text)


def start(*extra):
    global server
    server = subprocess.Popen([BIN / "attention-mcp", "serve", *PORT, *extra],
                              stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True)
    assert rpc("initialize", protocolVersion="2025-11-25", capabilities={},
               clientInfo={"name": "sample", "version": "1"})["protocolVersion"] == "2025-11-25"
    send({"jsonrpc": "2.0", "method": "notifications/initialized"})
    assert rpc("ping") == {}
    return {x["name"] for x in rpc("tools/list")["tools"]}


def stop():
    server.stdin.close()
    assert server.wait(3) == 0


def exercise_personal():
    start()
    initial = call("list", includeDone=True)
    assert len(initial["cards"]) == 4
    assert initial["current"] == ""
    card, = call("list", query="checkout")["cards"]
    assert card["id"].startswith("personal/")
    assert call("focus", id=card["id"], previous="", revision=card["revision"])["current"] == card["id"]
    done = call("resolve", id=card["id"], revision=card["revision"])
    assert done["current"] == "" and done["cards"][0]["state"] == "done"
    assert not call("list", query="checkout")["cards"]
    assert len(call("list", includeDone=True)["cards"]) == 4
    stop()


def exercise():
    assert start("--workspace", str(BIN.parents[3])) == {
        "attention_" + x for x in ["list", "find", "update", "focus", "wait", "resume", "resolve"]}
    assert call("find", query="unknown-id")["matches"] == []
    assert call("list", includeDone=True)["cards"] == []  # All built-in examples remain private.
    key = "personal/launch"
    call("update", id="other/launch", revision="new", title="Other", error=True)
    call("update", id=key, revision="new", title="Stay here", owner="other", error=True)
    call("update", id=key, revision="new", kind="fixed", error=True)
    response = call("update", id=key, revision="new", title="Is Friday too soon?")
    first = response["cards"][0]
    assert response["current"] == "" and first["steps"] == []
    assert call("list", currentOnly=True)["cards"] == []
    call("update", id=key, revision="new", title="Duplicate", error=True)
    call("focus", id=key, revision=first["revision"], previous="other", error=True)
    assert call("focus", id=key, revision=first["revision"], previous="")["current"] == key
    changed = call("update", id=key, revision=first["revision"],
                   steps=["Compare dates", "Ask support"])["cards"][0]
    call("update", id=key, revision=first["revision"], title="Old", error=True)
    call("update", id=key, revision=changed["revision"], check=[str(uuid.uuid4())], error=True)
    checked = call("update", id=key, revision=changed["revision"],
                   check=[changed["steps"][0]["id"]])["cards"][0]
    assert checked["steps"][0]["checked"] and not checked["steps"][1]["checked"]
    assert checked["title"] == first["title"] and call("list", query="friday")["cards"] == [checked]
    now = subprocess.check_output([BIN / "attention-mcp", "now", *PORT, "--read-only"])
    assert json.loads(now)["cards"] == [checked]
    call("wait", id=key, revision=checked["revision"], minutes=True, reason="Weekend", error=True)
    waiting = call("wait", id=key, revision=checked["revision"], minutes=30, reason="Weekend")
    assert waiting["current"] == "" and waiting["cards"][0]["state"] == "waiting"
    back = call("resume", id=key, revision=waiting["cards"][0]["revision"])["cards"][0]
    assert back["steps"] == checked["steps"]
    call("resolve", id=key, revision=back["revision"], outcome="Tuesday")
    assert call("list")["cards"] == []
    assert call("list", id=key)["cards"][0]["outcome"] == "Tuesday"
    stop()
    assert start("--read-only") == {"attention_list"}
    call("update", id="personal/no", revision="new", title="No", error=True)
    assert len(call("list", includeDone=True)["cards"]) == 1


def run_sample(test, *options):
    app = subprocess.Popen([BIN / "Attention", "--sample", "--preview", *PORT, *options])
    try:
        for _ in range(40):
            probe = subprocess.run([BIN / "attention-mcp", "now", *PORT], capture_output=True, timeout=6)
            if probe.returncode == 0:
                break
            time.sleep(0.1)
        assert probe.returncode == 0, probe.stderr
        test()
    finally:
        app.terminate()
        app.wait(5)
        if server and server.poll() is None:
            stop()
    assert start("--read-only") == {"attention_list"}
    assert "Open Attention" in call("list", error=True)
    stop()


if __name__ == "__main__":
    server = None
    run_sample(exercise)
    run_sample(exercise_personal, "--all-personal")
    print("MCP passed for selected notes, all personal notes, conflicts, scope, focus, history, read-only and quit.")
