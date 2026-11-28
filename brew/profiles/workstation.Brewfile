# ------------------------------------------------------------------------------
# Generated Brewfile profile: workstation
# 完整个人工作站；包含 core、交互式 CLI、质量工具及 macOS GUI/字体
# Source of truth: brew/ownership.toml (run: python3 brew/generate.py --write)
# ------------------------------------------------------------------------------

# --- owner: core ---
tap "hashicorp/tap", trusted: { formulae: ["terraform"] }  # Terraform 官方 Homebrew tap
brew "age"  # 现代文件加密工具
brew "ccache"  # C/C++ 增量编译缓存
brew "chezmoi"  # Dotfiles 配置管理引擎
brew "cmake"  # 跨平台 C/C++ 构建系统
brew "gh"  # GitHub CLI
brew "git"  # Git
brew "go"  # 最新稳定版 Go
brew "hashicorp/tap/terraform"  # Terraform
brew "helm"  # Helm
brew "kubernetes-cli"  # kubectl
brew "llvm"  # C/C++ Clang/LLVM 工具链
brew "neovim"  # Neovim
brew "ninja"  # CMake 高性能构建后端
brew "node"  # 最新稳定版 Node.js
brew "pkgconf"  # 原生依赖发现
brew "python"  # 最新稳定版 Python
brew "rust-analyzer"  # Rust 语义分析
brew "rustup"  # Rust 工具链管理器；编译器与组件由 rustup 管理
brew "sops"  # 结构化配置加密
brew "tree-sitter-cli"  # Tree-sitter 解析器工具链
brew "uv"  # Python 包与虚拟环境管理
brew "zig"  # Zig 编译器

# --- owner: workstation ---
brew "atuin"  # Shell 历史
brew "bat"  # 现代 cat
brew "btop"  # 资源监控
brew "carapace"  # 跨 CLI 补全
brew "direnv"  # 目录环境切换
brew "duf"  # 磁盘概览
brew "dust"  # 目录空间分析
brew "duti" if OS.mac?  # macOS 文件类型默认应用恢复
brew "eza"  # 现代 ls
brew "fd"  # 文件搜索
brew "fzf"  # 模糊搜索
brew "git-delta"  # Git Pager
brew "hyperfine"  # 性能基准
brew "imagemagick"  # 图片与文档转换
brew "jq"  # JSON 处理
brew "lazygit"  # Git TUI
brew "mermaid-cli"  # Mermaid 渲染
brew "ripgrep"  # 文本搜索
brew "sd"  # 文本替换
brew "starship"  # Quiet Ops Prompt
brew "tio"  # 串口终端、观测与日志记录
brew "typst"  # 文档与数学公式渲染
brew "watchexec"  # 文件变化任务执行
brew "xh"  # HTTP 客户端
brew "yazi"  # 文件管理器
brew "yq"  # YAML 处理
brew "zellij"  # 终端工作区复用器
brew "zoxide"  # 智能目录跳转
brew "zsh-autosuggestions"  # Zsh 自动建议
brew "zsh-syntax-highlighting"  # Zsh 语法高亮
cask "font-inter" if OS.mac?  # Ghostty 标题栏 UI 字体
cask "font-jetbrains-mono-nerd-font" if OS.mac?  # 备用 Nerd Font
cask "font-maple-mono-nf-cn" if OS.mac?  # Nerd 图标与 CJK fallback
cask "font-symbols-only-nerd-font" if OS.mac?  # 末级 Nerd Symbols fallback
cask "ghostty" if OS.mac?  # macOS 终端与配置验证
cask "google-chrome" if OS.mac?  # 个人工作站浏览器；配合 Proton Pass 扩展
cask "markdown-preview" if OS.mac?  # Markdown 阅读器与 Finder Quick Look 预览
cask "orbstack" if OS.mac?  # macOS 容器与 Linux 虚拟机运行时
cask "proton-pass" if OS.mac?  # Proton Pass 桌面密码管理器

# --- owner: devcontainer ---
brew "wget"  # Mason/CI 下载器与 curl 故障回退
brew "zsh" if OS.linux?  # Linux 工作站与 Dev Container Shell；不修改登录 Shell

# --- owner: quality ---
brew "actionlint"  # GitHub Actions 校验
brew "gitleaks"  # 凭据泄漏扫描
brew "hadolint"  # Dockerfile 静态分析
brew "shellcheck"  # Shell 静态分析
brew "shfmt"  # Shell 格式化
brew "stylua"  # Lua 格式化
brew "taplo"  # TOML 校验与格式化
brew "zizmor"  # GitHub Actions 安全审计
