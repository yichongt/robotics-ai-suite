#!/usr/bin/env bash
# Nav2 + FAST-LIO relocalization + humanoid base stack (2.5D navigation on the pre-built robocasa_03 map).
source "$HOME/demo/common.sh"; source "$HOME/demo/env_ros.sh"
# open3d lives in a private dir (never in the global site: it would shadow the system numpy 1.26)
export PYTHONPATH="${PYTHONPATH:-}:$HOME/.local/open3d-site"
export DISPLAY="$DEMO_DISPLAY"
# NAV_PARAMS: alternative Nav2 params file (class mode uses a strict planner, see make_class_nav_params.py)
# RViz is NOT started by the navigation launch (RVIZ=1 used to be forwarded as rviz:=1 and opened a SECOND, stock-config RViz next to the class one,
# doubling the RViz load): start_all.sh starts the one classroom RViz via start_rviz.sh when RVIZ=1.
exec $(pin "$CPUS_NAV") ros2 launch humanoid humanoid_navigation_fastlio.launch.py rviz:=false ${NAV_PARAMS:+params:="$NAV_PARAMS"}
