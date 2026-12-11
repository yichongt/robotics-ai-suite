# Classroom kit: design notes and measurements

Dated working notes behind the design decisions (what was measured, what failed, what was fixed). Newest sections last.

> Machine names are anonymised: A = reference machine, B and C = identical class machines, "controller" = the 64 GB development machine that hosts the `class` test account.
> Script names such as `new_machine.sh`, `class_layer.sh`, `phase*.sh` belong to the machine installer, which is not part of this directory.

## Class layer: rehearsal harness bug (found 2026-12-08)
`class/rehearse.py` used to build the command with `-m {json.dumps(msg)}`. json.dumps defaults to `ensure_ascii=True`, so the shell passed literal
`\u51b0\u7bb1` text to the agent instead of "冰箱" and the model mis-decoded the names (冰箱 -> 水池, deterministic at temperature 0.1: 0/10 right;
with `shlex.quote(msg)`: 10/10 right). **Rehearsal rounds 1-6 were therefore invalid as a measure of the model** (their conclusions about "8B model
garbles names / cannot hold state" are NOT supported). Any new harness that sends Chinese text through a shell must quote it with shlex.quote.
The code-side place book (`class-places.ts`) stays: it is still the safer design (state and bounds in code), but it was not proven necessary.

## Class layer: final state (2026-12-08)
- Home pose is (-0.5, 0), NOT the spawn pose (0, 0) (0.25 m from the table: NavFn refuses to plan from there). `warmup.sh` leaves the robot there.
- Standing points are >= 0.85 m from counter fronts (`make_plan.py` STAND_OFF); the code refuses targets < 0.6 m from any obstacle (`class_clearance.json`).
- `class-places.ts` also parses well-formed teaching sentences deterministically (hook `before_agent_start`, classroom mode only) and stores them in code;
  the model must STILL call `remember_place` (a turn without a tool call in the history makes it copy its own text next turn).
- Prompt: `protocol.class.txt` (per-turn rules). Measured with the place book as ground truth: teach 48/48 over 12 sessions x 4 places.
- Robot stuck / sensors dead: `~/demo/health.sh [--fix]`, `~/demo/unstick.sh`. Between groups: `~/class/class_reset.sh`.
- rosbridge binds 127.0.0.1 only (patched stack script; `start_all.sh` restarts a stale all-interfaces rosbridge).
- RL next to the class demo (RViz + viewer 5 Hz, cameras off, unpinned): no RL RTF 1.16 | RL 2048 0.85 | RL 4096 0.78 (lidar 8.5 vs 7.8 Hz). Default 2048.
- Student task card `class/student_task_card.md`, instructor runbook `class/instructor_runbook.md`.

## Desktop double-click icons for students (added 2026-12-09)
- `class/btn.sh <start|chat|next|fix|stop|robot-start|robot-stop|rl-start|rl-stop>` is the only script behind the icons (Chinese messages, window waits for Enter).
  `class/install_desktop.sh` creates `~/Desktop/01-start … 05-stop.desktop`, `老师工具/` (robot start/stop, RL start/stop), `使用说明.txt` and `厨房平面图.png` (= `class/plan_student.png`).
  The installer runs it; run it again after any change (`bash ~/class/install_desktop.sh`).
- `.desktop` rules learned: `chmod +x` AND `gio set <file> metadata::trusted true` (needs the user session bus), `Terminal=true`, `Exec=bash -lc "/abs/path/btn.sh start"` (the validator rejects `$HOME` and single quotes).
- Display pitfalls found while testing an icon with `gio launch` in the real GNOME session:
  1. A terminal opened by an icon may not have DISPLAY/XAUTHORITY; without DISPLAY `common.sh` falls back to the invisible Xvfb `:99` and the students see nothing. `btn.sh` imports them from `systemctl --user show-environment` and refuses to start if the desktop is not logged in.
  2. A tmux server that outlives `stop_all.sh` (it keeps the `rl` session) remembers `DEMO_DISPLAY` from its first start; `start_all.sh` now passes `-e DEMO_DISPLAY` to every session (otherwise the sim died with "Failed to open display :99").
  3. A demo left running on `:99` (installer / ssh start) is stopped and restarted on the student's screen by the start icon.
  4. No monitor attached: Xwayland has no RandR modes (`xrandr --listmonitors` = 0) and rviz2 segfaults in OGRE `GLRenderSystem::initConfigOptions`; `btn.sh` tells the student to check the monitor cable instead of failing silently.
  5. No default web browser registered (machine C): `xdg-open` falls back to `gio open` and no page appears; `dashboard_url.sh --open` now starts firefox/chromium directly in that case.
- Checked with the 01-start icon via `gio launch` on machine C (HDMI monitor attached): sim, wbc, nav, rviz and rl all on display :0, health OK, RViz (1854x1011) and MuJoCo (1280x720) windows present in `xwininfo -root -tree`, chat page opens in Firefox. Nobody looked at the physical screen, so layout/readability on the monitor is still unchecked.
- machine A / machine B / controller had no monitor connected: their icons were installed (machine A also launched, display import verified) but the rendering was not seen.

## RL training and results icons (2026-12-09)
- `btn.sh train` (⑥ 开始训练): starts `rl_background.sh start` (NEW run from step 0, default 2000 iterations, 2048 envs) in tmux session `rl` and shows it in the icon window with a READ-ONLY attach (`tmux attach -r`: keystrokes/Ctrl-C cannot hurt the training; the hint "closing this window does not stop the training" is in the tmux status bar). Closing/minimising the window never stops it; double-clicking again only re-attaches. The session ends by itself after the last iteration (final checkpoint = last iteration, e.g. model_1999.pt; checkpoints 0,100,200,... every 100).
- `btn.sh results` (⑦ 看训练结果): newest run dir that has model_0.pt; lists the saved steps, asks for one (Enter = latest, q = quit; `RESULT_STEP=N` for scripts), runs the cmd.txt `eval ... --render-mode record algo.checkpoint=N` (MUJOCO_GL=egl, offscreen, ~20 s measured) and opens `view_stepN.html` (looping H.264 video) in Firefox. UniLab always writes `play_video.mp4` into the run dir, so each step is copied to `play_video_stepN.mp4` (cached).
- ① 开机 no longer starts RL; ③ 换下一组 does NOT touch the training (decided by the user); ⑤ 关机 leaves it running too. A fresh start from step 0 = teacher folder "重新开始训练". Teacher folder: restart / stop training.
- Browsers are started with `setsid -f` so closing the icon's terminal window does not close the chat/video page (found by closing the window in a test).
- Tested on machine A (no monitor): real gnome-terminal via `gio launch`, SIGHUP to the attach client (= close button), second double-click, 关机 while training; results rendering interactive + invalid input + q.

## Place names: "冰箱的坐标" stored instead of "冰箱" (fixed 2026-12-10)
- Symptom (machine C): the student said "冰箱的坐标是 x=-2.4 y=0 朝向180度", the book got the key "冰箱的坐标", then "去冰箱" found nothing. (The reply "已到达冰箱" without any movement was a SEPARATE problem: the 8B model skipped the tool call. That one is NOT fixed, see the runbook.)
- Cause: `parseTeach` took the last <=8 characters before `x=` as the name and only stripped 站位/位置/在/是.
- Fix = `src/tools/class-place-names.ts` (pure functions, no OpenClaw imports; `parseTeach` moved there) in four layers: filler words stripped on extraction (的坐标/坐标/的位置/的站位/这个地方/记住/我觉得/把 ...); names canonicalised on storage (auto-teach AND the remember_place tool); lookup = exact -> same canonical name -> (go only) the query is a part of exactly ONE stored name ("烤箱" finds "小烤箱"); `loadBook()` repairs names that were already stored wrongly. NOT done on purpose: a facility list (merges 小冰箱/大烤箱 into 冰箱/烤箱) and "stored name inside the query" (would turn "冰箱旁边" into 冰箱: a guess).
- Tests: `node --test packages/agenticros/test/class-place-names.test.ts` in the AgenticROS repository (no build, Node >= 22.18). Type-check: `tsc --noEmit` in `packages/agenticros`. Verified through the real agent on the controller's `class` user: legacy book repaired, the incident sentence, 4 more phrasings, re-teaching updates the same entry.
- Pitfall met while verifying: the OVMS container had disappeared from the controller (docker had no containers, image still there): recreate it with the `docker run` of the OVMS install step (the model directory is mounted into the container by root, the `class` account cannot list it).

## "The model skips the tool call" - measured, and fixed in code (2026-12-10/11)
- Symptom: the chat says "已到达冰箱" and the robot never moved. Cause, replaying the REAL compiled request of a turn against OVMS (`class/tests/replay_toolcalls.py`, 20 samples per cell, Qwen3-VL-8B INT4):
  a repeated "去冰箱" gets a tool call 0/20 at the production sampling (T=0.7) AND at T=0 / 0.2 (so it is not sampling noise; the model copies its previous reply);
  `tool_choice=required` 20/20; the same classroom rules moved from "appended to the user message" to the system prompt 20/20. Not a hard capability ceiling, but a robustness weakness of a small INT4 model.
  The teaching turn also handed the model the finished answer ("已记住：…") in the hook context; it copied it instead of calling `remember_place`.
- Other models (same replay): Qwen3.5-9B INT8 thinking ON 11/12 tool calls but ~10 s per request (8B: ~2 s) and a garbled output now and then; thinking OFF 0/12 (same copying).
- Fix, four layers (`class-places.ts`, `class-place-names.ts`, `robot-context.ts`, `plugin-api.ts`):
  1. classroom per-turn rules go into the SYSTEM prompt (`appendSystemContext`) instead of behind the student's message;
  2. the teach hook no longer puts the finished sentence into the context (the model must call `remember_place` to get it);
  3. an EXPLICIT command ("去冰箱", "先去咖啡机，再回出发点", `parseGo`) is carried out by code inside the `before_agent_start` hook (registered with `timeoutMs: 480000`, the default is 15 s); `go_route` answers once from that result; the model only reports it;
  4. a FREE sentence ("我想喝杯咖啡") goes through a separate call to the same model with a FORCED `choose_places` tool call (`buildRouterRequest`/`parseRouterReply`): which place it means is still the model's decision (the lesson), only the execution no longer depends on it calling a tool. Measured: 16 of 18 sentence types 8/8, the other two answered in text = nothing moves = correct; no false trigger on greetings, weather, "咖啡机在哪里？", "不要去咖啡机", unknown places.
- End-to-end benchmark through the real gateway, judged by the robot's REAL position (`class/tests/e2e_bench.py`, incident-order sessions): before 5/15 moves really happened (go_route called 3/15); layers 1-3: 14/15; layers 1-4: **20/20** (4 sessions), teach turns 8/8 `remember_place`.
  Live "must not move" check (`no_false_move.py`): 9 of 10 sentences correct; "你能去冰箱吗？" (a request in question form) moved the robot and said so truthfully.
- Cost: a route can take up to ~2.5 min (the chat shows "thinking" meanwhile, as before inside the tool); every non-teach, non-command turn pays one ~1-2 s router call.
- Deployed and verified on one machine (the controller's `class` account); every other machine needs the updated plugin files and a gateway restart (`systemctl --user restart openclaw-gateway`).

## Memory use of the class stack (measured on the 64 GB controller, 2026-12-10)
class user's processes 9.2 GB (sim 3.6, WBC 2.2, Nav2 0.9, FAST-LIO 0.7, RViz 0.5, gateway 0.3, rosbridge 0.3) + OVMS Qwen3-VL-8B INT4 6.7 GB + RL training (2048 envs) 2.9 GB = ~18.8 GB, + desktop/browser ~2 GB.
The iGPU shares system RAM (OpenVINO reports 58.1 GiB usable on 62 GiB). A 30 GB class machine therefore has ~9 GB headroom. Qwen3.5-9B INT8 costs 10.1 GB (+3.4 GB vs the 8B INT4).

## Does the class layer change the ORIGINAL demo?  And what happens on the latest OpenClaw?  (measured 2026-12-11, controller `class` user)
- **Original demo vs classroom install.** The classroom install is navigation-only (no `skills.vla`; the workspace `AGENTS.md` is the navigation-only protocol). The full stack with the VLA skill exists on the development machine under a different account. The full flow was run once against the pinned OpenClaw (637b073 + 4 patches) and AgenticROS (26f633f), class mode OFF, cameras ON: "去桌子上拿苹果" -> `list_navigation_tasks > list_vla_tasks > run_navigation_task(go_to_table) > run_vla_task(pick_apple)`, 2/2 (robot 0.14-0.16 m from the table point, VLA session of 80 steps ended `success=true`). The same request in English: the navigation tool hit the 30 s task timeout with 0.12 m to go (the robot had physically arrived) and the agent correctly stopped. The classroom tools were not offered to the model in this mode.
  Bring-up notes: the VLA client (ROS action server `/vla_inference`) must run under the SAME account as the rest of the ROS graph (across accounts DDS discovery works but no samples arrive); the VLA policy server is a plain TCP service and can run anywhere; `start_openclaw_agenticros_stack.sh --vla-ws <ws>` wires `skills.vla` but leaves an existing tool allow-list alone (add `list_vla_tasks`, `run_vla_task`); the workspace `AGENTS.md` must be the full multi-step protocol (`docs/agenticros-protocol-agents.md` of AgenticROS); a single-OV policy model directory without `warmup_observation.npz` needs `--ov-num-warmup 0`.
  **Not confirmed: that the apple is physically picked.** `pick_apple` is configured with `max_steps: 80`, about 2.4 s of arm motion at 50 Hz; camera frames before/after show the apple still on the table and the robot far from it, both at the home pose and at the `go_to_table` point. Only the agent flow (planning, tool order, navigation, VLA session) is verified.
- What the class layer changes outside classroom mode (after the fix of 2026-12-11): nothing. Class tools and the classroom hook are registered only when `skills.mission.robotContext.enabled === false` (= `class_mode.sh on`); `robot-context.ts` changes only its classroom branch; `plugin-api.ts` only gained an optional hook-options parameter; `start_openclaw_agenticros_stack.sh` now takes `ROSBRIDGE_ADDRESS` (unset = the stock launch line without any address argument; `demo/start_all.sh` sets 127.0.0.1). Before the fix the three class tools were registered in every mode (hidden from the model only by the original config's tool allow-list) and rosbridge bound to loopback in every mode.
- A/B with the original (class mode OFF) config, `class/tests/demo_flow_test.py`: pristine plugin (all my changes stashed) vs my code: identical tool sequences (`list_navigation_tasks > run_navigation_task`), robot reached the table every time; "Navigation to the table failed." showed up in 2 of 9 runs (pristine 1, mine 1) although the robot ended 0.1-0.2 m from the table: the 30 s task timeout of the original config, not the class layer.
- **Latest OpenClaw (v2026.12.7) in an isolated state dir and port 18795** (`~/oc_latest_test`, `class/tests/latest_ctl.sh`, `latest_flow_test.py`; the normal gateway untouched), same original config, robot's real position as judge:
  needs **Node >= 24.16 and pnpm 12.15** (the kit installs Node 22.22.3 + pnpm 11); building behind the proxy needs `NODE_USE_ENV_PROXY=1` (a build step fetches from the network with Node's fetch).
  The old agenticros plugin loads and connects, but: (1) `before_agent_start` is "unknown typed hook ... ignored" (the per-turn announcement protocol never reaches the model); (2) the new hook `before_prompt_build` is BLOCKED for non-bundled plugins unless `plugins.entries.<id>.hooks.allowConversationAccess` (and `allowPromptModification`) are approved, or the manifest declares `contracts.conversationAccess` and the capability is approved; (3) tool search is on by default: the model is offered only `tool_search`/`tool_describe`/`dispatch_action`.
  | experiment | result (robot really reached the table) |
  |---|---|
  | E1 latest, defaults | 0/5 (replies "Start navigating to the table." only) |
  | E2 + tool search off | 0/5 |
  | E3 + hook renamed to before_prompt_build, not approved | 0/5 (hook blocked) |
  | E4 + hook approved (`hooks.allowConversationAccess/allowPromptModification`) | 5/5 |
  | E5 as E4 but tool search left ON | 1 clean success, 1 borderline (0.43 m, "failed" = task timeout), 2 runs started at the table (the go-home step failed): tool search does not look like the blocker, not proven |
  Old OpenClaw 2026.5.31, same test: 5 of 6 reached.
- **agenticros itself**: the public repo was renamed Corebrum Synapse on 2026-10-30 (`packages/agenticros` -> `packages/synapse-openclaw`, plugin id `synapse`). The pin `675f108` is still valid (it is an ancestor of the latest tip, 285 commits behind); the 7 patches of `patches/agenticros` apply 0/7 on the latest tip, and none of the internal features the class layer builds on (`announcementProtocol`, `robotContext`, orchestrated missions) exist there. The internal development repository (56 commits) is 675f108 + 27 commits: the first 7 non-merge ones ARE patches 0001-0007; about 14 more (nav2 tool, VLA skeleton, navigation skill, announcement protocol, tracing, orchestrated missions ...) are not exported as patches yet, the class layer sits on top at 26f633f. The internal repo has no newer commit than 26f633f.
