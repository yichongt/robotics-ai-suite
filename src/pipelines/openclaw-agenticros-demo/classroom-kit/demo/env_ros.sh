# ROS 2 Jazzy + all overlays of the demo + DDS settings.
set +u
export PATH="/usr/bin:$HOME/.local/bin:$PATH"
source /opt/ros/jazzy/setup.bash
for ws in "$HOME/unitree_ros2_ws/src/unitree_ros2/cyclonedds_ws" "$HOME/ws_livox_ros2" "$HOME/ws_fastlio" "$HOME/ws_mc"; do
  source "$ws/install/setup.bash"
done
source "$HOME/demo/env_dds.sh"
