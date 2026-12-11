#!/usr/bin/env bash
# FAST-LIO2 odometry (publishes /Odometry + /cloud_registered) from the simulated Mid-360.
source "$HOME/demo/common.sh"; source "$HOME/demo/env_ros.sh"
exec $(pin "$CPUS_FASTLIO") ros2 launch fast_lio odometry_sim.launch.py
