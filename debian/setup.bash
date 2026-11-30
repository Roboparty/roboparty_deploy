#!/bin/bash
_deploy_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
_ros_setup="/opt/ros/@ROS_DISTRO@/setup.bash"
if [ -f "$_ros_setup" ]; then
    source "$_ros_setup"
fi
source "$_deploy_dir/install/setup.bash"
