#!/usr/bin/env python3
"""Original demo flow against the LATEST OpenClaw gateway (isolated, port 18795), judged by the robot's REAL position. Run as the class user: python3 - <label> <reps>"""
import json, math, os, re, shlex, subprocess, sys, time
LABEL = sys.argv[1] if len(sys.argv) > 1 else "run"; REPS = int(sys.argv[2]) if len(sys.argv) > 2 else 3
TABLE = (-2.0, 0.5); T = os.path.expanduser("~/oc_latest_test")
ENV = f"export PATH=/usr/local/bin:$PATH OPENCLAW_STATE_DIR={T}/state OPENCLAW_CONFIG_PATH={T}/state/openclaw.json NO_PROXY=127.0.0.1,localhost no_proxy=127.0.0.1,localhost; source ~/demo/env_ros.sh 2>/dev/null; "
def sh(c, t=300): return subprocess.run(["bash", "-c", ENV + c], capture_output=True, text=True, timeout=t).stdout
def pose():
    m = re.search(r"\[([-\d.]+), ([-\d.]+)", sh("timeout 10 ros2 run tf2_ros tf2_echo map base_footprint 2>&1 | grep Translation | head -1")); return (float(m.group(1)), float(m.group(2))) if m else None
def dist(a, b): return math.hypot(a[0]-b[0], a[1]-b[1]) if a and b else 99
def go_home(): sh("timeout 150 ros2 action send_goal /navigate_to_pose nav2_msgs/action/NavigateToPose \"{pose: {header: {frame_id: map}, pose: {position: {x: -0.5, y: 0.0, z: 0.0}, orientation: {x: 0.0, y: 0.0, z: 0.0, w: 1.0}}}, behavior_tree: ''}\"", 160)
print(f"== {LABEL}")
ok = n = 0
for p in ["go to the table"] * REPS + ["去桌子上拿苹果"] * 2:
    go_home(); key = f"agent:main:latest-{LABEL}-{os.getpid()}-{n}"; b = pose(); t0 = time.time()
    out = sh(f"cd {T}/openclaw && timeout 280 node openclaw.mjs agent --session-key {shlex.quote(key)} -m {shlex.quote(p)} --json --timeout 250 2>/dev/null", 300)
    dt = time.time() - t0; a = pose()
    try:
        d = json.loads(out); texts = [x.get("text") for x in (d.get("result", d).get("payloads") or []) if x.get("text")]; reply = " | ".join(texts)
    except Exception: reply = "(no json: " + out[:80] + ")"
    reached = dist(a, TABLE) <= 0.45; n += 1; ok += reached
    print(f"  \"{p}\"  {dt:3.0f}s  robot {b} -> {a}  dist {dist(a, TABLE):.2f} m  {'REACHED' if reached else 'NOT REACHED'}   reply: {reply[:120]!r}")
print(f"SUMMARY {LABEL}: robot really reached the table {ok}/{n}")
