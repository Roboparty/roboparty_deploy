# RPO 部署

[项目首页](../README_CN.md) | [English](rpo_deploy.md)

本文适用于 `rpo` 的 23 电机 DM / CAN 配置，文中的 CAN 映射、串口和腰部零偏适用于 RPO。

部署需要准备环境和构建工作空间，硬件配置、连接、标零和启动见下文。编译、日志、停机、手柄与服务操作见 [通用操作](operation_CN.md)，参数定义见 [YAML 配置参考](configuration_CN.md)。

## 环境准备

### 主控连接

已验证平台为 **Orange Pi 5 Plus**（`Ubuntu 22.04`，内核 `5.10`）与 **RDK X5**（`Ubuntu 22.04`，内核 `6.1.83`）。连接方法参考 [Orange Pi 5 Plus Wiki](http://www.orangepi.cn/orangepiwiki/index.php/Orange_Pi_5_Plus) 与 [RDK X5 Doc](https://d-robotics.github.io/rdk_doc/Quick_start/hardware_introduction/rdk_x5)。配置 [实时优先级](#实时优先级) 时使用实际账户名（如 `orangepi` 或 `sunrise`）。

### 软件依赖

1. 安装 ROS 2 Humble 或 Jazzy，参考 [Humble 安装文档](https://docs.ros.org/en/humble/Installation.html) 或 [Jazzy 安装文档](https://docs.ros.org/en/jazzy/Installation.html)。操作系统与 ROS 版本须满足对应安装文档的要求。
2. 使用以下命令安装部署依赖、手柄包与脚本依赖。使用 Jazzy 时，将 `ros-humble-joy` 替换为 `ros-jazzy-joy`。

   ```bash
   sudo apt update && sudo apt install -y ccache libfmt-dev libspdlog-dev libeigen3-dev screen zlib1g-dev ros-humble-joy python3-yaml python3-numpy
   ```

### 获取源码

```bash
git clone --recursive https://github.com/Roboparty/roboparty_deploy.git
cd roboparty_deploy
```

### 实时优先级

使用以下命令编辑实时权限配置。

```bash
sudo nano /etc/security/limits.conf
```

将以下配置添加到文件末尾，并将 `your_username` 替换为实际用户名。

```bash
your_username   -   rtprio   98
your_username   -   memlock  unlimited
```

重启设备后运行 `ulimit -r`，预期输出为 `98`。

### 实时内核

在 Orange Pi 5 Plus 上使用以下命令安装 **5.10 实时内核**。RDK X5 使用预装实时内核镜像，可跳过本节。

```bash
cd assets
sudo apt install ./*.deb
cd ..
```

### AP 配置（可选）

WiFi 热点用于主控无线调试，配置文件位于 `tools/create_ap/`。单网卡处于 AP 模式时连接外部无线网络的能力受限，下载软件包或部署依赖时请使用有线网络。

恢复无线连接前需停止 AP 服务。停止前请通过外接显示器或有线网络登录主控，避免断开当前无线会话后无法继续操作。

```bash
sudo systemctl stop create_ap.service
```

安装 AP 工具和 systemd 服务。

```bash
sudo cp tools/create_ap/create_ap /usr/bin/
sudo chmod +x /usr/bin/create_ap
sudo cp tools/create_ap/create_ap.service /etc/systemd/system/
```

按主控型号选择对应配置。Orange Pi 5 Plus 执行以下命令。

```bash
sudo cp tools/create_ap/create_ap_orangepi.conf /etc/create_ap.conf
```

RDK X5 执行以下命令。

```bash
sudo cp tools/create_ap/create_ap_sunrise.conf /etc/create_ap.conf
```

设置开机自启并启动 AP 服务。

```bash
sudo systemctl daemon-reload
sudo systemctl enable --now create_ap.service
```

> **注意** 默认热点名（`SSID`）为 `atom`，密码（`PASSPHRASE`）为 `jujujuju`，可在 `/etc/create_ap.conf` 中修改。

## 硬件配置

连接硬件前，应完成电机 ID、IMU 波特率和输出频率配置。

- 按 [产品安装手册](https://roboparty.feishu.cn/wiki/OiO2wF4NiiE08Yk1yJjcgnumnUw) 中的定义使用达妙上位机配置电机 ID。上位机用法参考 [达妙科技文档](https://gitee.com/kit-miao/damiao-document)。
- IMU 配置波特率为 `921600`，输出频率为 `500 Hz`。配置方法参考 [HiPNUC 产品手册](https://www.hipnuc.com/resource_hi14.html)。若修改波特率，需同步更新 `src/inference/robots/rpo/robot.yaml`，输出频率须大于 `200 Hz`。

## 硬件连接

无 udev 固定绑定时，电机 CAN 接口按 USB 接入顺序从 `can0` 起编号。默认映射见下表。

| 接口 | 连接电机 |
| --- | --- |
| `can0` | 左腿 |
| `can1` | 右腿和腰部 |
| `can2` | 左手 |
| `can3` | 右手 |

> **建议** USB 转 CAN 适配器建议连接主控的 **USB 3.0** 接口。使用扩展坞时，应选择 USB 3.0 扩展坞并连接主控的 USB 3.0 接口。IMU 和手柄可使用 USB 2.0 接口，走线方法见 [走线说明](https://roboparty.feishu.cn/wiki/QeY2wozbiiIivlkBfdccvqVlnog)。

### 手动配置（不推荐）

未配置 udev 规则时，按上述顺序接入 USB 转 CAN 设备。将以下命令中的 `canX` 依次替换为 `can0`、`can1`、`can2`、`can3`，对每个接口都执行两条 CAN 命令。设备和 IMU 接入后，再配置 IMU 串口权限。

```bash
sudo ip link set canX up type can bitrate 1000000
sudo ip link set canX txqueuelen 1000
sudo chmod 666 /dev/ttyUSB0
```

### udev 自动绑定（推荐）

udev 规则按物理 USB 端口绑定设备，接口命名与配置不再依赖接入顺序。`assets/99-auto-up-devs-orangepi.rules`（Orange Pi 5 Plus）与 `assets/99-auto-up-devs-sunrise.rules`（RDK X5）适用于接线与 [走线说明](https://roboparty.feishu.cn/wiki/QeY2wozbiiIivlkBfdccvqVlnog) 完全一致的设备。

若接线不同，使用以下命令监视 USB 事件，并将规则中的 `KERNELS` 改为实际端口。

```bash
sudo udevadm monitor
```

例如，设备路径 `/devices/pci0000:00/0000:00:14.0/usb3/3-8` 对应 `KERNELS` 值 `3-8`。通过扩展坞连接时可能出现 `3-8.x`，应以实际路径为准。完成配置后，按主控型号安装对应规则。Orange Pi 5 Plus 执行以下命令。

```bash
sudo cp assets/99-auto-up-devs-orangepi.rules /etc/udev/rules.d/
```

RDK X5 执行以下命令。

```bash
sudo cp assets/99-auto-up-devs-sunrise.rules /etc/udev/rules.d/
```

重新加载规则。

```bash
sudo udevadm control --reload && sudo udevadm trigger
```

重启主控后用 `ip a` 检查各 CAN 接口是否已自动启用。

## 电机标零（首次使用/零点丢失时）

首次部署、电机检修或更换、零点丢失后需要标零。可使用交互脚本逐个标定，也可在机器人软件运行时调用 `/set_zeros` 服务。两种方式的通用条件与注意事项见 [通用标零流程](operation_CN.md#电机标零流程)。

### 交互脚本标零

确认 CAN 接口和 udev 映射正常，检查 `scripts/config/set_zero_rpo.yaml` 中的电机 ID、CAN 接口和电机型号与实际硬件一致。先停止推理并失能电机，再关闭访问这些电机的机器人节点或其他进程，避免与脚本同时访问硬件。

在可交互终端加载 ROS 2 环境、构建并加载工作空间，然后运行脚本。将 `<distro>` 替换为 `humble` 或 `jazzy`。

```bash
source /opt/ros/<distro>/setup.bash
colcon build --symlink-install
source install/setup.bash
python3 scripts/set_zero.py --config scripts/config/set_zero_rpo.yaml
```

脚本按配置顺序使能电机并切入阻尼模式。按提示将当前电机摆到零位，按 `Enter` 标零或按 `Space` 跳过。

### 服务标零

先启动机器人软件，脚本完成构建并在后台启动后返回终端。

```bash
./tools/start_robot.sh
```

在调用终端加载对应 ROS 2 发行版与工作空间环境。将 `<distro>` 替换为 `humble` 或 `jazzy`。

```bash
source /opt/ros/<distro>/setup.bash
source install/setup.bash
ros2 service call /init_motors std_srvs/srv/Trigger
```

确认机器人已摆到物理零位且推理已停止，再调用标零服务。

```bash
ros2 service call /set_zeros std_srvs/srv/Trigger
```

> **注意** 无论采用哪种方式，标零完成后均须重新给电机上下电，使硬件零点生效。

## 启动软件

> **警告** 启动前须完成电机零点标定，并阅读 [安全操作指南](https://roboparty.feishu.cn/wiki/ZGtnwpHCjii2XykBYMGchoBBnSl)。

以以下配置为参考，确认 `src/inference/robots/rpo/robot.yaml` 中的腰部软件零偏与标定方式一致。

```yaml
motor_zero_offset:
    [0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
     0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 2.093,
     0.0, 0.0, 0.0, 0.0, 0.0,
     0.0, 0.0, 0.0, 0.0, 0.0]
```

- 采用腰部 yaw 限位块标定时，保留 `2.093`。
- 采用打印件固定腰部 yaw 标定时，将 `2.093` 改为 `0.0`。

使用以下命令启动机器人。无参数运行时使用 `rpo` 和 `default`，全部策略配置位于 `src/inference/robots/rpo/configs/`。以下命令为不同策略的启动示例。

```bash
./tools/start_robot.sh
./tools/start_robot.sh --robot rpo --policy default
./tools/start_robot.sh --robot rpo --policy amp
./tools/start_robot.sh --robot rpo --policy beyondmimic
./tools/start_robot.sh --robot rpo --policy getup
./tools/start_robot.sh --robot rpo --policy interrupt
```

运行 `parkour` 策略前，先在独立终端启动相机与深度处理节点，提供 `/depth_obs` 深度观测。

```bash
./tools/start_camera.sh --policy parkour
```

然后启动 `parkour` 策略。

```bash
./tools/start_robot.sh --robot rpo --policy parkour
```

查看日志和安全停机的步骤见 [通用操作](operation_CN.md#启动日志与停机)。
