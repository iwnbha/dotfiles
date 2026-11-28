# Mac 上的机器人实践环境

工作目录沿用五个一级目录：实践放 `~/Workspace/lab/robotics`，正式项目放
`~/Workspace/projects`，共享官方 SDK 放 `~/Workspace/projects/vendor/STM32CubeG4`，
原始采集数据放 `~/Workspace/data/robotics`。不增加新的 Workspace 一级目录或快捷命令。

## 工具与项目依赖

Homebrew workstation profile 提供 `tio`，chezmoi 管理 STM32 命令、补全、clangd 与调试集成。
Python 分析、Notebook 和 MuJoCo 属于实践项目的 `pyproject.toml`/`uv.lock`，不全局安装。
新 Mac 复制或检出实践项目后，在项目根执行 `uv sync --locked`，按该项目 `.python-version`
安装解释器；日常命令使用 `uv run --locked`。

目前学习环境使用 Python 3.12。Reachy Mini 的安装说明与所选 SDK 版本应共同核对；
MuJoCo 不能只取最新主版本，需匹配实际应用声明的依赖。
独立 MuJoCo 的 Mac 被动窗口通过 `mjpython` 启动，具体脚本和参数归实践项目所有。

```sh
cd ~/Workspace/lab/robotics
uv sync --locked
uv run --locked pytest
uv run --locked ty check
uv run --locked jupyter lab --ip=127.0.0.1
```

实践项目保存实验与验证记录；知识库保存学习规划；dotfiles 不代替固件的引脚、时钟、
控制参数、CMake/toolchain 和依赖版本配置。

### MuJoCo 的编辑器类型信息

MuJoCo 3.3.0 的编译扩展缺少配套类型声明时，ty/Pyright 可能报告
`Module mujoco has no member MjModel`，即使仿真可以正常运行。
先确认编辑器选中了项目 `.venv`，再使用与实际版本匹配的项目类型声明。
本机实践项目在 `typings/` 保存生成结果，在 `scripts/generate_mujoco_stubs.py`
记录生成与兼容处理，生成器和检查工具由 `uv.lock` 锁定。

新 Mac 恢复实践项目时一起保留 `.python-version`、`pyproject.toml`、`uv.lock`、
`typings/` 和 `scripts/`。按项目说明运行 `uv run --locked ty check`，并核对
Neovim 的实际诊断、补全和悬停类型。只有运行测试通过还不足以验证编辑器体验。
类型声明属于实践项目，不放进全局搜索路径，也不全局关闭属性诊断。

`chezmoi apply` 只恢复 dotfiles 管理的配置；不会复制实践代码、虚拟环境、SDK 或实验数据。
本机尚未发布的实践目录需另外纳入版本管理或备份，再在新机器检出/恢复。

## 获取官方 G4 SDK

```sh
mkdir -p ~/Workspace/projects/vendor
git clone --branch v1.6.3 --single-branch --recurse-submodules --jobs 4 \
  https://github.com/STMicroelectronics/STM32CubeG4.git \
  ~/Workspace/projects/vendor/STM32CubeG4
git -C ~/Workspace/projects/vendor/STM32CubeG4 submodule status --recursive
```

以上是固定 `v1.6.3` 的参考副本。已有目录时先核对仓库，不重复 clone 或覆盖。
自己的固件记录它实际使用的驱动版本，不依赖另一台电脑恰好拥有相同绝对路径。
需要图形化生成工程时另装 ST 官方 CubeMX，选择实际板卡及匹配的固件包。

## 串口观测

```sh
tio --list
tio -b 115200 /dev/cu.usbmodem实际设备名
```

设备路径和波特率由本次实验选择，不固定序列号、不自动连接第一个串口。
会话中 `Ctrl-T` 后按 `q` 退出，`Ctrl-T` 后按 `?` 查看帮助。
使用 `--log --log-directory <本次实验目录>` 保存日志；串口由一个程序持有。
采样时间、设备时间和主机接收时间分别记录。

## Neovim 与 STM32

clangd 使用项目的编译数据库，并允许查询标准 ST 安装目录里的 ARM GCC/G++。
不设置通用的 MCU 编译宏，也不复制一套全局 HAL include 路径。
若手动选择其他可信工具链路径，在项目的 clangd 启动配置中显式声明该 query-driver。

Mason 提供 `cortex-debug`，锁文件固定 Neovim 集成插件。此机 ST GDB 未启用 Python，
因此使用 Cortex-Debug 的 GDB/MI 通道，不依赖 GDB 原生 DAP。

1. 显式启动 `stm32 server -d -p 61234`，其他设备/端口参数按需传递。
2. 在固件源码中按 `<leader>dc`，选 `STM32: attach to existing GDB server`。
3. 指定与板上固件匹配的 ELF 和服务器地址。

默认入口是 attach，不自动启动第二个 server、下载固件或追加 reset/resume 命令。
暂停、断点与继续由调试会话显式操作。原有 CodeLLDB 主机调试保留。
项目可使用 `launch.json` 或 `require("config.stm32").configuration({...})` 定义自己的参数。

## 接下来的 R0 实践

当前环境先服务于一个可解释、可测量的输入—输出实验。按知识库规划依次补齐：

1. 为实践项目建立独立版本管理，保存代码、锁文件、类型声明和实验说明。
2. 创建实际板卡的最小 MCU 工程，记录工具版本、引脚、时钟与构建配置；从干净目录
   构建后，显式验证烧录、断点、寄存器、单步与恢复运行。CubeMX 在需要生成工程时安装。
3. 建立独立实验记录，关联实验编号、代码/固件版本、板卡修订、接线、单位和采样条件。
   串口采集需区分 MCU 时间与主机接收时间，并记录序号、缺样和异常；原始数据保存到
   `~/Workspace/data/robotics/<实验编号>/`，保留可重跑的分析入口。

没有执行的项目记为 `NOT RUN`；测试失败记为 `FAIL`；条件、记录和结果齐全后才记为 `PASS`。
板级验证完成前，不把仿真或工具启动成功当成 R0 通过。后续再将 `control/` 的主机入口
扩展为真实控制算法测试，结合 R1 测量推进 P/PI、采样周期与饱和等练习。

## 验证层次

工具能够启动、配置能够加载、适配器握手、仿真运行与实体板调试是不同证据。
当前配置有硬件无关回归检查；实际板卡仍需验证 ELF 对应关系、断点、寄存器与恢复运行。
ROS 2 到学习阶段 R5 再建立固定版本的 Linux 环境，并分别验证图形、DDS 网络和设备访问。

参考：[CubeG4 官方仓库](https://github.com/STMicroelectronics/STM32CubeG4)、
[MuJoCo Python](https://mujoco.readthedocs.io/en/3.3.0/python.html)、
[Reachy Mini 安装](https://huggingface.co/docs/reachy_mini/en/SDK/installation)、
[Cortex-Debug](https://github.com/Marus/cortex-debug)。
