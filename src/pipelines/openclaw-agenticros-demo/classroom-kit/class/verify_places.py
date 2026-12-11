#!/usr/bin/env python3
"""Drive the robot through candidate standing points with ros2 action goals and measure the arrival error from TF (map->base_footprint).
usage: verify_places.py places.json [passes]"""
import json, math, re, subprocess, sys, time
places = json.load(open(sys.argv[1])); passes = int(sys.argv[2]) if len(sys.argv) > 2 else 1
order = ["冰箱", "咖啡机", "灶台", "水池", "小烤箱", "桌子"]
def sh(c, t=200): return subprocess.run(["bash", "-c", "source ~/demo/env_ros.sh; " + c], capture_output=True, text=True, timeout=t).stdout
def pose():
    o = sh("timeout 8 ros2 run tf2_ros tf2_echo map base_footprint 2>&1 | grep -E 'Translation|Rotation' | head -2")
    t = re.search(r"Translation: \[([-\d.]+), ([-\d.]+)", o); r = re.search(r"Quaternion \(xyzw\) \[[-\d.]+, [-\d.]+, ([-\d.]+), ([-\d.]+)\]", o)
    if not (t and r): return None
    return float(t.group(1)), float(t.group(2)), math.degrees(2 * math.atan2(float(r.group(1)), float(r.group(2))))
res = []
for p in range(passes):
    for name in order:
        c = places[name]; a = math.radians(c["yaw_deg"])
        goal = "{pose: {header: {frame_id: map}, pose: {position: {x: %s, y: %s, z: 0.0}, orientation: {x: 0.0, y: 0.0, z: %.4f, w: %.4f}}}, behavior_tree: ''}" % (c["x"], c["y"], math.sin(a / 2), math.cos(a / 2))
        t0 = time.time(); out = sh("timeout 150 ros2 action send_goal /navigate_to_pose nav2_msgs/action/NavigateToPose \"%s\" 2>&1" % goal, 170); dt = time.time() - t0
        st = re.search(r"Goal finished with status: (\w+)", out); ps = pose()
        if ps:
            err = math.hypot(ps[0] - c["x"], ps[1] - c["y"]); dyaw = (ps[2] - c["yaw_deg"] + 180) % 360 - 180
        else: err = dyaw = None
        r = {"pass": p + 1, "place": name, "target": [c["x"], c["y"], c["yaw_deg"]], "status": st.group(1) if st else "NO_RESULT", "secs": round(dt, 1),
             "final": [round(v, 2) for v in ps] if ps else None, "pos_err_m": round(err, 2) if err is not None else None, "yaw_err_deg": round(dyaw) if dyaw is not None else None}
        res.append(r); print(json.dumps(r, ensure_ascii=False), flush=True)
json.dump(res, open("/tmp/verify_places_result.json", "w"), ensure_ascii=False, indent=1)
print("VERIFY_DONE")
