# 配置与维护手册

[返回项目首页](../README.md)

本页保留部署、工具归属、更新与恢复的操作细节。首次使用先阅读[初始化](#初始化)，日常查阅可直接跳到[维护命令](#日常维护)、[快捷键](#功能与快捷键速查)或 [SSH 与提交签名](#ssh-与提交签名)。

## 初始化

```bash
chezmoi init --apply https://github.com/iwnbha/dotfiles
```

初始化会询问 Git 姓名和邮箱，安装 Homebrew/Linuxbrew，并按机器类型安装 `workstation` 或 `devcontainer` profile 的缺失依赖，配置 SSH 签名与 gitleaks hook；macOS workstation 还会安装 Ghostty 并应用键盘、Finder、Dock 和截图偏好。日常 `chezmoi apply` 不更新 Homebrew 元数据、不主动批量升级已安装工具，也不会因 Ghostty 配置变化而重新应用 macOS defaults；安装新依赖所必需的依赖链升级仍由 Homebrew 决定，Homebrew 全量更新由 `brewup` 显式触发。Linux 使用现有终端模拟器，只部署跨平台的 Shell、TUI 与 Neovim 配置。macOS 工作站使用 Proton Pass 桌面应用中的个人 SSH key，首次部署按[SSH 与提交签名](#ssh-与提交签名)准备公钥。Linux 工作站在终端创建本地长期 SSH key 时需设置口令。

Linux 工作站由 Brewfile 显式安装 `/home/linuxbrew/.linuxbrew/bin/zsh`，新建的非登录交互 Shell 也会直接获得 Linuxbrew PATH、FPATH、插件与补全，不依赖 `.zprofile`。安装 Zsh 与选择登录 Shell 是两个独立行为：本仓库不会执行 `chsh` 或修改 `/etc/shells`。需要切换时，应先确认该路径存在，再由用户按发行版要求将它加入 `/etc/shells` 并显式运行 `chsh -s /home/linuxbrew/.linuxbrew/bin/zsh`。

Dev Container 使用 `CHEZMOI_PROFILE=devcontainer` 和独立的 `devcontainer.Brewfile`，通过 Linuxbrew 获得与 Linux workstation 相同的 60 个公式声明，但不会生成宿主密钥、修改宿主 Git hooks 或应用 macOS 偏好。基础镜像保留 `resolute` tag 便于 Dependabot 识别，同时固定其覆盖 Linux amd64/arm64 的 OCI manifest digest；镜像内的 chezmoi bootstrap 固定到 `2.73.1` 双架构制品，下载后先比对由上游 Sigstore 签名 checksum 得出的 SHA-256，再检查二进制自身版本，失败时不会留下可执行文件或成功 receipt。该固定制品只负责无 Homebrew 时的首次引导，稳态命令仍由 core profile 的 Homebrew owner 提供。post-create 是缺失 Neovim/Mason 工具的唯一 provisioning owner：瞬时失败最多重试三次，只有插件锁未漂移且 33 项 Mason receipt（21 项通用工具与去重后的 12 项额外 LSP） 完整时才返回成功；后续 lifecycle 复核 provisioning 并执行 warm UI 验收，不重新 apply；warm UI 必须在工具就绪后启动，不允许边安装边退出。CI 使用 Dev Container CLI 真实执行 post-create、非 root Shell、chezmoi、Neovim warm smoke 和二次 `up` 幂等验证。可用 `GIT_AUTHOR_NAME` 与 `GIT_AUTHOR_EMAIL` 覆盖缺省身份。

## 体验设计

- `.zshenv` 只定义 XDG Base Directory；`~/.config/zsh/homebrew.zsh` 是 Homebrew PATH/FPATH 的唯一所有者，由 `.zprofile` 与 `.zshrc` 共同加载且不执行启动期子进程；`.zshrc` 其余部分只处理交互功能。
- Starship、Atuin、fzf、direnv、zoxide 与 Carapace 每次按当前命令、参数与环境直接初始化；Zsh 补全缓存仍保留。
- Starship 使用 Quiet Ops Prompt：默认只显示目录、Git 状态和低频高价值反馈；语言、构建工具、包版本、Python 环境、容器、Docker context 与 Kubernetes 保持静默。非零退出只将输入箭头变红，后台任务数与超过 2 秒的命令耗时显示在第二行右侧。
- Ghostty 固定使用 Catppuccin Mocha 暗色主题；授权字体包中的 `MonoLisaCode` 变量字体负责拉丁文字与真实字重/斜体，PingFang SC 负责中文，Maple Mono NF CN 是 Nerd Font 图标的首选 fallback，`Symbols Nerd Font Mono` 保留为单字符宽度末级兜底，并提供 GPU 渲染和原生分屏。
- Zellij 默认处于 locked mode，避免在 macOS 和 Linux 上占用 Shell、Neovim 的 Alt 快捷键。
- Zsh 新安装将原生历史持久化到 `$XDG_STATE_HOME/zsh/history`，已有旧历史时保留兼容路径（见 XDG 目录策略）；Atuin 独占 `Ctrl-R` 并负责加密同步，选中命令只回填供复核，fzf 仅管理 `Ctrl-T/Alt-C`。
- Neovim 是唯一编辑器；Git、Yazi、sudo、systemd 与 kubectl 的编辑入口统一指向 Neovim。
- Neovim/LazyVim、LazyGit、Yazi 与全部颜色配置均由 chezmoi 纳管。
- Neovim 使用 Catppuccin Mocha 宿主与单一 DX E 源码投影；19 个源码角色允许两组有意共色，角色身份独立验证。背景、状态与装饰 UI 保持既有基线；[E 迁移记录与验收边界](../tests/nvim/E-VISUAL-MIGRATION.md)单独记录，自动化通过不等于人眼验收完成。
- `icons/contract.toml` 是 Neovim `mini.icons` 与 eza 的版本化图标契约；87 项显式映射使用“精确文件名 > 扩展名 > 消费者默认值”的优先级，glyph 和 Catppuccin 语义 RGB 由同一份数据生成，不跟随任一工具的实时内置表漂移。
- Markdown 在普通模式渲染标题、任务、表格与代码块，插入模式自动显示原文；Ghostty 直连及其承载的 Zellij 0.45+ 会话均支持文档内图片、数学公式与 Mermaid 预览。
- markdownlint-cli2 明确归 Mason 所有，仅供 Neovim lint/format 使用；XDG 配置保留结构与语义检查，只关闭对表格、URL 和 CJK 文档噪音较大的 `MD013` 行宽规则。Shell 不声明全局 markdownlint 命令。
- `CMakeLists.txt` 是 CMake 源文件而非 Markdown；neocmake 负责语义和 100 列诊断，gersemi 按同一宽度统一格式。
- `cxx init <name>` 从离线内置模板创建 C++23/CMake/Ninja 项目，生成后直接使用标准工具链，不依赖 cxx-init 运行。
- uv 项目按 `uv.lock` 与项目环境选择 Python；测试、调试与 `<leader>cT` 按目标项目解析解释器。Pyright 保留安装但默认不启用，作为回滚资产。
- C/C++、Python、Zig、Go 与 Rust 共用 LSP、格式化、测试、任务和 DAP 工作流；项目的 `.vscode/launch.json` 也可直接复用。

## 目录

```text
dotfiles/
├── .chezmoiroot                    # 将 chezmoi source state 指向 home/
├── .devcontainer/                  # Ubuntu 26.04 + Linuxbrew 开发环境
├── .github/
│   └── workflows/ci.yml            # 模板、配置、安全与 profile 安装校验
├── brew/
│   ├── ownership.toml              # 工具 owner、profile 成员关系与验证边界
│   ├── generate.py                 # 生成并检查四个 Brewfile profile
│   └── profiles/                   # core/workstation/devcontainer/quality
├── Brewfile                        # 生成的 workstation 兼容入口
├── fonts/                          # 授权字体的公开特性清单（不包含字体文件）
├── icons/                           # 跨 Neovim/eza 的声明式 Icon Contract 与生成器
├── scripts/supply-chain/            # 镜像、bootstrap 签名与漏洞状态门禁
├── supply-chain/                    # chezmoi 上游签名公钥等信任根
├── tests/fonts/                    # MonoLisa 清单与授权字体构建验证
├── tests/icons/                     # 72 类审计、87 项显式映射、字体与宽度验证
├── tests/supply-chain/              # 不可变输入与 fail-closed 故障注入
└── home/                           # 唯一会映射到 $HOME 的 source state
    ├── .chezmoi.toml.tmpl          # 本机数据与仓库 sourceDir
    ├── .chezmoidata.yaml           # Git 默认值与功能开关
    ├── .chezmoiscripts/            # Homebrew、身份、迁移、hook、macOS defaults
    ├── dot_zshenv.tmpl             # 最小 XDG 引导层
    ├── dot_zprofile.tmpl           # 登录 Shell 入口
    ├── dot_zshrc.tmpl              # 交互式 Shell 入口
    ├── private_dot_ssh/             # OpenSSH 原生固定目录
    └── dot_config/
        ├── atuin/                  # 历史检索
        ├── eza/theme.yml           # 由 Icon Contract 生成的文件图标主题
        ├── ghostty/                # macOS Ghostty 外观与宿主快捷键
        ├── git/                    # Git 全局配置与 ignore
        ├── lazygit/                # Git TUI 与 Catppuccin 主题
        ├── markdownlint-cli2/      # Neovim/Mason 的 Markdown 规则
        ├── nvim/                   # LazyVim 16 与插件锁
        ├── starship.toml
        ├── yazi/yazi.toml
        ├── zellij/config.kdl
        └── zsh/                    # Homebrew 环境、Shell 模块、缓存逻辑与诊断脚本
```

## XDG 目录策略

| 类型 | 默认目录 | 当前用途 |
| --- | --- | --- |
| 配置 | `~/.config` | Neovim、Ghostty、Git、Zsh 模块及所有支持 XDG 的 TUI |
| 数据 | `~/.local/share` | Atuin 数据库、Neovim 插件和工具持久数据 |
| 状态 | `~/.local/state` | Zsh 历史、Neovim 日志及可跨会话恢复的状态 |
| 缓存 | `~/.cache` | Zsh 初始化缓存、补全、uv 与可安全重建的数据 |
| 可执行文件 | `~/.local/bin` | 用户级引导程序与脚本 |

`~/.zshenv`、`~/.zprofile`、`~/.zshrc` 是 Zsh 原生启动入口，`~/.ssh` 是 OpenSSH 固定发现位置，因此保留在 HOME。Zsh 不再自动搬移或合并历史：已有普通 `~/.zsh_history`，或旧迁移留下的指向当前 XDG 历史的绝对 symlink 时，新会话继续使用 `~/.zsh_history`。默认 `HIST_SAVE_BY_COPY` 原子写入仍启用；它会在重写时将该 symlink 替换为普通文件，因此不能依靠 symlink 让不同历史路径永久共享。新安装和其他自定义 symlink 使用 `${XDG_STATE_HOME:-$HOME/.local/state}/zsh/history`，自定义链接不被改写。已经分别写入旧路径与 XDG 的会话须全部退出并重启；两个文件原样保留，已有分流内容须在会话退出后备份、人工核对，再决定是否合并或迁移，重启本身不会合并旧内容。Neovim 的 markdownlint-cli2 显式加载 XDG 主配置，项目内规则仍可覆盖。Cargo 与 Go 保留各自官方数据目录，避免破坏已安装工具和升级机制。

## 日常维护

```bash
devdoctor                         # 只读环境与工具来源诊断
scan-secrets                      # 扫描暂存内容中的凭据泄漏
chezmoi diff                      # 审核目标状态差异
chezmoi apply                     # 应用配置、安装缺失依赖；不主动全局升级
HOMEBREW_NO_AUTO_UPDATE=1 brew bundle install --no-upgrade --file="$(chezmoi source-path)/../brew/profiles/workstation.Brewfile"
brewup                            # update + upgrade + cleanup
uv tool install --upgrade --no-config cxx-init # 显式更新全局 cxx-init
devup                             # 独立 XDG Neovim 候选；不更新日用环境或源锁
python3 brew/generate.py --write # 修改 ownership 后重建四个 Brewfile profile
python3 brew/generate.py --check # 验证 profile 与根 Brewfile 入口未漂移
python3 icons/generate.py --write # 修改契约后重建 Neovim、eza 与测试制品
python3 icons/generate.py --check # 验证生成制品未漂移
```

`devdoctor` 检查 Homebrew、chezmoi、age、SSH、gitleaks、语言 Runtime、LLVM/CMake/Ninja、cxx-init、IaC/Kubernetes CLI 和终端工具。非 Rust Runtime 检查 Homebrew 路径；Rust 单独检查 rustup 所选工具链及 cargo/rustc 的实际入口，禁用诊断期间的自动安装；它不会自动修改系统。

### Neovim 日志与剪贴板

clangd 日常使用 `--log=error`：保留错误日志，不逐条记录正常 LSP 请求。
Neovim 会将语言服务器 stderr 统一标为 `ERROR`，所以旧日志中的 `I[...]` 并不表示故障。
这不关闭代码诊断、clang-tidy 或其他服务器的日志；排查时可临时将 clangd 参数改为
`--log=verbose` 并重启客户端，结束后恢复 `error`。日志位置用
`:lua print(vim.lsp.log.get_filename())` 查询。清理历史日志前先退出占用它的 Neovim，
压缩留档；不在启动时删除日志或改写其他进程正在使用的文件。

剪贴板使用 Neovim 原生 provider，不额外安装插件：

| 环境 | 选择与前提 |
| --- | --- |
| macOS | 原生 `pbcopy` / `pbpaste` |
| Linux Wayland | 已有 `wl-copy` / `wl-paste`，需要真实桌面会话 |
| Linux X11 | 已有 `xclip` 或 `xsel`，需要可访问的 `DISPLAY` |
| 本地 WSL2 | 优先已有 `win32yank.exe`；否则使用已有 `powershell.exe` 的 Windows 剪贴板 |
| SSH / 容器 | 保留原生终端探测；OSC 52 依赖终端及复用器支持，不保证能读取本机剪贴板 |

WSL2 的 Windows 工具必须在 Linux `$PATH` 中可执行，且 WSL interop 未关闭。
不会安装另一份 Neovim、自动下载 win32yank、硬编码 Windows 系统盘或改动 `/etc/wsl.conf`。
PowerShell 回退以 UTF-8 通过标准输入传递文本，粘贴保留多行并转换 CRLF；启动成本高于
win32yank。两者都缺失时保留原生 WSLg/终端探测；显式 `g:clipboard` 与 SSH 会话不被覆盖。

在 WSL 的 Neovim 中运行 `:checkhealth vim.provider` 查看实际 provider，分别测试
`"+yy` → Windows 应用，以及 Windows 复制中文、多行文本 → Neovim `"+p`。
普通 `y/p` 是否连接系统剪贴板取决于 `:set clipboard?`；终端的 `Ctrl-Shift-V` 是另一条
粘贴通道，不证明 Neovim provider 可用。OSC 52 读取可能受终端安全授权限制，
不要为复制功能全局放开剪贴板读取权限。
参见 [Neovim provider](https://neovim.io/doc/user/provider/) 与
[WSL interop](https://learn.microsoft.com/en-us/windows/wsl/interop)。

### C++ 项目与 vcpkg 环境

日常添加库、增量构建与运行的完整步骤见 [C++ 开发与第三方库指南](cpp-workflow.md)。
环境维护按本节执行；业务依赖仍由项目声明。

Homebrew 管理 LLVM、CMake、Ninja、Git 等通用工具，uv 管理 `cxx-init`；dotfiles
复用独立的 vcpkg Git checkout，不再通过 Brew 安装第二份 vcpkg。项目自己的
`vcpkg.json` 与 CMake target 决定库依赖；编辑器从编译数据库取得结果。

登录及非登录交互 Zsh 共用 `homebrew.zsh`：未指定时，`VCPKG_ROOT` 默认为
`${XDG_DATA_HOME:-$HOME/.local/share}/vcpkg`，并加入去重后的 PATH；继承的项目
`VCPKG_ROOT` 和 PATH 优先级保持不变。Shell 启动不联网、不安装工具。

chezmoi 在 Brew bundle 后调用 `scripts/cpp/provision-vcpkg.sh`。首次缺失时从官方仓库
取得已验证快照 `e456309491fd875487bf02b8a0dca76c1b1b00cc`，bootstrap 成功后才放入目标
位置；已有 checkout 不 pull、不 reset、不切换版本，缺少可执行文件时才 bootstrap。
非仓库、符号链接、不可执行或损坏入口会明确失败，不覆盖用户内容。初始化和首次 CMake
configure 可能联网；`cxx init` 本身仍离线。快照仅约束首次安装，不替项目升级 baseline。

```sh
cxx init demo --vcpkg
cd demo
cmake --workflow --preset dev
```

不需要再粘贴假的路径。若手动覆盖了 `VCPKG_ROOT`，应恢复实际 checkout 路径；无效的
显式值不会被静默改回默认值。`devdoctor` 只读检查实际 root 的 toolchain 与 executable，
不会自动修复。若安装目录后来被删除，`run_onchange` 不会自动重试相同版本脚本，使用
下面的显式修复入口（保持已有环境和版本）：

```sh
bash "$(chezmoi source-path)/../scripts/cpp/provision-vcpkg.sh" "$HOMEBREW_PREFIX"
```

更新已有 checkout 是单独的主动维护动作；本批不升级它、不改项目 manifest，也不自动
部署日用配置。vcpkg 的官方安装与 CMake 集成说明见 [Microsoft 文档](https://learn.microsoft.com/en-us/vcpkg/get_started/get-started)。

### Rust 工具链职责

Homebrew 管理通用 CLI 和 `rustup` 管理器；rustup 管理 `rustc`、Cargo、rustfmt、Clippy、rust-src 与编译 targets。Brew 的 `rust` 不再是声明的编译器 owner，但迁移不会自动卸载旧安装、删除 `~/.cargo`/`~/.rustup` 或执行 `brew cleanup`。

Shell 将 `$HOMEBREW_PREFIX/opt/rustup/bin` 放在全局 Brew/Cargo 入口之前，保留已继承的项目 shim 优先级、`RUSTUP_TOOLCHAIN`、`CARGO_HOME` 和 `RUSTUP_HOME`。不使用 alias、全局 `RUSTUP_TOOLCHAIN=stable` 或自建版本切换器。Neovim 仍通过固定的 `$HOMEBREW_PREFIX/bin/rust-analyzer` 使用独立的 Brew 语言服务器，避免 rustup 同名代理改变 owner；命令行直接调用 analyzer 时也使用该完整路径。

Brew bundle 后，chezmoi 与 CI 共用 `scripts/rust/provision.sh`：新环境采用 Brew rustup 的 stable 默认值；已有用户 default 保持不变。只安装缺失的默认工具链与 rustfmt/Clippy/rust-src 组件，之后验证实际可执行入口和标准库源码。重复 apply 不运行 `rustup update`、不重设 default，不改项目工具链文件。工具链更新由用户显式运行 `rustup update stable`；管理器更新由 Homebrew 负责。

需要固定 Rust 环境的项目自行提交 `rust-toolchain.toml`，例如：

```toml
[toolchain]
channel = "1.98.1" # 示例：按项目验证结果选择，不是 dotfiles 的全局锁
profile = "minimal"
components = ["rustfmt", "clippy", "rust-src"]
```

`rustup show active-toolchain`、`rustup which rustc` 和 `rustc --print sysroot` 用于核对当前项目选择。项目声明的缺失工具链仍遵循 rustup 原生安装行为；旧版本与当前 rust-analyzer 的兼容性需单独验证。Neovim 保存继续运行 Clippy，通过 `check.allTargets=true` 覆盖全部 targets，不再在 `extraArgs` 中重复添加 `--all-targets`。

本次迁移不引入 nextest 或改变测试/调试 UI；PR 合并和 CI 通过也不等于本机已激活。激活须单独授权，在新 Shell/Neovim 中核对工具来源后，再决定是否卸载旧 Brew Rust。

Rust 默认使用项目的默认 features，不再全局启用 `allFeatures`，避免互斥特性同时编译。
需要指定 features 或 target 时，在 Cargo workspace 根目录放置 `.nvim/rust.json`：

```json
{
  "features": ["fast"],
  "noDefaultFeatures": true,
  "target": "aarch64-apple-darwin"
}
```

三个字段均可省略；显式需要全部特性时用 `"features": "all"`。target 必须是项目实际使用、已安装的目标。
同一声明传给 rust-analyzer 的 Cargo 与 Clippy 设置，测试和调试仍消费 rust-analyzer 的原生 runnable，
不另行拼一套 Cargo 命令。不同 workspace 使用各自的语言服务；同一路径的别名仍复用同一项目。
修改声明后重启该项目的 Rust 语言服务再运行测试。此文件不会安装工具链或 target。
在当前 Rust 源文件执行 `:RustRunnableInfo`，可选择语言服务实际返回的 runnable，查看其所属项目、源码位置和原生命令参数。带源码位置的入口与通用 Cargo 入口会明确标注；命令未显式声明的 features/target 不推断为已经应用，Cargo 自己的配置和环境仍可能影响结果。此操作只查看，不构建、不执行测试、不改原生菜单或命令；调试构建还会由原生调试流程追加参数。

Rust 不在打开文件时预先编译所有 DAP 配置；通过原生 `:RustLsp debuggables` / 调试操作按需构建，
避免后台的另一套 features 构建覆盖即将调试的产物。选择带源码位置的二进制/测试目标；
原生菜单中的通用 `cargo run/test -p` 项仍采用 Cargo 自身默认特性，不能把它当作同一源码 runnable。

### 当前文件的工具与诊断状态

`:ProjectTools` 按需打开只读快照，显示当前文件的语言服务及其实际客户端根目录、配置的启动命令、自动格式化开关、LazyVim 选择的格式化来源、Conform 的格式化计划，以及已发布诊断的来源和数量。它不会执行格式化、构建、测试或安装工具，也不导出环境变量。按 `q` 关闭，再从源文件重新调用可刷新信息。

“已附着”不等于分析已完成；“无诊断”也不是正确性证明。尚未就绪或无法取得的信息会明确显示。不同检查器报告同一问题时保留各自来源，不自动去重或屏蔽。具体格式规则仍由原工具读取；需要格式化器原生详情时使用 `:LazyFormatInfo` / `:ConformInfo`。

编辑反馈回归覆盖五语言的真实保存、格式化、诊断修正与跨项目切换。Zig 这一合同只在隔离测试中停用后台 build-on-save，验证真实 ZLS 格式化和 AST 诊断；日用设置不变。现有 Zig/ZLS 0.17.0 的后台构建进程在本机旧主线也复现过 5 秒自然退出门槛失败，不能用此隔离合同的成功声称该生命周期问题已解决。

C/C++ 部分区分客户端显式数据库覆盖、受管项目默认数据库、CMakeTools 当前选择和数据库中的精确文件记录。记录中的参数只是 clangd 的输入，不能冒充叠加 `.clangd`、驱动查询和头文件推断后的最终参数；自定义 `.clangd` 不在这里解析。超大、不可读或不支持的数据库会明确跳过，头文件不猜测借用了哪个源文件。

`:ClangdProjectRefresh` 是显式的单客户端刷新，不负责 configure，也不切换构建 preset 或重写项目文件。它重新评估由 dotfiles 自动添加的数据库路径，同时保留用户明确设置的命令行或初始化覆盖；多个 clangd、服务未就绪或当前 Neovim 不支持该原生边界时拒绝操作。

### Neovim 隔离更新候选

`devup` 需要完整 source checkout。它把 Neovim/neocmake/markdownlint 配置复制到新的临时目录，独立设置 config/data/state/cache、日志与 `NVIM_APPNAME`；先更新候选插件，再在新进程安装缺失 Mason 工具/五语言 parser，最后复用 toolchain smoke。任一步失败或缺少完成标记都返回非零，目录和日志保留；不会升级 Homebrew/cxx-init、改写源 `lazy-lock.json` 或复制候选工具到日用目录。这是 Neovim 状态隔离，不是文件系统沙箱：仍使用本机 Homebrew 工具，第三方安装器可能使用自身的共享下载缓存。

候选目录记录 `baseline-lock.json`、新的 `config/nvim/lazy-lock.json`、`state/*.log`（含 Neovim 版本）和 `data/nvim/mason/packages/*/mason-receipt.json`。Mason receipt 是已安装版本的观测，不是可重现的版本锁；插件锁回退也不能还原全局工具。候选目录用于短期体验，可能被系统清理，不保证整体搬移后仍可运行。需要长期保存时保留 lock、receipt 和日志；需要可运行环境时，在最终位置重新创建。

```bash
candidate=/tmp/dotfiles-nvim-candidate.XXXXXX # 替换为 devup 实际输出
"$candidate/nvim" /path/to/project            # 仅体验候选；普通 nvim 仍使用日用环境
diff -u "$candidate/baseline-lock.json" "$candidate/config/nvim/lazy-lock.json"
```

下载与 smoke 成功不等于完整 CI 或交互验收。确认体验后，在独立维护分支审核并手动复制候选锁到 `$(chezmoi source-path)/dot_config/nvim/lazy-lock.json`，提交 PR，等待 Locked Cold Start/Lifecycle 等实际门禁。合并后才单独授权定向部署并用 `:Lazy restore` 恢复新锁；不自动搬运候选 Mason 安装。如需更新日用 Mason，另行显式执行 `:MasonToolsUpdateSync` 并验收。放弃候选只需退出其 Neovim，普通入口无需回滚。

若锁文件更新了 LazyVim、mason-lspconfig.nvim 或 nvim-lspconfig，先在候选环境运行 `tests/nvim/python_provider_ownership.sh`，确认 Ty 主服务、Ruff 辅助服务及停用的 Pyright 仍符合既有行为要求；再同步 `tests/nvim/python_provider_ownership_manifest.lua` 中对应的 `locked_plugins` 提交指纹，并运行 `python_provider_ownership_contract.lua`。这些指纹记录已验证的依赖版本，不能通过删除一致性断言或修改语义高亮预期来消除版本更新失败。维护工作流还需确认更新后 `lazy-lock.json` 无新增差异。

### STM32 交叉工具链

安装 STM32CubeCLT 后，Shell 的 Homebrew 环境入口会加载可选的 `stm32-env.zsh`，追加存在的 ARM GCC、Programmer 与 ST-LINK server 目录。`~/.local/bin/stm32` 提供可在脚本中使用的统一入口及原生参数透传，`stm32 doctor` 查看实际路径。主机 CMake/Ninja 继续由 Homebrew 管理，MCU flags、链接脚本和构建 preset 归固件项目所有。安装和命令说明见 [STM32 终端工作流](stm32-workflow.md)。

### 工具归属与验证边界

工具 owner 与安装目标是两个维度：每个工具在 `ownership.toml` 中只有一个 owner，但可以进入多个 profile。`core`、`quality` 和 `devcontainer` 均由 Ubuntu CI 真实安装并执行命令探针；macOS CI 还真实安装并验证 Ghostty 与公开字体。完整 `workstation` 中的 Proton Pass、OrbStack、GUI、字体和手工安装的授权 MonoLisa 保留真实主机验证边界，不在无交互 runner 上伪装成已验证。

Homebrew 的非官方来源审计目前只有 `hashicorp/tap/terraform`；Brewfile 只信任这个公式，不信任整个 tap、其他 formula、cask 或 command。`brew bundle cleanup` 会把全局 trust store 重置为当前 Brewfile 声明，因此普通 apply 与 CI 均不执行它；维护命令中的显式 cleanup 仍属于用户主动升级边界。PR/push 只用故障注入验证 `brew vulns` 的状态判定、有限重试与 fail-closed 逻辑；schedule/manual 维护任务才真实查询 `quality` 与 `devcontainer` profile，后者包含 `core` 并与 workstation 的 formula 集合一致。维护查询会从受审 Brewfile 读取对象级 trust 声明，在一次性 `XDG_CONFIG_HOME` 中授权后随任务清除，不读取或改写 runner/宿主机的默认 trust store。检查使用 Homebrew 的 OSV formula 数据，cask 与被上游标记为 skipped 的 formula 不在覆盖范围；结果严格区分 `PASS`、`VULNERABLE`、`UNAVAILABLE`，高危发现、无效响应或三次查询仍不可用都会让维护任务告警，但不会因一次外部网络故障阻塞普通 PR。

Icon Contract 固定采用“精确文件名 > 扩展名 > 消费者默认值”的解析顺序。生成器拒绝重复键、非法码点、缺失颜色角色和非单字符宽度 glyph；CI 验证 `72/72` 审计范围、`87/87` 显式消费者映射、`47/72` 真实项目观察与 `45/45` 唯一 glyph 字体覆盖，并解析 Neovim 最终 highlight RGB。eza 的未知无扩展名文件、空目录、`.github` 与 `build` 专用图标，以及 `mini.icons` 的对应默认值，明确属于消费者上游观察，不进入 87 项共享映射；两者无法表达的空目录差异不会被假装成已统一。其余 25 类合成 fixture 不表述为真实项目样本；升级 eza 或 `mini.icons` 时只报告上游差异，不自动改写本仓库拥有的契约。

GitHub Actions 会在每次提交验证 Brew ownership/profile 生成结果，真实安装并使用安全可自动化的 `core`、`quality` 与 `devcontainer` profile，同时验证模板、Shell、安全策略、macOS 配置、cxx-init、Dev Container 镜像与完整 lifecycle。常规 bootstrap 只验证仓库固定的 SHA-256，不下载公钥或签名验证器；schedule/manual 维护任务才使用提交 SHA 固定的临时 Cosign Action 复验上游 chezmoi checksum bundle，Cosign 不进入运行时镜像。基础镜像仍会连续解析两次并确认得到同一个多平台对象。macOS GUI/字体只声明真实可覆盖的边界；Proton Pass 解锁与实际签名、OrbStack 和授权 MonoLisa 的验收需要真实主机。每周一还会从空缓存同步上游最新 Neovim 插件与 Mason 工具，运行语义冒烟测试，并在插件锁落后时提示执行 `devup`。Dependabot 每周更新 GitHub Actions 与 `.devcontainer/Dockerfile` 中的 Docker 镜像；当前没有 Dev Container Features，因此不配置 Feature 专用 updater。

### 历史视觉研究恢复

DX-COLOR-003 的历史视觉研究文档已从生产树归档。这只移除 active tree 中的资料，不缩减 Git 历史体积。删除前的完整资料保留在：

```text
a4b3f109556ea89d19a437e11a034a935276be75:dx-color-003-docs/
```

恢复命令：

```bash
git archive --format=tar.gz \
  --output=/tmp/dx-color-003-docs.tar.gz \
  a4b3f109556ea89d19a437e11a034a935276be75 \
  dx-color-003-docs/
```

当前行为由主题源码与 `tests/nvim/` 的生产契约定义。

## 主线合并门禁

`Main Merge Gate` 汇总同一 workflow run 的实际 `needs` 结果，不把 workflow 的笼统绿色当作验收。路径分类及其五项 `0/1` 输出必须完整有效；分类失败时其他任务仍保守执行，但不能因此批准合并。

| 事件 | 必须实际成功 | 允许不适用跳过 |
| --- | --- | --- |
| PR → main | Classifier、Validate，以及分类器选中的 macOS / Build / Core Brew / Lifecycle / Locked Cold Start | 仅输出 `0` 的路径任务、Provenance、Rolling-Latest |
| push → main | Validate 和全部五项路径任务 | Classifier、Provenance、Rolling-Latest |
| schedule / manual | Validate、macOS、Build、Core Brew、Lifecycle、Provenance、Rolling-Latest | Classifier、Locked Cold Start |

后两项维护任务使用独立的 `Maintenance Gate` 名称，不能代替 PR/main 的门禁。`skipped` 只在表中明确豁免时接受，并标记为 **NOT APPLICABLE / not executed**；额外任务成功可接受，但任何任务失败或取消都阻断。必跑任务跳过、结果缺失、未知状态、未知事件和异常分类输出全部 fail closed。超时体现为非成功结果，同样阻断；全局取消即使发生在其他任务完成之后也不算通过。汇总任务使用 `always()` 和有界超时；若它自身未运行、取消或失败，也没有可用于合并的成功结论。

GitHub 原生规则的受审定义在 [main-ruleset.json](../.github/main-ruleset.json)：只保护 `refs/heads/main`，要求 PR、最新 base 上的 `Main Merge Gate`，并绑定实际 GitHub Actions App（ID `15368`）。禁止强推和删除，无 bypass actor；审批人数为 **0**，不要求 CODEOWNERS 或最后推送者之外的人批准。管理员仍能修改规则，因此这是日常合并约束，不是抵御仓库管理员的安全边界。

规则不是通过 chezmoi 或 CI 自动写入的。首次启用前，先让包含门禁的 PR 精确 Head 通过；确认仓库没有冲突规则后，用 `gh api --method POST repos/iwnbha/dotfiles/rulesets --input .github/main-ruleset.json` 创建并读取核对。以后先列出规则 ID，再以同一文件 `PUT /repos/iwnbha/dotfiles/rulesets/<id>` 更新，不重复创建。启用后正常合并，不使用绕过；若 main 前进，应更新分支并重新验收。维护故障与 PR 门禁分开报告；重跑必须绑定同一 SHA，不能用旧 Head 的绿灯代替新代码验证。

回归入口是 `python3 tests/ci/test_merge_gate.py`（Python 标准库；工作流结构检查复用现有 Ruby YAML）。它覆盖任务矩阵、合法/非法跳过、分类失败、失败/取消、缺失与异常输入、真实 CLI 非零退出，以及工作流与规则定义的一致性。不部署日用配置，也不执行待运行的 chezmoi 脚本。

## 功能与快捷键速查

修饰键按作用层解释，不把 macOS 的物理按键名称与终端协议混用：

| 文档记法 | macOS | Linux | 作用范围 |
| --- | --- | --- | --- |
| `Cmd` | Command（⌘） | 无对应绑定 | 仅 macOS Ghostty 宿主快捷键 |
| `Alt` | Ghostty 中的左 Option（⌥）；右 Option 保留字符输入 | Alt | Shell 与 Zellij 收到的 Alt/Meta |
| `Ctrl` | Control | Ctrl | Shell、Neovim 与 Zellij |
| `<leader>` | 空格 | 空格 | 仅 Neovim |

除明确标为 macOS Ghostty 的 `Cmd` 项以外，本节的 Shell、Neovim 与 Zellij 快捷键均适用于 macOS 和 Linux。在 macOS 上换用其他终端模拟器时，需要自行启用“Option 作为 Alt/Meta”，否则 `Alt-C`、`Alt-F` 和 Zellij 的 Alt 快捷键可能不会发送预期序列。Zellij 默认处于 locked mode，不会在启动后立即占用 Shell 或 Neovim 按键。

### Shell 与终端工具

兼容性敏感的 `find`、`grep` 与 `cd` 保留原始语义；现代搜索使用 `ff`（fd）、`rgg`（ripgrep）和 `z`（zoxide）。交互展示命令仍会在工具存在时增强：`ls` → `eza`、`cat` → `bat`、`top` → `btop`、`vi`/`vim` → `nvim`。

Quiet Ops Prompt 将第一行留给位置与 Git 状态，第二行留给命令输入。Node、Go、Rust、Zig、C/C++、CMake、Helm、package、Python 环境、容器与 Kubernetes 信息默认永不显示；需要时使用对应工具的专用命令查询。

| 快捷键或命令 | 功能 |
| --- | --- |
| `Ctrl-R` | 使用 Atuin 检索加密同步历史；Enter 只回填命令行，复核后再执行 |
| `Ctrl-T` | 使用 FZF 选择文件并插入命令行 |
| `Alt-C` | 使用 FZF 选择并进入目录 |
| `Ctrl-F` | 接受完整的 Zsh 自动建议 |
| `Alt-F` | 向前移动/接受一个单词 |
| `ll` / `lt` | 详细文件列表 / 目录树 |
| `ff` / `rgg` | 使用 fd 查找路径 / 使用 ripgrep 检索内容 |
| `z <keyword>` / `cdi` | 按使用频率跳转目录 / 交互式选择目录 |
| `y` | 启动 Yazi，退出后进入最后访问的目录 |
| `mkcd <dir>` / `up <n>` | 创建并进入目录 / 向上跳转 n 层 |
| `port <port>` / `fkill [signal]` | 查找端口占用 / 模糊选择进程并默认发送 SIGTERM |
| `ghc <owner/repo>` | 克隆 GitHub 仓库 |
| `dotenv [file]` | 导出 `.env` 的字面量赋值；支持空值、整行注释和成对引号，拒绝命令替换、续行与非法键名 |
| `reload` | 重新加载 Zsh 配置 |

工作站运行 `chezmoi apply` 会创建 `~/Workspace` 和五个分类目录，并将 `vault` 的权限设为 `700`。目录内的文件由你自行管理。如果手动改过已托管的 `vault` 权限，在下次 `apply` 的权限冲突提示中选择 `overwrite` 可恢复为 `700`。

`projects` 放持续维护的项目，`lab` 放具体学习和实验，`data` 放独立的大文件与运行数据，`archive` 放明确结束的内容，`vault` 放敏感资料。项目自己的设计文档、部署配置和小型测试样本随项目保存；不预建空的实验分类，也不统一重命名现有仓库及其内部文件。

`ws` 进入 `~/Workspace`。`w1`、`w2`、`w3`、`w4`、`w5` 依次进入 `projects`、`lab`、`data`、`archive`、`vault`。基础设施项目位于 `projects/local-infrastructure`，知识库设计资料位于 `projects/knowledge-base/architecture`，SQL 面试练习放在 `lab/sql-interview`。顶层不再保留 `platform`、`architecture`、`interview` 分类；已有材料保留内部结构，不自动去重或归档。`dataclean` 仍需交互确认，只清理 `~/Workspace/data/scratch`；目录迁移不通过 `chezmoi apply` 自动执行。

### Neovim 导航与检索

| 快捷键 | 功能 |
| --- | --- |
| `<leader><space>` / `<leader>ff` | 查找项目根目录中的文件 |
| `<leader>fF` / `<leader>fg` | 查找当前目录文件 / Git 文件 |
| `<leader>fr` / `<leader>fb` | 最近文件 / Buffer 列表 |
| `<leader>e` / `<leader>fE` | 打开项目根目录 / 当前目录文件树 |
| `<leader>/` / `<leader>sg` | 在项目根目录全文检索 |
| `<leader>sG` | 在当前目录全文检索 |
| `<leader>sk` / `<leader>sR` | 搜索所有快捷键 / 恢复上一次搜索 |
| `s` / `S` | Flash 跳转 / Tree-sitter 结构跳转 |
| `H` / `L` | 上一个 / 下一个 Buffer |
| `Ctrl-H/J/K/L` | 在 Neovim 窗口间移动 |
| `<leader>uW` | 切换当前窗口的自动换行 |

### 代码、LSP 与诊断

| 快捷键 | 功能 |
| --- | --- |
| `<leader>cr` / `<leader>ca` | 重命名符号（预览） / Code Action |
| `gd` / `gr` / `gI` / `gy` | 定义 / 引用 / 实现 / 类型定义；`gr` 即时打开引用，不作为原生 `gr*` 前缀 |
| `gO` | 文档符号与大纲 |
| `[d` / `]d` | 上一个 / 下一个诊断 |
| `<leader>sd` / `<leader>sD` | 工作区 / 当前 Buffer 诊断检索 |
| `<leader>xx` / `<leader>xX` | Trouble 工作区 / Buffer 诊断 |
| `gcc` / `gc` | 注释当前行 / 选区或动作范围 |
| `gsa` / `gsd` / `gsr` | 添加 / 删除 / 替换包围符号 |
| `<leader>p` | 打开 Yank 历史；`[y`、`]y` 切换记录 |

### 测试、调试与 Git

| 快捷键 | 功能 |
| --- | --- |
| `<leader>tr` / `<leader>tt` | 运行光标附近测试 / 当前文件测试 |
| `<leader>tT` / `<leader>tl` | 运行当前目录下测试 / 重新运行上次测试 |
| `<leader>td` / `<leader>ts` | 调试光标附近测试 / 测试摘要 |
| `<leader>tw` / `<leader>to` | Watch 模式 / 测试输出 |
| `<leader>tq` | 重开测试失败列表；测试结果只更新自己的 Trouble 视图，不改写 quickfix 或关闭其他诊断／引用窗口 |
| `<leader>db` / `<leader>dc` | 设置断点 / 继续调试 |
| `<leader>di` / `<leader>dO` / `<leader>do` | 步入 / 步过 / 步出 |
| `<leader>du` / `<leader>de` / `<leader>dt` | DAP UI / 计算表达式 / 终止调试 |
| `<leader>oo` / `<leader>ow` | 运行任务 / 任务列表 |
| `<leader>oA` / `<leader>oE` | 通用任务动作 / 显式导出已完成任务的保留输出 |
| `<leader>oW` | 执行项目原生 CMake workflow preset |
| `<leader>oZ` | 按 `.nvim/zig.json` 显式构建成功后调试 Zig |
| `<leader>ot` / `<leader>oD` / `<leader>oT` | CMake 构建并测试 / 构建并调试 / 选择 CTest preset |
| `<leader>gs` / `<leader>gd` | Git 状态 / 仓库 Diff hunks |
| `<leader>gl` / `<leader>gS` | 仓库提交历史 / Stash |
| `<leader>gL` / `<leader>gf` | 当前目录提交历史 / 当前文件提交历史 |
| `<leader>g/` | GitHub 综合检索（Octo）；与 Stash 独立 |
| `lg` | 在终端中启动 LazyGit |

任务输出导出先选择已完成任务，再输入一个新的绝对 JSON 路径。记录包含该任务的命令、
工作目录、状态、退出码、时间和仍保留在任务 buffer 中的输出；不会复制进程环境变量，
也不会把 quickfix 或当前窗口当成输出。已有文件和链接不覆盖。历史输出可能已被截断，
导出不承诺完整原始字节流；命令参数和程序输出本身可能包含敏感内容，分享前请检查。

### 多语言开发环境

| 语言 | 语义、检查与格式化 | 构建、测试与调试 |
| --- | --- | --- |
| C/C++ | clangd、clang-tidy、clang-format | cxx-init、CMake、Ninja、ccache、Overseer、codelldb |
| Python | uv、Ty、Ruff；`<leader>cT` 运行 `ty check` | pytest、Neotest、debugpy |
| Zig | zls、`zig fmt` | `zig build test`、Neotest、codelldb |
| Go | gopls、gofumpt、goimports、golangci-lint | `go test`、Neotest、Delve |
| Rust | rust-analyzer、rustaceanvim、rustfmt、Clippy | Cargo、Neotest、codelldb |

Mason 只安装编辑器侧的 LSP、格式化器与调试适配器；Rust 编译工具链由 rustup 提供，其余声明的全局编译器和构建系统由 Homebrew 提供。C/C++ 的 clangd 与 clang-format 是例外：两者显式使用 Homebrew LLVM 的同一滚动版本，避免 Mason 与终端工具链发生版本漂移。CMake 使用 neocmake 与 gersemi，两者统一为 100 列；neocmake 保留内置语义和样式诊断，不再额外启动固定 80 列且维护停滞的 cmakelint。CMake 和通用任务输出进入 Overseer；C/C++ 测试使用 CTest/presets，`<leader>ot` 构建并测试、`<leader>oD` 构建并调试、`<leader>oT` 选择 test preset；Python、Go、Rust、Zig 测试使用 Neotest。原生语言使用 codelldb。调试配置优先读取项目的 `.vscode/launch.json`，也可以使用内置的 launch/attach 配置。Zig 内置 launch 的程序选择与工作目录采用同一当前项目，启动前仍须手动构建，不会自动执行 `zig build`。

Zig 的显式构建调试入口为 `:ZigBuildDebug` / `<leader>oZ`。在项目根目录创建 `.nvim/zig.json`：

```json
{
  "build": { "argv": ["zig", "build", "-Doptimize=Debug"] },
  "debug": { "program": "zig-out/bin/demo", "cwd": ".", "args": [], "env": {} }
}
```

`argv` 原样传递参数，只接受 `zig build` 或 `zig build-exe`，不经过 shell；程序与工作目录必须留在项目内。
构建失败、取消、切换项目或检测到源文件/已加载 Buffer/声明变化时停止调试。
检查范围包含项目内普通 `.zig`、`.zon` 文件和该声明；外部、生成或其他类型的构建输入仍由项目构建系统负责。
用 `:ZigBuildDebugOutput` 查看输出，`:ZigBuildDebugStop` 取消待完成的构建。原有手动 launch 继续可用。

Zig 0.17 测试沿用 Neotest 的文件、最近测试、摘要与 DAP 入口。构建项目从原生 `build.zig` 图中选测试，
保留模块导入、运行环境及工作目录；自定义 wrapper、跨目标等无法确认可直接调试的布局明确报错，
可继续使用项目原生命令。临时构建辅助文件使用独占名称并只清理本次创建且身份未变的文件，
不会写入或覆盖固定的 `neotest_build.zig`。

#### 编辑器工具与项目格式化

`:MasonUpdate` 只刷新工具目录；`:MasonToolsInstallSync` 补齐缺失工具，`:MasonToolsUpdateSync` 显式更新工具。后两者共用最终启用的工具与 Mason LSP 清单，包含语言 extra 增加的服务器，排除外部管理的 clangd / rust-analyzer。启动不主动批量升级。

`:MasonToolsClean` 仅预览清单外的已安装包，不执行卸载；手动安装不等于废弃。确认不用后，在 `:Mason` 中或通过 `:MasonUninstall <package>` 单独删除。

Web 文件从已启用的 Biome、Oxfmt、Prettier/Prettierd 中选择一个：按文件路径查找项目配置，最近的配置优先，搜索不越过当前 Git 仓库。支持 Prettier 的 `package.json` 配置；目录相同且多种工具配置并存时提示冲突并跳过，缺少项目配置时也跳过，不退回另一工具或 LSP 风格。用 `:ConformInfo` 查看当前选择和工具可用性；需要一次性指定时可运行 `:lua require("conform").format({ formatters = { "prettier" } })`。该策略不改变 C/C++、Python、Rust、Zig 等其他格式化流程，也不自动启用未安装的 extra。

新建规范 C++ 项目时直接运行：

```bash
cxx init hello
cd hello
cmake --workflow --preset dev
```

模板内置 C++23、CMake Presets、Ninja、clangd、clang-format、clang-tidy、CTest 与 Sanitizer 配置；创建过程不访问网络，生成项目也不依赖 `cxx` 命令。

`cmake --workflow --preset dev` 不只是首次构建：它还会生成 clangd 所需的 `build/dev/compile_commands.json`。对于包含 `.cxx.toml` 的受管项目，若该固定位置的文件不存在，Neovim 会报告缺失事实并提示项目 flags 可能不完整；workflow 完成后若当前文件仍使用旧编译上下文，可在该源文件执行 `:ClangdProjectRefresh`，只刷新附着于它的唯一 clangd，并保留该客户端的其他缓冲区；其他项目的 clangd 不会一起重启。其他项目的 `.clangd` 语义不由 dotfiles 解析或改写。C/C++ Buffer 默认使用 4 空格实时缩进，与 cxx 模板的 `.clang-format` 保持一致；项目自己的 EditorConfig 仍可覆盖该默认值，保存时由 clang-format 作最终格式化。

#### ClickHouse 与 ByteHouse SQL

打开 `.sql` 文件后，用 `:SQLDialect` 查看当前方言和 SQLFluff 格式化策略。两个方言沿用现有主题的字段、类型、函数和字符串颜色。Neovim 仅替换该缓冲区的高亮，保留 `filetype=sql`、补全和数据库工具。普通 SQL 继续使用原有的 Tree-sitter 配置。

| 需要 | 操作 |
| --- | --- |
| 临时指定方言 | `:SQLDialect clickhouse` 或 `:SQLDialect bytehouse`，只影响当前缓冲区 |
| 恢复普通高亮或自动识别 | `:SQLDialect sql` 或 `:SQLDialect auto` |
| 让普通查询下次也能识别 | 文件名以 `.clickhouse.sql` 或 `.bytehouse.sql` 结尾，或在首行写 `-- dialect: clickhouse` 或 `-- dialect: bytehouse` |
| 检查未保存的 SQL | 安装 ClickHouse CLI 后执行 `:ClickHouseCheck`。它只将当前缓冲区传给本机 [clickhouse format](https://clickhouse.com/docs/concepts/features/tools-and-utilities/clickhouse-format) 的 `--quiet --multiquery`，不保存、不连接数据库、不执行查询 |

自动识别先看首行和文件名，再看项目的 SQLFluff 方言。明确配置的 PostgreSQL、T-SQL 等方言优先于内容推断。没有指定方言时，检查开头 200 行内的前 32 KiB，跳过常见注释和引号内容。`MergeTree` 系列、`Nullable(...)`、`DateTime64(...)` 和 `PREWHERE` 等可触发 ClickHouse 高亮。`CnchMergeTree` 等 Cnch 引擎和 `HaUniqueMergeTree` 触发 ByteHouse 高亮，在 ClickHouse 项目中也能单独识别。`UNIQUE KEY` 单独出现不会切换方言。

ClickHouse 项目可在已有 `.sqlfluff` 的 `[sqlfluff]` 下设置 `dialect = clickhouse`，或在 `pyproject.toml` 的 `[tool.sqlfluff.core]` 下设置 `dialect = "clickhouse"`。诊断使用当前文件路径。自动格式化仅调整排版，保留[函数和类型的大小写](https://clickhouse.com/docs/reference/syntax)。只开启高亮不会新建项目配置，也不会启用自动格式化。

ByteHouse 缓冲区跳过 SQLFluff 自动诊断和格式化，避免将 [CnchMergeTree 的 UNIQUE KEY 等扩展](https://docs.volcengine.com/docs/bytehouse-cloud-data-warehouse-version/cnchmergetree-engine?lang=en) 误判为错误。离线检查使用本机 ClickHouse 解析器，多语句报错位置相对于出错的语句。ByteHouse 专属语法、表结构及权限仍需在目标环境另行确认。

#### C++ 代码骨架与语义补全

C++ 可调用值使用 `DxCallable`，不改变类型名的颜色。clangd 适配器结合真实 AST、semantic tokens 和同一 buffer 的 document highlights：直接 lambda、明确写出的函数指针／引用（含成员函数指针、回调参数／字段）以及函数衰减初始化的 `auto` 可以在声明处识别；仿函数、`std::function`、`std::ref`／`std::bind_front` 结果、复制或工厂返回的闭包，则在存在 clangd 已解析成功的直接调用时，将同一符号的声明和引用统一投影。没有调用证据的未知对象／别名、依赖模板和未解析代码保持原角色；这不是任意类型的完整可调用性判定，也不是调用一定有效的保证。

识别不解析 hover／AST dump 文本，不按库名猜测，不打开额外头文件或改写原始 LSP token。更新有 200 ms debounce、最多 4 个并发符号请求，并跳过大于 512 KiB 的 buffer；编辑／客户端退出时清空旧投影，过期或失败响应不产生颜色。该限制只停用额外 Callable 投影，原有语法高亮、语义高亮与诊断继续工作。

clangd 提供符号、成员、函数／模板参数及上下文代码模式，Blink 展示候选，LuaSnip 执行占位符展开。保留完整 LSP `snippetSupport`，不屏蔽 clangd 候选。针对 clangd 多行控制结构缺失相对缩进的问题，只在这些代码模式的独立正文占位符前补一层缩进；已有缩进、namespace、调用参数、头文件编辑与其他服务器候选保持原样，不在接受补全后格式化整个文件。

如果旧项目为绕过缩进问题设置了 `Completion.CodePatterns: None`，需手动删除该项或改为下面的设置，再从该项目源文件执行 `:ClangdProjectRefresh`。不要覆盖项目原有的 `CompileFlags` 等配置；dotfiles 不会自动改写项目的 `.clangd`。

```yaml
Completion:
  CodePatterns: All
  ArgumentLists: FullPlaceholders
```

Enter 接受候选，Tab / Shift-Tab 前后跳转占位符；C/C++ 默认每层 4 空格，仍尊重项目 EditorConfig。LSP 代码模式与 Snippets 代码骨架可同时出现，按来源选择即可。恢复补全入口不等于 clangd 和所用标准库已实现全部 C++23 特性；语义能力仍取决于实际编译数据库、LLVM 和标准库版本。

候选右侧显示来源（如 LSP、Snippets）。在独立声明行输入 `stru`、`clas` 或 `enu`，优先提供带 `};` 的完整定义；`enum class` 可从 `enu` 的 Snippets 列表选择。clangd 的单个关键字仍可选择，用于前置声明或其他上下文；`template<class T>` 等行内位置不提供这些完整定义片段。

Tab / Shift-Tab 只在光标所在片段内跳转，移到其他行后不再跳回旧片段。C++ 注释中只保留自身输出注释的文档片段，字符串中不提供代码片段；路径和 LSP 补全仍由各自来源提供。

`condition` 等默认占位文字不是合法条件的保证；展开后直接输入实际表达式替换，再按 Tab 进入正文。未填写时 clangd 的“未声明标识符”诊断正常保留，不自动接受近似拼写修复。

macOS 新交互式 Zsh 会将过低的文件句柄软上限提高到 4096（受既有硬上限约束），避免 GUI 终端继承 256 后令 clangd 连 `.clang-format` 和标准库头文件都无法读取。已有更高值或 unlimited 不变；不修改系统全局限制，也不改变现有进程。部署后保存编辑内容，在新终端重新启动 Neovim，可用 `ulimit -Sn` 核对。其他启动入口不在此保护范围；若仍出现 `Too many open files` 或 SIGSEGV，应继续检查句柄增长和 clangd 崩溃日志，不能把提高上限当成已修复上游泄漏或崩溃。

在 C++ Buffer 输入以下触发词，从 Blink 的 Snippets 候选确认后，用 `Tab` / `Shift-Tab` 前后跳转；重复出现的模板参数名会联动更新，最后一站是正文或片段末尾。

| 触发词 | 代码骨架 |
| --- | --- |
| `struct` / `class` / `enum` / `enum class` | 带末尾分号的最小定义；仅在独立声明行提供 |
| `tfn` / `tclass` | 函数模板 / `struct` 类模板 |
| `tusing` | 别名模板 |
| `concept` | 带类型要求的概念定义（C++20） |
| `requires` | requires 表达式（C++20；用于概念定义时自行补结尾分号） |
| `ifce` | `if constexpr`（C++17） |
| `tpack` | 转发参数包与逗号折叠（C++17；需要 `<utility>` 和实际的消费函数） |
| `tspec` | 类模板显式特化（需先声明主模板） |

这些是小型骨架，不自动插入头文件，也不推断业务约束。`tpack` 保留实参的值类别，丢弃调用返回值以避免重载逗号运算符干扰折叠，并支持空参数包。缩进随 Buffer 的 `shiftwidth` / `expandtab`，不会在展开后格式化整个文件。常用反向循环 `forr` 继续使用安全的反向迭代器版本。

### Markdown 与 Python

Markdown 在普通、命令和终端模式渲染标题、任务、表格、代码块、图片和数学公式，进入插入模式后显示原始文本，兼顾阅读与编辑。

| 快捷键 | 功能 |
| --- | --- |
| `<leader>um` | 切换 Neovim 内 Markdown 渲染 |
| `<leader>cp` | 切换 Markdown 浏览器预览，适合 Mermaid 和 Zellij 会话 |
| `[[` / `]]` | 跳转到上一节 / 下一节 |
| `gO` | 打开 Markdown 文档大纲 |
| `<leader>cv` | 在 Python Buffer 中手动选择虚拟环境 |
| `<leader>fP` | 为当前 Python 项目打开使用目标环境的新终端 |
| `<leader>cT` | 使用 ty 对整个 Python 项目做补充类型检查 |

`:PythonProjectTerminal` / `<leader>fP` 明确使用目标项目的解释器、PATH 和工作目录。
改选环境后会创建对应环境的新终端，已有终端进程不被改写。撤销选择或进入无环境的
其他项目时，新开的通用终端不再残留编辑器之前添加的 venv 路径；启动 Neovim 时已经
继承的外部环境，以及之后由用户添加的 PATH 项会保留。

新 uv 项目先执行 `uv sync`，再打开 Neovim。打开 Python 文件时，默认使用 `uv.lock` 根下的 `.venv/bin/python`；`UV_PROJECT_ENVIRONMENT` 支持相对于该根的路径和绝对路径。手动选择的环境按项目记忆，不被下一次进入 Buffer 的自动选择覆盖；显式停用后不自动重新激活。已知项目环境缺失时提示修复，不偷偷使用另一个项目的环境或自动安装。

Neotest 的 Run Last、测试摘要与测试调试按测试所属项目选择解释器及工作目录，切换到另一个项目不改变原测试的环境。普通 Python 调试同样按目标程序或配置的 cwd 解析，保留显式指定的解释器；`<leader>cT` 向 Ty 传递目标项目和解释器。Ty 继续负责补全、导航、重构与类型分析，Ruff 负责 Lint、修复与 Code Action；Python 的语义分类不变。Pyright 默认禁用且不附着，保留为显式回滚资产。

### Ghostty（macOS）与 Zellij（macOS/Linux）

Ghostty 固定使用 Catppuccin Mocha 暗色主题，并使用职责明确的字体栈：授权字体包中的 `MonoLisaCode` 变量字体负责拉丁文字、代码、字重与斜体，PingFang SC 负责中文，Maple Mono NF CN 是 Nerd Font 图标的首选 fallback，`Symbols Nerd Font Mono` 保留为单字符宽度末级符号兜底。默认字面使用 MonoLisa 原生 `wght=600 / GRAD=25`，ANSI 强调使用 `wght=800 / GRAD=25`，斜体由独立 Italic 字形文件提供并使用相同的对应端点。OpenType 偏好记录在 `fonts/monolisa-opentype.toml`：启用标准/上下文连字、`cv04` 往返箭头、`cv08` 箭头、`ss03` 直立体 alternate g、`ss07` traditional `*` 与 `ss11` alternate braces；新包的标准连字（`liga`）包含 `===`，默认即可连写；`dlig`、斜线零和其余 alternates 默认关闭。该策略由 MonoLisa customizer 固化到用户授权字体，并通过 `tests/fonts/test_monolisa_manifest.py --upright <font> --italic <font>` 验证；Ghostty 1.3 的 feature 会作用于全部 fallback，因此终端配置不直接设置 `font-feature`。配置同时关闭字体增重和合成字形，不额外缩放图标；fallback 仅按缺字与配置顺序发生，不按 Git、Prompt 或 Neovim 等语义强制分配，也不维护脆弱的码点映射。MonoLisa 字体文件不进入本仓库；Maple 与 Symbols Nerd Font 由 Brewfile 管理。终端同时提供透明模糊背景、10 万行回滚、剪贴板读取确认和失焦窗口长命令完成通知。Zellij 保留会话结构恢复，但不把 Pane 可见内容序列化到缓存。

Ghostty 标题文字同样使用`MonoLisaCode` 字体家族；保留 macOS 红黄绿窗口按钮，隐藏只能显示或关闭、无法自定义的当前目录代理文件夹图标。

| 平台与程序 | 快捷键 | 功能 |
| --- | --- | --- |
| macOS · Ghostty | `Cmd-Alt-Space` | 显示/隐藏 Quick Terminal；此处 Alt 是左 Option |
| macOS · Ghostty | `Cmd-D` / `Cmd-Shift-D` | 向右 / 向下创建分屏 |
| macOS · Ghostty | `Cmd-H/J/K/L` | 在分屏间移动 |
| macOS · Ghostty | `Cmd-Z` | 放大/恢复当前分屏 |
| macOS/Linux · Zellij | `Ctrl-G` | 解锁或重新锁定 Zellij |
| macOS/Linux · Zellij | `Alt-H/J/K/L` | 在已解锁的 Pane 间移动 |
| macOS/Linux · Zellij | `Alt-N` / `Alt-F` | 新建 Pane / 切换浮动 Pane |
| macOS/Linux · Zellij | `Ctrl-P` / `Ctrl-T` | 进入 Pane / Tab 模式 |
| macOS/Linux · Zellij | `Ctrl-S`，然后 `e` | 进入滚动模式并用 Neovim 编辑滚动缓冲区 |
| macOS/Linux · Zellij | `Ctrl-O`，然后 `w` / `d` | 打开 Session Manager / Detach |

Ghostty 与 Zellij 0.45+ 均支持 Kitty Graphics Protocol；Zellij 会按 Pane 跟踪图片位置，因此内联图片在缩放、重排、滚动、全屏和浮动 Pane 中仍能正确显示。浏览器预览继续作为 Mermaid 交互查看和非兼容终端的通用回退。

### Git 同步、chezmoi 与维护

`git pull` 仅允许 fast-forward，不会隐式创建 Merge Commit 或自动 Rebase。需要把当前分支显式更新到远端主干时，分步执行：

```bash
git fetch origin
git rebase origin/main
```

`fetch.prune` 会在同步时清理已经从远端删除的跟踪引用；`rerere` 会复用曾经人工解决过的冲突；`zdiff3` 冲突标记会同时展示共同祖先。新分支首次执行 `git push` 时会自动建立 upstream，新仓库默认使用 `main`。

| 命令 | 功能 |
| --- | --- |
| `git lg` / `git st` / `git dfs` | 图形日志 / 状态 / 已暂存 Diff |
| `git amend` / `git undo` | 修改上次提交 / 撤销提交并保留文件 |
| `git rescue` | 查看 Reflog |
| `git sweep` / `git sweep-delete` / `git sweep-force` | 预览失去远端的分支 / 安全删除已合并分支 / 显式强制删除 |
| `cz` / `cza` / `czd` | chezmoi 命令入口 / 应用目标状态 / 查看目标差异 |
| `cze` / `czu` | 编辑受管文件 / 更新 source state 并显示差异（不应用） |
| `brewup` / `devup` | 更新并清理 Homebrew / 隔离准备与冒烟验证 Neovim 更新候选，不自动采用 |
| `devdoctor` | 只读检查配置、Runtime 来源、签名和关键工具 |
| `scan-secrets` | 使用 gitleaks 扫描暂存内容 |

## 日用密码管理

个人 macOS 工作站使用 **Chrome + Proton Pass**。`brew/ownership.toml` 声明应用安装，`home/private_Library/Application Support/private_Google/private_Chrome/private_External Extensions/private_ghmbeldphafepmbegfdlkpapadhbakde.json` 声明 Chrome Web Store 扩展安装来源。这些项仅部署到 macOS `workstation`；Linux 和 Dev Container 不安装 Chrome，也不接收该声明。

新 Mac 的首次启用、账户登录、扩展默认管理器开关、Chrome 的三个密码开关、Apple 自动填充关闭和旧记录核对，按[新 Mac 密码管理配置](new-mac-setup.md#6-统一使用-proton-pass-管理密码)执行。浏览器配置文件、扩展存储、保险库及凭据数据库不纳入 chezmoi。同步回来的旧密码先在 Proton 核对，迁移后保留原副本；删除副本是单独操作。

只更新扩展安装声明时，使用目标路径定向预览和应用：

```sh
chrome_pass_manifest="$HOME/Library/Application Support/Google/Chrome/External Extensions/ghmbeldphafepmbegfdlkpapadhbakde.json"
chezmoi diff -- "$chrome_pass_manifest"
chezmoi apply -- "$chrome_pass_manifest"
```

这不会自动启用或登录扩展，也不会重启 Chrome。若曾手动删除受管声明，chezmoi 会要求确认后才恢复文件。Chrome 下次启动后按提示确认；此前拒绝或移除过扩展时，从指南中的官方商店链接手动安装。

恢复其他密码管理方案时，先编辑源仓库移除这个安装声明，并从 Brew ownership 移除不再需要的应用、重新生成 Brewfile；再处理本机的同名声明和扩展。Chrome 可能随外部安装声明的移除卸载对应扩展，操作前确认 Proton 保险库已同步且能从桌面端访问。仅从 Brewfile 移除条目不会自动卸载应用。Chrome 和 Apple 自动填充开关在各自设置界面恢复，旧登录记录无需从 dotfiles 恢复。

CI 验证扩展声明的 profile 范围、重复部署、删除后重建，以及保留已有 Chrome Preferences、Login Data 和其他扩展文件；首次下载、启用、登录与网页填充需要在真实 Mac 验收。

## SSH 与提交签名

| 环境 | SSH 与 Git 行为 |
| --- | --- |
| macOS 工作站 | Proton Pass 桌面应用保存私钥。GitHub SSH 认证和提交签名选择 `~/.ssh/keys/git_signing.pub` 对应的同一把个人钥匙。 |
| Linux 工作站 | 默认在 `~/.ssh/keys/` 分别保存 `github_auth`、`git_signing`。首次创建 Ed25519 私钥需交互输入非空口令。 |
| Dev Container | 容器不设置宿主 agent 或固定身份。按需使用转发的凭据或项目自己的签名配置。 |

### 在 macOS 准备 Proton Pass

1. 安装并打开 **Proton Pass** 桌面应用，登录并解锁支持 SSH agent 的账户。已有 Homebrew 时可先运行 `brew install --cask proton-pass`。如果先运行完整 `chezmoi apply`，Brew bundle 会安装应用；身份初始化遇到缺少公钥或 socket 时会停止。完成以下步骤后重新运行 `chezmoi apply`。
2. 在桌面应用中选定用于此 GitHub 账户的个人 SSH key，然后在 **Settings → General → SSH Agent** 启用 **Use Proton Pass as SSH agent**。支持该功能的订阅和设置界面见 [Proton 官方指南](https://proton.me/support/ssh-agent)。
3. 从该条目复制 **Public key** 字段。运行 `mkdir -p ~/.ssh/keys`，将这**一行 OpenSSH 公钥**保存为 `~/.ssh/keys/git_signing.pub`。如果文件已存在，先比较指纹；只在确认更换身份时替换。签名私钥始终由 Proton Pass 持有。
4. 比较下面两条命令中的 `SHA256:` 指纹。第一条应显示一个指纹，且该指纹必须出现在第二条的列表中。桌面应用的 macOS socket 固定为 `~/.ssh/proton-pass-ssh-agent.sock`。[Proton 桌面端实现](https://github.com/ProtonMail/WebClients/blob/4fb2338484ee474aa5690fb17255ac3214ac2822/applications/pass-desktop/native/napi/src/ssh_agent/mod.rs#L435-L440)

```sh
ssh-keygen -lf ~/.ssh/keys/git_signing.pub
SSH_AUTH_SOCK="$HOME/.ssh/proton-pass-ssh-agent.sock" ssh-add -l
```

在 GitHub 的 **Settings → SSH and GPG keys → New SSH key** 检查账户注册状态。缺哪种用途，就把这行**公钥**以对应类型添加一次：**Authentication Key** 用于 SSH 连接，**Signing Key** 用于提交签名。要让 GitHub 显示 Verified，提交者邮箱也应属于该账户的已验证邮箱。[GitHub 公钥注册指南](https://docs.github.com/en/authentication/connecting-to-github-with-ssh/adding-a-new-ssh-key-to-your-github-account)

### 从 1Password 迁移及验收

当 `chezmoi apply` 提示 Git 签名配置被覆盖时，先检查工作站默认值及来源。`-C /` 排除当前仓库的局部设置。

```sh
git -C / config --show-origin --get-all gpg.ssh.program
git -C / config --show-origin --get-all user.signingkey
git -C / config --show-origin --get-regexp '^(gpg\.format|(commit|tag)\.gpgsign|user\.email)$'
```

macOS 签名程序应指向 `~/.local/bin/git-ssh-sign-proton`，签名公钥应指向 `~/.ssh/keys/git_signing.pub`。该程序直接连接 Proton Pass 的 socket，并让 OpenSSH 在 agent 内签名，GUI 启动的 Git 也使用同一身份。

旧 `~/.gitconfig` 优先于受管的 XDG Git 配置。如果第一条命令显示该文件仍指定 `op-ssh-sign`，只删除对应旧值。例如，来源和值与下例完全一致时，可运行：

```sh
git config --file "$HOME/.gitconfig" --fixed-value --unset-all gpg.ssh.program '/Applications/1Password.app/Contents/MacOS/op-ssh-sign'
```

如果 `~/.gitconfig` 还设置了 `user.signingkey = key::…`，用 `git config --file "$HOME/.gitconfig" --get-all user.signingkey` 列出该文件里的值。如果只有一条，且以 `key::` 开头，读取完整值并核对旧公钥指纹：

```sh
old_signing_key=$(git config --file "$HOME/.gitconfig" --get user.signingkey)
printf '%s\n' "${old_signing_key#key::}" | ssh-keygen -lf -
```

确认后仅移除该文件中与所选值完全相同的条目：

```sh
git config --file "$HOME/.gitconfig" --fixed-value --unset-all user.signingkey "$old_signing_key"
```

如果有多个值或出现其他来源，通过 `--show-origin` 找到配置文件，在编辑器中只移除旧个人身份的 `signingkey` 条目。保留工作或项目专用的条件配置。重新运行 `chezmoi apply`，再进入目标仓库执行 `git config --show-origin --get user.signingkey`，确认在那里实际生效的身份。普通个人仓库应使用 Proton 公钥路径、`gpg.format=ssh`，并启用 `commit.gpgsign` 和 `tag.gpgsign`。

用临时仓库创建并验证一条真实的签名提交：

```sh
sign_test_dir=$(mktemp -d)
git -C "$sign_test_dir" init -q
git -C "$sign_test_dir" commit --allow-empty -S -m 'Verify Proton Pass signing'
git -C "$sign_test_dir" verify-commit HEAD
```

验收时保持应用解锁。`git verify-commit` 应报告与本机 `allowed_signers` 条目相符的身份、所选公钥的指纹，并以状态 0 退出。要另外验收 GitHub SSH 认证，可运行 `ssh -T git@github.com`，核对欢迎信息中的账户。GitHub 成功认证后会提示不提供 shell，并返回状态 1。[GitHub SSH 连接测试](https://docs.github.com/en/authentication/connecting-to-github-with-ssh/testing-your-ssh-connection)

### Linux 本地密钥与其他默认值

缺少本地认证或签名私钥时，请从交互终端运行 `chezmoi apply` 设置口令。Linux 初始化脚本通过 Brew 管理的 `gh` 检查 `github.com` 登录状态；已认证时同步公钥，查询或上传失败可在下次 apply 重试。尚未认证时脚本输出手动注册命令。

工作站默认启用提交签名，保留 GitHub HTTPS URL；`git.rewrite_github_https_to_ssh` 可显式启用全局改写，`ghc` 自身使用 SSH。全局 Git ignore 处理系统和编辑器文件，项目缓存与环境文件由仓库级 `.gitignore` 管理。工作站的 `gitleaks` hook 使用 Brew 提供的程序，扫描失败会返回非零；已有非受管 hook 会保留并提示。

### 机器人实践环境

串口工具由 workstation profile 提供，STM32 编辑器集成由 chezmoi 管理；Python、仿真和实际 MCU 工程依赖由实践项目锁定。参见 [Mac 机器人实践环境](robotics-workflow.md)。
