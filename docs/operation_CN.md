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

- 整机软件已运行时，可使用 `/set_zeros` 服务。在调用终端加载 ROS 2 与工作空间环境，初始化电机，并确认机器人位于物理零位且推理已停止。使用以下命令写入硬件零点，YAML 中的 `motor_zero_offset` 保持不变。

  ```bash
  ros2 service call /init_motors std_srvs/srv/Trigger
  ros2 service call /set_zeros std_srvs/srv/Trigger
  ```

> **注意** 无论采用哪种方式，标零完成后均须**重新给电机上下电**，新的硬件零点才会生效。

## 手柄控制

默认按键映射由 `src/inference/configs/joy/xbox_xinput.yaml` 定义。可通过 `--joy` 切换自定义映射，具体用法见 [手柄映射配置](configuration_CN.md#手柄映射配置)。

| 按键 | 动作名 | 操作 |
| --- | --- | --- |
| `X` | `toggle_motors` | 初始化 / 失能电机（失能时重置推理状态并回到配置的初始策略、首个条目） |
| `A` | `reset_joints` | 重置当前激活策略的运行状态；策略 `require_reset` 为 `true` 时复位到默认关节角，为 `false` 时仅同步关节反馈而不移动关节 |
| `B` | `toggle_inference` | 开始 / 暂停推理（开始前需已初始化电机，并按当前策略要求完成关节复位或传感器同步） |
| `Y` | `toggle_joy_control` | 切换手柄控制 / `/cmd_vel` 速度控制 |
| `LB` | `play` | 激活或播放选中条目（策略 / 动作 / latent / `live` / Interrupt，停止与运行中均可切换） |
| `RB` | `return` | 返回配置的初始策略、停止播放并关闭 Interrupt / `live` |
| 方向键左 / 右 | `select_prev` / `select_next` | 选择上一个 / 下一个条目 |
| 右摇杆 | `cmd_vel` | 策略支持时控制前后左右移动 |
| `LT` / `RT` | `cmd_vel` | 策略支持时控制左右转向 |

- `LB`、`RB` 与方向键仅在配置包含可切换条目时启用。方向键和自定义快捷键可随时预选条目；推理启动前也可通过 `LB` / `RB` 切换待启动的目标条目，关节复位或传感器同步进行中禁止切换。暂停推理会清空待处理切换请求。
- 暂停推理时电机保持使能，失能请按 `X` 或调用 `/deinit_motors`。

## 服务接口

调用前需在当前终端加载 ROS 2 与工作空间环境并确认节点运行中。以下服务均使用 `std_srvs/srv/Trigger`。

| 服务 | 说明 |
| --- | --- |
| `/init_motors` | 初始化并使能电机 |
| `/deinit_motors` | 暂停推理、重置运行状态并失能电机 |
| `/start_inference` | 开始推理（需已初始化电机，并按当前策略要求完成关节复位或传感器同步） |
| `/stop_inference` | 暂停推理并清空待处理切换请求 |
| `/clear_errors` | 清除电机错误 |
| `/set_zeros` | 将当前电机轴位置设为硬件零点（需已初始化电机且停止推理） |
| `/reset_joints` | 暂停推理并重置当前激活策略状态；按策略 `require_reset` 复位到默认姿态或仅同步传感器数据 |
| `/refresh_joints` | 按驱动刷新电机状态并更新关节缓存 |
| `/read_joints` | 更新并读取关节状态 |
| `/read_imu` | 更新并读取 IMU 状态 |

使用以下服务调用读取关节状态。

```bash
ros2 service call /read_joints std_srvs/srv/Trigger
```
