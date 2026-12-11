#!/usr/bin/env python3
"""Start the RoboCasa SONIC simulator WITHOUT the three cameras (no render threads, nothing published on
/robocasa/*/image_raw) and without modifying the repo: load the stock script, empty its module-level CAMERA_SPECS, run main().
Navigation-only pipeline has no camera consumer; the VLA task and the agent's ros2_camera_snapshot do (use SIM_CAMERAS=1 then).
Same CLI as the stock script."""
import importlib.util, os, sys
path = os.path.expanduser("~/02.robocasa/robocasa/robocasa/scripts/expose_sonic_direct_ros2_sensors.py")
spec = importlib.util.spec_from_file_location("expose_sonic_nocam", path)
m = importlib.util.module_from_spec(spec); sys.modules[spec.name] = m; spec.loader.exec_module(m)
m.CAMERA_SPECS = []
print("[demo] cameras DISABLED (CAMERA_SPECS=[]): no camera render threads, no image topics", flush=True)
m.main()
