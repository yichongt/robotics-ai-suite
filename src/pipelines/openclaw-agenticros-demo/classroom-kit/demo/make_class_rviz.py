#!/usr/bin/env python3
"""Light RViz config for the class: the stock navigation2_fastlio.rviz minus everything students do not need or that costs CPU/GPU
(head-camera Image panel - cameras are off - voxel clouds, particle cloud, bumper cloud, waypoint markers, TF clutter, big lidar cloud).
Kept ON: Map, RobotModel, Global Costmap, Path, Local Plan, lidar_nav cloud OFF by default (toggle in the Displays panel).
usage: make_class_rviz.py <stock .rviz> <out .rviz>"""
import sys, yaml
src, dst = sys.argv[1], sys.argv[2]
d = yaml.safe_load(open(src))
OFF = {"TF", "Bumper Hit", "Amcl Particle Swarm", "VoxelGrid", "MarkerArray", "Image", "PointCloud2", "Polygon", "Downsampled Costmap", "Trajectories"}
# The head-camera Image display must be REMOVED, not disabled: with "Enabled: false" RViz2 (Jazzy) aborts loading the whole config
# ("Could not load display config: Invalid argument") and shows an empty window. Found by flipping the 10 Enabled flags one at a time.
REMOVE = {"Image"}
def walk(ds):
    ds[:] = [x for x in ds if x.get("Name", "") not in REMOVE]
    for x in ds:
        name = x.get("Name", "")
        if name in OFF: x["Enabled"] = False
        if "Displays" in x: walk(x["Displays"])
walk(d["Visualization Manager"]["Displays"])
for p_ in d.get("Panels", []):   # drop the stale tree-expansion entry of the removed display
    ex = p_.get("Property Tree Widget", {}).get("Expanded")
    if ex: ex[:] = [e for e in ex if not e.startswith("/Image1")]
yaml.safe_dump(d, open(dst, "w"), sort_keys=False, allow_unicode=True)
n_on = []
def lst(ds):
    for x in ds:
        if x.get("Enabled"): n_on.append(x.get("Name"))
        if "Displays" in x: lst(x["Displays"])
lst(d["Visualization Manager"]["Displays"]); print("wrote", dst, "| enabled displays:", n_on)
