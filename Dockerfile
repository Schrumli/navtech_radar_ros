# Navtech RAS-3 raw-FFT publisher — ROS 2 Jazzy
#
# Builds the `colossus_publisher` node, which connects to the radar over TCP
# (Colossus protocol) and publishes:
#   /radar_data/fft_data            (messages/msg/RadarFftDataMessage)
#   /radar_data/configuration_data  (messages/msg/RadarConfigurationMessage)
#
# The node reaches the radar purely over the network, so the container needs
# no privileged access or host devices — only a route to the radar's IP.

FROM ros:jazzy-ros-base

ARG DEBIAN_FRONTEND=noninteractive

# --- Build + ROS dependencies -------------------------------------------------
# nav_ros/CMakeLists.txt pulls in the SDK (protobuf/network/...), tf2, OpenCV
# and protobuf. package.xml only lists the rcl/msg deps, so the rest are
# installed explicitly here.
RUN apt-get update && apt-get install -y --no-install-recommends \
      build-essential \
      cmake \
      git \
      protobuf-compiler \
      libprotobuf-dev \
      libboost-dev \
      libasio-dev \
      libopencv-dev \
      ros-jazzy-sensor-msgs \
      ros-jazzy-tf2 \
      ros-jazzy-tf2-ros \
    && rm -rf /var/lib/apt/lists/*

# --- Navtech IASDK (C++17) ----------------------------------------------------
# CMake hard-codes SDK_PATH = $ENV{HOME}/iasdk/cpp_17/src, and $HOME is /root
# in this image, so the SDK must be cloned to /root/iasdk. Defaults to the
# public mirror; override with --build-arg SDK_REPO=... to use Navtech's
# official bitbucket (https://bitbucket.org/navtechradar/iasdk-public.git).
ARG SDK_REPO=https://github.com/norlab-ulaval/iasdk_navtech_radar.git
ARG SDK_REF=master
RUN git clone --depth 1 --branch "${SDK_REF}" "${SDK_REPO}" /root/iasdk

# --- Build the workspace (colcon also compiles the SDK libraries) -------------
WORKDIR /ros2_ws
COPY . /ros2_ws/

# -include cstdint/utility: the IASDK relies on transitive includes that
# GCC 13 (Ubuntu 24.04 / Jazzy) no longer provides — e.g.
# Colossus_message_types.h uses std::uint8_t and Socket.cpp uses
# std::exchange without including the corresponding headers.
RUN . /opt/ros/jazzy/setup.sh \
    && colcon build \
         --symlink-install \
         --cmake-args -DCMAKE_BUILD_TYPE=Release \
                      -DCMAKE_CXX_FLAGS="-include cstdint -include utility"

# --- Runtime ------------------------------------------------------------------
COPY docker/entrypoint.sh /entrypoint.sh
RUN chmod +x /entrypoint.sh
ENTRYPOINT ["/entrypoint.sh"]

# Override the radar endpoint at run time with -e RADAR_IP=... / -e RADAR_PORT=...
#
# `exec` the installed binary directly (not `ros2 run`) so the node becomes
# PID 1. Docker delivers SIGINT/SIGTERM to PID 1, and rclcpp's own signal
# handler then stops the spin loop cleanly — so Ctrl+C / `docker stop` work.
CMD ["bash", "-lc", "exec /ros2_ws/install/navtech_nav_ros/lib/navtech_nav_ros/colossus_publisher --ros-args \
        --params-file src/launch_ros/config/colossus_publisher.yaml \
        -p radar_ip:=${RADAR_IP:-192.168.123.161} \
        -p radar_port:=${RADAR_PORT:-6317}"]
