#!/usr/bin/env python3
"""Runs boringNotch/agent-hook against a throwaway socket. Never touches the real one."""
import json, os, pathlib, socket, subprocess, sys, tempfile, threading, time

HOOK = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else pathlib.Path(__file__).parent.parent / "boringNotch/agent-hook")
failures = []


class App:
    """Reads like AgentListener: one line for each connection, and it gives up after 250 ms of silence."""
    def __init__(self, path):
        self.lines = []
        self.server = socket.socket(socket.AF_UNIX)
        self.server.bind(path)
        self.server.listen(64)
        threading.Thread(target=self.serve, daemon=True).start()

    def serve(self):
        while True:
            try: client, _ = self.server.accept()
            except OSError: return
            client.settimeout(0.25)
            data = b""
            try:
                while b"\n" not in data and (part := client.recv(1024)): data += part
            except OSError: pass
            client.close()
            if data: self.lines.append(json.loads(data))


def run(path, agent="claude", chunks=(), pause=0.0, **extra):
    env = {"HOME": "/nonexistent", "PATH": "/usr/bin:/bin", "NOTCH_APPLE_SOCKET": path, "CLAUDE_PID": "4242", **extra}
    started = time.time()
    hook = subprocess.Popen([str(HOOK), agent], stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE, env=env)
    try:
        for chunk in chunks:
            time.sleep(pause)
            hook.stdin.write(chunk)
            hook.stdin.flush()
        hook.stdin.close()
    except BrokenPipeError: pass
    hook.stdin = None
    out, err = hook.communicate(timeout=20)
    return hook.returncode, out + err, time.time() - started


def check(name, passed, detail=""):
    print(("ok    " if passed else "FAIL  ") + name, "" if passed else detail)
    if not passed: failures.append(name)


def event(name="PreToolUse", **fields):
    return json.dumps({"session_id": "s-1", "hook_event_name": name, "cwd": "/tmp/demo", **fields}).encode()


with tempfile.TemporaryDirectory(dir="/tmp") as folder:
    path = folder + "/a.sock"
    app = App(path)

    def sends(name, chunks, expected, **options):
        before = len(app.lines)
        code, output, seconds = run(path, chunks=chunks, **options)
        time.sleep(0.1)
        got = app.lines[before:]
        kept = [{key: line.get(key) for key in expected} for line in got] if expected else got
        check(name, code == 0 and not output and kept == ([expected] if expected else []), (code, output, got, round(seconds, 2)))
        return seconds

    sends("running", [event()], {"agent": "claude", "session": "s-1", "kind": "running", "project": "demo", "pid": 4242})
    sends("waiting", [event("PermissionRequest")], {"kind": "waiting"})
    sends("a question waits", [event(tool_name="AskUserQuestion")], {"kind": "waiting"})
    sends("finished", [event("Stop")], {"kind": "finished"})
    sends("a reminder does not say who waits", [event("Notification", notification_type="permission_prompt")], {"kind": "reminder"})
    sends("other notifications are left out", [event("Notification", notification_type="idle_prompt")], None)
    sends("a subagent is named", [event(agent_id="sub-7")], {"kind": "running", "subagent": "sub-7"})
    sends("unknown events are left out", [event("Setup")], None)
    sends("nonsense is left out", [b"not json"], None)
    sends("input that arrives late", [event("Stop")], {"kind": "finished"}, pause=0.5)
    sends("2 MB of input", [event("PostToolUse", tool_response="x" * 2_000_000)], {"kind": "running"})
    sends("a null character", [event("PostToolUse", tool_response="a\0b")], {"kind": "running"})
    sends("half an emoji", [event("PostToolUse", tool_response="a\ud83d")], {"kind": "running"})
    sends("a backslash before u0000", [event("PostToolUse", tool_response="\\u0000 \0")], {"kind": "running"})
    sends("no prompt text is sent", [event("UserPromptSubmit", prompt="SECRET")], {"kind": "running"})
    check("no prompt text in any line", "SECRET" not in json.dumps(app.lines))

    started = time.time()
    slow = subprocess.Popen([str(HOOK), "claude"], stdin=subprocess.PIPE, env={"HOME": "/nonexistent", "NOTCH_APPLE_SOCKET": path})
    while slow.poll() is None and time.time() - started < 8:
        try: slow.stdin.write(b" "); slow.stdin.flush()
        except BrokenPipeError: break
        time.sleep(0.5)
    ended = slow.poll() is not None
    if not ended: slow.kill()
    check("a slow sender cannot hold the hook", ended and time.time() - started < 4, round(time.time() - started, 1))

    app.server.close()
    code, output, seconds = run(path, chunks=[event()])
    check("app gone, socket left behind", code == 0 and not output and seconds < 0.3, (code, output, seconds))
    code, output, seconds = run(folder + "/none.sock", chunks=[event()])
    check("no socket", code == 0 and not output and seconds < 0.3, (code, output, seconds))

if failures: sys.exit(f"{len(failures)} agent-hook checks failed")
print("Agent hook checks passed")
