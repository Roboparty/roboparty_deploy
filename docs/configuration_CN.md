# YAML 配置参考

[项目首页](../README_CN.md) | [English](configuration.md)

本文介绍配置文件的参数、单位、顺序和约束。部署与操作见 [RPO 部署](rpo_deploy_CN.md)、[RP1 部署](rp1_deploy_CN.md) 和 [通用操作](operation_CN.md)。

## 文件与加载方式

| 文件 | 读取方 | 用途 |
| --- | --- | --- |
| `src/inference/robots/<robot>/robot.yaml` | `RobotInterface` | 硬件配置 |
| `src/inference/robots/<robot>/configs/<policy>.yaml` | `inference_node` | 单策略或组合切换配置 |
| `src/inference/configs/joy/<joy>.yaml` | `inference_node` | 手柄映射 |
| `src/camera/configs/parkour.yaml` | `depth_node` | 深度处理参数 |
| `src/camera/configs/realsense_d435i.yaml` | `realsense2_camera` 包中的 `rs_launch.py` | RealSense 启动参数 |

通过 `--robot`、`--policy` 和 `--joy` 选择配置，`--joy` 支持绝对路径。新增 YAML 后需重新编译，修改参数后需重启节点。

| 机器人 | 电机数 | 策略配置目录 |
| --- | --- | --- |
| `rpo` | `23` | `src/inference/robots/rpo/configs/` |
| `rp1_24dof` | `24` | `src/inference/robots/rp1_24dof/configs/` |
| `rp1` | `28` | `src/inference/robots/rp1/configs/` |

## 机器人硬件配置

`N` 表示电机数，`B` 表示总线数。

### IMU

| 参数 | 类型 / 长度 | 说明 |
| --- | --- | --- |
| `imu.imu_id` | `int` | 设备 ID（CAN 用于匹配报文） |
| `imu.imu_interface_type` | `str` | IMU 接口类型（`serial` / `can` / `canfd`） |
| `imu.imu_interface` | `str` | 串口路径或 SocketCAN 接口名 |
| `imu.imu_type` | `str` | 驱动类型 |
| `imu.baudrate` | `int` | 串口波特率或 CAN 通信速率 |

### 电机与总线

| 参数 | 类型 / 长度 | 说明 |
| --- | --- | --- |
| `motors.motor_id` | `int[N]` | 电机 ID，按总线顺序排列，总线内唯一 |
| `motors.motor_interface_type` | `str[B]` | 各总线协议（`can` / `canfd`） |
| `motors.motor_interface` | `str[B]` | 各总线接口名，决定总线顺序 |
| `motors.motor_num` | `int[B]` | 各总线电机数，总和须为 `N` |
| `motors.motor_type` | `str[B]` | 各总线驱动 |
| `motors.motor_model` | `int[N]` | 型号枚举 |
| `motors.master_id_offset` | `int` | DM 主机反馈 ID 偏移 |
| `motors.motor_zero_offset` | `float[N]` | 软件零偏，单位为 rad。硬件零点由标零写入 |

`motor_id`、`motor_model`、`motor_zero_offset` 顺序须一致。

### 机器人映射与控制

| 参数 | 类型 / 长度 | 说明 |
| --- | --- | --- |
| `robot.type` | `str` | 闭链解耦类型，可选 `rpo` / `rp1`（`rp1_24dof` 也用 `rp1`） |
| `robot.motor_sign` | `int[N]` | 电机方向（`1` / `-1`），按电机顺序 |
| `robot.close_chain_motor_idx` | `int[4]` | 闭链电机在 `motor_id` 中的索引，从 `0` 开始（左侧一对、右侧一对） |
| `robot.urdf2motor` | `int[N]` | 逻辑关节 `j` 对应的电机索引（`0..N-1` 排列） |
| `robot.extrinsic_R` | `float[9]` | 行主序 `3 × 3` IMU 安装旋转矩阵 |

## 推理策略配置

策略 YAML 使用顶层字段，分为单策略配置和组合切换配置。

- 单策略配置定义一个模型及其参数，可单独启动或被组合配置引用。
- 组合切换配置通过 `policies` 引用单策略，支持策略名或 `{ ref, name, override }`，并定义初始策略和切换规则。各策略须使用相同的 `joint_num`、`dt` 和 `decimation`，其余参数独立生效。

以下示例来自 `src/inference/robots/rpo/configs/beyondmimic.yaml`。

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

### 模型、资产与观测布局

| 参数 | 类型 / 长度 | 说明 |
| --- | --- | --- |
| `model` | `str` | ONNX 模型路径（相对 `src/inference/robots/<robot>/models/` 或使用绝对路径） |
| `motions` | `str[]` | 动作 NPZ 列表（相对 `src/inference/robots/<robot>/motions/`），可选 |
| `latents` | `str[]` | UFO latent NPZ 列表（相对 `src/inference/robots/<robot>/latents/`），可选 |
| `obs_layout` | `str` | 观测项顺序、单帧维度与历史 tap |
| `frame_stack` | `int` | 历史容量（正整数），须大于所有 tap |
| `obs_stack_order` | `str` | 堆叠方式，可选 `frame_major` / `obs_major` |
| `obs_history_zero_init` | `bool` | 历史观测的初始化方式，`true` 表示旧槽位补零，`false` 表示首步填满历史 |
| `policies` / `initial` | `list` / `str` | 策略列表与初始策略名 |
| `transitions` | `str[]` | 跨策略切换规则，支持策略名、下标和通配符 `*`。用 `->` 表示单向，`<->` 表示双向。`["none"]` 禁止切换策略 |
| `transition_duration` | `float` | 跨策略动作、`kp` 和 `kd` 的过渡时长，单位为 s，设为 `0` 时关闭过渡 |

观测项使用 `name:size` 或 `name:size@tap|tap` 格式。tap `0` 表示当前帧，`1` 表示上一步。省略 tap 时取全部历史帧。

| 观测名 | 维度 | 说明 |
| --- | --- | --- |
| `ang_vel` | `3` | 机身角速度 |
| `gravity_b` | `3` | 机身系单位重力向量 |
| `cmd_vel` | `3` | 目标前进、侧向、偏航速度 |
| `dof_pos` | `joint_num` | 关节角减默认角（策略顺序） |
| `dof_vel` | `joint_num` | 关节速度（策略顺序） |
| `last_action` | `joint_num` | 上步目标角反算到当前策略空间的动作（策略顺序） |
| `prev_action` | `joint_num` | 上一步模型的原始输出，按策略顺序排列。复位、切换策略或重播时清零。运行中的 MimicLite 在同一策略内重播或切换参考源时保留动作历史 |
| `motion_beyondmimic` | `2 × joint_num` | 参考关节位置与速度（需 `motions`） |
| `motion_mimiclite` | `len(reference_steps) × (12 + joint_num)` | 运动参考窗口，见 [运动参考](#运动参考) |
| `partymimic_proprio` | `3 × joint_num + 6` | 按帧拼接 `dof_pos`、`dof_vel`、`ang_vel`、`gravity_b`、`prev_action` |
| `partymimic_quat` | `8` | 动作坐标系下的机身和参考姿态（`wxyz`） |
| `motion_partymimic` | 由模型决定 | 参考关节角与根位姿窗口 |
| `root_quat` | `4` | 机身姿态四元数（`wxyz`） |
| `interrupt` | `1` | Interrupt 状态（`0` / `1`） |
| `perception` | 同发布方 | 感知向量（如深度编码） |
| `latent` | 同 `z.shape[1]` | UFO latent 向量（需 `latents`） |

### 历史观测

tap 须为非负且不重复的整数。堆叠顺序如下。

- `obs_major` 按观测项分组。显式 tap 保持填写顺序，隐式 tap 从旧到新排列。
- `frame_major` 从旧到新按帧排列，帧内遵循 `obs_layout` 顺序。显式 tap 须严格降序，例如 `@4|2|0`。

以下示例中，感知仅取当前帧，其余观测项取 `8` 帧。

```yaml
obs_layout: "ang_vel:3, gravity_b:3, cmd_vel:3, dof_pos:23, dof_vel:23, last_action:23, perception:128@0"
frame_stack: 8
obs_stack_order: "obs_major"
```

### 周期、缩放与限制

| 参数 | 类型 / 长度 | 说明 |
| --- | --- | --- |
| `joint_num` | `int` | 关节数，须匹配电机数与模型输出 |
| `dt` | `float` | 电机控制周期，单位为 s |
| `decimation` | `int` | 推理周期为 `dt × decimation` |
| `intra_threads` | `int` | ONNX Runtime 算子内线程数（正数生效） |
| `act_alpha` | `float` | 位置目标低通系数，`0 < alpha <= 1` |
| `obs_scales_*` | `float` | `lin_vel` / `ang_vel` / `dof_pos` / `dof_vel` / `gravity_b` 缩放 |
| `clip_observations` | `float` | 缩放后单帧观测裁剪上限 |
| `clip_actions` | `float` | 模型输出裁剪上限，在 `action_rescale` 前生效 |
| `action_rescale` | `float` | 裁剪后输出乘数，同时作用于 `last_action` |
| `action_scale` | `float[1]` / `float[N]` | 动作到关节偏移的缩放，按逻辑关节顺序，支持单值广播 |
| `kp`、`kd` | `float[N]` | 必填，逻辑关节顺序 MIT 增益（`kp > 0`、`kd >= 0`） |
| `usd2urdf` | `int[N]` | 策略输出索引到逻辑关节索引的映射（`0..N-1` 排列） |
| `clip_cmd` | `float[6]` | 速度范围为 `[vx_min, vx_max, vy_min, vy_max, yaw_min, yaw_max]` |
| `joint_default_angle` | `float[N]` | 默认关节角（逻辑关节顺序，用于复位、`dof_pos` 与动作偏置），单位为 rad |
| `joint_limits` | `float[2N]` | 关节限位 `[j0_min, j0_max, ...]`，按逻辑关节顺序，单位为 rad。越限时退出 |
| `gravity_z_upper` | `float` | 机身重力 `z` 上限，超过时触发倒地退出 |
| `require_reset` | `bool` | 启动前是否需要关节复位，默认为 `true`；设为 `false` 时按 `A` / `/reset_joints` 仅同步传感器数据而不移动关节 |
| `perception_obs_topic` | `str` | `Float32MultiArray` 感知输入话题 |
| `use_depth` | `bool` | 开始或重置推理时是否清空深度历史 |
| `gamma`、`window_size` | `float` / `int` | UFO latent 融合的权重衰减系数与帧数 |

### 策略、动作与 latent 切换

用方向键或快捷键预选条目，按 `LB` 启动。条目可以是策略、动作文件、latent 文件、实时参考或 Interrupt。`transitions` 只限制跨策略切换。同一策略内可直接切换条目，重复按 `LB` 只会重播动作或 latent。

`RB` 停止播放并返回初始策略，保留最近选中的文件。跨策略返回也须符合切换规则。完整重置会选中首个条目，并恢复各策略的首个文件。按键操作见 [手柄控制](operation_CN.md#手柄控制)。

动作文件（`motions`）使用 NPZ 格式，包含标量 `fps` 和按策略关节顺序排列的 `joint_pos [T, N]`。动作数组支持 `float32` 和 `float64`，四元数顺序为 `wxyz`。

- BeyondMimic 还需要 `joint_vel [T, N]`。
- MimicLite 和 PartyMimic 需要 `root_pos [T, 3]` 和 `root_quat [T, 4]`，也可使用 `body_pos_w` 和 `body_quat_w` 中的第一个刚体。
- UFO 的 latent 文件（`latents`）为 NPZ 格式，包含 `float32` 数组 `z [T, dim]`。

动作和 latent 从头播放，结束后保持末帧。

| 观测 | 采样方式 |
| --- | --- |
| `motion_beyondmimic` | 按文件 `fps` 取最近帧 |
| `motion_mimiclite` | 使用 [运动参考](#运动参考)，在 `transition_steps` 步内过渡至首帧后按 `fps` 插值 |
| `motion_partymimic` | 加载时重采样至 50 Hz，播放前保持首帧 |
| `latent` | 每推理步一帧，按 `window_size` 与 `gamma` 融合 |

### 运动参考

以下参数专用于 `motion_mimiclite` 观测。

| 参数 | 类型 / 长度 | 说明 |
| --- | --- | --- |
| `reference_steps` | `int[]` | 必填，窗口各帧相对当前的推理步偏移 |
| `stand_height` | `float` | 必填，站姿根高，单位为 m。关节角使用 `joint_default_angle` |
| `transition_steps` | `int` | 参考源切换时的过渡推理步数 |
| `live_reference_topic` | `str` | 实时参考话题，设为 `""` 禁用实时订阅与 `live` 条目 |
| `live_reference_timeout` | `float` | 实时参考超时时间，单位为 s，超时后回站姿 |

- 实时消息使用 `Float32MultiArray`，长度为 `7 + joint_num`，格式为 `[root_pos(3), root_quat wxyz(4), joint_pos(策略顺序)]`，兼容 `roboparty_teleop`。
- 重置后，参考从与当前朝向对齐的站姿开始。`live` 超时后返回站姿，收到新数据后自动恢复。暂停后恢复推理时，参考会重新对齐当前朝向。

### RP1 MimicLite

`warp_mimiclite.py` 将 24 或 28 关节 RP1 的双输入学生模型（`policy`、`command`）转换为单输入模型。`--config` 指定与模型匹配的策略参数 YAML，需包含站姿根高 `stand_height`。`--policy-out` 生成包含观测布局的策略配置。

```bash
rp1=src/inference/robots/rp1_24dof
python3 src/inference/scripts/warp_mimiclite.py \
  --onnx student.onnx --config params.yaml \
  --output "$rp1/models/policy_mimiclite.onnx" --policy-out "$rp1/configs/mimiclite.yaml"
```

### RP1 PartyMimic

新增动作策略时，使用 PartyMimic 导出的 `joint` 模型和配套 YAML。脚本支持 24 和 28 关节的 RP1。以下示例使用 `rp1_24dof/motions/` 下的 `dance.npz`。

```bash
rp1=src/inference/robots/rp1_24dof
python3 src/inference/scripts/warp_partymimic.py \
  --onnx joint.onnx --config joint.yaml --motions dance.npz \
  --output "$rp1/models/policy_dance.onnx" --policy-out "$rp1/configs/dance.yaml"
```

## 手柄映射配置

通过 `--joy` 加载 `src/inference/configs/joy/<joy>.yaml`。

- 输入名包括按键 `A`、`B`、`X`、`Y`、`LB`、`RB`、`BACK`、`START`、`HOME`、`L_STICK`、`R_STICK`，以及轴 `LX`、`LY`、`LT`、`RX`、`RY`、`RT`、`DPAD_X`、`DPAD_Y`。
- `cmd_vel` 的 `vx`、`vy` 和 `vyaw` 使用单轴 `{ axis, scale, deadzone }` 或双扳机 `{ positive, negative, scale, deadzone }`（互斥，`deadzone` ∈ `[0, 1)`），最终按 `clip_cmd` 限幅。
- `actions` 支持按键、带符号轴（`DPAD_X+` / `DPAD_X-`）、`+` 组合键（`LB+A`）或 `none` 解绑，启动检查冲突。动作及按键功能见 [手柄控制](operation_CN.md#手柄控制)。
- 可选的 `shortcuts` 将按键、带符号轴或组合键绑定到已加载的策略或条目。快捷键只预选，不打断当前播放。按 `LB` 执行或按 `RB` 返回时，跨策略切换遵循 `transitions`。

快捷键和 [`/select_policy` 服务](operation_CN.md#预选与执行) 使用相同的名称。传入策略名可预选该策略的首个条目。指定完整条目名可选择动作或 latent，例如 `策略名/motion/文件名`、`策略名/latent/文件名`，省略 `.npz`。实时参考和手臂控制使用 `策略名/live` 和 `策略名/interrupt`。名称不存在或有歧义时，手柄配置加载失败，ROS 客户端返回错误码 3。

```yaml
shortcuts:
  START: wave
  HOME: dance1/motion/dance1
```

## 相机配置

### 深度处理参数

深度处理参数位于 `src/camera/configs/parkour.yaml` 的 `depth_node.ros__parameters` 下。

| 参数 | 类型 / 长度 | 说明 |
| --- | --- | --- |
| `depth_topic` / `depth_obs_topic` | `str` | 输入深度图（`16UC1` 的单位为 mm，`32FC1` 的单位为 m）与输出话题（须匹配 `perception_obs_topic`） |
| `depth_process_hz` | `float` | 处理与编码频率，单位为 Hz |
| `use_depth_encoder` | `bool` | 是否启用 ONNX 编码器，设为 `false` 时输出归一化裁剪历史 |
| `depth_encoder_model_name` / `depth_encoder_output_dim` | `str` / `int` | 编码器文件（位于 `src/camera/models/`）与输出维度（须匹配 `perception`） |
| `depth_history_taps` | `int[]` | 深度历史偏移（非空、非负、严格降序） |
| `intra_threads` | `int` | 编码器 ONNX Runtime 线程数 |
| `debug_vis` / `debug_depth_vis_topic` | `bool` / `str` | 是否发布 `/downsample`、`/crop` 调试图及前缀 |
| `depth_use_bilinear` | `bool` | 设为 `true` 时使用双线性插值，设为 `false` 时使用区域插值 |
| `depth_input_width` / `depth_input_height` | `int` | 输入深度图的分辨率，须匹配 RealSense 深度流配置 |
| `depth_width` / `depth_height` | `int` | 下采样网格宽高 |
| `depth_crop_up` / `depth_crop_down` / `depth_crop_left` / `depth_crop_right` | `int` | 下采样网格各边裁剪像素数 |
| `depth_min_distance` / `depth_max_distance` | `float` | 有效深度裁剪与归一化区间（`max > min`），单位为 m |

### RealSense 启动参数

`src/camera/configs/realsense_d435i.yaml` 使用 `realsense2_camera` 顶层参数。以下字段须与相关配置保持一致。

- `camera_namespace` 和 `camera_name` 决定话题前缀，修改后须同步更新 `depth_topic` 与 `tools/start_camera.sh`。
- `depth_module.depth_profile` 指定深度流配置，例如 `480x270x60`，须匹配 `depth_input_width` 和 `depth_input_height`。
- `depth_module.depth_format` 使用 `Z16`。
