# RPO Deployment

[Project Home](../README.md) | [中文](rpo_deploy_CN.md)

This guide covers the 23-motor DM / CAN `rpo` configuration. Except for source retrieval, run commands from the repository root on the controller. Complete environment setup and workspace build as deployment prerequisites. Follow the wiring, zeroing, and startup instructions below. The CAN mapping, serial interface, and waist offset described here apply to RPO.

See [Common Operation](operation.md) for build, environment loading, logs, shutdown, gamepad, and services. Parameter definitions and array ordering are documented in the [YAML Configuration Reference](configuration.md).

## Environment Setup

### Controller Connection

The validated platforms are **Orange Pi 5 Plus** with `Ubuntu 22.04` and kernel `5.10`, and **RDK X5** with `Ubuntu 22.04` and kernel `6.1.83`. See [Orange Pi 5 Plus Wiki](http://www.orangepi.cn/orangepiwiki/index.php/Orange_Pi_5_Plus) and [RDK X5 Doc](https://d-robotics.github.io/rdk_doc/Quick_start/hardware_introduction/rdk_x5) for connection instructions and related resources. [Ubuntu 22.04](https://releases.ubuntu.com/22.04/) provides OS release resources.

Use the actual account name when configuring [real-time priority](#real-time-priority), such as `orangepi` on Orange Pi or `sunrise` on RDK X5.

### Software Dependencies

Install ROS 2 Humble or Jazzy using the [Humble installation guide](https://docs.ros.org/en/humble/Installation.html) or [Jazzy installation guide](https://docs.ros.org/en/jazzy/Installation.html). Use an operating system supported by the selected ROS distribution. The startup scripts select the ROS environment as described in [Common Operation](operation.md#ros-environment-and-build).

Install deployment dependencies on the controller.

```bash
sudo apt update && sudo apt install -y ccache libfmt-dev libspdlog-dev libeigen3-dev screen zlib1g-dev
```

Gamepad control requires the ROS 2 `joy` package. Install the package for the selected distribution.

```bash
# Humble
sudo apt install -y ros-humble-joy

# Jazzy
sudo apt install -y ros-jazzy-joy
```

Install the Python dependencies used by repository scripts such as `scripts/set_zero.py`.

```bash
sudo apt install -y python3-yaml python3-numpy
```

### Source Code

Clone the repository and initialize its submodules.

```bash
git clone --recursive https://github.com/Roboparty/roboparty_deploy.git
cd roboparty_deploy
git submodule update --init --recursive
```

### Real-time Priority

Configure real-time priority permissions for the runtime account. Open `/etc/security/limits.conf` and append the following entries, replacing `your_username` with the actual account name.

```bash
your_username   -   rtprio   98
your_username   -   memlock  unlimited
```

Restart the device to apply the configuration, then run `ulimit -r`. The expected output is `98`.

### Real-time Kernel

Install the **5.10 real-time kernel** on Orange Pi 5 Plus with the following commands. RDK X5 uses the project-provided image with a preinstalled real-time kernel and can skip these commands.

```bash
cd assets
sudo apt install ./*.deb
cd ..
```

### AP Configuration (Optional)

A WiFi access point provides a wireless debugging connection to the controller. Configuration files are in `tools/create_ap/`.

A single wireless adapter has limited access to external wireless networks while in AP mode. Use a wired connection to download packages and dependencies. Before stopping the AP service to restore wireless access, connect to the controller through a monitor or wired network so the session remains available.

```bash
sudo systemctl stop create_ap.service
```

Install the AP utility and service file.

```bash
sudo cp tools/create_ap/create_ap /usr/bin/
sudo chmod +x /usr/bin/create_ap
sudo cp tools/create_ap/create_ap.service /etc/systemd/system/
```

Install the configuration for the controller in use. For Orange Pi 5 Plus, run the following command.

```bash
sudo cp tools/create_ap/create_ap_orangepi.conf /etc/create_ap.conf
```

For RDK X5, run the following command.

```bash
sudo cp tools/create_ap/create_ap_sunrise.conf /etc/create_ap.conf
```

> **Note** The default hotspot `SSID` is `atom` and `PASSPHRASE` is `jujujuju`. Edit the corresponding fields in `/etc/create_ap.conf` to change them.

Enable the service at boot and start it.

```bash
sudo systemctl daemon-reload
sudo systemctl enable --now create_ap.service
```

## Hardware Configuration

Configure motor IDs and the IMU baud rate and output frequency before connecting the hardware.

- Configure motor IDs with the Damiao utility according to the [RoboParty RPO Product Installation Manual](https://roboparty.feishu.cn/wiki/OiO2wF4NiiE08Yk1yJjcgnumnUw). See the [Damiao documentation](https://gitee.com/kit-miao/damiao-document) for utility instructions.
- The IMU defaults to `921600` baud and `500 Hz` output. The output frequency must exceed `200 Hz`. See the [HiPNUC Product Manual](https://www.hipnuc.com/resource_hi14.html) for configuration instructions. Update `src/inference/robots/rpo/robot.yaml` if using another baud rate.

## Hardware Connection

Without udev bindings, motor CAN interfaces are numbered from `can0` in USB connection order. The default mapping is shown below.

| Interface | Connected motors |
| --- | --- |
| `can0` | Left leg |
| `can1` | Right leg and waist |
| `can2` | Left hand |
| `can3` | Right hand |

> **Recommendation** Connect USB-to-CAN adapters to the controller's USB 3.0 ports. When a hub is needed, use a USB 3.0 hub connected to a USB 3.0 port. The IMU and gamepad may use USB 2.0 ports. See the [RoboParty RPO Wiring Instructions](https://roboparty.feishu.cn/wiki/QeY2wozbiiIivlkBfdccvqVlnog) for details.

### Manual Configuration (Not Recommended)

Without udev rules, connect the adapters in the order above. After connecting the adapters and IMU, configure the CAN interfaces and IMU serial permissions.

```bash
sudo ip link set canX up type can bitrate 1000000
sudo ip link set canX txqueuelen 1000
sudo chmod 666 /dev/ttyUSB0
```

Replace `canX` with each interface from `can0` through `can3`, and run both `ip link` commands for every interface.

### udev Rules (Recommended)

The udev rules bind devices to physical USB ports, making interface names and configuration independent of connection order. `assets/99-auto-up-devs-orangepi.rules` and `assets/99-auto-up-devs-sunrise.rules` apply to wiring matching the [RoboParty RPO Wiring Instructions](https://roboparty.feishu.cn/wiki/QeY2wozbiiIivlkBfdccvqVlnog).

For other wiring layouts, inspect the USB events with `sudo udevadm monitor` and update each `KERNELS` entry to match the actual port. For example, the device path `/devices/pci0000:00/0000:00:14.0/usb3/3-8` corresponds to `KERNELS` value `3-8`. Ports behind a hub use the `3-8.x` form. Use the actual path observed on the controller.

After updating the rules, install the file for the controller. For Orange Pi 5 Plus, run the following command.

```bash
sudo cp assets/99-auto-up-devs-orangepi.rules /etc/udev/rules.d/
```

For RDK X5, run the following command.

```bash
sudo cp assets/99-auto-up-devs-sunrise.rules /etc/udev/rules.d/
```

Reload the rules and trigger them.

```bash
sudo udevadm control --reload
sudo udevadm trigger
```

Restart the controller. The rules also configure the IMU serial port. After they take effect, the CAN interfaces should be configured and enabled automatically. Check their status with `ip a`.

## Motor Zeroing (Initial Setup / Zero Loss)

Perform zeroing on initial deployment and after motor servicing, replacement, or zero loss. Two methods are available. The interactive script supports individual motors, initial setup, and partial recalibration. The `/set_zeros` service can be used when the robot software is running, the motors are initialized, and inference is stopped. Both methods set hardware zeros. They do not change the YAML software offsets.

### Interactive Script

Stop inference and disable the motors before closing the robot node and any other process accessing the same motor hardware. Then run the script.

1. Confirm that the CAN interfaces and, if used, udev mappings are working.
2. Check `scripts/config/set_zero_rpo.yaml` and ensure that motor IDs, CAN interfaces, and motor models match the hardware.
3. In a terminal at the repository root, source the ROS 2 environment, build the workspace, source the workspace environment, and run the script. Replace `<distro>` with `humble` or `jazzy`.

```bash
source /opt/ros/<distro>/setup.bash
colcon build --symlink-install
source install/setup.bash
python3 scripts/set_zero.py --config scripts/config/set_zero_rpo.yaml
```

The script processes motors in configuration order and applies damping so each motor can be moved by hand. At each prompt, move the motor to its zero position. Press `Enter` to send the zero command or `Space` to skip the motor.
Power-cycle the motors after zeroing so the new hardware zeros take effect.

### Service

Start the robot software from the repository root. The script builds the inference package and its dependencies, then starts the nodes in background `screen` sessions.

```bash
./tools/start_robot.sh
```

In the calling terminal, source ROS 2 and the workspace environment, then initialize the motors. Replace `<distro>` with `humble` or `jazzy`.

```bash
source /opt/ros/<distro>/setup.bash
source install/setup.bash
ros2 service call /init_motors std_srvs/srv/Trigger
```

Position the robot at its physical zeroing reference and confirm that inference is stopped before calling the service.

```bash
ros2 service call /set_zeros std_srvs/srv/Trigger
```

Power-cycle the motors after zeroing so the new hardware zeros take effect.

The [Motor Zeroing Workflow](operation.md#motor-zeroing-workflow) also describes these methods and their common prerequisites.

## Start Software

> **Warning** Complete motor zeroing and read the [RoboParty RPO Safety Operation Guide](https://roboparty.feishu.cn/wiki/ZGtnwpHCjii2XykBYMGchoBBnSl) before startup.

The waist software offset in `src/inference/robots/rpo/robot.yaml` must match the calibration method. Use the following configuration as a reference.

```yaml
motor_zero_offset:
    [0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
     0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 2.093,
     0.0, 0.0, 0.0, 0.0, 0.0,
     0.0, 0.0, 0.0, 0.0, 0.0]
```

- Retain `2.093` when calibrating with the waist yaw limit block.
- Change `2.093` to `0.0` when calibrating with the 3D-printed waist yaw fixture.

Start the robot after completing the configuration. Running without arguments selects `rpo` and the `default` policy. The `policy` argument selects a configuration from `src/inference/robots/rpo/configs/`. The following commands are examples for different policies.

```bash
./tools/start_robot.sh
./tools/start_robot.sh --robot rpo --policy default
./tools/start_robot.sh --robot rpo --policy amp
./tools/start_robot.sh --robot rpo --policy beyondmimic
./tools/start_robot.sh --robot rpo --policy getup
./tools/start_robot.sh --robot rpo --policy interrupt
```

Before running `parkour`, launch the camera and depth processing in a separate terminal to provide the `/depth_obs` observation.

```bash
./tools/start_camera.sh --policy parkour
```

Then start the `parkour` policy.

```bash
./tools/start_robot.sh --robot rpo --policy parkour
```

See [Common Operation](operation.md#startup-logs-and-shutdown) for logs and safe shutdown.
