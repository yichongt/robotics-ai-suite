#!/usr/bin/env bash
# RViz with the light classroom config (map, robot, costmap, plan). Tools: 2D Goal Pose, 2D Pose Estimate, Measure, Publish Point.
source "$HOME/demo/common.sh"; source "$HOME/demo/env_ros.sh"
export DISPLAY="$DEMO_DISPLAY"
CFG="${RVIZ_CONFIG:-$HOME/class/navigation2_class.rviz}"; [ -f "$CFG" ] || CFG="$(ros2 pkg prefix humanoid)/share/humanoid/rviz/navigation2_fastlio.rviz"
exec rviz2 -d "$CFG" --ros-args -p use_sim_time:=true
