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

- Use the `/set_zeros` service when the robot software is running. Source ROS 2 and the workspace in the calling terminal, initialize the motors, and confirm that the robot is at its zeroing reference with inference stopped. The node disables the motors after sending the zeroing commands. This leaves `motor_zero_offset` in YAML unchanged.

  ```bash
  ros2 service call /init_motors std_srvs/srv/Trigger
  ros2 service call /set_zeros std_srvs/srv/Trigger
  ```

> **Note** With either method, **power-cycle the motors** after zeroing so the new hardware zeros take effect.

## Gamepad Controls

Default bindings come from `src/inference/configs/joy/xbox_xinput.yaml`. Customize them with `--joy` as described in [Gamepad Mapping Configuration](configuration.md#gamepad-mapping-configuration).

| Control | Action | Operation |
| --- | --- | --- |
| `X` | `toggle_motors` | Initialize / disable motors (resets inference state to the configured initial policy and first entry) |
| `A` | `reset_joints` | Reset the active policy state, then move to its default joint angles or sync feedback according to `require_reset` |
| `B` | `toggle_inference` | Start / pause inference (requires initialized motors and reset or sensor sync according to the active policy) |
| `Y` | `toggle_joy_control` | Switch gamepad / `/cmd_vel` velocity control |
| `LB` | `play` | Activate or play the selected entry (policy, motion, latent, `live`, or Interrupt) while stopped or running |
| `RB` | `return` | Return to the configured initial policy, stop playback, and disable Interrupt / `live` while stopped or running |
| D-pad left / right | `select_prev` / `select_next` | Select the previous / next entry |
| Right stick | `cmd_vel` | Forward / backward / lateral movement when supported by the policy |
| `LT` / `RT` | `cmd_vel` | Left / right rotation when supported by the policy |

- `LB`, `RB`, and D-pad controls are active only when the configuration registers entries. You can select an entry at any time with the D-pad or a custom shortcut. `LB` and `RB` can take effect while inference is stopped or running. Pausing clears pending switch requests.
- Motors stay enabled while inference is paused. Disable them with `X` or `/deinit_motors`.

## ROS Interfaces

Use the ROS 2 [messages](../src/inference/msg) and [services](../src/inference/srv) generated by `roboparty_inference`. Match `reliable`, `transient_local` QoS to receive the retained catalog and status.

### Services

All services except `/select_policy` use `std_srvs/srv/Trigger`.

| Service | Operation |
| --- | --- |
| `/init_motors` | Initialize and enable motors |
| `/deinit_motors` | Pause inference, reset runtime state, and disable motors |
| `/start_inference` | Start inference (requires initialized motors and reset or sensor sync according to the active policy) |
| `/stop_inference` | Pause inference and clear pending switch requests |
| `/select_policy` | Preselect a policy or a full entry name using `roboparty_inference/srv/SelectPolicy` |
| `/play_selected` | Request playback of the selected entry while stopped or during inference, like `LB` |
| `/return_to_initial` | Request a return to the initial policy and stop playback while stopped or during inference, like `RB` |
| `/clear_errors` | Send a clear-error command. Returns busy during reset. Success confirms only that the command was sent |
| `/set_zeros` | Send zeroing commands and disable motors (requires initialized motors and stopped inference). Power-cycle the motors afterwards |
| `/reset_joints` | Pause inference, reset the active policy state, and asynchronously reset to the default pose or sync feedback according to `require_reset` |
| `/refresh_joints` | Refresh motor status and update joint caches after enabling and before control starts |
| `/read_joints` | Update and read joint states while enabled |
| `/read_imu` | Update and read IMU state |

### Topics

| Topic | Type | Depth and publication schedule |
| --- | --- | --- |
| `/robot_status` | `roboparty_inference/msg/RobotStatus` | 1, on changes and at 5 Hz as a heartbeat |
| `/policy_catalog` | `roboparty_inference/msg/PolicyCatalog` | 1, once after loading at startup |
| `/robot_events` | `roboparty_inference/msg/RobotEvent` | 32, on gamepad and service results, asynchronous operation updates, and runtime errors |

### State and operation results

Use `/robot_status.state` as the software controller state. Treat it as stale when the 5 Hz heartbeat stops. It does not confirm every physical motor enable bit.

| `state` | Meaning |
| --- | --- |
| `disabled` | Motors disabled |
| `enabled` | Motors enabled, without the readiness required by the active policy. `resetting=true` indicates a reset or sync in progress |
| `reset` | Physical reset complete. Pausing inference returns here only when readiness is reset and preserves the active entry |
| `inference` | Inference running |

`/robot_events` reports `operation`, `outcome`, `code`, `message`, `joints` and `state`. A successful reset response means the reset started. Successful play and return responses mean the request was queued. Follow the event until `final_result=true`. `joints` uses the names from `/joint_states`.

| `code` | Meaning |
| --- | --- |
| 0 | OK. Check `outcome` to distinguish start from completion |
| 1 / 2 | Invalid state / busy |
| 3 / 4 | Unknown or ambiguous selection / direct switch denied |
| 5 / 6 | Cancelled / timeout |
| 10 / 11 | Motor offline / motor fault |
| 12 / 13 / 14 | Joint limit violation / fall / invalid policy output |
| 99 | Internal error |

`final_result=false` means started or pending. Reset has an 8-second deadline. Queued policy switches expire after 1 second. Hardware failures use `MOTOR_OFFLINE` or `MOTOR_FAULT` and include affected joints and driver details. Repeated runtime faults are deduplicated until recovery.

The node process returns `0` on normal shutdown, including handled `SIGINT` and `SIGTERM`. Startup, fatal runtime and shutdown errors return the matching code, or `99` for an unclassified exception. Unhandled signal termination is reported by the calling environment. Launch wrappers may return a different code.

### Selection and Playback

1. Build the menu from `/policy_catalog`. Each entry has a full name, policy, kind and optional gamepad shortcuts.
2. Call `/select_policy` with a policy name or full entry name. It changes the selection shared by the gamepad and ROS clients, and does not start playback.
3. Use `selected_entry`, `active_policy`, `active_entry`, `playback_progress`, `executable_entries` and `can_return` from `/robot_status` to update the UI. `executable_entries` lists entries that can be started from the current active entry.

`playback_progress` applies to motion and latent entries. It reaches `1.0` at the final frame. Use the entry kind from `/policy_catalog` to interpret it. Live, interrupt and continuous policy entries report `0`. A completed motion or latent remains active at its final frame.

Both forms below select `wave/motion/wave` without starting playback.

```bash
ros2 service call /select_policy roboparty_inference/srv/SelectPolicy "{name: wave}"
ros2 service call /select_policy roboparty_inference/srv/SelectPolicy "{name: wave/motion/wave}"
```

A joint reset selects the first entry again. During inference, call `/play_selected` only for an entry listed in `executable_entries`. Use `/return_to_initial` to return.
