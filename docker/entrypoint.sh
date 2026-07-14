#!/bin/bash
# Source ROS 2 and this workspace's overlay, then exec the container command.
set -e
source /opt/ros/humble/setup.bash
source /ros2_ws/install/setup.bash
exec "$@"
