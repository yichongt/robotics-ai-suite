#!/usr/bin/env bash
# Virtual X display for the MuJoCo viewer (no desktop session on this box).
source "$HOME/demo/common.sh"
[ "$DEMO_DISPLAY" != ":$DISPLAY_NUM" ] && { echo "using the real display $DEMO_DISPLAY (no Xvfb)"; exit 0; }
pgrep -f "Xvfb :$DISPLAY_NUM" >/dev/null && { echo "Xvfb :$DISPLAY_NUM already running"; exit 0; }
setsid nohup Xvfb ":$DISPLAY_NUM" -screen 0 1280x720x24 +extension GLX +render -noreset > /tmp/xvfb.log 2>&1 &
sleep 1; pgrep -f "Xvfb :$DISPLAY_NUM" >/dev/null && echo "Xvfb :$DISPLAY_NUM started" || { echo "Xvfb failed"; cat /tmp/xvfb.log; exit 1; }
