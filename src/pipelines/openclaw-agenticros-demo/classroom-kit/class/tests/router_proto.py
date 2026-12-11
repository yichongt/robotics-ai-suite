#!/usr/bin/env python3
"""Prototype of the 'need router': a SEPARATE small model call with a FORCED tool call decides which taught places (if any) the student's sentence means.
Measured against OVMS directly. usage: router_proto.py [--n 8] [--port 8000]"""
import argparse, json, urllib.request, collections
ap = argparse.ArgumentParser(); ap.add_argument("--n", type=int, default=8); ap.add_argument("--port", type=int, default=8000); a = ap.parse_args()
opener = urllib.request.build_opener(urllib.request.ProxyHandler({}))

def router(book, student):
    names = []
    desc = []
    for k, aliases in book.items():
        names += [k] + aliases; desc.append(k + (f"（别名：{'、'.join(aliases)}）" if aliases else ""))
    system = ("你是厨房机器人“小厨”的调度员。机器人已经学会的地点：" + "；".join(desc) + "。\n"
              "判断同学这句话是不是要机器人去某些地方：要么同学直接说了要去，要么他想做的事必须去已学地点里的某个地方才能完成（例如想喝咖啡要去咖啡机，想洗手要去水池）。\n"
              "是的话，调用 choose_places，places 按顺序写出要去的已学地点的名字。\n"
              "不是（聊天、问候、提问、问地点在哪里、教新地点），或者已学地点里没有合适的，places 传空数组 []。不要编造没学过的地点。")
    tool = {"type": "function", "function": {"name": "choose_places", "description": "决定机器人要去哪些已学地点（按顺序）；不需要行动就传空数组。",
            "parameters": {"type": "object", "properties": {"places": {"type": "array", "items": {"type": "string", "enum": names}}}, "required": ["places"]}}}
    body = {"model": "qwen3-vl-8b-ov-int4", "messages": [{"role": "system", "content": system}, {"role": "user", "content": student}],
            "tools": [tool], "tool_choice": {"type": "function", "function": {"name": "choose_places"}}, "temperature": 0, "max_tokens": 80, "stream": False}
    req = urllib.request.Request(f"http://127.0.0.1:{a.port}/v3/chat/completions", data=json.dumps(body).encode(), headers={"Content-Type": "application/json"})
    with opener.open(req, timeout=60) as r: m = json.load(r)["choices"][0]["message"]
    tcs = m.get("tool_calls") or []
    if not tcs: return "NO-TOOL-CALL:" + (m.get("content") or "")[:40]
    try: return json.dumps(json.loads(tcs[0]["function"]["arguments"]).get("places"), ensure_ascii=False)
    except Exception as e: return "BAD-ARGS:" + str(tcs[0]["function"].get("arguments"))[:60]

B1 = {"冰箱": [], "咖啡机": ["咖啡台"]}
B2 = {"冰箱": [], "咖啡机": [], "水池": ["洗手台"], "灶台": []}
cases = [  # (book, sentence, acceptable answers as python lists)
    (B1, "我想喝杯咖啡", [["咖啡机"]]), (B1, "我想喝咖啡", [["咖啡机"]]), (B1, "好渴，想来杯咖啡", [["咖啡机"]]), (B1, "我想去冰箱", [["冰箱"]]),
    (B1, "我想洗手", [[]]), (B1, "你好呀", [[]]), (B1, "今天天气怎么样", [[]]), (B1, "你记住了哪些地方？", [[]]), (B1, "咖啡机在哪里？", [[]]),
    (B1, "我想知道你喜欢喝咖啡吗", [[]]), (B1, "冰箱的站位是 x=-2 y=0 朝向180", [[]]), (B1, "去阳台", [[]]),
    (B2, "我想洗手", [["水池"]]), (B2, "我想洗杯子然后做咖啡", [["水池"], ["水池", "咖啡机"]]), (B2, "我想煮点东西", [["灶台"]]), (B2, "我想拿点冷饮", [["冰箱"]]),
    (B2, "先洗手，再煮面", [["水池", "灶台"]]), (B2, "洗手台那边", [["水池"], []]),
]
tot_ok = tot = 0
for book, st, ok in cases:
    c = collections.Counter(router(book, st) for _ in range(a.n)); good = sum(v for k, v in c.items() if any(json.dumps(x, ensure_ascii=False) == k for x in ok))
    tot_ok += good; tot += a.n
    print(f"{'OK ' if good == a.n else ('~  ' if good else 'BAD')} {good:2d}/{a.n}  book={'+'.join(book)[:14]:<14} \"{st}\"  ->  {dict(c)}")
print(f"\nrouter accuracy on {len(cases)} sentences x {a.n}: {tot_ok}/{tot}")
