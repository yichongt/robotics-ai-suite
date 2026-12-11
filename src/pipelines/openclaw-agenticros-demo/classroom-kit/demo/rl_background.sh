#!/usr/bin/env bash
# Run the UniLab MicroDuck PPO training (~/UniLab/cmd.txt) in the BACKGROUND next to the running navigation demo.
# The profile depends on whether the simulator cameras run (nothing consumes them without VLA / camera snapshots):
#  * cameras OFF (start the demo with SIM_CAMERAS=0): NO pinning, NO iGPU cap - RL just runs (RL on XPU, 2048 envs).
#      measured: sim RTF 0.98, lidar 9.8 Hz, RL 2.08 s/iter, LLM decode 14.4 tok/s   (demo alone: 1.0 / 10.0 / - / 17.5)
#  * cameras ON  : S2 CPU partition + iGPU max-freq cap + RL on E-cores 8-11.
#      sim 0-7 | nav/agent/ovms-host 0-3 | FAST-LIO 12-13 | WBC 14 (+ctrl thread 15) | RL 8-11 | iGPU capped at $GPU_CAP MHz
#      measured: sim RTF 0.94, camera 4.7 Hz, lidar 9.4 Hz, RL 2.5 s/iter, LLM decode 11.6 tok/s (the price of the cap)
#   Every start = a NEW run from step 0 (no resume); 2000 iterations by default, then the training ends and the tmux session closes by itself.
#   usage: rl_background.sh start|stop|status      env: RL_ENVS=2048 RL_ITERS=2000 GPU_CAP=900
GT=/sys/class/drm/card1/device/tile0/gt0/freq0/max_freq
cams_off(){ sed 's/\x1b\[[0-9;]*m//g' ~/demo/logs/sim.log 2>/dev/null | grep -q "cameras DISABLED"; }
case "${1:-status}" in
start)
  tmux has-session -t rl 2>/dev/null && { echo "RL already running (tmux a -t rl)"; exit 0; }
  RLCPUS=""; rm -f /tmp/igpu_max_freq.orig
  if cams_off; then
    echo "simulator cameras are OFF -> profile: no pinning, no iGPU cap"
  else
    echo "simulator cameras are ON -> profile: S2 pinning + iGPU cap (tip: restart the demo with SIM_CAMERAS=0 for a much lighter load if nothing needs the cameras)"
    python3 ~/loadtest/pin.py S2 >/dev/null && echo "S2 pinning applied to the running demo"; RLCPUS=8-11
    cat "$GT" > /tmp/igpu_max_freq.orig 2>/dev/null; echo "${GPU_CAP:-900}" | sudo -n tee "$GT" >/dev/null && echo "iGPU max freq -> ${GPU_CAP:-900} MHz (was $(cat /tmp/igpu_max_freq.orig))"
  fi
  : > ~/demo/logs/rl.log
  tmux new-session -d -s rl "bash -c 'RL_ENVS=${RL_ENVS:-2048} RL_ITERS=${RL_ITERS:-2000} RL_DEVICE=xpu RL_CPUS=$RLCPUS RL_MEMMAX=8G bash ~/loadtest/rl_run.sh 2>&1 | tee ~/demo/logs/rl.log'"
  echo "RL started: tmux a -t rl   |   $0 status" ;;
stop)
  # graceful first: SIGINT lets PyTorch/XPU shut down cleanly (up to 30 s). A hard kill in the middle of a GPU job caused an Xe compute-engine
  # reset ("Timedout job ... in python", seen once in the kernel log); with a monitor attached that can disturb the desktop.
  for p in $(pgrep -f "[t]rain --algo ppo"); do kill -INT "$p" 2>/dev/null; done
  for i in $(seq 1 30); do pgrep -f "[t]rain --algo ppo" >/dev/null || break; sleep 1; done
  tmux kill-session -t rl 2>/dev/null
  for p in $(pgrep -f "[t]rain --algo ppo"); do kill "$p" 2>/dev/null; done; sleep 3
  for p in $(pgrep -f "[t]rain --algo ppo"); do kill -9 "$p" 2>/dev/null; done
  if [ -f /tmp/igpu_max_freq.orig ]; then O=$(cat /tmp/igpu_max_freq.orig); echo "$O" | sudo -n tee "$GT" >/dev/null && echo "iGPU max freq restored to $O MHz"; rm -f /tmp/igpu_max_freq.orig; fi
  python3 ~/loadtest/pin.py reset >/dev/null && echo "demo pinning reset" ;;
status)
  tmux has-session -t rl 2>/dev/null && echo "RL: running" || echo "RL: not running"
  echo "iGPU max freq: $(sudo -n cat $GT) MHz"
  sed 's/\x1b\[[0-9;]*m//g' ~/demo/logs/rl.log 2>/dev/null | grep -E "Learning iteration|Iteration time|ETA" | tail -3 ;;
esac
