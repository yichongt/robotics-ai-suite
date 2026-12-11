# Shared settings. Override any of them from the environment, e.g.  CPUS_SIM=0-7 ~/demo/start_all.sh
export DEMO_DIR="$HOME/demo"
export R="$HOME/02.robocasa"
export WBC="$R/frameworks.robotics.embodied-intelligence.gr00t-wbc"
export DISPLAY_NUM="${DISPLAY_NUM:-99}"
# Display for the MuJoCo viewer and RViz: from a desktop terminal $DISPLAY is the real screen (students watch it); over ssh it is empty -> virtual Xvfb.
export DEMO_DISPLAY="${DEMO_DISPLAY:-${DISPLAY:-:$DISPLAY_NUM}}"
export GRAIL_SAMPLE="${GRAIL_SAMPLE:-pickup_table__apple_0__000}"
export RAYCAST_WORKERS="${RAYCAST_WORKERS:-8}"
# Headless box: nobody watches the Xvfb viewer, so render it at 2 Hz with 2 llvmpipe threads (measured: -6 W package power, sim RTF
# 0.67 -> 0.83 under RL load). Camera/lidar sensors are unaffected. Override for VNC viewing: SIM_RENDER_HZ=20 LP_NUM_THREADS=10
export SIM_RENDER_HZ="${SIM_RENDER_HZ:-2}" LP_NUM_THREADS="${LP_NUM_THREADS:-2}"
# CPU pinning (taskset -c LIST); empty = unpinned. WBC default follows the pipeline guide (RT core 14).
CPUS_SIM="${CPUS_SIM:-}"; CPUS_WBC="${CPUS_WBC:-14}"; CPUS_FASTLIO="${CPUS_FASTLIO:-}"
CPUS_NAV="${CPUS_NAV:-}"; CPUS_ROSBRIDGE="${CPUS_ROSBRIDGE:-}"
pin(){ if [ -n "${1:-}" ]; then echo "taskset -c $1"; fi; }

# optional per-run overrides written by the load test (SIM_RENDER_HZ, LP_NUM_THREADS, RAYCAST_WORKERS, ...)
[ -f "$HOME/demo/knobs.env" ] && source "$HOME/demo/knobs.env"
