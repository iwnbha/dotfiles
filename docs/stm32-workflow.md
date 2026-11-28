# STM32 终端工作流

沿用 Neovim、CMake/Ninja 和项目自己的固件配置。`stm32` 是 chezmoi 管理的
`~/.local/bin/stm32` 可执行文件，交互终端、脚本和 CI 均可调用。入口由 Zsh
执行；配置检测不会枚举硬件，也不安装或升级 ST 软件。

## 从旧别名切换

部署后执行 `reload` 或打开新终端，再用 `whence -v stm32` 确认解析到
`~/.local/bin/stm32`。已有终端可以用 `source ~/.zshrc` 重新加载；配置会移除旧的
`alias stm32="STM32_Programmer_CLI"`，其他自定义别名保持原样。

若 `stm32 list` 只有 Programmer 横幅，检查是否仍由旧别名接收参数：它会把 `list`
直接交给 Programmer，而原生列举选项是 `-l`。可用 `~/.local/bin/stm32 list`
绕过别名确认。新命令的 `list` 只枚举探针，`list all` 等价于原生 `-l`。

## 工具链选择

在新 Mac 从 [ST 官方页面](https://www.st.com/en/development-tools/stm32cubeclt.html)
手动安装 Apple Silicon 版本 STM32CubeCLT，完成其安装许可步骤，再执行
`chezmoi apply` 并打开新终端。Homebrew 继续管理主机 CMake/Ninja/LLVM；
CLT 提供 ARM GCC、GDB、STM32CubeProgrammer 和 ST-LINK GDB server。

默认从 `/opt/ST/STM32CubeCLT_*` 检测可用安装，按版本号从新到旧选择；Linux
也检测 `/opt/st/stm32cubeclt_*`。若要求项目可复现，在项目的 `.envrc` 或调用环境中
显式设置 `STM32_CUBE_CLT`，而不是依赖自动选择。新版本自动检测发生在未设置该变量
的新会话；运行中的终端保持已选版本。

```sh
stm32 doctor
arm-none-eabi-gcc --version
stm32 cli --version
STM32_CUBE_CLT=/opt/ST/STM32CubeCLT_1.23.0 stm32 doctor
```

环境模块只追加存在的 ST 工具目录，重复加载不会重复 PATH，不改变 `CC`、`CXX`
或编译 flags。ST 安装器若通过 `/etc/paths` 提前加入整套工具目录，会在当前 Shell 内
把这些目录移到主机工具和项目 shims 之后；不改写系统文件，避免 ST 的 CMake/Ninja/Clang
覆盖 Homebrew 版本。`stm32` 内部直接使用所选 CLT，以免混用 PATH 上的其他版本；
直接运行 `arm-none-eabi-gcc` 时仍遵从 PATH，项目自己的 shims 可以优先。
`stm32 doctor` 展示的是入口实际选用的路径。

需要独立安装或其他调试器时，可以分别用 `STM32_PROGRAMMER_CLI`、`STM32_GDB`、
`STM32_GDBSERVER` 指定可执行文件的完整路径；变量是单一路径，不是命令字符串。
指定的文件缺失时会报错，不会悄悄改用另一个版本。没有选中 CLT 时才从 PATH 寻找工具。

## 常用命令

| 命令 | 行为 |
| --- | --- |
| `stm32 list` | `-l stlink-only`，只枚举探针，不连接目标 |
| `stm32 list all` / `stm32 list usb` | 列出全部接口 / DFU 接口 |
| `stm32 connect` | `-c port=SWD` |
| `stm32 connect sn=SERIAL freq=1000 mode=UR` | 原样传递连接参数 |
| `stm32 connect port=JTAG` | 显式接口覆盖默认 SWD |
| `stm32 flash build/firmware.elf sn=SERIAL` | 按文件内地址写入并校验 |
| `stm32 flash firmware.bin 0x08000000 sn=SERIAL` | BIN 显式指定加载地址，写入并校验 |
| `stm32 reset sn=SERIAL` | 对选定目标执行软件复位 |
| `stm32 build --preset debug --parallel` | `cmake --build --preset debug --parallel` |
| `stm32 build build/Debug --target firmware` | 使用明确的构建目录和目标 |

`sn=SERIAL` 用实际探针序列号替换；不把本机序列号写进全局配置。
`connect` 不固定频率、复位模式或访问端口，所有 ST 原生连接参数均可指定。
`flash` 接受 ELF/HEX/SREC/S19 和有明确地址的 BIN，始终校验，不隐式追加整片擦除
或复位。写入仍可能擦除相关扇区，这是 Programmer 的正常编程行为。
若需要写入后复位，显式增加 `-- -rst`。

```sh
stm32 --dry-run flash 'build/firmware.elf' sn=SERIAL -- -rst
stm32 flash 'build/firmware.elf' sn=SERIAL -- -rst
```

`--dry-run` 放在子命令之前，检查参数与文件并打印经过 Shell 转义的实际命令，不运行工具。
对于非标准文件格式、外部 Flash、特殊写入模式等场景，使用原生参数入口：

```sh
stm32 cli --help
stm32 cli -c port=SWD sn=SERIAL -r32 0x08000000 4
stm32 -c port=SWD sn=SERIAL -r32 0x08000000 4
```

`cli`、`--` 或以 `-` 开始的调用均完整透传 Programmer 参数；原有 `stm32 -c ...`
用法保留。入口不使用 `eval`，保留空格、参数边界和工具退出状态。未知子命令报错。
Zsh 提供子命令、连接参数和文件路径补全，按 Tab 不访问开发板。

## 构建和调试

固件仓库管理 `CMakePresets.json`、toolchain 文件、MCU 编译选项、HAL/CMSIS、链接脚本
和产物名称。先按该项目的约定配置，例如 `cmake --preset debug`，再用 `stm32 build`；
入口不猜构建目录、不自动搜索 ELF、不创建通用但不适配项目的 CMake 工程。

在两个终端中分别运行：

```sh
# 终端一：原生 ST-LINK server 参数，-d 指定 SWD，-i 选择探针。
stm32 server -d -p 61234 -i SERIAL

# 终端二：连接已有调试服务；是否 load/reset 由调试会话显式决定。
stm32 gdb build/firmware.elf -ex 'target extended-remote localhost:61234'
```

`server` 默认补充所选 CLT 的 Programmer 路径；显式 `-cp` 或 server 配置文件优先。
其他 server/GDB 参数保持原样；不后台化进程、不抢占端口，也不自动执行 `load`。
可用 `stm32 server --help` 和 `stm32 gdb --help` 查看安装版本的选项。

Programmer 参数以本机 `stm32 cli --help` 和 [ST 官方 CLI 手册](https://dev.st.com/stm32cube-docs/prog/2.23.0/en/docs/markup/CubeProg_Command_Lines.html)
为准。NUCLEO-G474RE 的板载 ST-LINK 可用于这套工作流；USB-C 直连若出现枚举错误，
可复用本机已验证的 USB 转接路径，再用 `stm32 list` 核对探针。

## 维护与验证

源文件为 `home/dot_local/bin/executable_stm32`、`home/dot_config/zsh/stm32-env.zsh`
及补全文件。`python3 tests/zsh/stm32_test.py` 全部调用隔离的假工具，覆盖原生参数透传、
路径空格、BIN 地址、校验、退出码、dry-run 及 PATH 幂等性。
CI 不声称验证实体开发板的烧录和调试。

Neovim 的 ARM 头文件识别、Cortex-Debug attach 配置与串口观测见 [机器人实践环境](robotics-workflow.md#neovim-与-stm32)。
