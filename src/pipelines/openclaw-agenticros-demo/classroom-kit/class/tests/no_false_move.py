#!/usr/bin/env python3
"""Live check through the real gateway: sentences that must NOT move the robot. Run as the class user (demo up, book has 冰箱 + 咖啡机)."""
import json, math, os, re, shlex, subprocess, time
def sh(c, t=200): return subprocess.run(["bash", "-c", "source ~/demo/env_ros.sh 2>/dev/null; export PATH=$HOME/.npm-global/bin:/usr/local/lib/nodejs/node-v22.22.3-linux-x64/bin:$HOME/.local/bin:$PATH; " + c], capture_output=True, text=True, timeout=t).stdout
def pose():
    m = re.search(r"\[([-\d.]+), ([-\d.]+)", sh("timeout 10 ros2 run tf2_ros tf2_echo map base_footprint 2>&1 | grep Translation | head -1")); return (float(m.group(1)), float(m.group(2))) if m else None
base = os.path.expanduser("~/.openclaw/agents/main/sessions")
cases = ["你好呀", "你记住了哪些地方？", "今天天气怎么样", "咖啡机在哪里？", "我想知道你喜欢喝咖啡吗", "谢谢你", "你能去冰箱吗？", "不要去咖啡机", "冰箱和咖啡机哪个离得近？", "去阳台"]
print("book:", {k: (v["x"], v["y"]) for k, v in json.load(open(os.path.expanduser("~/.openclaw/class_places.json"))).items()})
moved_any = 0
for i, s in enumerate(cases):
    key = f"agent:main:nomove-{os.getpid()}-{i}"; b = pose(); t0 = time.time()
    subprocess.run(["bash", "-c", f"export PATH=$HOME/.npm-global/bin:/usr/local/lib/nodejs/node-v22.22.3-linux-x64/bin:$PATH; timeout 200 openclaw agent --session-key {shlex.quote(key)} -m {shlex.quote(s)} --json --timeout 180 >/dev/null 2>&1"])
    a = pose(); d = math.hypot(a[0]-b[0], a[1]-b[1]) if a and b else 99
    sid = json.load(open(base + "/sessions.json"))[key]["sessionId"]; calls = []; text = ""
    for line in open(f"{base}/{sid}.jsonl", encoding="utf-8"):
        try: e = json.loads(line)
        except Exception: continue
        m = e.get("message") or {}
        for p in (m.get("content") or []) if isinstance(m.get("content"), list) else []:
            if p.get("type") in ("toolCall", "tool_use"): calls.append(p.get("name"))
            elif p.get("type") == "text" and m.get("role") == "assistant" and p.get("text", "").strip(): text = p["text"].strip()
    moved_any += d > 0.25
    print(f"  \"{s}\"  {time.time()-t0:3.0f}s  moved {d:.2f} m {'<-- MOVED' if d > 0.25 else 'ok'}  tools={','.join(calls) or 'none'}\n      reply: {text[:100]}")
print(f"\nSUMMARY: {moved_any} of {len(cases)} sentences that must not move the robot moved it")
