#!/usr/bin/env bash
source "$HOME/demo/common.sh"; source "$HOME/demo/env_ros.sh"
source "$WBC/.venv_sim_sdk_py312/bin/activate"
export CYCLONEDDS_HOME="$HOME/cyclonedds-c/install"; export LD_LIBRARY_PATH="$CYCLONEDDS_HOME/lib:${LD_LIBRARY_PATH:-}"
export USE_G1_SDK=false MUJOCO_GL=egl PYOPENGL_PLATFORM=egl OMP_NUM_THREADS=2
cd "$R/robocasa"; python "$HOME/class/dump_fixtures.py" 2>&1 | grep -E "DUMP_JSON|Error|Traceback|error"
