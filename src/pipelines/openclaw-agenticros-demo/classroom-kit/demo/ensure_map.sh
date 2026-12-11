#!/usr/bin/env bash
# Make sure Nav2's map_server is ACTIVE.  usage: ensure_map.sh [--check]   (exit 0 = active)
# Seen once: lifecycle_manager_map stopped after "Configuring map_server", the node stayed `inactive` and never published /map. The global
# costmap then stayed a default 5x5 m window ("Can't update static costmap layer, no map received", "Sensor origin ... is out of map bounds
# (0,0) to (4.98,4.98)") and EVERY plan failed with "Costmap timed out waiting for update" although all other Nav2 nodes were active.
source "$HOME/demo/env_ros.sh" >/dev/null 2>&1
st(){ timeout 8 ros2 lifecycle get /map_server 2>&1 | grep -oE "(unconfigured|inactive|active|finalized)" | head -1; }
if [ "${1:-}" = "--check" ]; then [ "$(st)" = active ]; exit $?; fi
for i in 1 2 3; do
  s=$(st)
  case "$s" in
    active)       echo "map_server: active"; exit 0 ;;
    unconfigured) echo "map_server unconfigured -> configure"; timeout 30 ros2 lifecycle set /map_server configure >/dev/null 2>&1 ;;
    inactive)     echo "map_server inactive -> activate";      timeout 30 ros2 lifecycle set /map_server activate  >/dev/null 2>&1 ;;
    *)            echo "map_server state '${s:-unknown}' (not up yet?)"; sleep 3 ;;
  esac
  sleep 2
done
[ "$(st)" = active ] && { echo "map_server: active"; exit 0; }
echo "map_server: could NOT be activated"; exit 1
