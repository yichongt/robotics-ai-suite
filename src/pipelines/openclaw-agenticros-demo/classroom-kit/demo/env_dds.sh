# DDS settings shared by every ROS 2 process of the demo (single machine: stay off the LAN).
# Every process (sim, WBC, FAST-LIO, Nav2, rosbridge) must agree on these.
export ROS_DOMAIN_ID="${ROS_DOMAIN_ID:-99}"
export RMW_IMPLEMENTATION=rmw_fastrtps_cpp
export ROS_LOCALHOST_ONLY=1
