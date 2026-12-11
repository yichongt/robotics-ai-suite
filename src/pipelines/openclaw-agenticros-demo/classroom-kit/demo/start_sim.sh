#!/usr/bin/env bash
# RoboCasa SONIC simulator (layout 3 / style 8, SonicG1) exposing ROS 2 sensors. Press 'b' in this pane (or
# `tmux send-keys -t sim b`) to release the robot AFTER the WBC controller is up.
source "$HOME/demo/common.sh"; source "$HOME/demo/env_ros.sh"
source "$WBC/.venv_sim_sdk_py312/bin/activate"
export CYCLONEDDS_HOME="$HOME/cyclonedds-c/install"; export LD_LIBRARY_PATH="$CYCLONEDDS_HOME/lib:${LD_LIBRARY_PATH:-}"
export DISPLAY="$DEMO_DISPLAY" USE_G1_SDK=false MUJOCO_GL=egl PYOPENGL_PLATFORM=egl
# the viewer window runs on Xvfb with Mesa llvmpipe (software GL): by default one raster thread per core
[ -n "${LP_NUM_THREADS:-}" ] && export LP_NUM_THREADS
export OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=1 MKL_NUM_THREADS=1 NUMEXPR_NUM_THREADS=1
cd "$R/robocasa"
# SIM_CAMERAS=0: no camera render/publish at all (see sim_launch.py). Default 1 = stock behaviour (needed by VLA / camera snapshots).
if [ "${SIM_CAMERAS:-1}" = "0" ]; then ENTRY="$HOME/demo/sim_launch.py"; else ENTRY=robocasa/scripts/expose_sonic_direct_ros2_sensors.py; fi
exec $(pin "$CPUS_SIM") python "$ENTRY" \
  --layout 3 --style 8 --robot SonicG1 --grail-sample "$GRAIL_SAMPLE" --mid360-raycast-workers "$RAYCAST_WORKERS" ${SIM_RENDER_HZ:+--render-hz "$SIM_RENDER_HZ"}
