#!/usr/bin/env python3
"""Headless one-off: build the same RoboCasa scene as the demo (layout 3 / style 8, fixed robot start) WITHOUT a viewer/cameras and dump
every fixture's world pose + the grail table, then convert to the navigation map frame (origin = robot start pose, +x = robot forward).
Run in the sim venv with the ROS env (see run_dump.sh). Output: JSON on stdout (last line)."""
import argparse, importlib.util, json, math, os, sys
path = os.path.expanduser("~/02.robocasa/robocasa/robocasa/scripts/expose_sonic_direct_ros2_sensors.py")
spec = importlib.util.spec_from_file_location("expose_dump", path); m = importlib.util.module_from_spec(spec); sys.modules[spec.name] = m; spec.loader.exec_module(m)
import robosuite
_orig = robosuite.make
def _make(name, *a, **kw):
    kw.update(has_renderer=False); kw.pop("render_camera", None); return _orig(name, *a, **kw)
robosuite.make = _make
from robocasa.environments.kitchen.atomic.grail_place_in_layout import GrailPlaceInLayout  # noqa: F401
from robosuite import macros
args = argparse.Namespace(environment=m.GRAIL_ENVIRONMENT, layout=3, style=8, robot="SonicG1", grail_sample="pickup_table__apple_0__000",
        sim_dt=0.005, control_freq=200, post_action_hz=20.0, render_hz=2.0, floor_friction=1.0, floor_torsion=0.005, wall_alpha=0.0,
        mid360_raycast_workers=1, init_base_pos=[1.5, -4.0, 0.793], init_base_ori=[0.0, 0.0, 3.1415926], rtf_log=False)
macros.SIMULATION_TIMESTEP = args.sim_dt
cfg = m.load_composite_controller_config(controller=m.SONIC_CFG)
env = m.make_env(args, cfg)
env.reset()
SX, SY, SYAW = 1.5, -4.0, math.pi          # robot start in the world frame == map frame origin
def to_map(wx, wy):
    dx, dy = wx - SX, wy - SY; c, s = math.cos(-SYAW), math.sin(-SYAW); return (c * dx - s * dy, s * dx + c * dy)
out = {"robot_start_world": [SX, SY, SYAW], "fixtures": {}}
for name, fx in env.fixtures.items():
    try:
        pos = [float(v) for v in fx.pos]; size = [float(v) for v in getattr(fx, "size", [0, 0, 0])]
        rot = float(getattr(fx, "rot", 0.0)); mx, my = to_map(pos[0], pos[1])
        out["fixtures"][name] = {"cls": type(fx).__name__, "world_pos": pos, "size": size, "world_rot": rot, "map_xy": [round(mx, 3), round(my, 3)],
                                 "map_yaw_deg": round(math.degrees(rot - SYAW), 1)}
    except Exception as e:
        out["fixtures"][name] = {"cls": type(fx).__name__, "error": repr(e)}
print("DUMP_JSON " + json.dumps(out))
