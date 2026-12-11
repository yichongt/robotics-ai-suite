#!/usr/bin/env python3
"""Free a robot that is wedged against furniture, without restarting the demo.

Why it gets stuck: Nav2's collision_monitor (action "approach") counts raw lidar points inside the robot's
footprint circle (r = 0.22 m, min_points = 20). If the body is already that close to a counter, the time to
collision is 0 for EVERY direction, so all velocity commands are zeroed -- including Nav2's own recovery
behaviours. The costmap looks clean, which is why this is easy to misdiagnose.

What this does: (1) reads the Livox cloud, finds the most open direction around the robot;
(2) sends a short Nav2 goal that way (the helper only forwards /cmd_vel while a Nav2 task is RUNNING);
(3) publishes a small override velocity on /cmd_vel (the collision_monitor has stopped publishing by then)
until the footprint is clear; (4) lets Nav2 finish the short goal and stop.
Usage: source ~/demo/env_ros.sh; python3 ~/demo/unstick.py [--check]
"""
import math
import sys
import time

import numpy as np
import rclpy
from geometry_msgs.msg import Twist
from nav2_msgs.action import NavigateToPose
from rclpy.action import ActionClient
from rclpy.node import Node
from rclpy.qos import qos_profile_sensor_data
from sensor_msgs.msg import PointCloud2
from sensor_msgs_py import point_cloud2 as pc2
from tf2_ros import Buffer, TransformListener

FOOT_R, MIN_PTS = 0.22, 20          # must match collision_monitor FootprintApproach
CLEAR_R = 0.30                      # leave the lock zone with some margin
SPEED, MAX_S, GOAL_DIST = 0.20, 6.0, 0.55
CLOUD = "/robocasa/livox/lidar_nav"


class Unstick(Node):
    def __init__(self):
        super().__init__("unstick")
        self.tfb = Buffer()
        TransformListener(self.tfb, self)
        self.cloud = None
        self.create_subscription(PointCloud2, CLOUD, self._on_cloud, qos_profile_sensor_data)
        self.pub = self.create_publisher(Twist, "/cmd_vel", 10)
        self.ac = ActionClient(self, NavigateToPose, "navigate_to_pose")

    def _on_cloud(self, m):
        self.cloud = m

    def spin_for(self, s):
        t0 = time.time()
        while time.time() - t0 < s:
            rclpy.spin_once(self, timeout_sec=0.05)

    def wait_cloud(self, timeout=15.0):
        self.cloud = None
        t0 = time.time()
        while time.time() - t0 < timeout:
            rclpy.spin_once(self, timeout_sec=0.1)
            if self.cloud is not None:
                try:
                    return self._points(self.cloud)
                except Exception:
                    self.cloud = None
        return None

    def _points(self, m):
        tf = self.tfb.lookup_transform("base_footprint", m.header.frame_id, rclpy.time.Time()).transform
        q = tf.rotation
        x, y, z, w = q.x, q.y, q.z, q.w
        R = np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                      [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                      [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])
        P = np.array([[p[0], p[1], p[2]] for p in pc2.read_points(m, field_names=("x", "y", "z"), skip_nans=True)], float)
        P = P @ R.T + np.array([tf.translation.x, tf.translation.y, tf.translation.z])
        return P[(P[:, 2] >= 0.15) & (P[:, 2] <= 2.0)]

    @staticmethod
    def inside(P, r=FOOT_R):
        return int((np.hypot(P[:, 0], P[:, 1]) < r).sum())

    @staticmethod
    def open_bearing(P):
        """Bearing (rad, base frame) of the most open 45-degree sector."""
        d = np.hypot(P[:, 0], P[:, 1])
        ang = np.arctan2(P[:, 1], P[:, 0])
        best, best_d = 0.0, -1.0
        for a0 in np.radians(np.arange(-180, 180, 45)):
            sel = np.abs((ang - a0 + math.pi) % (2 * math.pi) - math.pi) < math.radians(22.5)
            nearest = float(d[sel].min()) if sel.any() else 9.0
            if nearest > best_d:
                best, best_d = a0, nearest
        return best, best_d

    def pose(self):
        t = self.tfb.lookup_transform("map", "base_footprint", rclpy.time.Time()).transform
        return t.translation.x, t.translation.y, 2 * math.atan2(t.rotation.z, t.rotation.w)


def main():
    check_only = "--check" in sys.argv
    rclpy.init()
    n = Unstick()
    P = n.wait_cloud()
    if P is None:
        print("unstick: no point cloud / TF - is the demo running?")
        return 2
    k = n.inside(P)
    print(f"unstick: {k} lidar points inside the footprint circle (lock when >= {MIN_PTS})")
    if check_only:
        return 0 if k < MIN_PTS else 1
    if k < MIN_PTS:
        print("unstick: not locked, nothing to do")
        return 0
    bearing, nearest = n.open_bearing(P)
    print(f"unstick: escaping towards bearing {math.degrees(bearing):.0f} deg (nearest obstacle there {nearest:.2f} m)")
    x, y, yaw = n.pose()
    gx, gy = x + GOAL_DIST * math.cos(yaw + bearing), y + GOAL_DIST * math.sin(yaw + bearing)
    if not n.ac.wait_for_server(10):
        print("unstick: navigate_to_pose not available")
        return 2
    goal = NavigateToPose.Goal()
    goal.pose.header.frame_id = "map"
    goal.pose.pose.position.x, goal.pose.pose.position.y = gx, gy
    goal.pose.pose.orientation.z, goal.pose.pose.orientation.w = math.sin(yaw / 2), math.cos(yaw / 2)
    fut = n.ac.send_goal_async(goal)
    # let the helper see the task go RUNNING (it arms the WBC), then drive
    n.spin_for(1.5)
    vx, vy = SPEED * math.cos(bearing), SPEED * math.sin(bearing)
    t0, freed = time.time(), False
    while time.time() - t0 < MAX_S:
        m = Twist()
        m.linear.x, m.linear.y = vx, vy
        n.pub.publish(m)
        n.spin_for(0.05)
        if int((time.time() - t0) * 4) % 2 == 0 and n.cloud is not None:
            try:
                if n.inside(n._points(n.cloud), CLEAR_R) < MIN_PTS:
                    freed = True
                    break
            except Exception:
                pass
    print(f"unstick: override ran {time.time() - t0:.1f} s, footprint {'clear' if freed else 'STILL LOCKED'}")
    # let Nav2 finish the short goal on its own (collision_monitor passes it now), then check
    n.spin_for(8.0)
    P2 = n.wait_cloud(5.0)
    k2 = n.inside(P2) if P2 is not None else -1
    x2, y2, _ = n.pose()
    print(f"unstick: pose moved ({x:.2f},{y:.2f}) -> ({x2:.2f},{y2:.2f}); points inside footprint now: {k2}")
    return 0 if 0 <= k2 < MIN_PTS else 1


if __name__ == "__main__":
    sys.exit(main())
