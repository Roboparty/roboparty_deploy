# RP1 Deployment

[Project Home](../README.md) | [中文](rp1_deploy_CN.md)

This guide covers RP1 (LRO / CAN FD, 24-motor `rp1_24dof` and 28-motor `rp1`). Except for source retrieval and transfer, run all commands from the repository root on the controller.

The factory image comes preconfigured with ROS 2 Jazzy, dependencies, the real-time kernel, CAN interfaces, and IMU setup. This guide covers controller connection, zeroing references, and startup. See [Common Operation](operation.md) for build, logs, shutdown, gamepad, and services, and [YAML Configuration Reference](configuration.md) for parameter definitions.

## Controller Connection

Connect Ethernet to the controller and set the host static IP to `192.168.137.1` with netmask `255.255.255.0`. Use the following command to log in over SSH with the default password `robo`.

```bash
ssh robo@192.168.137.250
```

If the repository is not yet on the controller, use the following commands to clone and transfer it from the host machine, then enter the repository root on the controller.

```bash
# On host machine
git clone --recursive https://github.com/Roboparty/roboparty_deploy.git
scp -r roboparty_deploy robo@192.168.137.250:/home/robo

# On controller
cd ~/roboparty_deploy
```

## Motor Zeroing (Initial Setup / Zero Loss)

Before calibration, position the robot using the following physical zeroing references.

- Lock the waist roll joint with the alignment pin.
- Lift the limbs horizontally and rotate each end effector in one direction until the mechanical stop locks under gravity. If a pitch joint is not held against the stop by gravity, rotate in the opposite direction.
- Rotate ankle pitch toes-down to the stop and ankle roll clockwise, viewed from rear to front, to the stop. Apply gentle force to hold waist yaw against its stop if needed.
- On the 28-motor `rp1` with 7-DoF arms, the two distal wrist joints cannot be held by gravity at their stops. Align them using their mechanical index marks and **do not** zero them against stops. All other joints match the 24-motor reference.

Once positioned, follow the [Motor Zeroing Workflow](operation.md#motor-zeroing-workflow) using either the interactive script or the service.

- For the interactive script, use `scripts/config/set_zero_rp1_24dof.yaml` for 24 motors or `scripts/config/set_zero_rp1.yaml` for 28 motors.
- For the `/set_zeros` service, run `./tools/start_robot.sh rp1_24dof` for 24 motors or `./tools/start_robot.sh rp1` for 28 motors, then follow the service steps in the common workflow.

## Start Software

> **Warning** Confirm that motor zeroing is complete, motors are powered on, and the gamepad is connected before startup.

Use the following commands to start RP1, explicitly selecting `rp1_24dof` for 24 motors or `rp1` for 28 motors. All policy configurations are in `src/inference/robots/rp1_24dof/configs/` and `src/inference/robots/rp1/configs/`.

```bash
# 24-motor (rp1_24dof) examples
./tools/start_robot.sh rp1_24dof
./tools/start_robot.sh --robot rp1_24dof --policy beyondmimic
./tools/start_robot.sh --robot rp1_24dof --policy ufo

# 28-motor (rp1) examples
./tools/start_robot.sh rp1
./tools/start_robot.sh --robot rp1 --policy rough
```

### UFO Policy

The `ufo` policy uses latent references. After initializing and resetting, press `B` to start inference and `LB` to play the selected latent. `RB` stops playback and returns to the initial UFO policy, using the starting window of its most recently selected latent. The resulting pose depends on the file. Pausing with `B` keeps motors enabled until `X` disables them.
