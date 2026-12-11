#!/usr/bin/env bash
# Free a robot wedged against a counter/table WITHOUT restarting the demo (see unstick.py for why it happens). Use when a goal fails with
# "collision ahead"/"Failed to make progress" and the robot does not move at all.
#   ~/demo/unstick.sh           free it     ~/demo/unstick.sh --check   only report (exit 1 = locked)
source "$(dirname "$0")/env_ros.sh"
python3 "$(dirname "$0")/unstick.py" "$@" 2>&1 | grep -v "ROS_LOCALHOST_ONLY\|localhost_only"
exit "${PIPESTATUS[0]}"
