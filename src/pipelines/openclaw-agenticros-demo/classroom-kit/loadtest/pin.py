#!/usr/bin/env python3
"""Apply a CPU-affinity strategy to the RUNNING demo (no restart): taskset -a -cp over each component's process tree
and `docker update --cpuset-cpus` for OVMS. NOTE: the WBC process is deliberately left alone - its own control thread pins
itself to core 15 (observation_config.yaml cpu_affinity) and `taskset -a` would drag that thread onto the main thread's core."""
import json, os, re, subprocess, sys

COMPONENTS = {   # name -> pgrep -f regex
    "sim":     r"expose_sonic_direct_ros2_sensors|sim_launch\.py|Xvfb :99",   # sim_launch.py = SIM_CAMERAS=0 entry
    "fastlio": r"fastlio_mapping|invert_sim_sensors",
    "nav":     r"nav2_|bt_navigator|controller_server|planner_server|smoother_server|behavior_server|waypoint_follower|"
               r"opennav_docking|lifecycle_manager|map_server|global_localization|transform_fusion|humanoid_|"
               r"robot_state_publisher|pointcloud_to_laserscan|ros2 launch humanoid",
    "agent":   r"openclaw-gateway|openclaw-agent|rosbridge_websocket|openclaw-agenticros-demo/openclaw/dist/index.js",
}
STRATEGIES = {   # clusters: P=0-3 (4.7GHz) E=4-11 (3.7GHz) LPE=12-15 (3.3GHz)
    "none": {},
    # S1: RL confined to the 8 E-cores; everything latency-sensitive stays off them. WBC keeps 14/15 (own pinning).
    "S1": {"sim": "0-3", "nav": "0-3", "agent": "0-3", "ovms": "0-3", "fastlio": "12-13", "rl_cpus": "4-11"},
    # S2: like S1 but the simulator (heaviest CPU consumer) also gets 4 E-cores; RL shrinks to the other 4 E-cores.
    "S2": {"sim": "0-7", "nav": "0-3", "agent": "0-3", "ovms": "0-3", "fastlio": "12-13", "rl_cpus": "8-11"},
}

def pids_of(regex):
    me = {os.getpid(), os.getppid()}
    out = subprocess.run(["pgrep", "-f", regex], capture_output=True, text=True).stdout.split()
    return [int(p) for p in out if int(p) not in me]

def tree(pid):
    r = [pid]
    for c in subprocess.run(["pgrep", "-P", str(pid)], capture_output=True, text=True).stdout.split():
        r += tree(int(c))
    return r

def apply(name):
    s = STRATEGIES[name]; res = {}
    for comp, cpus in s.items():
        if comp == "rl_cpus": continue
        if comp == "ovms":
            r = subprocess.run(["docker", "update", "--cpuset-cpus", cpus, "ovms-qwen3-vl"], capture_output=True, text=True)
            res[comp] = f"docker cpuset {cpus}: {r.stdout.strip() or r.stderr.strip()}"; continue
        n = 0
        for p in set(sum((tree(p) for p in pids_of(COMPONENTS[comp])), [])):
            if subprocess.run(["taskset", "-a", "-cp", cpus, str(p)], capture_output=True).returncode == 0: n += 1
        res[comp] = f"{n} procs -> {cpus}"
    return res

def reset():
    allc = "0-15"; res = {}
    for comp in COMPONENTS:
        for p in set(sum((tree(p) for p in pids_of(COMPONENTS[comp])), [])):
            subprocess.run(["taskset", "-a", "-cp", allc, str(p)], capture_output=True)
    subprocess.run(["docker", "update", "--cpuset-cpus", allc, "ovms-qwen3-vl"], capture_output=True)
    return "reset to 0-15 (WBC untouched)"

if __name__ == "__main__":
    cmd = sys.argv[1]
    print(json.dumps(reset() if cmd == "reset" else apply(cmd), indent=1))
