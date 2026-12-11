#!/usr/bin/env python3
"""Floor plans for the class from the real scene: occupancy grid + fixture footprints (map frame, origin = robot start, +x = robot forward).
Outputs: plan_instructor.png (stand points + coordinates), plan_student.png (names + grid, no answers), places_candidates.json."""
import json, math, os, matplotlib; matplotlib.use("Agg")
import matplotlib.pyplot as plt, matplotlib.patches as pa, numpy as np
from PIL import Image
import warnings; warnings.filterwarnings("ignore"); import matplotlib.font_manager as _fm
_have = {f.name for f in _fm.fontManager.ttflist}
_cjk = [n for n in ("Noto Sans CJK SC", "Noto Sans CJK JP", "WenQuanYi Zen Hei", "Droid Sans Fallback") if n in _have]
assert _cjk, "no CJK font known to matplotlib: Chinese labels would render as boxes"
plt.rcParams["font.sans-serif"] = _cjk + ["DejaVu Sans"]; plt.rcParams["axes.unicode_minus"] = False
D = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))  # kit root
fx = json.load(open(f"{D}/class/fixtures.json"))["fixtures"]
im = np.array(Image.open(os.environ["MAP_PGM"]))  # MAP_PGM = robocasa_03/robocasa_fastlio.pgm of the humanoid navigation package
res, ox, oy = 0.05, -3.977778, -4.153194; H, W = im.shape
ext = [ox, ox + W * res, oy, oy + H * res]
# Only places whose standing points are >= 0.85 m apart and >= 0.85 m from the counter fronts (microwave/dishwasher/shelves/plant dropped:
# they collapse onto the stove / coffee-machine / sink standing points).
LABELS = {"fridge_right_group": "冰箱", "sink_main_group": "水池", "stove_right_group": "灶台",
          "coffee_machine_right_group": "咖啡机", "toaster_oven_main_group": "小烤箱", "grail_table_grail_group": "桌子"}
STAND_OFF = 0.85   # metres from the fixture's front face to base_footprint: localisation error (~0.15) + goal error (<=0.3) + footprint radius (0.22) must not reach it
def footprint(name):
    v = fx[name]; cx, cy = v["map_xy"]; sx, sy = v["size"][0], v["size"][1]; yaw = math.radians(v["map_yaw_deg"])
    return cx, cy, sx, sy, yaw
def rect(cx, cy, sx, sy, yaw):
    c, s = math.cos(yaw), math.sin(yaw); pts = []
    for dx, dy in ((-sx/2, -sy/2), (sx/2, -sy/2), (sx/2, sy/2), (-sx/2, sy/2)): pts.append((cx + c*dx - s*dy, cy + s*dx + c*dy))
    return pts
def front_map(name):   # world front = (sin(rot), -cos(rot)); map frame = world rotated by -pi
    rot = fx[name]["world_rot"]; return (-math.sin(rot), math.cos(rot))
cands = {}
for name, lab in LABELS.items():
    if name == "grail_table_grail_group":
        cands[lab] = {"x": -0.5, "y": 0.0, "yaw_deg": 0.0, "src": name, "note": "class home pose, 0.75 m in front of the table (spawn pose (0,0) is too close to it)"}; continue
    cx, cy, sx, sy, yaw = footprint(name); fxm, fym = front_map(name)
    depth = sy                               # local y = depth
    d = depth / 2 + STAND_OFF
    if name in ("coffee_machine_right_group", "microwave_right_group", "toaster_oven_main_group", "plant_main_group", "shelves_right_group"):
        d = 0.325 + 0.65 + (STAND_OFF - 0.65) + 0.08   # sits on a 0.65 m deep counter: stand off the COUNTER edge, not the item
        if name == "coffee_machine_right_group": cx_, cy_ = cx, cy
    sx_, sy_ = cx + fxm * d, cy + fym * d
    cands[lab] = {"x": round(sx_, 2), "y": round(sy_, 2), "yaw_deg": round(math.degrees(math.atan2(-fym, -fxm)), 0), "src": name, "obj_xy": [cx, cy]}
json.dump(cands, open(f"{D}/class/places_candidates.json", "w"), ensure_ascii=False, indent=1)

def base(ax, student):
    ax.imshow(im, cmap="gray", extent=ext, vmin=0, vmax=254, alpha=0.55, interpolation="nearest")
    for name, v in fx.items():
        if v.get("cls") in ("Counter", "HingeCabinet", "SingleCabinet", "Box", "OpenCabinet", "Drawer") and "stack" not in name and name not in LABELS:
            cx, cy, sx, sy, yaw = footprint(name); ax.add_patch(pa.Polygon(rect(cx, cy, sx, sy, yaw), closed=True, fc="#d9d9d9", ec="#aaaaaa", lw=0.5, alpha=0.7))
    for name, lab in LABELS.items():
        cx, cy, sx, sy, yaw = footprint(name); col = "#f4a261" if lab == "桌子" else "#6aa5d6"
        ax.add_patch(pa.Polygon(rect(cx, cy, sx, sy, yaw), closed=True, fc=col, ec="k", lw=0.8, alpha=0.85))
    ax.set_xticks(np.arange(-4, 2.01, 0.5)); ax.set_yticks(np.arange(-4.5, 1.51, 0.5)); ax.grid(True, color="#888", lw=0.4, alpha=0.6)
    ax.set_xlim(-4.0, 1.9); ax.set_ylim(-4.2, 1.6); ax.set_aspect("equal"); ax.tick_params(labelsize=7)
    ax.set_xlabel("x（米）→ 机器人出发时的正前方", fontsize=9); ax.set_ylabel("y（米）→ 出发时的左手边", fontsize=9)
    ax.add_patch(pa.Circle((-0.5, 0), 0.12, fc="#e63946", ec="k")); ax.annotate("", xy=(0.05, 0), xytext=(-0.5, 0), arrowprops=dict(arrowstyle="-|>", color="#e63946", lw=2))
    ax.text(-0.45, -0.28, "机器人出发点\n(-0.5, 0) 朝向 0°", fontsize=8, color="#e63946")
    for name, lab in LABELS.items():
        cx, cy, *_ = footprint(name)
        dy = 0.0 if lab != "桌子" else 0.0
        ax.text(cx + (0.12 if lab in ("冰箱", "灶台", "咖啡机", "微波炉", "置物架", "桌子") else 0), cy + (0.17 if lab in ("水池", "洗碗机", "小烤箱", "绿植") else 0.0), lab, fontsize=9, ha="left" if lab in ("冰箱", "灶台", "咖啡机", "微波炉", "置物架", "桌子") else "center", weight="bold")
# compass for heading
def compass(ax):
    ax.text(1.0, 1.45, "朝向角（度）：\n0° 朝右 →\n90° 朝上 ↑\n180° 朝左 ←\n−90° 朝下 ↓", fontsize=8, va="top", bbox=dict(fc="white", ec="k", lw=0.6))
fig, ax = plt.subplots(figsize=(8.6, 8.2), dpi=130); base(ax, False); compass(ax)
for lab, c in cands.items():
    if lab == "桌子": continue
    ax.plot(c["x"], c["y"], "x", color="#2a9d8f", ms=8, mew=2)
    a = math.radians(c["yaw_deg"]); ax.annotate("", xy=(c["x"] + 0.35 * math.cos(a), c["y"] + 0.35 * math.sin(a)), xytext=(c["x"], c["y"]), arrowprops=dict(arrowstyle="-|>", color="#2a9d8f", lw=1.5))
    ax.text(c["x"] + 0.08, c["y"] - 0.2, f"{lab}站位\n({c['x']}, {c['y']}) {int(c['yaw_deg'])}°", fontsize=6.5, color="#1b6b61")
ax.set_title("教师版：厨房平面图（含参考站位，待实机验证）", fontsize=11); fig.tight_layout(); fig.savefig(f"{D}/class/plan_instructor.png"); plt.close(fig)
fig, ax = plt.subplots(figsize=(8.6, 8.2), dpi=130); base(ax, True); compass(ax)
ax.set_title("厨房平面图：每格 0.5 米。冰箱、水池等是设施本身；机器人要站在设施前面（站位点）", fontsize=10); fig.tight_layout(); fig.savefig(f"{D}/class/plan_student.png"); plt.close(fig)
print(json.dumps(cands, ensure_ascii=False))
