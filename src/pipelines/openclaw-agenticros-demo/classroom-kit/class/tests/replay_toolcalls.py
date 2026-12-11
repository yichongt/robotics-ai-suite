#!/usr/bin/env python3
"""Replay the REAL compiled request of one classroom turn against an OVMS endpoint N times and count how often the model calls a tool.
usage: replay_toolcalls.py --turn 4 --n 20 [--temp 0.0] [--tool-choice required] [--port 8000] [--model NAME] [--drop-last-assistant-text] [--label X]
Source: /tmp/replay_turns.json (exported from the trajectory of the incident-order test: turns 1-4 of one session)."""
import argparse, json, re, time, urllib.request, collections

ap = argparse.ArgumentParser()
ap.add_argument("--turn", type=int, default=4); ap.add_argument("--n", type=int, default=20)
ap.add_argument("--temp", type=float, default=None); ap.add_argument("--top-p", type=float, default=None); ap.add_argument("--top-k", type=int, default=None)
ap.add_argument("--tool-choice", default=None); ap.add_argument("--port", type=int, default=8000)
ap.add_argument("--model", default="qwen3-vl-8b-ov-int4"); ap.add_argument("--label", default="")
ap.add_argument("--drop-last-assistant-text", action="store_true", help="remove the final assistant text of the history (test: does copying the previous reply drive the skip?)")
ap.add_argument("--stream", action="store_true", help="use SSE streaming like the OpenClaw gateway does")
ap.add_argument("--show-text", action="store_true", help="print up to 6 non-tool replies")
ap.add_argument("--tool-history", action="store_true", help="test: give every text-only '到了X' report in the history a go_route call + result before it (as if the model had called the tool)")
ap.add_argument("--no-thinking", action="store_true"); ap.add_argument("--max-tokens", type=int, default=160)
ap.add_argument("--rules-in-system", action="store_true", help="move the appended classroom rules from the user prompt into the system prompt")
ap.add_argument("--student", default=None, help="replace the student sentence of the turn (keeps the timestamp prefix and the appended rules)")
a = ap.parse_args()

T = json.load(open("/tmp/replay_turns.json"))["turns"][a.turn - 1]
if a.student:
    import re
    p = T["prompt"]; i = p.find("\n\n\n###"); head, tail = (p[:i], p[i:]) if i > 0 else (p, "")
    m = re.match(r"^(\[[^\]]*\]\s*)", head); T["prompt"] = (m.group(1) if m else "") + a.student + tail

def text_of(m):
    c = m.get("content")
    if isinstance(c, str): return c
    return "".join(p.get("text", "") for p in c or [] if isinstance(p, dict) and p.get("type") == "text")

def build():
    msgs = []
    sysmsg = T["systemPrompt"]; prompt = T["prompt"]
    if a.rules_in_system and "### 课堂规则" in prompt:
        i = prompt.index("### 课堂规则"); sysmsg += "\n\n" + prompt[i:]; prompt = prompt[:i].strip()
    msgs.append({"role": "system", "content": sysmsg})
    hist = list(T["messages"])
    if a.drop_last_assistant_text and hist and hist[-1].get("role") == "assistant" and not any(p.get("type") == "toolCall" for p in hist[-1].get("content") or [] if isinstance(p, dict)):
        hist = hist[:-1]
    if a.tool_history:
        fixed = []; seen_user = ""
        for m in hist:
            if m.get("role") == "user": seen_user = text_of(m)
            if m.get("role") == "assistant" and not any(p.get("type") == "toolCall" for p in m.get("content") or [] if isinstance(p, dict)) and re.match(r"^\s*(到了|已到达)", text_of(m)):
                mm = re.search(r"去([一-鿿]{1,6})", seen_user)
                if mm and fixed and fixed[-1].get("role") != "toolResult":
                    cid = f"synth{len(fixed)}"
                    fixed.append({"role": "assistant", "content": [{"type": "toolCall", "id": cid, "name": "go_route", "partialArgs": json.dumps({"places": [mm.group(1)]}, ensure_ascii=False)}]})
                    fixed.append({"role": "toolResult", "toolCallId": cid, "content": [{"type": "text", "text": '{"success": true}\n第1步 ' + mm.group(1) + '：到了。'}]})
            fixed.append(m)
        hist = fixed
    last_id = None
    for m in hist:
        role = m.get("role")
        if role == "user":
            msgs.append({"role": "user", "content": text_of(m)})
        elif role == "assistant":
            calls = [p for p in (m.get("content") or []) if isinstance(p, dict) and p.get("type") == "toolCall"]
            if calls:
                tcs = []
                for p in calls:
                    args = p.get("partialArgs") or json.dumps(p.get("arguments"), ensure_ascii=False)
                    tcs.append({"id": p.get("id") or "call0", "type": "function", "function": {"name": p["name"], "arguments": args if isinstance(args, str) else json.dumps(args, ensure_ascii=False)}})
                    last_id = tcs[-1]["id"]
                msgs.append({"role": "assistant", "content": text_of(m) or "", "tool_calls": tcs})
            else:
                msgs.append({"role": "assistant", "content": text_of(m)})
        elif role == "toolResult":
            msgs.append({"role": "tool", "tool_call_id": m.get("toolCallId") or m.get("tool_call_id") or last_id or "call0", "content": text_of(m)})
    msgs.append({"role": "user", "content": prompt})
    tools = [{"type": "function", "function": {"name": t["name"], "description": t.get("description", ""), "parameters": t.get("parameters") or t.get("inputSchema") or {"type": "object", "properties": {}}}} for t in T["tools"]]
    return msgs, tools

msgs, tools = build()
body = {"model": a.model, "messages": msgs, "tools": tools, "max_tokens": a.max_tokens, "stream": bool(a.stream)}
if a.temp is not None: body["temperature"] = a.temp
if a.top_p is not None: body["top_p"] = a.top_p
if a.top_k is not None: body["top_k"] = a.top_k
if a.tool_choice: body["tool_choice"] = a.tool_choice if a.tool_choice in ("auto", "none", "required") else {"type": "function", "function": {"name": a.tool_choice}}
if a.no_thinking: body["chat_template_kwargs"] = {"enable_thinking": False}

opener = urllib.request.build_opener(urllib.request.ProxyHandler({}))
def call():
    req = urllib.request.Request(f"http://127.0.0.1:{a.port}/v3/chat/completions", data=json.dumps(body).encode(), headers={"Content-Type": "application/json"})
    try:
        with opener.open(req, timeout=240) as r:
            if not a.stream: return json.load(r)
            content, calls = "", {}
            for raw in r:
                line = raw.decode("utf-8", "replace").strip()
                if not line.startswith("data:") or line.endswith("[DONE]"): continue
                try: ch = json.loads(line[5:])["choices"][0]
                except Exception: continue
                d = ch.get("delta") or {}
                content += d.get("content") or ""
                for tc in d.get("tool_calls") or []:
                    e = calls.setdefault(tc.get("index", 0), {"function": {"name": "", "arguments": ""}})
                    f = tc.get("function") or {}
                    if f.get("name"): e["function"]["name"] = f["name"]
                    e["function"]["arguments"] += f.get("arguments") or ""
            return {"choices": [{"message": {"content": content, "tool_calls": list(calls.values())}}]}
    except urllib.error.HTTPError as e: return {"error": f"HTTP {e.code}: {e.read().decode()[:200]}"}
    except Exception as e: return {"error": str(e)[:200]}

cnt = collections.Counter(); names = collections.Counter(); samples = []; t0 = time.time()
for i in range(a.n):
    r = call()
    if "error" in r:
        cnt["ERROR"] += 1; samples.append("ERR " + r["error"]);
        if i == 0: break
        continue
    m = r["choices"][0]["message"]; tcs = m.get("tool_calls") or []
    if tcs:
        cnt["TOOL"] += 1
        for t in tcs: names[t["function"]["name"] + str(t["function"].get("arguments", ""))[:40]] += 1
    else:
        txt = (m.get("content") or "").strip()
        kind = "RAW-TOOL-TEXT" if "<tool_call>" in txt or "<function=" in txt else "TEXT"
        cnt[kind] += 1; samples.append(txt[:90].replace("\n", " "))
n = sum(cnt.values())
print(f"[{a.label or 'run'}] turn {a.turn} model={a.model} temp={a.temp} tool_choice={a.tool_choice} drop_last_text={a.drop_last_assistant_text} rules_in_system={a.rules_in_system}"
      f"  ->  tool-call {cnt['TOOL']}/{n}   plain text {cnt['TEXT']}   raw-tool-text {cnt['RAW-TOOL-TEXT']}   errors {cnt['ERROR']}   ({(time.time()-t0)/max(n,1):.1f}s per request)")
if names: print("   tool calls:", dict(names.most_common(4)))
for s in samples[:(6 if a.show_text else 3)]: print("   non-tool reply:", s)
