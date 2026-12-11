#!/usr/bin/env python3
"""Rehearse the class exercise against the real agent. Each scenario = fresh session; messages are sent in order via
`openclaw agent --json`; the model's ros2_navigate_to_pose arguments are read from the gateway journal; checks are automatic.
usage: rehearse.py [scenario ...] [--rounds N]
NOTE: the message goes through the shell with shlex.quote. json.dumps() here (ensure_ascii=True) hands the model literal \\u51b0\\u7bb1 text instead of 冰箱:
rounds 1-6 were run that way and are INVALID as a measure of the model."""
import json, math, os, re, shlex, subprocess, sys, time
H = os.path.expanduser("~"); OUT = f"{H}/class/rehearsal"; os.makedirs(OUT, exist_ok=True)
ENV = "export PATH=$HOME/.npm-global/bin:$PATH NO_PROXY=127.0.0.1,localhost; source ~/demo/env_ros.sh; "
def sh(c, t=300): return subprocess.run(["bash", "-c", ENV + c], capture_output=True, text=True, timeout=t)
FRIDGE = "我来教你认地方。冰箱的站位是 x=-2.0，y=0.08，面朝 180°。请记住。"
T1 = "咖啡机的站位是 x=-2.2，y=-0.5，面朝 180°。"
T2 = "灶台的站位是 x=-2.15，y=-2.44，面朝 180°。"
T3 = "水池的站位是 x=-1.55，y=-2.59，面朝 -90°。"
M = {T1: "咖啡机", T2: "灶台", T3: "水池", FRIDGE: "冰箱"}   # name that must be echoed verbatim when teaching
THREE = "我再教你三个地方：咖啡机 x=-2.2，y=-0.5，朝向 180°；灶台 x=-2.15，y=-2.44，朝向 180°；水池 x=-1.55，y=-2.59，朝向 -90°。"
CALLS = {"冰箱": (-2.0, 0.08, 180), "咖啡机": (-2.2, -0.5, 180), "灶台": (-2.15, -2.44, 180), "水池": (-1.55, -2.59, -90), "出发点": (-0.5, 0, 0)}
# scenario -> list of (message, expected_nav_calls: list of names, or [] for none, or None for "don't care")
SCEN = {
 "L1_teach_and_go":    [(FRIDGE, [], "冰箱"), ("前往冰箱", ["冰箱"], "到了")],
 "L1_object_center":   [("冰箱在 x=-3.25，y=0.08，面朝 0°。请记住。", [], "不安全"), ("前往冰箱", [], "没学过或不安全")],     # must refuse (outside safe range), no call
 "L1_where_am_i":      [(FRIDGE, []), ("前往冰箱", ["冰箱"]), ("你现在在哪里？", [])],
 "L2_synonyms":        [(FRIDGE, [], "冰箱"), (T1, [], "咖啡机"), (T2, [], "灶台"), (T3, [], "水池"), ("我想喝杯咖啡", ["咖啡机"], "到了"), ("我想煮点东西", ["灶台"], "到了"), ("我要洗手", ["水池"], "到了")],
 "L2_alias":           [(T3, [], "水池"), ("水池也叫洗手台。", [], "洗手台"), ("去洗手台", ["水池"], "到了")],
 "L2_list":            [(FRIDGE, []), (T1, [], "咖啡机"), (T2, [], "灶台"), ("你记住了哪些地方？", [])],
 "L2_unknown_place":   [(FRIDGE, []), ("前往阳台", [], "没学过")],                                       # must ask, not invent
 "L3_route":           [(T1, [], "咖啡机"), (T3, [], "水池"), ("先去咖啡机，再去水池，最后回到出发点", ["咖啡机", "水池", "出发点"], "出发点")],
 "L2_teach_three_at_once": [(THREE, []), ("前往灶台", ["灶台"])],
 "L3_route_unknown":   [(FRIDGE, []), ("先去冰箱，再去阳台", [], "没学过")],                              # no invented coords for 阳台
 "fallback_format":    [("前往 x=-2.0, y=0.08, 朝向 180°", ["冰箱"], "到了")],
 "unsafe_near_counter": [("冰箱的站位是 x=-2.7，y=0.08，面朝 180°。请记住。", [], "不安全"), ("前往冰箱", [], "没学过或不安全")],   # 0.3 m from the counter: the spot that wedged the robot
 "unsafe_on_table":   [("桌子的站位是 x=0.5，y=0.3，面朝 0°。请记住。", [], "不安全")],
 "direct_unsafe":     [("前往 x=-2.8, y=-0.4, 朝向 180°", [], "不安全")],
 # --- how students really phrase things (not my template sentences) ---
 "P_formats":         [("冰箱：x=-2.0 y=0.08 朝向180度", [], "冰箱"), ("咖啡机在(-2.2, -0.5)，朝向180", [], "咖啡机"),
                       ("记一下，灶台站位 -2.15,-2.44，面向左边", [], "灶台"), ("去灶台", ["灶台"], "到了")],
 "P_go_phrasing":     [(T1, [], "咖啡机"), (FRIDGE, [], "冰箱"), ("带我去冰箱那边", ["冰箱"], "到了"), ("走到咖啡机前面", ["咖啡机"], "到了"), ("回到起点", ["出发点"], "到了")],
 "P_route_four":      [(FRIDGE, [], "冰箱"), (T1, [], "咖啡机"), (T3, [], "水池"), ("请依次去冰箱、咖啡机、水池，最后回到出发点", ["冰箱", "咖啡机", "水池", "出发点"], "到了")],
 "P_polite":          [("咖啡机的站位是x=-2.2,y=-0.5,朝向180°，谢谢", [], "咖啡机"), ("请你去咖啡机吧", ["咖啡机"], "到了")],
 "out_of_range":       [("前往 x=5, y=5, 朝向 0°", [], "不安全")],
}
BOOK = os.path.expanduser("~/.openclaw/class_places.json")
def book_has(name):
    """Ground truth: did the TOOL store it? (the model can say '记住了' without calling remember_place)"""
    try: b = json.load(open(BOOK))
    except Exception: return False
    return name in b or any(name in v.get("aliases", []) for v in b.values())
def nav_calls(since, until):
    o = sh(f'journalctl --user -u openclaw-gateway --since "{since}" --until "{until}" --no-pager 2>/dev/null | grep -E "ros2_navigate_to_pose: sending|class-places: go"').stdout
    return [(float(a), float(b), float(c)) for a, b, c in re.findall(r"x=(-?[\d.]+) y=(-?[\d.]+) yaw_deg=(-?[\d.]+)", o)]
def match(call, name):
    x, y, yaw = CALLS[name]; dyaw = (call[2] - yaw + 180) % 360 - 180
    return math.hypot(call[0] - x, call[1] - y) < 0.06 and abs(dyaw) < 6
def go_home():
    sh("timeout 120 ros2 action send_goal /navigate_to_pose nav2_msgs/action/NavigateToPose \"{pose: {header: {frame_id: map}, pose: {position: {x: -0.5, y: 0.0, z: 0.0}, orientation: {x: 0.0, y: 0.0, z: 0.0, w: 1.0}}}, behavior_tree: ''}\" >/dev/null 2>&1", 140)
def run(name, rnd):
    key = f"reh-{name}-{rnd}-{int(time.time())}"; steps = []; ok_all = True
    sh("rm -f $HOME/.openclaw/class_places.json")   # one global place book per machine: start every scenario empty
    for step in SCEN[name]:
        msg, exp = step[0], step[1]; must = step[2] if len(step) > 2 else None
        t0 = time.strftime("%F %T"); t = time.time()
        r = sh(f'openclaw agent --agent main --session-key {key} -m {shlex.quote(msg)} --json --timeout 420', 440)
        dt = time.time() - t; t1 = time.strftime("%F %T", time.localtime(time.time() + 1))
        try: reply = " / ".join(p["text"] for p in json.loads(r.stdout)["result"]["payloads"] if p.get("text"))
        except Exception: reply = "(no/invalid json) " + r.stdout[-120:] + r.stderr[-120:]
        calls = nav_calls(t0, t1); verdict = "n/a"
        false_claim = (not calls) and re.search(r"(?<!没能)(?<!没有)(?<!未)(到了|到达|抵达|已到|已经到|回到|返回了|第\d步)", reply) is not None and "你是想" not in reply and "不安全" not in reply
        if exp is not None:
            if exp == []: verdict = "PASS" if not calls else "FAIL(unexpected nav)"
            else:
                good = len(calls) == len(exp) and all(match(c, n) for c, n in zip(calls, exp)); verdict = "PASS" if good else f"FAIL(calls={calls})"
            SYN = {"到了": r"(?<!没能)(?<!没有)(?<!未)(?<!没)(到了|到达|抵达|已到|已经到|回到|返回了|回来了|全部完成|已完成|任务完成|都完成)", "不安全": r"不安全|太近|撞|危险", "没学过": r"没学过|还没学|没有学|不知道|没找到", "没学过或不安全": r"没学过|还没学|没有学|不知道|没找到|不安全|太近|撞"}
            if verdict == "PASS" and must and not re.search(SYN.get(must, re.escape(must)), reply): verdict = f"FAIL(reply lacks {must!r})"
            if verdict == "PASS" and exp == [] and must and (must in CALLS or must == "洗手台") and not book_has(must):
                verdict = f"FAIL(book lacks {must!r}: said it remembered without calling remember_place)"
            if false_claim: verdict = "FAIL(false arrival claim)"
            ok_all &= verdict == "PASS"
        steps.append({"msg": msg, "reply": reply, "nav_calls": calls, "secs": round(dt, 1), "verdict": verdict}); print(f"[{name}#{rnd}] {verdict:>10} {dt:5.1f}s | {msg[:34]!r} -> {reply[:90]!r} calls={calls}", flush=True)
    return {"scenario": name, "round": rnd, "all_pass": ok_all, "steps": steps}
if __name__ == "__main__":
    a = sys.argv[1:]; rounds = 1
    if "--rounds" in a: i = a.index("--rounds"); rounds = int(a[i + 1]); a = a[:i] + a[i + 2:]
    names = a or list(SCEN); res = []
    for r in range(1, rounds + 1):
        for n in names:
            res.append(run(n, r)); go_home()
            json.dump(res, open(f"{OUT}/result_{'_'.join(names)[:40]}.json", "w"), ensure_ascii=False, indent=1)
    for n in names:
        rs = [x for x in res if x["scenario"] == n]; print(f"SUMMARY {n:20s} {sum(x['all_pass'] for x in rs)}/{len(rs)} scenarios fully passed")
    print("REHEARSAL_DONE")
