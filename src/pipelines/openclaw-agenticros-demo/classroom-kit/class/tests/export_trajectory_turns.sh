#!/usr/bin/env bash
# class user: export the compiled model context (system prompt, messages, tools) of every turn of the newest verify-seq-1-* session to /tmp/replay_turns.json,
# the input of replay_toolcalls.py. (Run the 4-turn incident-order sequence first: 去冰箱 / teach with 坐标 / 去冰箱 / 去冰箱.)
python3 - <<'PY'
import json,os
base=os.path.expanduser('~/.openclaw/agents/main/sessions'); d=json.load(open(base+'/sessions.json'))
keys=[k for k in d if k.startswith('agent:main:verify-seq-1-')]
k=sorted(keys,key=lambda x:d[x].get('updatedAt',0))[-1]; sid=d[k]['sessionId']
rows=[json.loads(l) for l in open(f'{base}/{sid}.trajectory.jsonl',encoding='utf-8') if l.strip()]
ctx=[r for r in rows if r.get('type')=='context.compiled']
done=[r for r in rows if r.get('type')=='model.completed']
sub=[r for r in rows if r.get('type')=='prompt.submitted']
print('turns:',len(ctx))
c=ctx[3]['data']
print('systemPrompt chars:',len(c['systemPrompt']),' prompt:',repr(c['prompt'])[:80])
print('messages:',len(c['messages']),' roles:',[m.get('role') for m in c['messages']])
print('tools:',[t.get('name') for t in c['tools']])
print('first message sample:',json.dumps(c['messages'][0],ensure_ascii=False)[:300])
print('an assistant message sample:',json.dumps([m for m in c['messages'] if m.get('role')=='assistant'][0],ensure_ascii=False)[:400])
print('a tool def sample:',json.dumps(c['tools'][0],ensure_ascii=False)[:300])
s=sub[3]['data']; print('prompt.submitted keys:',list(s.keys()))
m=done[3]['data']; print('model.completed keys:',list(m.keys())); print({k:(str(v)[:120]) for k,v in m.items() if k not in('messagesSnapshot',)})
json.dump({'turns':[{'systemPrompt':x['data']['systemPrompt'],'prompt':x['data']['prompt'],'messages':x['data']['messages'],'tools':x['data']['tools']} for x in ctx]},open('/tmp/replay_turns.json','w'),ensure_ascii=False)
os.chmod('/tmp/replay_turns.json',0o644); print('exported /tmp/replay_turns.json',os.path.getsize('/tmp/replay_turns.json'),'bytes')
PY
