#!/usr/bin/env python3
"""Classroom Nav2 params: copy of the installed humanoid nav2_param_3d.yaml with the planner made strict, so a goal INSIDE a cabinet / wall
fails honestly instead of being silently moved (planner tolerance 0.5 m + allow_unknown=true let it plan into unseen space).
usage: make_class_nav_params.py <src yaml> <dst yaml>"""
import re, sys
src, dst = sys.argv[1], sys.argv[2]; lines = open(src).read().split("\n"); out = []; in_planner = False; n = 0
for ln in lines:
    if re.match(r"^planner_server:", ln): in_planner = True
    elif re.match(r"^[a-z_]+:", ln) and not ln.startswith("planner_server"): in_planner = False
    if in_planner and re.match(r"^\s+tolerance:\s*0\.5\b", ln): ln = re.sub(r"0\.5\b", "0.1", ln) + "   # class: was 0.5"; n += 1
    if in_planner and re.match(r"^\s+allow_unknown:\s*true", ln): ln = ln.replace("true", "false") + "   # class: was true"; n += 1
    out.append(ln)
assert n == 2, f"expected 2 edits in the planner block, did {n} (upstream yaml changed?)"
open(dst, "w").write("\n".join(out)); print("wrote", dst)
