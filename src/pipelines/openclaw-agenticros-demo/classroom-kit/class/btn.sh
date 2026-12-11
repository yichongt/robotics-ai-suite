#!/usr/bin/env bash
# The one script behind the desktop icons (double-click). Friendly Chinese messages, plain-language failures, and it ALWAYS waits for Enter at the
# end (when run from a terminal) so the window does not vanish. Actions:
#   start   开机: robot + chat page (NOT the training)       chat     only open the chat page
#   next    换下一组: robot back home, forget places, clear the chat (does NOT touch the RL training)
#   fix     出问题了: health check and automatic repair      stop     关机: stop the robot (a running training keeps going)
#   train   开始训练: start the RL training from step 0 in the background (tmux session `rl`) and WATCH it read-only in this window; closing the
#           window never stops the training. Default 2000 iterations, then it ends by itself.   results  看训练结果: pick a saved step, render, play
# teacher tools:  robot-start  robot-stop  rl-restart  rl-stop
H="$HOME/demo"; C="$HOME/class"; LOGS="$H/logs"
export PATH="$HOME/.npm-global/bin:/usr/local/lib/nodejs/node-v22.22.3-linux-x64/bin:$HOME/.local/bin:$PATH"
# A terminal opened by double-click does not always carry the desktop's display variables. Without DISPLAY, start_all.sh silently falls back to the
# invisible virtual display :99 and the students would see nothing on the monitor -> take them from the logged-in desktop session (user manager).
if [ -z "${DISPLAY:-}" ] || [ -z "${XAUTHORITY:-}" ]; then
  while IFS='=' read -r k v; do case "$k" in DISPLAY|WAYLAND_DISPLAY|XAUTHORITY) [ -z "${!k:-}" ] && export "$k=$v" ;; esac; done < <(systemctl --user show-environment 2>/dev/null)
fi
[ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ] || { [ -S "/run/user/$(id -u)/bus" ] && export DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$(id -u)/bus"; }
say(){ echo "$*"; }
bar(){ echo; echo "────────────────────────────────────────"; }
wait_enter(){ if [ -t 0 ]; then echo; read -rp "按回车键关闭这个窗口 " _; fi; }
need(){ [ -x "$1" ] || { say "找不到 $1，这台机器还没装好，请叫老师。"; wait_enter; exit 1; }; }
# translate the technical step names of start_all.sh into something a student can follow
zh(){ case "$1" in
  "agent stack"*) echo "启动语言模型" ;; "virtual display"*) echo "准备显示" ;; "RoboCasa simulator"*) echo "启动仿真厨房" ;;
  "WBC controller"*) echo "启动机器人身体控制（第一次会慢一些）" ;; "release robot"*) echo "让机器人站起来" ;; "FAST-LIO"*) echo "启动定位" ;;
  "Nav2"*) echo "启动导航和地图" ;; "RViz"*) echo "打开地图窗口" ;; "navigation warm-up"*) echo "导航预热" ;;
  "rosbridge"*) echo "连接聊天和机器人" ;; "summary"*) echo "检查" ;; *) echo "$1" ;; esac; }
robot_up(){ tmux has-session -t sim 2>/dev/null && tmux has-session -t nav 2>/dev/null; }

do_robot_start(){
  need "$H/start_all.sh"
  if [ -z "${DISPLAY:-}" ] && [ -z "${DEMO_DISPLAY:-}" ]; then say "找不到屏幕：电脑的桌面好像没有登录。请先在屏幕上登录桌面，再点一次。"; return 1; fi
  # a desktop with no monitor attached has no display modes at all: the simulator window would be invisible and RViz crashes when it starts
  if [ -z "${DEMO_DISPLAY:-}" ] && [ -z "${BTN_ALLOW_NO_MONITOR:-}" ] && command -v xrandr >/dev/null 2>&1; then
    nm=$(xrandr --listmonitors 2>/dev/null | sed -n 's/^Monitors: *//p')
    if [ "${nm:-1}" = "0" ]; then say "没有检测到显示器。请检查显示器的线有没有插好、显示器有没有开机，然后再点一次。"; return 1; fi
  fi
  # a demo left running on the invisible virtual display (e.g. started by the installer or over ssh) must be moved to the screen in front of the student
  local cur want; cur=$(tmux show-environment -t sim DISPLAY 2>/dev/null | sed -n 's/^DISPLAY=//p' | sed 's/\.[0-9]*$//')
  want=$(echo "${DEMO_DISPLAY:-${DISPLAY:-}}" | sed 's/\.[0-9]*$//')
  if robot_up && [ -n "$cur" ] && [ -n "$want" ] && [ "$cur" != "$want" ]; then
    say "机器人之前是在看不见的屏幕上运行的，正在重新启动，让画面出现在你面前的屏幕上……"; "$H/stop_all.sh" >/dev/null 2>&1; sleep 3
  fi
  if robot_up && "$H/health.sh" >/dev/null 2>&1; then say "机器人已经在运行，不需要再开机。"; return 0; fi
  say "正在启动机器人，大约 2～4 分钟，请不要关闭这个窗口。"; mkdir -p "$LOGS"; local LOG="$LOGS/btn_start.log"; : > "$LOG"
  ( "$H/start_all.sh" > "$LOG" 2>&1; echo "START_ALL_EXIT=$?" >> "$LOG" ) & local bg=$! seen="" t0=$(date +%s) step
  while kill -0 "$bg" 2>/dev/null; do
    step=$(grep -E '^=== \[' "$LOG" | tail -1 | sed -E 's/^=== \[[0-9:]+\] //')
    if [ -n "$step" ] && [ "$step" != "$seen" ]; then say "  [$(( $(date +%s) - t0 )) 秒] $(zh "$step")"; seen="$step"; fi
    sleep 3
  done
  if grep -q DEMO_UP "$LOG"; then
    say "✔ 机器人已经启动。"
    tmux has-session -t rviz 2>/dev/null || say "  （注意：地图窗口没有打开。请叫老师，或者点〖关机〗再点〖开机〗。）"
    return 0
  fi
  say "✘ 启动没有成功。请点桌面上的〖出问题了〗，如果还不行就叫老师。（记录文件：$LOG）"; return 1
}
# ---- background RL training (UniLab MicroDuck PPO), independent of the robot ------------------------------------------------------------------
UL="$HOME/UniLab"; RLRUNS="$UL/logs/rsl_rl_ppo/MicroduckVelocityFlat"; ITERS="${RL_ITERS:-2000}"
rl_up(){ tmux has-session -t rl 2>/dev/null; }
latest_run(){ local d; for d in $(ls -1d "$RLRUNS"/*/ 2>/dev/null | sort -r); do [ -f "${d}model_0.pt" ] && { basename "$d"; return; }; done; }   # newest run that already saved step 0
rl_steps(){ ls "$RLRUNS/$1" 2>/dev/null | sed -n 's/^model_\([0-9][0-9]*\)\.pt$/\1/p' | sort -n; }
rl_progress(){ sed 's/\x1b\[[0-9;]*m//g' "$LOGS/rl.log" 2>/dev/null | grep -oE "Learning iteration [0-9]+/[0-9]+" | tail -1; }
do_train(){
  if [ ! -d "$UL" ]; then say "这台机器没有安装强化学习训练，请叫老师。"; return 1; fi
  need "$H/rl_background.sh"
  if rl_up; then
    say "训练已经在后台进行中（$(rl_progress)）。下面是它现在的实时画面。"
  else
    say "正在从第 0 步开始训练，一共 $ITERS 步。开头要准备一会儿，请稍等……"
    mkdir -p "$LOGS"; RL_ITERS="$ITERS" "$H/rl_background.sh" start >/dev/null 2>&1; sleep 2
    rl_up || { say "✘ 训练没有启动成功，请叫老师。（记录文件：$LOGS/rl.log）"; return 1; }
  fi
  bar
  say "【小提示】这个窗口只是用来“看”训练的画面（只能看，不会被你误操作）："
  say "  · 可以把窗口最小化，也可以直接关掉：训练会继续在后台跑，直到 $ITERS 步结束。"
  say "  · 想再看训练画面：重新双击〖⑥ 开始训练〗（不会重新开始）。"
  say "  · 训练过程中，随时可以点〖⑦ 看训练结果〗看机器人学得怎么样了。"
  # the tips above are hidden while the training screen is shown -> keep the most important one in the bottom bar of the window
  tmux set-option -t rl status on \; set-option -t rl status-left-length 120 \; set-option -t rl status-left "【训练在后台运行】可以最小化，也可以直接关掉这个窗口，训练不会停止。 " \; set-option -t rl status-right "" \; set-option -t rl window-status-format "" \; set-option -t rl window-status-current-format "" 2>/dev/null
  bar; sleep 4
  if [ -t 0 ]; then tmux attach-session -r -t rl 2>/dev/null; fi
  bar
  if rl_up; then say "（已经退出观看。训练还在后台继续：$(rl_progress)）"
  else say "✔ 训练结束了。请点〖⑦ 看训练结果〗，看看机器人学到了什么。"; fi
}
render_step(){   # run step -> UniLab writes play_video.mp4 into the run directory (the same name every time), so keep one copy per step
  local run="$1" n="$2" out="$RLRUNS/$1"; mkdir -p "$LOGS"; rm -f "$out/play_video.mp4"
  ( cd "$UL" && source .venv/bin/activate && export HF_ENDPOINT=https://hf-mirror.com PYTHONUNBUFFERED=1 MUJOCO_GL=egl
    uv run --extra mujoco --extra microduck --no-sync eval --algo ppo --sim mujoco --task microduck_velocity_flat --load-run "$run" --render-mode record \
      training.device=xpu training.play_env_num=6 training.play_steps=600 training.render_spacing=0.4 training.cam_distance=3 training.cam_elevation=-25 \
      'training.cam_lookat=[0.2,0.2,0.08]' algo.checkpoint="$n" ) > "$LOGS/rl_render.log" 2>&1 || return 1
  [ -s "$out/play_video.mp4" ] || return 1
  cp -f "$out/play_video.mp4" "$out/play_video_step$n.mp4"
  printf '<!doctype html><meta charset=utf-8><title>训练到第 %s 步</title><body style="margin:0;background:#111;color:#eee;font:20px sans-serif;text-align:center"><p>训练到第 %s 步时，机器人走路的样子（自动循环播放）</p><video src="play_video_step%s.mp4" autoplay loop muted controls style="max-width:100%%;max-height:88vh"></video></body>' "$n" "$n" "$n" > "$out/view_step$n.html"
}
play_page(){   # open the page with the browser that really works on this machine (open_url.sh: default browser, no snap stub when snapd is down, Chrome without first-run dialog)
  "$C/open_url.sh" "file://$1" >/dev/null 2>&1 || say "（没能自动打开浏览器，请叫老师。页面文件：$1）"
}
do_results(){
  if [ ! -d "$UL" ]; then say "这台机器没有安装强化学习训练，请叫老师。"; return 1; fi
  local run steps latest n page
  run=$(latest_run); if [ -z "$run" ]; then say "还没有训练结果。请先点〖⑥ 开始训练〗，过一会儿再来。"; return 1; fi
  while true; do
    steps=$(rl_steps "$run"); latest=$(echo "$steps" | tail -1)
    say "这次训练已经保存了这些步数的结果（第 0 步 = 还什么都没学的样子）："; say "   $(echo $steps | tr '\n' ' ')"
    rl_up && say "（训练还在进行，$(rl_progress)；过一会儿会有更多步数。制作视频时电脑会稍微变慢。）"
    if [ -n "${RESULT_STEP:-}" ]; then n="$RESULT_STEP"
    elif [ -t 0 ]; then echo; read -rp "想看第几步的结果？输入数字后回车（直接回车 = 最新的第 $latest 步，输入 q 退出）：" n
    else n="$latest"; fi
    [ -z "$n" ] && n="$latest"
    case "$n" in q|Q) break ;; esac
    if ! echo "$steps" | grep -qx "$n"; then say "没有第 $n 步的结果，请从上面的数字里选一个。"; [ -n "${RESULT_STEP:-}" ] || ! [ -t 0 ] && return 1; continue; fi
    page="$RLRUNS/$run/view_step$n.html"
    if [ ! -f "$page" ] || [ ! -s "$RLRUNS/$run/play_video_step$n.mp4" ]; then
      say "正在制作第 $n 步的视频，大约需要 1 分钟，请稍等……"
      render_step "$run" "$n" || { say "✘ 视频没有做出来。请叫老师。（记录文件：$LOGS/rl_render.log）"; return 1; }
    fi
    play_page "$page"; say "✔ 视频已经在浏览器里打开了。（文件：$RLRUNS/$run/play_video_step$n.mp4）"
    { [ -n "${RESULT_STEP:-}" ] || ! [ -t 0 ]; } && break
  done
}
do_chat(){ need "$C/dashboard_url.sh"; "$C/dashboard_url.sh" --open >/dev/null 2>&1; say "聊天页面已经在浏览器里打开。如果没有出现，请叫老师。"; }

case "${1:-}" in
  start)
    bar; say "【开机】启动机器人 + 聊天页面"; bar
    do_robot_start; rc=$?
    if [ $rc -eq 0 ]; then do_chat; bar; say "全部完成！请在聊天页面里和机器人说话。想让机器人同时学走路，请再双击〖⑥ 开始训练〗。"; fi ;;
  chat) bar; do_chat ;;
  next)
    bar; say "【换下一组】机器人回到出发点，忘掉上一组教过的地点，清空聊天记录（后台训练不受影响）"; bar; need "$C/class_reset.sh"
    out=$("$C/class_reset.sh" 2>&1); echo "$out" | grep -E "forgetting|place book empty|chat cleared|back to home|WARNING|health" | sed 's/^/  /'
    if echo "$out" | grep -q "SUCCEEDED"; then bar; say "✔ 好了。聊天记录已经清空。如果聊天页面里还能看到上一组的对话，请按键盘上的 F5 刷新一下页面。"; echo "$out" | grep -q "chat NOT cleared" && say "（注意：聊天记录没有清空成功，请在聊天页面里手动点“新会话”。）"; else bar; say "机器人没能回到出发点。请再点一次〖换下一组〗，还不行就点〖出问题了〗。"; fi ;;
  fix)
    bar; say "【出问题了】检查机器人并自动修复"; bar; need "$H/health.sh"
    out=$("$H/health.sh" --fix 2>&1); echo "$out" | sed 's/^/  /' | tail -12
    if "$H/health.sh" >/dev/null 2>&1; then bar; say "✔ 现在一切正常。请回到聊天页面再试一次。"; else bar; say "还是不太对。请叫老师，或者点〖关机〗再点〖开机〗重新来一遍。"; fi ;;
  stop)
    bar; say "【关机】停止机器人"; bar
    [ -x "$H/stop_all.sh" ] && "$H/stop_all.sh" >/dev/null 2>&1 && say "  机器人已停止"
    if rl_up; then say "  （后台训练没有停，它会继续，到 $ITERS 步自己结束。现在就想停掉请叫老师。）"; fi
    bar; say "✔ 已经关机。要再用请点〖开机〗。" ;;
  robot-start) bar; say "【老师工具】只启动机器人"; bar; do_robot_start ;;
  robot-stop)  bar; say "【老师工具】只停止机器人"; bar; "$H/stop_all.sh" >/dev/null 2>&1; say "✔ 机器人已停止" ;;
  train)       bar; say "【开始训练】机器人学走路（强化学习）"; bar; do_train ;;
  results)     bar; say "【看训练结果】"; bar; do_results ;;
  rl-restart)  bar; say "【老师工具】重新开始训练（先停掉正在跑的，再从第 0 步开始）"; bar
               if rl_up; then say "  正在停止当前训练（最多等 30 秒）……"; "$H/rl_background.sh" stop >/dev/null 2>&1; fi; do_train ;;
  rl-stop)     bar; say "【老师工具】停止后台训练（温和停止，最多等 30 秒）"; bar; "$H/rl_background.sh" stop 2>&1 | sed 's/^/  /'; say "✔ 完成" ;;
  *) say "用法: btn.sh start|chat|next|fix|stop|train|results|robot-start|robot-stop|rl-restart|rl-stop"; exit 2 ;;
esac
wait_enter
