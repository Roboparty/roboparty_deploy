# RP1 部署

[项目首页](../README_CN.md) | [English](rp1_deploy.md)

本文适用于 RP1（LRO / CAN FD，含 24 电机 `rp1_24dof` 与 28 电机 `rp1`）。

出厂镜像已预置 ROS 2 Jazzy、依赖库、实时内核、CAN 接口及 IMU 环境。本文说明主控连接、标零基准与软件启动。编译、日志、停机、手柄与服务操作见 [通用操作](operation_CN.md)，参数定义见 [YAML 配置参考](configuration_CN.md)。

## 主控连接

使用网线连接主控网口，将开发机有线网卡设为静态 IP `192.168.137.1`，子网掩码设为 `255.255.255.0`。使用以下命令通过 SSH 登录主控，默认密码为 `robo`。

```bash
ssh robo@192.168.137.250
```

拉取部署源码：

```bash
git clone --recursive https://github.com/Roboparty/roboparty_deploy.git
cd roboparty_deploy
```

## 电机标零（首次使用/零点丢失时）

标零前须按以下物理基准完成机械摆位。

- 使用插销固定腰部 roll 电机。
- 将四肢抬至水平，握住末端朝同一方向旋转至受重力自然限死的限位处。
- 将双腿脚踝 pitch 方向脚尖向下转至限位，roll 方向从后往前看顺时针转至限位。腰部 yaw 必要时可施加外力靠紧限位。
- 对于配有 7 DoF 手臂的 28 电机 `rp1`，手臂末端两个关节无法在限位处被重力约束，须按机械刻度线对准零位，**不要**转至限位标零。其余关节与 24 电机基准一致。

摆位完成后，选择交互脚本或服务，按 [通用标零流程](operation_CN.md#电机标零流程) 执行。

- 使用交互脚本时，24 电机使用 `scripts/config/set_zero_rp1_24dof.yaml`，28 电机使用 `scripts/config/set_zero_rp1.yaml`。
- 使用 `/set_zeros` 服务时，24 电机先运行 `./tools/start_robot.sh rp1_24dof`，28 电机先运行 `./tools/start_robot.sh rp1`，再按通用流程调用服务。

## 启动软件

> **警告** 启动前须确认已完成电机零点标定、电机已上电且手柄已连接主控。

使用以下命令启动 RP1，须显式指定 24 电机 `rp1_24dof` 或 28 电机 `rp1`。全部策略配置位于 `src/inference/robots/rp1_24dof/configs/` 与 `src/inference/robots/rp1/configs/`。

```bash
# 24 电机（rp1_24dof）示例
./tools/start_robot.sh rp1_24dof
./tools/start_robot.sh --robot rp1_24dof --policy beyondmimic
./tools/start_robot.sh --robot rp1_24dof --policy ufo

# 28 电机（rp1）示例
./tools/start_robot.sh rp1
./tools/start_robot.sh --robot rp1 --policy rough
```
