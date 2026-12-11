#!/usr/bin/env bash
# One command for the instructor: is this machine's robot demo healthy, and if not, fix it.
#   ~/demo/health.sh           report only
#   ~/demo/health.sh --fix     report and apply the matching fix
# Exit: 0 healthy | 1 robot wedged against furniture (fix: unstick, no restart) | 2 lidar/TF dead (fix: full restart, ~1.5 min)
#       | 3 map_server not active = no /map, every plan fails with "Costmap timed out waiting for update" (fix: ensure_map.sh, instant)
# Known cause of 2: the simulator logs "simulator step error; re-sampling and continuing: FactorizeHessian: rank-deficient"
# (MuJoCo solver failure, ~once per 12 h of use, more likely when the robot pushes against furniture). The sim then resets its world and the
# Mid-360 publisher never comes back, so FAST-LIO and TF are lost. Upstream bug in the RoboCasa sensor bridge; only a restart recovers it.
H="$HOME/demo"
"$H/unstick.sh" --check; rc=$?
case "$rc" in
  0) if "$H/ensure_map.sh" --check; then echo "health: OK"; exit 0; fi
     echo "health: map_server is not active -> no /map; the planner fails with 'Costmap timed out waiting for update'"
     [ "$1" = "--fix" ] && { "$H/ensure_map.sh"; r=$?; [ $r -eq 0 ] && echo "health: OK (map restored)"; exit $r; }
     echo "  fix: ~/demo/health.sh --fix   (or ~/demo/ensure_map.sh)"; exit 3 ;;
  1) echo "health: robot is wedged against furniture (collision_monitor lock)"
     [ "$1" = "--fix" ] && { "$H/unstick.sh"; exit $?; }
     echo "  fix: ~/demo/health.sh --fix   (or ~/demo/unstick.sh)"; exit 1 ;;
  *) echo "health: no lidar / no TF -> sensors are dead, the demo must be restarted"
     if grep -q "step error" "$H/logs/sim.log" 2>/dev/null; then
       echo "  evidence: sim.log has '$(grep -m1 -A1 'step error' "$H/logs/sim.log" | tr '\n' ' ' | cut -c1-110)'"
     fi
     if [ "$1" = "--fix" ]; then
       echo "health: restarting the demo (about 1.5 min) ..."
       "$H/stop_all.sh"; sleep 3; "$H/start_all.sh"; exit $?
     fi
     echo "  fix: ~/demo/health.sh --fix   (= stop_all.sh + start_all.sh)"; exit 2 ;;
esac
