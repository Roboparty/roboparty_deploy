# Common Operation

[Project Home](../README.md) | [中文](operation_CN.md)

These operations apply to both RPO and RP1. Run all commands from the repository root. See [RPO Deployment](rpo_deploy.md) and [RP1 Deployment](rp1_deploy.md) for robot-specific connections, zeroing references, and policy examples, and [YAML Configuration Reference](configuration.md) for parameter definitions.

## ROS Environment and Build

`tools/start_robot.sh` and `tools/start_camera.sh` use `tools/ros_environment.sh` to select the ROS 2 distribution automatically (`humble` or `jazzy`). If `ROS_DISTRO` is set, the scripts validate and use it. Otherwise they check Humble first, then Jazzy.

For manual builds, service calls, or Python SDK usage, source the matching ROS 2 distribution and build the workspace with the following commands. Replace `<distro>` with `humble` or `jazzy`.

```bash
source /opt/ros/<distro>/setup.bash
colcon build --symlink-install
source install/setup.bash
```

For an existing build, source ROS 2 and `install/setup.bash` in each new terminal. Keep each terminal and workspace on a single ROS 2 distribution.

## Startup, Logs, and Shutdown

Start the robot with the following command. The defaults are `rpo`, `default`, and `xbox_xinput`. Positional arguments `ROBOT POLICY` are also accepted.

```bash
./tools/start_robot.sh --robot ROBOT --policy POLICY [--joy JOY]
```

The script builds the workspace in its own process and starts `inference_session` (inference node) and `joy_session` (joystick node) in background `screen` sessions (camera startup uses `realsense_session` and `camera_session`).

Inspect the background logs with the following commands. Press `Ctrl+A`, then `D` inside `screen` to detach.

```bash
screen -r inference_session
screen -r joy_session
```

Shut down in the order **stop inference → disable motors → quit sessions** using the following commands.

```bash
ros2 service call /stop_inference std_srvs/srv/Trigger
ros2 service call /deinit_motors std_srvs/srv/Trigger
screen -S inference_session -X quit
screen -S joy_session -X quit
```

## Motor Zeroing Workflow

Perform zeroing on initial deployment and after motor servicing, replacement, or zero loss. Refer to [RPO Deployment](rpo_deploy.md#motor-zeroing-initial-setup--zero-loss) and [RP1 Deployment](rp1_deploy.md#motor-zeroing-initial-setup--zero-loss) for physical zeroing poses and robot-specific configurations. Choose one of the following methods.

- The interactive script is recommended for initial setup, maintenance, or partial recalibration. After building and sourcing the workspace, run the following command in an interactive terminal.

  ```bash
  python3 scripts/set_zero.py --config <config>
  ```

  Each motor enters damping mode in configuration order. Move it to the zero pose and press `Enter` to zero, or `Space` to skip.

- Use the `/set_zeros` service when the robot software is running. Source ROS 2 and the workspace in the calling terminal, initialize the motors, and confirm that the robot is at its zeroing reference with inference stopped. Set hardware zeros with the following commands. This leaves `motor_zero_offset` in YAML unchanged.

  ```bash
  ros2 service call /init_motors std_srvs/srv/Trigger
  ros2 service call /set_zeros std_srvs/srv/Trigger
  ```

> **Note** With either method, **power-cycle the motors** after zeroing so the new hardware zeros take effect.

## Gamepad Controls

Default bindings come from `src/inference/configs/joy/xbox_xinput.yaml`. Customize them with `--joy` as described in [Gamepad Mapping Configuration](configuration.md#gamepad-mapping-configuration).

| Control | Action | Operation |
| --- | --- | --- |
| `X` | `toggle_motors` | Initialize / disable motors (disabling resets inference state to the configured initial policy and first entry) |
| `A` | `reset_joints` | Reset runtime state for the active policy; move to default joint angles when `require_reset` is `true`, or only sync joint feedback without moving joints when `false` |
| `B` | `toggle_inference` | Start / pause inference (requires initialized motors and completed joint reset or sensor sync for the active policy) |
| `Y` | `toggle_joy_control` | Switch gamepad / `/cmd_vel` velocity control |
| `LB` | `play` | Activate or play the selected entry (policy, motion, latent, `live`, or Interrupt; works while stopped or running) |
| `RB` | `return` | Return to the configured initial policy, stop playback, and disable Interrupt / `live` |
| D-pad left / right | `select_prev` / `select_next` | Select the previous / next entry |
| Right stick | `cmd_vel` | Forward / backward / lateral movement when supported by the policy |
| `LT` / `RT` | `cmd_vel` | Left / right rotation when supported by the policy |

- `LB`, `RB`, and D-pad controls are active only when the configuration registers entries. You can select an entry at any time with the D-pad or a custom shortcut, and switch the target entry with `LB` or `RB` before starting inference or while running (blocked while joint reset or sensor sync is in progress). Pausing clears pending switch requests.
- Motors stay enabled while inference is paused. Disable them with `X` or `/deinit_motors`.

## Service Interfaces

Source ROS 2 and the workspace in the calling terminal while the node is running. All services use `std_srvs/srv/Trigger`.

| Service | Operation |
| --- | --- |
| `/init_motors` | Initialize and enable motors |
| `/deinit_motors` | Pause inference, reset runtime state, and disable motors |
| `/start_inference` | Start inference (requires initialized motors and completed joint reset or sensor sync for the active policy) |
| `/stop_inference` | Pause inference and clear pending switch requests |
| `/clear_errors` | Clear motor errors |
| `/set_zeros` | Set current motor-shaft positions as hardware zeros (motors initialized, inference stopped) |
| `/reset_joints` | Pause inference, reset state for the active policy, and move to default pose or sync sensor data according to `require_reset` |
| `/refresh_joints` | Refresh motor status through each driver and update joint caches |
| `/read_joints` | Update and read joint states |
| `/read_imu` | Update and read IMU state |

Read joint states with the following service call.

```bash
ros2 service call /read_joints std_srvs/srv/Trigger
```
