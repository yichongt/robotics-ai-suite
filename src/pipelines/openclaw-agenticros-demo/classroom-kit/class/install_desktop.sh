#!/usr/bin/env bash
# Runs ON the machine as the user who sits in front of it: puts double-click icons on the desktop for students who do not know the command line.
# Safe to run again (it rewrites the same files). Needs ~/class/btn.sh. A student never has to open a terminal.
#   Desktop:        ① 开机  ② 打开聊天  ③ 换下一组  ④ 出问题了  ⑤ 关机  ⑥ 开始训练  ⑦ 看训练结果   + 使用说明.txt + 厨房平面图.png
#   Desktop/老师工具: 只启动机器人 / 只停止机器人 / 重新开始训练 / 停止训练
set -uo pipefail
D="$HOME/Desktop"; T="$D/老师工具"
[ -x "$HOME/class/btn.sh" ] || { echo "no ~/class/btn.sh"; exit 1; }
mkdir -p "$D" "$T"
# Chrome shows a first-run "Welcome" dialog to a new user and opens no window until it is clicked away: mark the first run as done (per user)
if command -v google-chrome >/dev/null 2>&1; then mkdir -p "$HOME/.config/google-chrome" && touch "$HOME/.config/google-chrome/First Run"; fi
# a desktop session bus is needed for `gio set ... trusted`; over ssh it is the user bus of the lingering user manager
[ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ] || { [ -S "/run/user/$(id -u)/bus" ] && export DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$(id -u)/bus"; }
mk(){  # dir file name comment icon action
  local f="$1/$2.desktop"
  cat > "$f" <<EOF
[Desktop Entry]
Type=Application
Version=1.0
Name=$3
Comment=$4
Exec=bash -lc "$HOME/class/btn.sh $6"
Icon=$5
Terminal=true
Categories=Utility;
EOF
  chmod +x "$f"
  gio set "$f" metadata::trusted true 2>/dev/null || echo "  (could not mark $2 as trusted automatically: right-click it once and choose 'Allow Launching')"
}
mk "$D" 01-start "① 开机"       "启动机器人和聊天页面（大约 2～4 分钟）" system-run          start
mk "$D" 02-chat  "② 打开聊天"   "打开和机器人说话的聊天页面"                         internet-chat       chat
mk "$D" 03-next  "③ 换下一组"   "机器人回到出发点，忘掉教过的地点，清空聊天记录"             view-refresh        next
mk "$D" 04-fix   "④ 出问题了"   "检查机器人并自动修复"                               dialog-warning      fix
mk "$D" 05-stop  "⑤ 关机"       "停止机器人（后台训练不受影响）"                     system-shutdown     stop
mk "$D" 06-train   "⑥ 开始训练"   "让机器人从零开始学走路（在后台一直训练，关掉窗口也不会停）" applications-science  train
mk "$D" 07-results "⑦ 看训练结果" "选一个训练步数，看机器人那时候走路的视频"                 video-x-generic       results
mk "$T" t1-robot-start "只启动机器人"   "只启动机器人（不开后台训练、不打开聊天）" media-playback-start  robot-start
mk "$T" t2-robot-stop  "只停止机器人"   "关掉机器人和仿真（后台训练不受影响）"       media-playback-stop   robot-stop
rm -f "$T/t3-rl-start.desktop"   # old name of the restart icon
mk "$T" t3-rl-restart  "重新开始训练"   "停掉正在跑的训练，再从第 0 步重新开始"           view-refresh          rl-restart
mk "$T" t4-rl-stop     "停止训练"       "温和地停止后台强化学习训练（最多等 30 秒）"     process-stop          rl-stop
# the kitchen floor plan for the students (facility names + 0.5 m grid, NO answers): double-click opens it in the image viewer
[ -f "$HOME/class/plan_student.png" ] && cp -f "$HOME/class/plan_student.png" "$D/厨房平面图.png" || echo "  (no ~/class/plan_student.png, floor plan not copied)"
cat > "$D/使用说明.txt" <<'EOF'
教机器人认路 —— 桌面图标怎么用（不需要打命令）

上课开始：  双击 ① 开机   → 等 2～4 分钟，屏幕上会出现仿真厨房、地图窗口和聊天页面
和机器人说话： 在聊天页面里输入（看任务卡）；聊天页面不小心关了，双击 ② 打开聊天
换下一组同学： 双击 ③ 换下一组（机器人回到出发点、忘掉上一组教的地点、清空聊天记录；后台训练不受影响）。聊天页面如果还显示旧对话，按 F5 刷新
让机器人学走路： 双击 ⑥ 开始训练 → 会弹出一个窗口显示训练过程。这个窗口可以最小化，也可以直接关掉，
              训练会在后台一直进行，到 2000 步自己结束。想再看训练画面，再双击一次 ⑥ 就行（不会重新开始）。
看训练效果：  双击 ⑦ 看训练结果 → 输入想看的步数（第 0 步是什么都没学的样子），等大约 1 分钟，会在浏览器里播放视频。
打字：        电脑默认是中文拼音输入法。打 x=、数字之前先按一下 Shift 切到英文，打完再按 Shift 切回中文；Windows 键+空格 可以切换输入法。
看地图：      双击 厨房平面图，可以看到冰箱、水池等在哪里（每一格是 0.5 米）
机器人不动了 / 画面不对： 双击 ④ 出问题了，等它说完；还不行就叫老师
下课：        双击 ⑤ 关机

每个图标打开的黑色窗口里会用中文告诉你正在做什么，做完以后按回车键关闭它。
老师工具文件夹里是单独启动/停止机器人和后台训练的图标。
EOF
echo "desktop icons installed in $D:"; ls "$D" "$T" | sed 's/^/  /'
for f in "$D"/*.desktop "$T"/*.desktop; do
  v=$(gio info -a metadata::trusted "$f" 2>/dev/null | grep -o "metadata::trusted: .*"); echo "  $(basename "$f"): ${v:-trusted flag NOT set}"
done | head -12
command -v desktop-file-validate >/dev/null && for f in "$D"/*.desktop "$T"/*.desktop; do desktop-file-validate "$f" 2>&1 | grep -v "hint:" | head -2; done
echo DESKTOP_OK
