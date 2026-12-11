#!/usr/bin/env python3
"""Classroom Nav2 params: copy of the installed humanoid nav2_param_3d.yaml with
 (1) the planner made strict, so a goal INSIDE a cabinet / wall fails honestly instead of being silently moved (planner tolerance 0.5 m +
     allow_unknown=true let it plan into unseen space);
 (2) bt_navigator default_server_timeout 20 ms -> 1000 ms: with RViz/RL/LLM on the same box the planner/controller action servers sometimes answer
     a goal later than 20 ms and the whole leg is aborted at once ("Timed out while waiting for action server to acknowledge goal request",
     seen 4 times in 18 legs with RViz on).
usage: make_class_nav_params.py <src yaml> <dst yaml>"""
import re, sys
src, dst = sys.argv[1], sys.argv[2]; lines = open(src).read().split("\n"); out = []; in_planner = False; in_bt = False; n = 0
for ln in lines:
    if re.match(r"^planner_server:", ln): in_planner = True
    elif re.match(r"^[a-z_]+:", ln) and not ln.startswith("planner_server"): in_planner = False
    if re.match(r"^bt_navigator:", ln): in_bt = True
    elif re.match(r"^[a-z_]+:", ln): in_bt = False
    if in_bt and re.match(r"^\s+default_server_timeout:\s*20\b", ln): ln = re.sub(r"20\b", "1000", ln) + "   # class: was 20 ms"; n += 1
    if in_planner and re.match(r"^\s+tolerance:\s*0\.5\b", ln): ln = re.sub(r"0\.5\b", "0.1", ln) + "   # class: was 0.5"; n += 1
    if in_planner and re.match(r"^\s+allow_unknown:\s*true", ln): ln = ln.replace("true", "false") + "   # class: was true"; n += 1
    out.append(ln)
assert n == 3, f"expected 3 edits (2 planner + 1 bt_navigator), did {n} (upstream yaml changed?)"
open(dst, "w").write("\n".join(out)); print("wrote", dst)
