#!/bin/bash

# 颜色定义，用于美化输出
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m' # 无颜色

# 函数：打印成功消息
print_success() {
    echo -e "${GREEN}$1${NC}"
}

# 函数：打印提示消息
print_info() {
    echo -e "${YELLOW}$1${NC}"
}

# 函数：打印错误消息
print_error() {
    echo -e "${RED}$1${NC}"
}

show_usage() {
    echo "用法: $0 [--robot ROBOT] [--policy POLICY] [--joy JOY]"
    echo "      $0 [ROBOT] [POLICY] [--joy JOY]"
    echo
    echo "默认: robot=rpo, policy=default, joy=xbox_xinput；ROS 自动检测，仅支持 Humble、Jazzy"
    echo "示例: $0 --robot rpo --policy amp"
    echo "示例: $0 rpo beyondmimic --joy xbox_xinput"
}

validate_name() {
    local label=$1
    local value=$2

    if [[ ! "$value" =~ ^[A-Za-z0-9][A-Za-z0-9_.-]*$ ]]; then
        print_error "$label 必须以字母或数字开头，且只能包含字母、数字、下划线、短横线和点: $value"
        exit 1
    fi
}

ROBOT="rpo"
POLICY="default"
JOY="xbox_xinput"
ROBOT_SET=0
POLICY_SET=0

while [ $# -gt 0 ]; do
    case "$1" in
        --robot|-r|--policy|-p|--joy|-j)
            if [[ -z ${2:-} || $2 == -* ]]; then
                print_error "缺少 $1 参数值"
                show_usage
                exit 1
            fi
            case "$1" in
                --robot|-r) ROBOT="$2"; ROBOT_SET=1 ;;
                --policy|-p) POLICY="$2"; POLICY_SET=1 ;;
                --joy|-j) JOY="$2" ;;
            esac
            shift 2
            ;;
        --help|-h)
            show_usage
            exit 0
            ;;
        -*)
            print_error "未知参数: $1"
            show_usage
            exit 1
            ;;
        *)
            if [ "$ROBOT_SET" -eq 0 ]; then
                ROBOT="$1"
                ROBOT_SET=1
            elif [ "$POLICY_SET" -eq 0 ]; then
                POLICY="$1"
                POLICY_SET=1
            else
                print_error "未知参数: $1"
                show_usage
                exit 1
            fi
            shift
            ;;
    esac
done

validate_name "robot" "$ROBOT"
validate_name "policy" "$POLICY"
if [[ "$JOY" != /* ]]; then
    validate_name "joy" "$JOY"
fi

export ROBOT_CONTROL_ISOLATION="${ROBOT_CONTROL_ISOLATION:-isolated}"

# 启动组件并等待节点上线
start_component() {
    local session_name=$1
    local node_name=$2
    shift 2

    # 为 screen 中的 Bash 逐个转义启动参数。
    local launch_cmd
    printf -v launch_cmd '%q ' "$@"

    print_info "启动 $session_name ..."
    local screen_args=(-dmS "$session_name")
    local authenticate=""
    if [ "$session_name" = "inference_session" ] && [ "$ROBOT_CONTROL_ISOLATION" = "isolated" ] && [ "$EUID" -ne 0 ]; then
        if [ -t 0 ] && [ -t 1 ]; then
            print_info "请在会话内完成 sudo 验证，随后自动转入后台；仅隔离管理程序提权"
            screen_args=(-S "$session_name")
            # sudo credentials belong to this screen's terminal.
            authenticate='sudo -v || exit 1; screen -d "$STY"; '
        else
            print_info "无交互终端，隔离管理程序将使用 sudo 非交互授权"
        fi
    fi
    local session_script
    printf -v session_script 'source install/setup.bash || exit 1; export RMW_IMPLEMENTATION=%q; export RMW_FASTRTPS_USE_QOS_FROM_XML=%q; export FASTRTPS_DEFAULT_PROFILES_FILE=%q; %s; exec bash' \
        "$RMW_IMPLEMENTATION" "$RMW_FASTRTPS_USE_QOS_FROM_XML" "$FASTRTPS_DEFAULT_PROFILES_FILE" "$launch_cmd"
    screen "${screen_args[@]}" bash -c "${authenticate}${session_script}" || {
        cleanup_sessions
        return 1
    }

    if ! timeout 10s bash -c '
        until ros2 node list | grep -q "/$1$"; do
            sleep 0.2
        done
    ' _ "$node_name"; then
        print_error "$session_name 启动失败！10 秒内未检测到 $node_name 节点。"
        # 停止仍在运行的启动命令，保留会话以便查看输出
        screen -S "$session_name" -X stuff $'\003'
        cleanup_sessions "$session_name"
        print_info "查看输出: screen -r $session_name"
        exit 1
    fi
}

# 函数：清理所有会话，参数指定的会话除外
cleanup_sessions() {
    [ "${1:-}" = inference_session ] || screen -S inference_session -X quit &>/dev/null
    [ "${1:-}" = joy_session ] || screen -S joy_session -X quit &>/dev/null
}

# 切换到脚本目录
cd "$(dirname "$0")/.." || exit 1

POLICY_FILE="${POLICY%.yaml}.yaml"

ROBOT_DIR="src/inference/robots/$ROBOT"
if [ ! -f "$ROBOT_DIR/robot.yaml" ]; then
    print_error "机器人配置不存在: $ROBOT_DIR/robot.yaml"
    exit 1
fi
if [ ! -f "$ROBOT_DIR/configs/$POLICY_FILE" ]; then
    print_error "推理配置不存在: $ROBOT_DIR/configs/$POLICY_FILE"
    exit 1
fi
if [[ "$JOY" == /* ]]; then
    JOY_CONFIG_PATH="$JOY"
else
    JOY_CONFIG_PATH="src/inference/configs/joy/${JOY%.yaml}.yaml"
fi
if [ ! -f "$JOY_CONFIG_PATH" ]; then
    print_error "手柄配置不存在: $JOY_CONFIG_PATH"
    exit 1
fi

print_info "选择机器人: $ROBOT"
print_info "选择策略: $POLICY"
print_info "选择手柄映射: $JOY"

# 设置 DDS 配置文件
export RMW_IMPLEMENTATION=rmw_fastrtps_cpp
export RMW_FASTRTPS_USE_QOS_FROM_XML=1
export FASTRTPS_DEFAULT_PROFILES_FILE="$(pwd)/assets/rt_fastdds_profile.xml"
print_info "设置 DDS 配置文件: $FASTRTPS_DEFAULT_PROFILES_FILE"

# 检查 DDS 配置文件是否存在
if [ ! -f "$FASTRTPS_DEFAULT_PROFILES_FILE" ]; then
    print_error "DDS 配置文件不存在: $FASTRTPS_DEFAULT_PROFILES_FILE"
    exit 1
fi

source tools/ros_environment.sh || exit 1
setup_ros_environment || exit 1

# 检查 colcon 和 ros2
if ! command -v colcon &> /dev/null; then
    print_error "colcon 未安装，请安装 ROS 2 开发工具"
    exit 1
fi
if ! command -v ros2 &> /dev/null; then
    print_error "ros2 未安装"
    exit 1
fi

# 检查是否已安装screen
if ! command -v screen &> /dev/null; then
    print_error "screen 未安装"
    exit 1
fi

# 编译推理包
print_info "编译推理包..."
colcon build --symlink-install \
    --base-paths src \
    --packages-up-to roboparty_inference || {
    print_error "推理包编译失败"
    exit 1
}
source install/setup.bash || exit 1

# 停止可能正在运行的screen会话
print_info "停止现有相关screen会话..."
cleanup_sessions
if [ -e /run/roboparty-realtime.lock ]; then
    if ! (flock -x -w 25 9) 9< /run/roboparty-realtime.lock; then
        print_error "上一推理实例仍未退出或未完成恢复，请检查 screen -r inference_session"
        exit 1
    fi
fi

start_component "inference_session" "inference_node" \
    ros2 launch roboparty_inference inference.launch.py "robot:=$ROBOT" "policy:=$POLICY" "joy:=$JOY" || exit 1
start_component "joy_session" "joy_node" ros2 run joy joy_node || exit 1

# 所有组件启动完成
print_success "----------------------------------------"
print_success "所有组件已在后台成功启动！"
print_success "使用以下命令查看各组件输出："
print_success "推理模块: screen -r inference_session"
print_success "手柄控制: screen -r joy_session"
print_success "----------------------------------------"
print_info "若要退出某个screen会话，按Ctrl+A然后按D"
print_info "使用以下命令停止所有组件："
print_info "screen -S inference_session -X quit"
print_info "screen -S joy_session -X quit"
print_success "----------------------------------------"

# 直接展示推理节点实际加载的映射。Humble 在未设置参数时可能返回 None。
if joy_controls=$(timeout 10s ros2 param get --hide-type /inference_node joy_controls 2>/dev/null) &&
    [[ -n "$joy_controls" && "$joy_controls" != None ]]; then
    printf '%b%s%b\n' "$YELLOW" "$joy_controls" "$NC"
else
    print_info "未能读取手柄说明，请查看手柄配置 $JOY_CONFIG_PATH"
fi
