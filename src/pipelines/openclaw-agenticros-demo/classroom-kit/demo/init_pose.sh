#!/usr/bin/env bash
# Seed FAST-LIO relocalization (replaces RViz "2D Pose Estimate"; the repo's publish_initial_pose.py breaks on Jazzy:
# Point(*xyz) needs keyword args). Pose is in the *map* frame; the map origin is where the robot stood when the prior
# map was built, which is the sim's fixed start pose -> (0,0,yaw 0). Must run within Nav2's 60 s activation window,
# so start_all.sh launches it right after the nav stack and it keeps publishing until map->odom exists.
source "$HOME/demo/common.sh"; source "$HOME/demo/env_ros.sh"
X="${INIT_X:-0.0}"; Y="${INIT_Y:-0.0}"; YAW="${INIT_YAW:-0.0}"
QZ=$(python3 -c "import math;print(math.sin($YAW/2))"); QW=$(python3 -c "import math;print(math.cos($YAW/2))")
MSG="{header: {frame_id: map}, pose: {pose: {position: {x: $X, y: $Y, z: 0.0}, orientation: {x: 0.0, y: 0.0, z: $QZ, w: $QW}}, covariance: [0.25,0,0,0,0,0, 0,0.25,0,0,0,0, 0,0,0.25,0,0,0, 0,0,0,0.0,0,0, 0,0,0,0,0.0,0, 0,0,0,0,0,0.07]}}"
for i in $(seq 1 "${INIT_TRIES:-45}"); do
  timeout 10 ros2 topic pub --once /initialpose geometry_msgs/msg/PoseWithCovarianceStamped "$MSG" >/dev/null 2>&1
  if timeout 5 ros2 run tf2_ros tf2_echo map odom 2>&1 | grep -q "Translation"; then
    echo "map->odom is up (initial pose x=$X y=$Y yaw=$YAW, $i attempt(s))"
    "$HOME/demo/ensure_map.sh" || echo "WARNING: map_server is not active - the planner will time out (see ensure_map.sh)"
    # Nav2's lifecycle manager gives up ("Aborting bringup") when it activates before /clock + map->odom exist (sim
    # time starts at 0 on a fresh node -> the 60 s costmap timeout fires instantly). Recover with RESET + STARTUP.
    if ! timeout 5 ros2 lifecycle get /bt_navigator 2>&1 | grep -q "active \[3\]"; then
      echo "Nav2 not active -> RESET + STARTUP lifecycle_manager_navigation"
      timeout 60  ros2 service call /lifecycle_manager_navigation/manage_nodes nav2_msgs/srv/ManageLifecycleNodes "{command: 3}" >/dev/null 2>&1
      timeout 120 ros2 service call /lifecycle_manager_navigation/manage_nodes nav2_msgs/srv/ManageLifecycleNodes "{command: 0}" 2>&1 | grep -o "success=[A-Za-z]*"
    fi
    for n in bt_navigator planner_server controller_server; do printf "%s: " $n; timeout 5 ros2 lifecycle get /$n 2>&1 | grep -vE "WARN" | head -1; done
    exit 0
  fi
  sleep 1
done
echo "relocalization did not converge (map->odom missing)"; exit 1
