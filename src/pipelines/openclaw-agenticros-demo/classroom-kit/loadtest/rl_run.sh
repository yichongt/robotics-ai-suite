#!/usr/bin/env bash
# MicroDuck PPO training exactly as ~/UniLab/cmd.txt, with knobs for the load test:
#   RL_ENVS (4096) RL_ITERS (3000) RL_DEVICE (xpu|cpu) RL_CPUS (taskset list) RL_NICE RL_CPUWEIGHT RL_MEMMAX RL_THREADS
set -uo pipefail
export PATH="$HOME/.local/bin:$PATH"
cd "$HOME/UniLab"
source .venv/bin/activate
export HF_ENDPOINT=https://hf-mirror.com PYTHONUNBUFFERED=1
[ -n "${RL_THREADS:-}" ] && export OMP_NUM_THREADS="$RL_THREADS" MKL_NUM_THREADS="$RL_THREADS"
CMD=(uv run --no-sync train --algo ppo --sim mujoco --task microduck_velocity_flat
     algo.num_envs="${RL_ENVS:-4096}" algo.max_iterations="${RL_ITERS:-3000}" training.device="${RL_DEVICE:-xpu}" training.no_play=true)
[ -n "${RL_NICE:-}" ] && CMD=(nice -n "$RL_NICE" "${CMD[@]}")
[ "${RL_SCHED:-}" = "idle" ] && CMD=(chrt -i 0 "${CMD[@]}")   # SCHED_IDLE: runs only on otherwise idle CPU time
[ -n "${RL_CPUS:-}" ] && CMD=(taskset -c "$RL_CPUS" "${CMD[@]}")
SCOPE=()
if [ -n "${RL_MEMMAX:-}" ] || [ -n "${RL_CPUWEIGHT:-}" ] || [ -n "${RL_CPUQUOTA:-}" ]; then
  SCOPE=(systemd-run --user --scope --quiet)
  [ -n "${RL_MEMMAX:-}" ]    && SCOPE+=(-p "MemoryMax=$RL_MEMMAX" -p MemorySwapMax=0)
  [ -n "${RL_CPUWEIGHT:-}" ] && SCOPE+=(-p "CPUWeight=$RL_CPUWEIGHT")
  [ -n "${RL_CPUQUOTA:-}" ]  && SCOPE+=(-p "CPUQuota=$RL_CPUQUOTA")
  SCOPE+=(--)
fi
echo "[rl_run] ${SCOPE[*]:-} ${CMD[*]}"
exec "${SCOPE[@]}" "${CMD[@]}"
