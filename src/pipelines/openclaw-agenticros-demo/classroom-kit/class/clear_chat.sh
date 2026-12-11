#!/usr/bin/env bash
# Clear the chat of the web page: start a NEW session for the key the control UI chat uses (agent:main:main). The old transcript stays on disk as
# <id>.jsonl.reset.<time> (archived, not shown anywhere). "/new" is sent the way a student would send it: that needs only the CLI's `write` scope.
# (The gateway RPC sessions.reset needs `admin`; the CLI device is only approved for read+write, so that route would wait for a human to approve a scope upgrade.)
# Success = the sessionId of the key changed. If the chat page still shows the old messages, reload it (F5).
export PATH="$HOME/.npm-global/bin:/usr/local/lib/nodejs/node-v22.22.3-linux-x64/bin:$HOME/.local/bin:$PATH"
KEY="${CHAT_SESSION_KEY:-agent:main:main}"; S="$HOME/.openclaw/agents/main/sessions/sessions.json"
sid(){ python3 -c "import json;print(json.load(open('$S')).get('$KEY',{}).get('sessionId','none'))" 2>/dev/null || echo none; }
before=$(sid)
timeout 90 openclaw agent --session-key "$KEY" -m "/new" --json --timeout 60 > /tmp/clear_chat.$(id -un).log 2>&1
after=$(sid)
if [ "$after" != none ] && [ "$after" != "$before" ]; then echo "chat cleared: new session ${after:0:8} (the old conversation is archived)"
else echo "WARNING: chat NOT cleared (see /tmp/clear_chat.$(id -un).log)"; exit 1; fi
