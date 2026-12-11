#!/usr/bin/env bash
# The class home pose is (-0.5, 0), NOT the spawn pose (0, 0) (0.25 m from the table: the planner refuses to start from there).
# The first navigation goal after a fresh start often ABORTs (costmaps still empty). Burn it here so students never see it.
source "$HOME/demo/common.sh"; source "$HOME/demo/env_ros.sh"
goal(){ echo "{pose: {header: {frame_id: map}, pose: {position: {x: $1, y: 0.0, z: 0.0}, orientation: {x: 0.0, y: 0.0, z: 0.0, w: 1.0}}}, behavior_tree: ''}"; }
for i in 1 2 3; do
  out=$(timeout 90 ros2 action send_goal /navigate_to_pose nav2_msgs/action/NavigateToPose "$(goal -0.5)" 2>&1 | grep -o "Goal finished with status: [A-Z]*")
  echo "warm-up try $i: ${out:-no result}"; echo "$out" | grep -q SUCCEEDED && break; sleep 3
done
echo "robot stays at the class home pose (-0.5, 0)"
