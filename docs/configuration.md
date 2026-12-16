# YAML Configuration Reference

[Project Home](../README.md) | [中文](configuration_CN.md)

See [RPO Deployment](rpo_deploy.md), [RP1 Deployment](rp1_deploy.md), and [Common Operation](operation.md) for deployment and operation.

## Files and Loading

| File | Reader | Purpose |
| --- | --- | --- |
| `src/inference/robots/<robot>/robot.yaml` | `RobotInterface` | Hardware configuration (top-level `imu` / `motors` / `robot`) |
| `src/inference/robots/<robot>/configs/<policy>.yaml` | `inference_node` | Single-policy or suite switching configuration (top-level) |
| `src/inference/configs/joy/<joy>.yaml` | `inference_node` | Gamepad bindings |
| `src/camera/configs/parkour.yaml` | `depth_node` | Depth processing parameters (`depth_node.ros__parameters`) |
| `src/camera/configs/realsense_d435i.yaml` | `rs_launch.py` in the `realsense2_camera` package | RealSense launch parameters (top-level) |
| `scripts/config/set_zero_*.yaml` | `scripts/set_zero.py` | Motor zeroing configuration (top-level) |

Select configurations with `--robot`, `--policy`, and `--joy`. `--joy` also accepts an absolute path. Rebuild after adding YAML files and restart nodes after editing parameters.

| Robot | Motors | Hardware interface | Policy directory |
| --- | --- | --- | --- |
| `rpo` | `23` | DM / CAN, HIPNUC serial | `src/inference/robots/rpo/configs/` |
| `rp1_24dof` | `24` | LRO / CAN FD, HIPNUC CAN | `src/inference/robots/rp1_24dof/configs/` |
| `rp1` | `28` | LRO / CAN FD, HIPNUC CAN | `src/inference/robots/rp1/configs/` |

## Robot Hardware Configuration

`N` is the motor count and `B` is the bus count.

### IMU

| Parameter | Type / length | Description |
| --- | --- | --- |
| `imu.imu_id` | `int` | Device ID, matching CAN frames or identifying the serial configuration |
| `imu.imu_interface_type` | `str` | `HIPNUC` supports `serial` / `can`, and `MCT7123` supports `serial` / `canfd` |
| `imu.imu_interface` | `str` | Serial path or SocketCAN interface name |
| `imu.imu_type` | `str` | Driver type, either `HIPNUC` or `MCT7123` |
| `imu.baudrate` | `int` | Serial baud rate or CAN bitrate |

### Motors and Buses

| Parameter | Type / length | Description |
| --- | --- | --- |
| `motors.motor_id` | `int[N]` | Motor IDs concatenated by bus order, unique per bus |
| `motors.motor_interface_type` | `str[B]` | Protocol per bus (`can` / `canfd`) |
| `motors.motor_interface` | `str[B]` | Interface name per bus, defining the grouping order |
| `motors.motor_num` | `int[B]` | Motor count per bus, with the sum equal to `N` |
| `motors.motor_type` | `str[B]` | Driver per bus, chosen from `DM` / `LRO` / `EVO` / `RP` / `XYN` |
| `motors.motor_model` | `int[N]` | Model enumeration, DM `0=DM4340P_48V`, `1=DM10010L_48V`, LRO `0=5550`, `1=6562`, `2=8462`, `3=10062` |
| `motors.master_id_offset` | `int` | DM host feedback ID offset |
| `motors.motor_zero_offset` | `float[N]` | Software offset in rad, added to feedback and subtracted from commands. Hardware zeros are written during calibration |

`motor_id`, `motor_model`, and `motor_zero_offset` must use the same order.

### Robot Mapping and Control

| Parameter | Type / length | Description |
| --- | --- | --- |
| `robot.type` | `str` | Closed-chain decoupling type, either `rpo` or `rp1` (`rp1_24dof` uses `rp1`) |
| `robot.motor_sign` | `int[N]` | Motor direction in motor order (`1` / `-1`) |
| `robot.close_chain_motor_idx` | `int[4]` | Closed-chain motor indices in `motor_id` (0-based, left pair then right pair) |
| `robot.urdf2motor` | `int[N]` | Motor index for logical joint `j` (`0..N-1` permutation) |
| `robot.extrinsic_R` | `float[9]` | Row-major `3 × 3` IMU mounting rotation matrix |

## Inference Policy Configuration

Policy YAML files use top-level fields and support two forms.

- A single-policy configuration defines one model and its parameters. It can run independently or be included in a suite.
- A suite references single-policy configurations with `policies` and defines `initial`, `transition_duration`, and `transitions`. Entries support shorthand `- default` or `{ ref, name, override }`. All policies in a suite must share `joint_num`, `dt`, and `decimation`. Other parameters remain specific to each policy.

The following example is from `src/inference/robots/rpo/configs/beyondmimic.yaml`.

```yaml
policies:
  - default
  - wave
  - ref: wave
    name: dance0
    override:
      model: "policy_dance0.onnx"
      motions: ["dance0.npz"]
  - ref: wave
    name: dance1
    override:
      model: "policy_dance1.onnx"
      motions: ["dance1.npz"]
  - ref: wave
    name: reach
    override:
      model: "policy_reach.onnx"
      motions: ["reach.npz"]

initial: default
transition_duration: 0.25
```

### Models, Assets, and Observation Layout

| Parameter | Type / length | Description |
| --- | --- | --- |
| `model` | `str` | ONNX model path, relative to `src/inference/robots/<robot>/models/` or absolute |
| `motions` | `str[]` | Optional motion NPZ files, relative to `src/inference/robots/<robot>/motions/` |
| `latents` | `str[]` | Optional UFO latent NPZ files, relative to `src/inference/robots/<robot>/latents/` |
| `obs_layout` | `str` | Observation order, per-frame sizes, and optional taps |
| `frame_stack` | `int` | History capacity, a positive integer greater than all taps |
| `obs_stack_order` | `str` | Stack order, either `frame_major` or `obs_major` |
| `obs_history_zero_init` | `bool` | History initialization. `true` fills older slots with zeros and `false` fills history on the first step |
| `policies` / `initial` | `list` / `str` | Suite policies and initial policy |
| `transitions` | `str[]` | Use policy names, indices, or `*` with `->` for one-way switches or `<->` for two-way switches. `["none"]` disables policy switches |
| `transition_duration` | `float` | Cross-policy action, `kp`, and `kd` blend time in s. Set `0` to disable blending |

Observation entries use `name:size` or `name:size@tap|tap`. Tap `0` is the current frame and `1` is the previous step. Omit taps to use all history frames.

| Observation | Dimension | Description |
| --- | --- | --- |
| `ang_vel` | `3` | Body angular velocity |
| `gravity_b` | `3` | Unit gravity vector in body frame |
| `cmd_vel` | `3` | Target forward, lateral, and yaw velocity |
| `dof_pos` | `joint_num` | Joint positions minus default angles (policy order) |
| `dof_vel` | `joint_num` | Joint velocities (policy order) |
| `last_action` | `joint_num` | Previous target position projected into active policy action space |
| `prev_action` | `joint_num` | Raw previous model output in policy order, reset to zero on policy changes and replay |
| `motion_beyondmimic` | `2 × joint_num` | Reference joint positions and velocities (needs `motions`) |
| `motion_mimiclite` | `len(reference_steps) × (12 + joint_num)` | Motion reference window described in [Motion Reference](#motion-reference) |
| `partymimic_proprio` | `3 × joint_num + 6` | Per-frame concatenation of `dof_pos`, `dof_vel`, `ang_vel`, `gravity_b`, `prev_action` |
| `partymimic_quat` | `8` | Robot and reference orientations in the motion frame (`wxyz`) |
| `motion_partymimic` | Model-dependent | Reference joint positions and root poses |
| `root_quat` | `4` | Body orientation quaternion (`wxyz`) |
| `interrupt` | `1` | Interrupt state (`0` / `1`) |
| `perception` | Matches publisher | Perception vector (e.g. depth encoding) |
| `latent` | Matches `z.shape[1]` | UFO latent vector (needs `latents`) |

### Observation History

Taps are unique non-negative integers. The stack orders work as follows.

- `obs_major` groups values by observation. Explicit taps preserve their written order, and implicit taps run from oldest to current.
- `frame_major` orders frames from oldest to current, using `obs_layout` order within each frame. Explicit taps must descend strictly, for example `@4|2|0`.

The following example uses only the current perception frame and `8` frames for other observations.

```yaml
obs_layout: "ang_vel:3, gravity_b:3, cmd_vel:3, dof_pos:23, dof_vel:23, last_action:23, perception:128@0"
frame_stack: 8
obs_stack_order: "obs_major"
```

### Timing, Scaling, and Limits

| Parameter | Type / length | Description |
| --- | --- | --- |
| `joint_num` | `int` | Joint count matching the motor count and model output |
| `dt` | `float` | Motor control period in s |
| `decimation` | `int` | Inference period is `dt × decimation` |
| `intra_threads` | `int` | ONNX Runtime intra-op thread count, applied when positive |
| `act_alpha` | `float` | Position target low-pass factor, `0 < alpha <= 1`. Set `1` to disable filtering |
| `obs_scales_*` | `float` | Scales for `lin_vel` / `ang_vel` / `dof_pos` / `dof_vel` / `gravity_b` |
| `clip_observations` | `float` | Scaled single-frame observation clamp |
| `clip_actions` | `float` | Raw model output clamp, applied before `action_rescale` |
| `action_rescale` | `float` | Post-clip multiplier, also affecting `last_action` |
| `action_scale` | `float[1]` / `float[N]` | Action-to-angle scale in logical joint order. A single value is broadcast |
| `kp`, `kd` | `float[N]` | Required MIT gains in logical joint order (`kp > 0`, `kd >= 0`) |
| `usd2urdf` | `int[N]` | Policy output index to logical joint index (`0..N-1` permutation) |
| `clip_cmd` | `float[6]` | Velocity limits in the order `[vx_min, vx_max, vy_min, vy_max, yaw_min, yaw_max]` |
| `joint_default_angle` | `float[N]` | Default angles in rad, in logical joint order, used for reset, `dof_pos`, and action offsets |
| `joint_limits` | `float[2N]` | Joint limits in rad, `[j0_min, j0_max, ...]` in logical joint order. Violations stop inference |
| `gravity_z_upper` | `float` | Body gravity `z` upper bound. Exceeding it triggers a fall exit |
| `perception_obs_topic` | `str` | Input `Float32MultiArray` perception topic |
| `use_depth` | `bool` | Request depth-history reset on inference start or reset |
| `gamma`, `window_size` | `float` / `int` | UFO latent blending weight decay and number of frames |

### Policy, Motion, and Latent Switching

Use the D-pad or a shortcut to select an entry and press `LB` to start it. An entry can be a policy, motion file, latent file, live reference, or Interrupt. `transitions` only restricts switches between policies. You can switch freely between entries in the same policy. Pressing `LB` again restarts a motion or latent file and leaves other entries unchanged.

`RB` stops playback and returns to the initial policy, retaining the most recently selected files. A return from another policy must also be allowed by the transition rules. A full reset selects the first entry and restores each policy’s first file. See [Gamepad Controls](operation.md#gamepad-controls) for button operations.

Motion files (`motions`) are NPZ archives with scalar `fps` and `joint_pos [T, N]` in policy joint order. Motion arrays support `float32` and `float64`. Quaternions use `wxyz` order.

- BeyondMimic also requires `joint_vel [T, N]`.
- MimicLite and PartyMimic use `root_pos [T, 3]` and `root_quat [T, 4]`, or the first body in `body_pos_w` and `body_quat_w`.
- UFO latent files (`latents`) use NPZ format with a `float32` array `z [T, dim]`.

Motion and latent files play from the beginning and hold the final frame at the end.

| Observation | Sampling |
| --- | --- |
| `motion_beyondmimic` | Nearest frame at file `fps` |
| `motion_mimiclite` | Uses [Motion Reference](#motion-reference) to blend to the first frame over `transition_steps` inference steps, then interpolate at `fps` |
| `motion_partymimic` | Resample to 50 Hz at load time and hold the first frame until playback starts |
| `latent` | One frame per inference step, blended via `window_size` and `gamma` |

### Motion Reference

The following parameters apply to the `motion_mimiclite` observation.

| Parameter | Type / length | Description |
| --- | --- | --- |
| `reference_steps` | `int[]` | Required window frame offsets in inference steps |
| `stand_height` | `float` | Required stand pose root height in m. Joint angles use `joint_default_angle` |
| `transition_steps` | `int` | Reference-source transition length in inference steps |
| `live_reference_topic` | `str` | Live reference topic. Set `""` to disable the subscription and `live` entry |
| `live_reference_timeout` | `float` | Live reference timeout in s before returning to the stand pose |

- Live messages use `Float32MultiArray` with length `7 + joint_num` and format `[root_pos(3), root_quat wxyz(4), joint_pos(policy order)]`, matching `roboparty_teleop`.
- After reset, the reference starts at a stand pose aligned with the current yaw. On timeout, `live` returns to stand and resumes when fresh data arrives. Resuming inference from pause realigns the reference yaw.

### RP1 MimicLite

`warp_mimiclite.py` converts a 24- or 28-joint RP1 student model with `policy` and `command` inputs into a single-input model. Use `--config` to supply the matching policy parameters in YAML, including `stand_height`. Use `--policy-out` to generate the policy configuration with the observation layout.

```bash
rp1=src/inference/robots/rp1_24dof
python3 src/inference/scripts/warp_mimiclite.py \
  --onnx student.onnx --config params.yaml \
  --output "$rp1/models/policy_mimiclite.onnx" --policy-out "$rp1/configs/mimiclite.yaml"
```

### RP1 PartyMimic

To add a policy, use the PartyMimic `joint` export and its matching YAML. The script supports both 24- and 28-joint RP1 models. This example uses `dance.npz` in `rp1_24dof/motions/`.

```bash
rp1=src/inference/robots/rp1_24dof
python3 src/inference/scripts/warp_partymimic.py \
  --onnx joint.onnx --config joint.yaml --motions dance.npz \
  --output "$rp1/models/policy_dance.onnx" --policy-out "$rp1/configs/dance.yaml"
```

## Gamepad Mapping Configuration

Load gamepad mappings via `--joy` from `src/inference/configs/joy/<joy>.yaml`.

- Input names include buttons `A`, `B`, `X`, `Y`, `LB`, `RB`, `BACK`, `START`, `HOME`, `L_STICK`, `R_STICK`, and axes `LX`, `LY`, `LT`, `RX`, `RY`, `RT`, `DPAD_X`, `DPAD_Y`.
- The `cmd_vel` fields `vx`, `vy`, and `vyaw` use either single-axis `{ axis, scale, deadzone }` or dual-trigger `{ positive, negative, scale, deadzone }` mappings. These forms are mutually exclusive, `deadzone` is in `[0, 1)`, and the resulting commands are clamped by `clip_cmd`.
- The `actions` section supports buttons, signed axes (`DPAD_X+` / `DPAD_X-`), `+` chords (`LB+A`), or `none` to unbind. Startup checks for conflicts. See [Gamepad Controls](operation.md#gamepad-controls) for actions and button functions.
- The optional `shortcuts` section maps buttons, signed axes, or chords to loaded entries. A shortcut selects an entry without interrupting playback. Cross-policy switches follow `transitions` when you press `LB` to start or `RB` to return.

Use the policy name for a policy-only entry. For motion and latent files, use `policy/motion/filename` or `policy/latent/filename` without `.npz`. Use `policy/live` for live references and `policy/interrupt` for arm control. This example uses the `rp1_24dof` robot with the `ufo` policy.

```yaml
shortcuts:
  START: ufo/latent/dance1_subject2
  BACK: ufo/latent/fightAndSports1_subject4
```

## Camera Configuration

### Depth Processing Parameters

Depth processing parameters are under `depth_node.ros__parameters` in `src/camera/configs/parkour.yaml`.

| Parameter | Type / length | Description |
| --- | --- | --- |
| `depth_topic` / `depth_obs_topic` | `str` | Input depth (`16UC1` in mm or `32FC1` in m) and output topic (matches `perception_obs_topic`) |
| `depth_process_hz` | `float` | Processing and encoding rate in Hz |
| `use_depth_encoder` | `bool` | Enable ONNX encoding. `false` outputs normalized cropped history directly |
| `depth_encoder_model_name` / `depth_encoder_output_dim` | `str` / `int` | Encoder file (in `src/camera/models/`) and output dimension (matches `perception`) |
| `depth_history_taps` | `int[]` | Depth-step history offsets (non-empty, non-negative, strictly descending) |
| `intra_threads` | `int` | Encoder ONNX Runtime threads |
| `debug_vis` / `debug_depth_vis_topic` | `bool` / `str` | Publish `/downsample`, `/crop` debug images and topic prefix |
| `depth_use_bilinear` | `bool` | Bilinear interpolation when `true`, area interpolation when `false` |
| `depth_input_width` / `depth_input_height` | `int` | Input depth resolution (matches RealSense profile) |
| `depth_width` / `depth_height` | `int` | Downsample grid width and height |
| `depth_crop_up` / `depth_crop_down` / `depth_crop_left` / `depth_crop_right` | `int` | Pixels cropped from each edge of downsample grid |
| `depth_min_distance` / `depth_max_distance` | `float` | Valid depth clip and normalization range (`max > min`), in m |

### RealSense Launch Parameters

`src/camera/configs/realsense_d435i.yaml` uses top-level `realsense2_camera` parameters. The following fields must stay consistent with related configuration.

- `camera_namespace` and `camera_name` determine the topic prefix. Update `depth_topic` and `tools/start_camera.sh` when they change.
- `depth_module.depth_profile` specifies the depth stream profile, for example `480x270x60`, and must match `depth_input_width` and `depth_input_height`.
- `depth_module.depth_format` uses `Z16`.

## Zeroing Configuration

`scripts/config/set_zero_*.yaml` uses the `motors` fields from the robot hardware configuration at the top level. It can contain a subset of motors and supports broadcasting a single string for `motor_interface_type` and `motor_type`. The robot hardware configuration requires arrays for these fields.
