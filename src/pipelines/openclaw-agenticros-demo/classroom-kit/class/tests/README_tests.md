# class/tests

| file | what it checks | how |
|---|---|---|
| `place_names.test.ts` | place-name extraction/lookup/migration and the explicit-command parser (`parseGo`) | moved to the AgenticROS repository: `packages/agenticros/test/class-place-names.test.ts` |
| `replay_toolcalls.py` | **does the model call a tool?** replays the REAL compiled request of one classroom turn N times against OVMS and counts tool calls. Options: `--turn`, `--temp`, `--tool-choice required`, `--rules-in-system`, `--student "<sentence>"`, `--stream`, `--port/--model` (second model) | needs `/tmp/replay_turns.json` from `export_trajectory_turns.sh` |
| `router_proto.py` | the need router (a separate call with a forced tool call): accuracy on 18 sentence types | `python3 class/tests/router_proto.py` (needs OVMS on :8000) |
| `no_false_move.py` | live: chit-chat, questions, negations and unknown places must NOT move the robot | `ssh class@host 'python3 -' < class/tests/no_false_move.py` |
| `e2e_bench.py` | whole chain through the real gateway, judged by the robot's REAL position (reached within 0.45 m? false "arrived" claims?) | `ssh class@host 'python3 - 3' < class/tests/e2e_bench.py` (demo must be up) |

Measured 2026-12-10 (Qwen3-VL-8B INT4, 20 samples per cell, repeated "去冰箱"): rules appended to the user message 0/20 tool calls (also at temperature 0 and 0.2);
`tool_choice=required` 20/20; rules in the system prompt 20/20. Qwen3.5-9B INT8: thinking on 11/12 (10 s per request), thinking off 0/12.

End-to-end (4 sessions, 20 movement turns, robot position as judge): before the fix 5/15 moves really happened, after: 20/20. See the README section "The model skips the tool call".
