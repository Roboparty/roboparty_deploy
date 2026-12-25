# Python SDK

[项目首页](../README_CN.md) | [English](python_sdk.md)

Python SDK 提供 IMU（`imu_py`）、电机（`motors_py`）和机器人（`robot_py`）接口，需先按 [通用操作](operation_CN.md#ros-环境与构建) 完成工作空间构建并加载 ROS 2 及 `install/setup.bash`。硬件参数定义与关节、电机顺序见 [YAML 配置参考](configuration_CN.md#机器人硬件配置)。

> **警告** 电机和机器人接口直接控制真实硬件。运行前须确认机器人已可靠支撑、急停可用且设备参数正确，并避免多进程同时访问同一硬件。

以下示例脚本位于 `scripts/`。

| 示例脚本 | 说明 |
| --- | --- |
| `scripts/imu_py_example.py` | HIPNUC 串口示例（对应 RPO，RP1 需改为 CAN 参数） |
| `scripts/motors_py_example.py` | DM / CAN 单电机示例（RP1 需修改电机类型与 CAN FD 接口） |

`robot_py` 可读取硬件配置 `src/inference/robots/<robot>/robot.yaml`，其中 `<robot>` 为 `rpo`、`rp1_24dof` 或 `rp1`。

## IMU SDK（`imu_py`）

通过 `IMUDriver.create_imu(imu_id, interface_type, interface, imu_type, baudrate=0) -> IMUDriver` 创建 IMU 驱动。`HIPNUC` 支持 `serial` 和 `can`，`MCT7123` 支持 `serial` 和 `canfd`。

反馈接口读取 IMU 坐标系下的异步缓存。缓存初始为零，首次读取前需短暂等待。

| 接口 | 操作或返回内容 |
| --- | --- |
| `get_ang_vel() -> List[float]` | 角速度 `[x, y, z]`（rad/s） |
| `get_quat() -> List[float]` | 四元数 `[w, x, y, z]` |
| `get_lin_acc() -> List[float]` | 线加速度 `[x, y, z]`（m/s²） |
| `get_imu_id() -> int` | 配置的 IMU ID |

```python
import time
import imu_py

imu = imu_py.IMUDriver.create_imu(8, "serial", "/dev/ttyUSB0", "HIPNUC", 921600)
time.sleep(0.1)  # 等待异步首帧
quat = imu.get_quat()
```

## 电机 SDK（`motors_py`）

`MotorControlMode` 的有效模式为 `MIT`、`POS` 和 `SPD`。首次控制或切换模式前需先调用 `set_motor_control_mode()`。

通过 `MotorDriver.create_motor(motor_id, interface_type, interface, motor_type, motor_model, master_id_offset=0, motor_zero_offset=0.0) -> MotorDriver` 创建电机驱动。支持 `DM`、`EVO`、`LRO`、`RP` 和 `XYN`。`master_id_offset` 仅用于 DM，`motor_zero_offset` 的单位为 rad。

控制与维护接口如下。

| 接口 | 操作或返回内容 |
| --- | --- |
| `init_motor() -> int` / `deinit_motor()` | 使能 / 失能电机 |
| `set_motor_control_mode(mode: MotorControlMode)` | 设置控制模式 |
| `motor_mit_cmd(pos, vel, kp, kd, torque)` | 单电机 MIT 指令（rad、rad/s、N·m） |
| `motors_mit_cmd(f_p, f_v, f_kp, f_kd, f_t)` | 最多 8 槽位批量 MIT 指令（支持情况取决于驱动） |
| `motor_pos_cmd(pos, spd, ignore_limit=False)` / `motor_spd_cmd(spd)` | 位置 / 速度指令 |
| `set_motor_zero()` | 发送硬件标零命令（标零后须重新上下电） |
| `clear_motor_error()` / `refresh_motor_status()` | 清除错误 / 刷新状态 |

异步反馈接口包括以下内容。

| 接口 | 返回内容 |
| --- | --- |
| `get_motor_pos()` | 位置，单位 rad |
| `get_motor_spd()` | 速度，单位 rad/s |
| `get_motor_current()` | 力矩或电流，取决于驱动 |
| `get_motor_temperature()` | 温度，单位 °C |
| `get_error_id()` | 错误 ID |

```python
import motors_py

motor = motors_py.MotorDriver.create_motor(1, "can", "can0", "DM", 0, 16)
try:
    motor.init_motor()
    motor.set_motor_control_mode(motors_py.MotorControlMode.MIT)
    motor.motor_mit_cmd(0.0, 0.0, 0.0, 1.0, 0.0)  # kp=0，纯阻尼模式
finally:
    motor.deinit_motor()
```

## 机器人 SDK（`robot_py`）

`RobotInterface(config_file)` 根据 `src/inference/robots/<robot>/robot.yaml` 创建全部电机与 IMU 驱动。所有关节向量均采用**逻辑关节顺序**，长度须与电机数一致。

控制与维护接口如下。

| 接口 | 操作或返回内容 |
| --- | --- |
| `init_motors()` / `deinit_motors()` | 使能 / 失能全部电机 |
| `apply_action(p, v, kp, kd, tau=[])` | 发送逻辑关节顺序 MIT 指令，空的 `v` 和 `tau` 按零处理，`kp > 0` 且 `kd >= 0`，电机未使能时直接返回 |
| `reset_joints(joint_default_angle, kp, kd)` | 约 4 秒平滑复位至目标角度 |
| `sync_joints()` | 不移动关节，同步电机反馈与关节缓存 |
| `set_zeros()` / `clear_errors()` | 硬件标零（保留 YAML 软件零偏）/ 清除全部电机错误 |

使用反馈接口前，先调用 `read_joints()` 或 `refresh_joints()` 更新关节缓存，并调用 `read_imu()` 更新 IMU 缓存，再使用对应的读取接口。

| 接口 | 操作或返回内容 |
| --- | --- |
| `read_joints()` | 根据电机反馈更新关节缓存 |
| `refresh_joints()` | 刷新各电机驱动，等待 1 秒后更新关节缓存 |
| `read_imu()` | 更新 IMU 缓存 |
| `get_joint_q()` / `get_joint_vel()` / `get_joint_tau()` | 按逻辑关节顺序缓存的关节状态 |
| `get_quat()` / `get_ang_vel()` | 缓存的机身坐标系 IMU 状态 |
| `is_init: bool` | 只读的电机初始化状态 |

```python
import robot_py

robot = robot_py.RobotInterface("src/inference/robots/rpo/robot.yaml")
try:
    robot.init_motors()
    robot.refresh_joints()
    joint_q = robot.get_joint_q()
    kp = [40.0] * len(joint_q)
    kd = [2.0] * len(joint_q)
    robot.apply_action(joint_q, [], kp, kd)
finally:
    if robot.is_init:
        robot.deinit_motors()
```
