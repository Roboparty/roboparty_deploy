# 通用操作

[项目首页](../README_CN.md) | [English](operation.md)

以下操作适用于 RPO 与 RP1，所有命令均在仓库根目录执行。各机型的连接、标零基准与策略示例见 [RPO 部署](rpo_deploy_CN.md) 和 [RP1 部署](rp1_deploy_CN.md)，参数定义见 [YAML 配置参考](configuration_CN.md)。

## ROS 环境与构建

`tools/start_robot.sh` 和 `tools/start_camera.sh` 通过 `tools/ros_environment.sh` 自动选择 ROS 2 发行版，支持 `humble` 和 `jazzy`。已设置 `ROS_DISTRO` 时，脚本会校验并使用该值。未设置时优先查找 Humble，其次 Jazzy。

手动构建、调用服务或运行 Python SDK 时，需在新终端中加载对应 ROS 2 发行版，并使用以下命令构建工作空间。将 `<distro>` 替换为 `humble` 或 `jazzy`。

```bash
source /opt/ros/<distro>/setup.bash
colcon build --symlink-install
source install/setup.bash
```

已完成构建的工作空间，后续只需加载 ROS 2 环境与 `install/setup.bash`。每个终端和工作空间应固定使用单一 ROS 2 发行版。

## 启动、日志与停机

使用以下命令启动机器人。默认值依次为 `rpo`、`default` 和 `xbox_xinput`，也支持位置参数 `ROBOT POLICY`。

```bash
./tools/start_robot.sh --robot ROBOT --policy POLICY [--joy JOY]
```

启动脚本会在独立进程中完成编译，并在后台创建 `inference_session`（推理节点）和 `joy_session`（手柄节点）两个 `screen` 会话（相机启动对应 `realsense_session` 与 `camera_session`）。

使用以下命令查看后台日志。在 `screen` 中先按 `Ctrl+A`，再按 `D` 可分离会话。

```bash
screen -r inference_session
screen -r joy_session
```

按照**停止推理 → 失能电机 → 关闭后台会话**的顺序执行以下命令。

```bash
ros2 service call /stop_inference std_srvs/srv/Trigger
ros2 service call /deinit_motors std_srvs/srv/Trigger
screen -S inference_session -X quit
screen -S joy_session -X quit
```

## 电机标零流程

首次部署、电机检修/更换或零点丢失后需重新标零。物理摆位基准与机型对应配置文件见 [RPO 部署](rpo_deploy_CN.md#电机标零首次使用零点丢失时) 和 [RP1 部署](rp1_deploy_CN.md#电机标零首次使用零点丢失时)。可选择以下两种方式之一。

- 首次装机、检修或单电机重标时，推荐使用交互脚本。构建并加载工作空间后，在交互终端运行以下命令。

  ```bash
  python3 scripts/set_zero.py --config <配置文件>
  ```

  脚本按配置顺序将电机切入阻尼模式。手动摆至零位后按 `Enter` 写入硬件零点，按 `Space` 跳过。

- 整机软件已运行时，可使用 `/set_zeros` 服务。在调用终端加载 ROS 2 与工作空间环境，初始化电机，并确认机器人位于物理零位且推理已停止。节点发送标零命令后会失能电机，YAML 中的 `motor_zero_offset` 保持不变。

  ```bash
  ros2 service call /init_motors std_srvs/srv/Trigger
  ros2 service call /set_zeros std_srvs/srv/Trigger
  ```

> **注意** 无论采用哪种方式，标零完成后均须**重新给电机上下电**，新的硬件零点才会生效。

## 手柄控制

默认按键映射由 `src/inference/configs/joy/xbox_xinput.yaml` 定义。可通过 `--joy` 切换自定义映射，具体用法见 [手柄映射配置](configuration_CN.md#手柄映射配置)。

| 按键 | 动作名 | 操作 |
| --- | --- | --- |
| `X` | `toggle_motors` | 初始化 / 失能电机（同步重置推理状态并回到配置的初始策略、首个条目） |
| `A` | `reset_joints` | 重置当前激活策略状态，并按 `require_reset` 复位到默认关节角或仅同步关节反馈 |
| `B` | `toggle_inference` | 开始 / 暂停推理（开始前需已初始化电机，并按当前策略完成关节复位或传感器同步） |
| `Y` | `toggle_joy_control` | 切换手柄控制 / `/cmd_vel` 速度控制 |
| `LB` | `play` | 推理停止或运行中均可启动选中条目（策略 / 动作 / latent / `live` / Interrupt） |
| `RB` | `return` | 推理停止或运行中均可返回配置的初始策略、停止播放并关闭 Interrupt / `live` |
| 方向键左 / 右 | `select_prev` / `select_next` | 选择上一个 / 下一个条目 |
| 右摇杆 | `cmd_vel` | 策略支持时控制前后左右移动 |
| `LT` / `RT` | `cmd_vel` | 策略支持时控制左右转向 |

- `LB`、`RB` 与方向键仅在配置包含可切换条目时启用。方向键和自定义快捷键可随时预选条目，`LB` 和 `RB` 可在推理停止或运行中生效。暂停推理会清空待处理切换请求。
- 暂停推理时电机保持使能，失能请按 `X` 或调用 `/deinit_motors`。

## ROS 接口

使用 `roboparty_inference` 生成的 ROS 2 [消息](../src/inference/msg) 和 [服务](../src/inference/srv)。订阅时匹配 `reliable`、`transient_local` QoS，以接收保留的目录和状态。

### 服务

除 `/select_policy` 外，以下服务均使用 `std_srvs/srv/Trigger`。

| 服务 | 说明 |
| --- | --- |
| `/init_motors` | 初始化并使能电机 |
| `/deinit_motors` | 暂停推理、重置运行状态并失能电机 |
| `/start_inference` | 开始推理（需已初始化电机，并按当前策略完成关节复位或传感器同步） |
| `/stop_inference` | 暂停推理并清空待处理切换请求 |
| `/select_policy` | 按策略名或完整条目名预选，类型为 `roboparty_inference/srv/SelectPolicy` |
| `/play_selected` | 推理停止或运行中请求执行预选条目，相当于 `LB` |
| `/return_to_initial` | 推理停止或运行中请求停止播放并返回初始策略，相当于 `RB` |
| `/clear_errors` | 发送清错命令。复位期间返回忙，成功响应仅表示命令已发送 |
| `/set_zeros` | 发送标零命令并失能电机（需已初始化电机且停止推理，完成后须重新上下电） |
| `/reset_joints` | 暂停推理、重置当前激活策略状态，并按 `require_reset` 异步复位到默认姿态或同步反馈 |
| `/refresh_joints` | 使能后、开始控制前刷新电机状态并更新关节缓存 |
| `/read_joints` | 使能后更新并读取关节状态 |
| `/read_imu` | 更新并读取 IMU 状态 |

### 话题

| 话题 | 消息类型 | 深度与发布时机 |
| --- | --- | --- |
| `/robot_status` | `roboparty_inference/msg/RobotStatus` | 1，状态变化时发布并以 5 Hz 发送心跳 |
| `/policy_catalog` | `roboparty_inference/msg/PolicyCatalog` | 1，启动加载完成后发布一次 |
| `/robot_events` | `roboparty_inference/msg/RobotEvent` | 32，手柄和服务操作结果、异步任务进度及运行异常 |

### 状态与操作结果

使用 `/robot_status.state` 显示软件控制器状态。5 Hz 心跳中断时应标记状态过期。该状态不能证明每个电机的物理使能位。

| `state` | 含义 |
| --- | --- |
| `disabled` | 失能 |
| `enabled` | 已使能，尚未满足当前策略的启动条件。`resetting=true` 表示正在复位或同步 |
| `reset` | 已完成物理复位。只有 readiness 为 Reset 时暂停推理才回到此状态，并保留当前播放条目 |
| `inference` | 正在推理 |

`/robot_events` 提供 `operation`、`outcome`、`code`、`message`、`joints` 和 `state`。复位成功响应表示任务已启动，播放和返回成功响应表示请求已入队。持续跟踪事件，直到 `final_result=true`。`joints` 使用 `/joint_states` 中的关节名。

| `code` | 含义 |
| --- | --- |
| 0 | 正常，是否完成由 `outcome` 区分 |
| 1 / 2 | 状态不允许 / 正忙 |
| 3 / 4 | 预选名称无效或有歧义 / 不允许直接切换策略 |
| 5 / 6 | 已取消 / 超时 |
| 10 / 11 | 电机离线 / 电机故障 |
| 12 / 13 / 14 | 关节超限 / 跌倒 / 策略输出无效 |
| 99 | 内部错误 |

`final_result=false` 表示已启动或仍在等待，`true` 才是最终结果。复位限时 8 秒，排队中的策略切换 1 秒后失效。硬件故障使用 `MOTOR_OFFLINE` 或 `MOTOR_FAULT`，并在事件中提供关节和驱动信息。运行时重复故障会去重，恢复后再次出现才重新上报。

节点进程正常关闭返回 `0`，包括正常处理的 `SIGINT` 和 `SIGTERM`。启动、运行致命错误和关闭错误返回对应错误码，未分类异常返回 `99`。未处理的信号终止由调用环境报告，外层启动程序的返回码可能不同。

### 预选与执行

1. 用 `/policy_catalog` 构建菜单。每个条目包含完整名称、所属策略、类型和可选快捷键。
2. 调用 `/select_policy`，传入策略名或完整条目名。它只更新手柄和 ROS 客户端共用的预选，不会开始播放。
3. 用 `/robot_status` 的 `selected_entry`、`active_policy`、`active_entry`、`playback_progress`、`executable_entries` 和 `can_return` 更新界面。`executable_entries` 列出从当前活动条目可以启动的条目。

`playback_progress` 仅用于 motion 和 latent 条目，到达最后一帧时为 `1.0`。客户端可结合 `/policy_catalog` 中的条目类型解释该字段。live、interrupt 和持续运行的策略始终返回进度 `0`。动作完成后仍会保持在最后一帧。

以下两种调用都会预选 `wave/motion/wave`，不会触发播放。

```bash
ros2 service call /select_policy roboparty_inference/srv/SelectPolicy "{name: wave}"
ros2 service call /select_policy roboparty_inference/srv/SelectPolicy "{name: wave/motion/wave}"
```

复位会把预选恢复为首个条目。推理中仅对 `executable_entries` 中的条目调用 `/play_selected`，需要返回时调用 `/return_to_initial`。
