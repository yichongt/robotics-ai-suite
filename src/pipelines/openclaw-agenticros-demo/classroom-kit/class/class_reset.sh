#!/usr/bin/env bash
# Between student groups, ONE command:
#   1. health check + automatic fix (wedged against furniture -> unstick; lidar/TF dead -> full restart, ~1.5 min)
#   2. forget the places the previous group taught (and show what was there)
#   3. clear the chat (new session for the web chat, old conversation archived)
#   4. drive the robot back to the class home pose (-0.5, 0)
source "$HOME/demo/env_ros.sh" >/dev/null 2>&1
"$HOME/demo/health.sh" --fix || echo "WARNING: demo still not healthy after the automatic fix -> ~/demo/stop_all.sh; ~/demo/start_all.sh"

F="$HOME/.openclaw/class_places.json"
[ -s "$F" ] && { echo "forgetting:"; python3 -c "import json;[print(' ',k,v) for k,v in json.load(open('$F')).items()]"; }
rm -f "$F"; echo "place book empty"
"$HOME/class/clear_chat.sh" || echo "WARNING: chat not cleared -> click the new-session button in the chat page"

out=$(timeout 120 ros2 action send_goal /navigate_to_pose nav2_msgs/action/NavigateToPose \
  "{pose: {header: {frame_id: map}, pose: {position: {x: -0.5, y: 0.0, z: 0.0}, orientation: {x: 0.0, y: 0.0, z: 0.0, w: 1.0}}}, behavior_tree: ''}" 2>&1 \
  | grep -o "Goal finished with status: [A-Z]*")
echo "back to home pose: ${out:-no result}"
echo "$out" | grep -q SUCCEEDED || echo "WARNING: robot did not reach the home pose -> run this script again (it also un-wedges the robot)"
