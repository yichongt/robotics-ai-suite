#!/usr/bin/env bash
# Bring up the whole navigation demo (agent stack must exist: OVMS container, openclaw-gateway service).
#   sim -> WBC -> release robot ('b') -> FAST-LIO -> Nav2 + relocalization -> rosbridge in the demo DDS domain
# CPU pinning via env, e.g.  CPUS_SIM=0-7 CPUS_WBC=14 CPUS_FASTLIO=12-13 ~/demo/start_all.sh
set -uo pipefail
source "$HOME/demo/common.sh"; source "$HOME/demo/env_ros.sh"
mkdir -p "$HOME/demo/logs"
step(){ echo; echo "=== [$(date +%T)] $*"; }
# -e DEMO_DISPLAY: a tmux server that outlives stop_all (it keeps the RL session) remembers the DEMO_DISPLAY of its first start in its global env; without this a demo
# restarted on another display (virtual :99 -> the real monitor) silently kept using the old one and the simulator died with "Failed to open display :99".
launch(){ local n=$1 s=$2; if tmux has-session -t "$n" 2>/dev/null; then echo "$n: already running"; else
  : > "$HOME/demo/logs/$n.log"   # truncate first: wait_for greps these logs, stale lines would be false positives
  tmux new-session -d -s "$n" -e DISPLAY="$DEMO_DISPLAY" -e DEMO_DISPLAY="$DEMO_DISPLAY" ${XAUTHORITY:+-e XAUTHORITY="$XAUTHORITY"} "bash -c '$HOME/demo/$s 2>&1 | tee $HOME/demo/logs/$n.log'"; echo "$n: started ($s)"; fi; }
wait_for(){ local d=$1 to=$2; shift 2; local t=0; until "$@" >/dev/null 2>&1; do sleep 2; t=$((t+2));
  if [ "$t" -ge "$to" ]; then echo "TIMEOUT (${to}s) waiting for: $d"; return 1; fi; done; echo "ok: $d (${t}s)"; }
# --no-daemon: the ros2 daemon keeps topics of already-killed nodes for a while (false positives)
has_topic(){ ros2 topic list --no-daemon 2>/dev/null | grep -qx "$1"; }
fail(){ echo "FAILED: $*"; exit 1; }

step "agent stack"
# A terminal opened inside the desktop session inherits an old `systemd --user` (started before this user was added to the docker group by
# base_install.sh), so it can lack the group although the user is a member (ssh logins have it). Fall back to `sg docker`, no password needed.
dk(){ if docker info >/dev/null 2>&1; then docker "$@"; else sg docker -c "docker $(printf '%q ' "$@")"; fi; }
dk ps --format '{{.Names}}' | grep -qx ovms-qwen3-vl || dk start ovms-qwen3-vl >/dev/null || fail "OVMS container (docker permission? run: sg docker -c 'docker ps')"
wait_for "OVMS model AVAILABLE" 300 bash -c "curl -s --noproxy '*' -m 5 http://127.0.0.1:8000/v1/config | grep -q AVAILABLE" || fail "OVMS"
systemctl --user is-active openclaw-gateway >/dev/null || systemctl --user start openclaw-gateway
wait_for "gateway active" 60 systemctl --user is-active openclaw-gateway || fail "gateway"

step "virtual display"; "$HOME/demo/start_xvfb.sh" || fail xvfb

step "RoboCasa simulator"
launch sim start_sim.sh
wait_for "/robocasa/odom_gt published" 300 has_topic /robocasa/odom_gt || fail "sim did not come up (see ~/demo/logs/sim.log)"

step "WBC controller (NPU)"
launch wbc start_wbc.sh
wait_for "WBC control loop running" 900 grep -q "Loop timing" "$HOME/demo/logs/wbc.log" || fail "WBC (see ~/demo/logs/wbc.log)"

step "release robot (sim hotkey 'b')"
sleep 3; tmux send-keys -t sim b
wait_for "robot standing (odom z>0.7)" 60 bash -c 'timeout 6 ros2 topic echo /robocasa/odom_gt --once --field pose.pose.position.z 2>/dev/null | awk "{exit !(\$1>0.7)}"' || fail "robot not standing"

step "FAST-LIO odometry"
launch fastlio start_fastlio.sh
wait_for "/Odometry published" 120 has_topic /Odometry || fail fastlio

step "Nav2 + relocalization"
launch nav start_nav.sh
sleep 8
"$HOME/demo/init_pose.sh" || fail "relocalization/Nav2"

step "RViz (RVIZ=1: map view for students)"
if [ "${RVIZ:-0}" = "1" ]; then launch rviz start_rviz.sh; else echo "RViz off (RVIZ=1 to start it)"; fi

step "navigation warm-up (first goal after a start often aborts)"
"$HOME/demo/warmup.sh" || true

step "rosbridge in DDS domain $ROS_DOMAIN_ID"
P=$(pgrep -f "[r]osbridge_websocket" | head -1)
# a rosbridge that listens on all interfaces (stock config, no auth) is stale: restart it through the stack script, which now binds loopback only
if [ -n "$P" ] && tr '\0' '\n' < "/proc/$P/environ" | grep -qx "ROS_DOMAIN_ID=$ROS_DOMAIN_ID" && ! ss -ltn 2>/dev/null | grep -qE '(0\.0\.0\.0|\[::\]|\*):9090'; then echo "rosbridge already in domain $ROS_DOMAIN_ID (loopback only)"
else
  export PATH="$HOME/.npm-global/bin:$PATH" NO_PROXY=127.0.0.1,localhost
  ( cd "$HOME/openclaw-agenticros-demo/agenticros" && ROSBRIDGE_ADDRESS="${ROSBRIDGE_ADDRESS:-127.0.0.1}" ./scripts/start_openclaw_agenticros_stack.sh >"$HOME/demo/logs/stack.log" 2>&1 ) || fail "stack script (see ~/demo/logs/stack.log)"
fi

step "summary"
ros2 action info /navigate_to_pose 2>/dev/null | head -4
for n in bt_navigator planner_server controller_server; do printf "%s: " $n; timeout 5 ros2 lifecycle get /$n 2>&1 | grep -vE "WARN" | head -1; done
GP=$(python3 -c "import json,os;print(json.load(open(os.path.expanduser('~/.openclaw/openclaw.json'))).get('gateway',{}).get('port',18789))" 2>/dev/null || echo 18789)
echo "DEMO_UP  (web UI: http://$(hostname -I | awk '{print $1}'):$GP/  -> 'openclaw dashboard --no-open' prints the tokenized URL)"
