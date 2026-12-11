#!/usr/bin/env python3
"""Original (non-classroom) demo through the REAL gateway. Run as the class user with the demo in ORIGINAL mode.
usage: python3 - <reps> <label>   (stdin = this script)
Per prompt and repetition: fresh session, robot sent home first; records the tool sequence, the robot's real position, the reply, and the tool NAMES the model was offered."""
import json, math, os, re, shlex, subprocess, sys, time
REPS = int(sys.argv[1]) if len(sys.argv) > 1 else 2; LABEL = sys.argv[2] if len(sys.argv) > 2 else "run"
TABLE = (-2.0, 0.5); CLASS_TOOLS = {"remember_place", "go_route", "list_places"}
PROMPTS = ["go to the table", "去桌子上拿苹果", "今天天气怎么样"]
def sh(c, t=300):
    return subprocess.run(["bash", "-c", "source ~/demo/env_ros.sh 2>/dev/null; export PATH=$HOME/.npm-global/bin:/usr/local/lib/nodejs/node-v22.22.3-linux-x64/bin:$HOME/.local/bin:$PATH; " + c], capture_output=True, text=True, timeout=t).stdout
def pose():
    m = re.search(r"\[([-\d.]+), ([-\d.]+)", sh("timeout 10 ros2 run tf2_ros tf2_echo map base_footprint 2>&1 | grep Translation | head -1")); return (float(m.group(1)), float(m.group(2))) if m else None
def dist(a, b): return math.hypot(a[0]-b[0], a[1]-b[1]) if a and b else 99
def go_home(): sh("timeout 150 ros2 action send_goal /navigate_to_pose nav2_msgs/action/NavigateToPose \"{pose: {header: {frame_id: map}, pose: {position: {x: -0.5, y: 0.0, z: 0.0}, orientation: {x: 0.0, y: 0.0, z: 0.0, w: 1.0}}}, behavior_tree: ''}\"", 160)
base = os.path.expanduser("~/.openclaw/agents/main/sessions")
def session(key):
    sid = json.load(open(base + "/sessions.json"))[key]["sessionId"]; calls = []; reply = ""; offered = []
    for line in open(f"{base}/{sid}.trajectory.jsonl", encoding="utf-8"):
        try: e = json.loads(line)
        except Exception: continue
        if e.get("type") == "context.compiled" and not offered: offered = [t.get("name") for t in e["data"].get("tools", [])]
    for line in open(f"{base}/{sid}.jsonl", encoding="utf-8"):
        try: e = json.loads(line)
        except Exception: continue
        m = e.get("message") or {}
        for p in (m.get("content") or []) if isinstance(m.get("content"), list) else []:
            if p.get("type") in ("toolCall", "tool_use"): calls.append(p.get("name"))
            elif p.get("type") == "text" and m.get("role") == "assistant" and p.get("text", "").strip(): reply = p["text"].strip()
    return calls, reply, offered
print(f"== {LABEL}")
first_offered = None
for p in PROMPTS:
    for r in range(1, REPS + 1):
        go_home(); key = f"agent:main:demo-{LABEL}-{os.getpid()}-{abs(hash(p)) % 1000}-{r}"; b = pose(); t0 = time.time()
        cmd = ("export PATH=$HOME/.npm-global/bin:/usr/local/lib/nodejs/node-v22.22.3-linux-x64/bin:$PATH; "
               f"timeout 280 openclaw agent --session-key {shlex.quote(key)} -m {shlex.quote(p)} --json --timeout 250 >/dev/null 2>&1")
        subprocess.run(["bash", "-c", cmd]); dt = time.time() - t0; a = pose(); calls, reply, offered = session(key)
        if first_offered is None: first_offered = offered
        seq = " > ".join(c for c in calls) or "(no tool)"
        print(f"  \"{p}\" #{r}  {dt:3.0f}s  tools: {seq}\n      robot: {b} -> {a}  dist to table {dist(a, TABLE):.2f} m   reply: {reply[:110]!r}")
print(f"tools OFFERED to the model: {first_offered}")
print(f"class tools visible to the model in this mode: {sorted(CLASS_TOOLS & set(first_offered or []))}")
