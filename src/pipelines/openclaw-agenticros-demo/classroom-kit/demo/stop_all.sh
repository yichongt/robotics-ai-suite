#!/usr/bin/env bash
# Stop every demo process (agent stack = OVMS container + openclaw-gateway + rosbridge is left running).
for s in rviz nav fastlio wbc sim; do tmux kill-session -t "$s" 2>/dev/null && echo "stopped $s"; done
sleep 2
pkill -f "expose_sonic_direct_ros2_sensors" 2>/dev/null; pkill -f g1_deploy_onnx_ref 2>/dev/null
pkill -f "[r]viz2" 2>/dev/null; pkill -f "ros2 launch humanoid" 2>/dev/null; pkill -f "ros2 launch fast_lio" 2>/dev/null
pkill -f "Xvfb :${DISPLAY_NUM:-99}" 2>/dev/null
echo done
