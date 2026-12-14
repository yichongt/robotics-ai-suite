# Classroom kit: teach a humanoid robot places by chat

A 20-30 minute student exercise built on the OpenClaw + AgenticROS navigation demo. Students open the OpenClaw web
chat, **teach the robot named standing points** in a simulated kitchen ("remember the fridge at x=-2.4 y=0, facing
180 degrees"), then send it there ("go to the fridge", "first the coffee machine, then back to the start"). A
background reinforcement-learning run (UniLab MicroDuck PPO) trains next to the demo and students can watch its
results at different training steps.

```
web chat (OpenClaw gateway) -> Qwen3-VL-8B INT4 on OVMS -> AgenticROS plugin (classroom mode) -> rosbridge
   -> Nav2 + FAST-LIO relocalisation -> SONIC whole-body controller (NPU) -> RoboCasa / MuJoCo simulator
```

Classroom mode keeps the small model reliable by moving the work that it does badly into code: the place book, the
safety check and the movement itself are executed by the plugin; the model only picks a tool or answers in words.
The measurements behind that design are in [docs/design-notes.md](docs/design-notes.md).

## What is in this directory

| Path | Content |
|---|---|
| `demo/` | start/stop/health scripts of the simulator + WBC + FAST-LIO + Nav2 + rosbridge stack, background RL (`rl_background.sh`), classroom simulator launcher without cameras (`sim_launch.py`) |
| `class/` | classroom mode switch (`class_mode.sh on/off`), the buttons behind the desktop icons (`btn.sh`, `install_desktop.sh`), input method, chat reset, kitchen plan and standing-point data, per-turn rules (`protocol.class.txt`) |
| `class/instructor_runbook.md`, `class/student_task_card.md` | instructor and student handouts (Chinese) |
| `loadtest/rl_run.sh`, `loadtest/pin.py` | run-time helpers of the RL icons (`demo/rl_background.sh` calls them from `~/loadtest/`) |
| `class/tests/` | replay and end-to-end test harnesses (tool-call replay against OVMS, real-position benchmark through the gateway) |
| `docs/design-notes.md` | dated notes: what was measured, what failed, what was fixed |

## Where the rest lives

* **Plugin code** (place-book tools, place-name parsing, the classroom branch of the context hook, optional hook
  timeout, `ROSBRIDGE_ADDRESS`) and its unit tests are part of AgenticROS itself: branch `yct/classroom-mode` of the
  AgenticROS development repository, with `docs/classroom-mode.md`. Classroom mode is off by default; with it off the
  plugin behaves as before.
* **Machine installation and replication** (OS packages, OpenClaw/OVMS/ROS/WBC/Nav2 builds, model staging, the pinned list of source
  repositories and of every download, the new-machine runbook) is maintained in the same internal AgenticROS branch, directory
  `deploy/classroom-kit`. It depends on internal repositories, mirrors and lab machines and is not part of this directory.
  Two details the scripts here rely on: the WBC simulator config must use DDS domain 99 (`DOMAIN_ID: 99` in `g1_29dof_sonic_model12.yaml`),
  and the WBC controller needs a local patch that makes its 500 ms LowState timeout configurable (otherwise a 0.6 s simulator stall stops it).

## Assumptions

* Ubuntu 24.04, ROS 2 Jazzy, Intel Core Ultra (iGPU + NPU), 30 GB RAM or more.
* RoboCasa SONIC simulator (layout 3, style 8, `SonicG1`, GRAIL sample `pickup_table__apple_0__000`), FAST-LIO map
  `robocasa_03`; the standing points and the obstacle clearance grid in `class/` describe this one map.
* OpenClaw `2026.5.31` (the pinned submodule) with the AgenticROS plugin; the newest OpenClaw needs plugin changes
  (see the last section of the design notes).
* `demo/` and `class/` are meant to be installed as `~/demo` and `~/class` of a dedicated account; the scripts use
  those paths.

## Typical use on a prepared machine

```bash
~/class/class_mode.sh on          # classroom mode (prompt, tools, simulator knobs); restart the demo afterwards
~/demo/start_all.sh               # simulator -> WBC -> FAST-LIO -> Nav2 -> rosbridge, about 1.5 min with cached models
~/demo/health.sh [--fix]          # robot stuck / map server inactive / sensors dead
~/class/class_reset.sh            # between student groups (clears the place book and the chat)
~/class/class_mode.sh off         # back to the original demo
bash ~/class/install_desktop.sh   # desktop icons for the students
```
