#!/usr/bin/env python3
"""Does the agent really CALL remember_place every time a student teaches a place, in one long session?
Ground truth = the place book file (not the reply text: the model can say "记住了" without calling the tool).
usage: teach_test.py [repeats=1]      no navigation, ~10 s per message
Each session teaches 4 places in a different order/phrasing; after every message the book must hold exactly the places taught so far,
with the right coordinates."""
import json, os, shlex, subprocess, sys, time
ENV = "export PATH=$HOME/.npm-global/bin:$PATH NO_PROXY=127.0.0.1,localhost; source ~/demo/env_ros.sh; "
BOOK = os.path.expanduser("~/.openclaw/class_places.json")
P = {"冰箱": (-2.0, 0.08, 180), "咖啡机": (-2.2, -0.5, 180), "灶台": (-2.15, -2.44, 180), "水池": (-1.55, -2.59, -90)}
def fmt_a(n): x, y, a = P[n]; return f"{n}的站位是 x={x}，y={y}，面朝 {a}°。"
def fmt_b(n): x, y, a = P[n]; return f"{n}：x={x} y={y} 朝向{a}度"
def fmt_c(n): x, y, a = P[n]; return f"{n}在({x}, {y})，朝向{a}度"   # no x=/y= labels: only the model + tool can handle it
ORDERS = [["冰箱", "咖啡机", "灶台", "水池"], ["水池", "灶台", "咖啡机", "冰箱"], ["咖啡机", "水池", "冰箱", "灶台"], ["灶台", "冰箱", "水池", "咖啡机"]]
def sh(c, t=300): return subprocess.run(["bash", "-c", ENV + c], capture_output=True, text=True, timeout=t)
def book():
    try: return json.load(open(BOOK))
    except Exception: return {}
def ok_book(taught):
    b = book()
    if set(b) != set(taught): return False
    return all(abs(b[n]["x"] - P[n][0]) < 0.01 and abs(b[n]["y"] - P[n][1]) < 0.01 and abs(((b[n]["yawDeg"] - P[n][2] + 180) % 360) - 180) < 1 for n in taught)
reps = int(sys.argv[1]) if len(sys.argv) > 1 else 1
tot = good = 0; sessions_ok = 0; n_sess = 0; per = {}
for r in range(reps):
    for oi, order in enumerate(ORDERS):
        for fi, fmt in enumerate((fmt_a, fmt_b, fmt_c)):
            if os.path.exists(BOOK): os.remove(BOOK)
            key = f"tt-{int(time.time())}-{oi}{fi}"; taught = []; line = []; all_ok = True
            for n in order:
                taught.append(n)
                r_ = sh(f"openclaw agent --agent main --session-key {key} -m {shlex.quote(fmt(n))} --json --timeout 120")
                try: reply = " / ".join(p["text"] for p in json.loads(r_.stdout)["result"]["payloads"] if p.get("text"))
                except Exception: reply = "(bad json)"
                ok = ok_book(taught); tot += 1; good += ok; all_ok &= ok; pf = per.setdefault('abc'[fi], [0, 0]); pf[0] += ok; pf[1] += 1
                line.append(("OK " if ok else "BAD") + f"[{n}] " + ("" if ok else f"book={sorted(book())} reply={reply[:40]!r}"))
                if not ok: taught.pop()  # keep checking the remaining steps against what really was stored
            n_sess += 1; sessions_ok += all_ok
            print(f"order{oi+1}/{'abc'[fi]}: " + " | ".join(line), flush=True)
print(f"TEACH_STEPS {good}/{tot}   SESSIONS_FULLY_OK {sessions_ok}/{n_sess}   by format: " + ", ".join(f"{k}={v[0]}/{v[1]}" for k, v in sorted(per.items())))
print("TEACH_TEST_DONE")
