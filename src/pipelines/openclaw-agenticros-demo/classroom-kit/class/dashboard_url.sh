#!/usr/bin/env bash
# The OpenClaw web chat URL WITH the gateway token. `openclaw dashboard --no-open` prints the URL WITHOUT it ("Token auto-auth not delivered"),
# so the page would ask for a token. Each machine has its OWN token: when several machines are port-forwarded to the same local port the browser
# keeps a stale token for that origin ("token mismatch"); forward each machine to a different local port and pass it as DASH_PORT.
# Usage:  ~/class/dashboard_url.sh          print it (copy it into the browser)
#   DASH_PORT=18791 ~/class/dashboard_url.sh   print the URL for a forwarded local port 18791
#                                           ~/class/dashboard_url.sh --open   print it and open it in the default browser (desktop terminal)
T="${OPENCLAW_GATEWAY_TOKEN:-$(python3 -c "import json,os;print(json.load(open(os.path.expanduser('~/.openclaw/openclaw.json')))['gateway']['auth']['token'])" 2>/dev/null)}"
[ -n "$T" ] || { echo "no gateway token found (~/.openclaw/openclaw.json gateway.auth.token)"; exit 1; }
GP=$(python3 -c "import json,os;print(json.load(open(os.path.expanduser('~/.openclaw/openclaw.json'))).get('gateway',{}).get('port',18789))" 2>/dev/null || echo 18789)
URL="http://127.0.0.1:${DASH_PORT:-$GP}/#token=$T"
echo "$URL"
[ "${1:-}" = "--open" ] && { "$(dirname "$(readlink -f "$0")")/open_url.sh" "$URL"; }   # picks a browser that really works here (see open_url.sh)
exit 0
