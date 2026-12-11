#!/usr/bin/env bash
# Classroom mode.  usage: class_mode.sh on|off|status   (then restart the demo: ~/demo/stop_all.sh; ~/demo/start_all.sh)
#  on : Chinese classroom prompt; ONLY remember_place/go_route/list_places (typed coordinates go through them too: every target is safety-checked in code) (the other 12 tool schemas + the default persona files SOUL/IDENTITY/
#       TOOLS/USER/HEARTBEAT are blanked, the stock per-turn announcement protocol is replaced by the classroom rules, the robot context is off, temperature 0.1: they made up most of the 9k prompt tokens and distract the 8B model); sim cameras OFF; strict Nav2 planner;
#       light RViz for the students' screen.
W="$HOME/openclaw-workspace"; K="$HOME/demo/knobs.env"; C="$HOME/.openclaw/openclaw.json"; STASH="$HOME/openclaw-workspace-class-stash"; touch "$K"
setknob(){ grep -v -E "$1" "$K" > "$K.tmp"; cat "$K.tmp" > "$K"; shift; for l in "$@"; do echo "$l" >> "$K"; done; rm -f "$K.tmp"; }
restart_gw(){ export PATH="$HOME/.npm-global/bin:$PATH"; openclaw gateway restart >/dev/null 2>&1 || openclaw gateway start >/dev/null 2>&1; sleep 8; }
case "${1:-status}" in
on)  [ -f "$W/AGENTS.demo.md" ] || cp "$W/AGENTS.md" "$W/AGENTS.demo.md"
     cp "$HOME/class/AGENTS.class.md" "$W/AGENTS.md"
     # OpenClaw recreates missing default files, so keep them but replace the content with a one-line stub (originals saved for `off`)
     mkdir -p "$STASH"; for f in SOUL IDENTITY TOOLS USER HEARTBEAT; do [ -f "$STASH/$f.md" ] || cp "$W/$f.md" "$STASH/$f.md" 2>/dev/null; echo "(课堂版：本文件留空)" > "$W/$f.md"; done
     [ -f "$C.demo-tools" ] || cp "$C" "$C.demo-tools"
     python3 - <<PY
import json, os
p=os.path.expanduser("~/.openclaw/openclaw.json"); c=json.load(open(p))
for a in c["agents"]["list"]:
    if a["id"]=="main":
        a["tools"]={"profile":"minimal","alsoAllow":["remember_place","go_route","list_places"]}
        a["params"]={"temperature":0.1}      # the request had NO temperature -> model default sampling; copying names needs near-greedy decoding
mission=c["plugins"]["entries"]["agenticros"]["config"].setdefault("skills",{}).setdefault("mission",{})
# the stock per-turn "announcement protocol" (mandatory, overrides everything) is REPLACED by the classroom rules; the ~8K-char robot
# context in the system prompt (topics/services/"Go to X" guide) is switched off with the local robotContext flag
mission["announcementProtocol"]={"enabled":True,"text":open(os.path.expanduser("~/class/protocol.class.txt")).read()}
mission["robotContext"]={"enabled":False}
json.dump(c,open(p,"w"),indent=2); open(p,"a").write("\n")
PY
     chmod 600 "$C"
     source "$HOME/demo/env_ros.sh" 2>/dev/null
     python3 "$HOME/demo/make_class_nav_params.py" "$(ros2 pkg prefix humanoid)/share/humanoid/config/nav2_param_3d.yaml" "$HOME/class/nav2_param_3d_class.yaml"
     setknob "SIM_CAMERAS|NAV_PARAMS|RVIZ|SIM_RENDER_HZ" "export SIM_CAMERAS=0" "export NAV_PARAMS=$HOME/class/nav2_param_3d_class.yaml" "export RVIZ=${CLASS_RVIZ:-1}" "export SIM_RENDER_HZ=${CLASS_RENDER_HZ:-5}"
     restart_gw; echo "class mode ON  -> restart the demo to apply the knobs:  ~/demo/stop_all.sh; ~/demo/start_all.sh" ;;
off) [ -f "$W/AGENTS.demo.md" ] && cp "$W/AGENTS.demo.md" "$W/AGENTS.md"
     for f in SOUL IDENTITY TOOLS USER HEARTBEAT; do [ -f "$STASH/$f.md" ] && cp "$STASH/$f.md" "$W/$f.md"; done
     [ -f "$C.demo-tools" ] && cp "$C.demo-tools" "$C" && chmod 600 "$C"
     setknob "SIM_CAMERAS|NAV_PARAMS|RVIZ|SIM_RENDER_HZ"
     restart_gw; echo "class mode OFF -> demo prompt/tools restored; restart the demo to apply the knobs" ;;
status) head -1 "$W/AGENTS.md"; cat "$K"; python3 -c "import json,os;c=json.load(open(os.path.expanduser('~/.openclaw/openclaw.json')));print([a['tools'] for a in c['agents']['list']])" ;;
esac
