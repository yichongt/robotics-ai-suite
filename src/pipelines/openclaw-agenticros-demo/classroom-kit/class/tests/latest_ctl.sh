#!/usr/bin/env bash
# class user: configure and (re)start the isolated LATEST gateway.  usage: latest_ctl.sh <toolsearch: on|off> <plugin: live|patched>
TS="${1:-on}"; PL="${2:-live}"; T=~/oc_latest_test; S=$T/state
python3 - "$TS" "$PL" <<'PY'
import json, os, sys
ts, pl = sys.argv[1], sys.argv[2]; t = os.path.expanduser("~/oc_latest_test"); p = t + "/state/openclaw.json"; c = json.load(open(p))
tools = c.setdefault("tools", {}); st = tools.setdefault("toolSearch", {})
if ts == "off": st["enabled"] = False
else: st.pop("enabled", None)
if not st: tools.pop("toolSearch", None)
c["plugins"]["load"]["paths"] = [os.path.expanduser("~/openclaw-agenticros-demo/agenticros/packages/agenticros") if pl == "live" else t + "/agenticros_patched/packages/agenticros"]
json.dump(c, open(p, "w"), indent=2); print("config: toolSearch", "OFF" if ts == "off" else "default(on)", "| plugin:", c["plugins"]["load"]["paths"][0].replace(os.path.expanduser("~"), "~"))
PY
PID=$(ss -ltnp 'sport = :18795' 2>/dev/null | grep -oE 'pid=[0-9]+' | head -1 | cut -d= -f2)
[ -n "$PID" ] && { kill "$PID"; for i in 1 2 3 4 5 6 7 8; do sleep 1; ss -ltn 'sport = :18795' 2>/dev/null | grep -q 18795 || break; done; echo "stopped the old latest gateway (pid $PID)"; }
export PATH=/usr/local/bin:$PATH OPENCLAW_STATE_DIR=$S OPENCLAW_CONFIG_PATH=$S/openclaw.json NO_PROXY=127.0.0.1,localhost no_proxy=127.0.0.1,localhost
cd $T/openclaw; : > $T/gateway.log
setsid nohup node openclaw.mjs gateway run --port 18795 --bind loopback --allow-unconfigured > $T/gateway.log 2>&1 < /dev/null &
for i in $(seq 1 50); do code=$(curl -s -o /dev/null -w '%{http_code}' --noproxy '*' http://127.0.0.1:18795/ 2>/dev/null); [ "$code" = 200 ] && break; sleep 3; done
sleep 12; echo "latest gateway http: $code"
sed 's/\x1b\[[0-9;]*m//g' $T/gateway.log | grep -E "AgenticROS plugin loaded|unknown typed hook|before_prompt_build|Injected robot context|loadFailedCount=[1-9]|registerFailed" | cut -c1-210 | head -6
