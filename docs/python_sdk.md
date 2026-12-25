# Python SDK

[Project Home](../README.md) | [中文](python_sdk_CN.md)

The Python SDK exposes IMU (`imu_py`), motor (`motors_py`), and robot (`robot_py`) interfaces. Build the workspace and source ROS 2 plus `install/setup.bash` first (see [Common Operation](operation.md#ros-environment-and-build)). Hardware fields and joint/motor ordering are documented in [YAML Configuration Reference](configuration.md#robot-hardware-configuration).

> **Warning** Motor and robot interfaces directly actuate real hardware. Securely support the robot, keep an emergency stop ready, verify device settings, and avoid accessing the same hardware from multiple processes.

The following example scripts are in `scripts/`.

| Script | Scope |
| --- | --- |
| `scripts/imu_py_example.py` | HIPNUC serial example for RPO, with CAN parameters required for RP1 |
| `scripts/motors_py_example.py` | DM / CAN single-motor example (adapt motor type and CAN FD for RP1) |

`robot_py` reads the hardware configuration at `src/inference/robots/<robot>/robot.yaml`, where `<robot>` is `rpo`, `rp1_24dof`, or `rp1`.

## IMU SDK (`imu_py`)

Use `IMUDriver.create_imu(imu_id, interface_type, interface, imu_type, baudrate=0) -> IMUDriver` to create an IMU driver. Supported interfaces are `serial` and `can` for `HIPNUC`, and `serial` and `canfd` for `MCT7123`.

Feedback getters read an asynchronous cache in the IMU frame. The cache is initially zero, so wait briefly before the first read.

| Interface | Operation or result |
| --- | --- |
| `get_ang_vel() -> List[float]` | Angular velocity `[x, y, z]` (rad/s) |
| `get_quat() -> List[float]` | Quaternion `[w, x, y, z]` |
| `get_lin_acc() -> List[float]` | Linear acceleration `[x, y, z]` (m/s²) |
| `get_imu_id() -> int` | Configured IMU ID |

```python
import time
import imu_py

imu = imu_py.IMUDriver.create_imu(8, "serial", "/dev/ttyUSB0", "HIPNUC", 921600)
time.sleep(0.1)  # Wait for first asynchronous sample
quat = imu.get_quat()
```

## Motor SDK (`motors_py`)

Valid `MotorControlMode` values are `MIT`, `POS`, and `SPD`. Call `set_motor_control_mode()` before the first control command or mode change.

Use `MotorDriver.create_motor(motor_id, interface_type, interface, motor_type, motor_model, master_id_offset=0, motor_zero_offset=0.0) -> MotorDriver` to create a motor driver. Supported driver types are `DM`, `EVO`, `LRO`, `RP`, and `XYN`. The `master_id_offset` parameter applies only to DM, and `motor_zero_offset` is in rad.

The following interfaces control and maintain the hardware.

| Interface | Operation or result |
| --- | --- |
| `init_motor() -> int` / `deinit_motor()` | Enable / disable motor |
| `set_motor_control_mode(mode: MotorControlMode)` | Set control mode |
| `motor_mit_cmd(pos, vel, kp, kd, torque)` | Single-motor MIT command (rad, rad/s, N·m) |
| `motors_mit_cmd(f_p, f_v, f_kp, f_kd, f_t)` | Batched MIT command for up to 8 slots (driver-dependent) |
| `motor_pos_cmd(pos, spd, ignore_limit=False)` / `motor_spd_cmd(spd)` | Position / speed commands |
| `set_motor_zero()` | Send hardware-zero command (power-cycle motor afterwards) |
| `clear_motor_error()` / `refresh_motor_status()` | Clear errors / refresh status |

The following interfaces read asynchronous feedback.

| Interface | Result |
| --- | --- |
| `get_motor_pos()` | Position in rad |
| `get_motor_spd()` | Speed in rad/s |
| `get_motor_current()` | Torque or current, depending on the driver |
| `get_motor_temperature()` | Temperature in °C |
| `get_error_id()` | Error ID |

```python
import motors_py

motor = motors_py.MotorDriver.create_motor(1, "can", "can0", "DM", 0, 16)
try:
    motor.init_motor()
    motor.set_motor_control_mode(motors_py.MotorControlMode.MIT)
    motor.motor_mit_cmd(0.0, 0.0, 0.0, 1.0, 0.0)  # kp=0: damping only
finally:
    motor.deinit_motor()
```

## Robot SDK (`robot_py`)

`RobotInterface(config_file)` creates all motor and IMU drivers from `src/inference/robots/<robot>/robot.yaml`. All joint vectors use **logical joint order** and must match the motor count.

The following interfaces control and maintain the hardware.

| Interface | Operation or result |
| --- | --- |
| `init_motors()` / `deinit_motors()` | Enable / disable all motors |
| `apply_action(p, v, kp, kd, tau=[])` | Send MIT commands in logical joint order with empty `v` and `tau` treated as zero, `kp > 0` and `kd >= 0`, and no action when motors are disabled |
| `reset_joints(joint_default_angle, kp, kd)` | Smoothly move to target angles (~4 s) |
| `sync_joints()` | Sync motor feedback and joint caches without moving joints |
| `set_zeros()` / `clear_errors()` | Set hardware zeros (retains YAML software offsets) / clear all motor errors |

Call `read_joints()` or `refresh_joints()` to update the joint cache, and `read_imu()` to update the IMU cache before using the corresponding getters.

| Interface | Operation or result |
| --- | --- |
| `read_joints()` | Update the joint cache from motor feedback |
| `refresh_joints()` | Refresh each motor driver, wait 1 s, and update the joint cache |
| `read_imu()` | Update the IMU cache |
| `get_joint_q()` / `get_joint_vel()` / `get_joint_tau()` | Cached joint state in logical joint order |
| `get_quat()` / `get_ang_vel()` | Cached IMU state in the body frame |
| `is_init: bool` | Read-only motor initialization state |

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
