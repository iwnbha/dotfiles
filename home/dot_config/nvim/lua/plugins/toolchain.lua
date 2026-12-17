local mason_tools = {
  -- Shared native debugging. clangd and clang-format come from the same
  -- rolling Homebrew LLVM toolchain as the compiler.
  "codelldb",
  "cortex-debug",
  "gersemi",
  -- Markdown linting/formatting is editor-only and intentionally owned by
  -- Mason rather than the global Homebrew profiles.
  "markdownlint-cli2",
  -- Python
  "debugpy",
  "pyright",
  "ruff",
  "ty",
  -- Zig
  "zls",
  -- Go
  "delve",
  "gofumpt",
  "goimports",
  "golangci-lint",
  "gopls",
}

local mason_policy = require("config.mason")

local function homebrew_llvm_tool(name)
  for _, bindir in ipairs({
    "/opt/homebrew/opt/llvm/bin",
    "/usr/local/opt/llvm/bin",
    "/home/linuxbrew/.linuxbrew/opt/llvm/bin",
  }) do
    local path = vim.fs.joinpath(bindir, name)
    if vim.fn.executable(path) == 1 then
      return path
    end
  end
  return name
end

local function extend_unique(target, values)
  for _, value in ipairs(values) do
    if not vim.tbl_contains(target, value) then
      target[#target + 1] = value
    end
  end
end

-- rustup also ships an analyzer proxy. Keep the independently Brew-owned
-- language server explicit while Cargo/rustc follow the project toolchain.
local rust_prefix = "/home/linuxbrew/.linuxbrew"
if vim.fn.has("mac") == 1 then
  rust_prefix = vim.uv.os_uname().machine == "arm64" and "/opt/homebrew" or "/usr/local"
end

return {
  -- Mason owns editor-only language servers, formatters and debug adapters.
  {
    "mason-org/mason.nvim",
    opts = function(_, opts)
      -- LazyVim's CMake extra still selects the older cmakelang/cmakelint
      -- pair. Prefer actively maintained gersemi and let neocmake own
      -- diagnostics under the global 100-column policy.
      opts.ensure_installed = vim.tbl_filter(function(tool)
        return tool ~= "cmakelang" and tool ~= "cmakelint"
      end, opts.ensure_installed or {})
      extend_unique(opts.ensure_installed, mason_tools)
      opts.ensure_installed = mason_policy.unique(opts.ensure_installed)
    end,
  },

  -- Keep C/C++ indexing and formatting on one rolling Homebrew LLVM release.
  -- Explicit paths prevent Mason's bin directory from selecting a stale clangd.
  {
    "neovim/nvim-lspconfig",
    opts_extend = { "servers.*.keys", "servers.clangd.keys" },
    opts = {
      servers = {
        clangd = {
          mason = false,
          keys = {
            {
              "<leader>ci",
              function()
                require("config.clangd_includes").choose()
              end,
              desc = "Insert Missing Include (clangd)",
            },
          },
          on_attach = require("theme.adapters.clangd").attach,
          root_dir = require("config.clangd_context").root_dir,
          before_init = require("config.clangd_context").before_init,
          cmd = {
            homebrew_llvm_tool("clangd"),
            require("config.stm32").query_driver_argument(),
            -- Neovim records all server stderr as ERROR, including clangd's
            -- default per-request INFO traces. Keep actual errors, not traffic.
            "--log=error",
            "--background-index",
            "--clang-tidy",
            "--header-insertion=iwyu",
            "--completion-style=detailed",
            "--fallback-style=llvm",
          },
        },
        neocmake = {
          init_options = {
            format = { enable = false },
            lint = { enable = true },
            scan_cmake_in_package = false,
            semantic_token = false,
          },
        },
        taplo = {
          settings = { evenBetterToml = {} },
          before_init = require("config.taplo_schema").before_init,
        },
        yamlls = {
          before_init = function(_, new_config)
            new_config.settings = new_config.settings or {}
            new_config.settings.yaml = new_config.settings.yaml or {}
            new_config.settings.yaml.schemas = vim.tbl_deep_extend(
              "force",
              new_config.settings.yaml.schemas or {},
              require("schemastore").yaml.schemas({
                ignore = { "clang-format (.clang-format)" },
              })
            )
          end,
        },
      },
    },
  },

  {
    "stevearc/conform.nvim",
    optional = true,
    opts = {
      formatters_by_ft = {
        c = { "clang-format" },
        cpp = { "clang-format" },
        objc = { "clang-format" },
        objcpp = { "clang-format" },
        cuda = { "clang-format" },
        cmake = { "gersemi" },
      },
      formatters = {
        ["clang-format"] = {
          command = homebrew_llvm_tool("clang-format"),
        },
        gersemi = {
          prepend_args = { "--line-length", "100" },
        },
        -- LazyVim's SQL extra forces ANSI. Let SQLFluff load the buffer's
        -- project dialect, retaining Conform's native require_cwd guard.
        sqlfluff = function(buf)
          local sql = require("config.sql")
          local enabled, clickhouse = sql.sqlfluff(buf)
          return {
            condition = function()
              return enabled
            end,
            -- 'format' uppercases case-sensitive ClickHouse functions and types.
            args = clickhouse and { "fix", "--rules", "layout", "--stdin-filename", "$FILENAME", "-" }
              or { "format", "--stdin-filename", "$FILENAME", "-" },
          }
        end,
      },
    },
  },

  {
    "stevearc/conform.nvim",
    optional = true,
    opts = function(_, opts)
      require("config.project_format").setup(opts)
    end,
  },

  -- neocmake owns CMake diagnostics. Disable LazyVim's redundant legacy
  -- cmakelint process; the global neocmakelsp config keeps its internal lint
  -- engine on the same 100-column policy as gersemi.
  {
    "mfussenegger/nvim-lint",
    optional = true,
    opts = function(_, opts)
      opts.linters_by_ft = opts.linters_by_ft or {}
      opts.linters_by_ft.cmake = {}
      opts.linters = opts.linters or {}
      opts.linters.sqlfluff = {
        condition = function()
          return require("config.sql").sqlfluff(0)
        end,
        args = {
          "lint",
          "--format=json",
          "--stdin-filename",
          function()
            return vim.api.nvim_buf_get_name(0)
          end,
          "-",
        },
      }
    end,
  },

  {
    "neovim/nvim-lspconfig",
    opts = function(_, opts)
      local dependency = require("config.cpp_dependency")
      for _, name in ipairs({ "virtual_text", "virtual_lines" }) do
        opts.diagnostics[name] = dependency.inline_option(opts.diagnostics[name])
      end
    end,
  },

  -- Mason packages have no lockfile. LazyVim's Mason integrations perform
  -- missing-only startup installs; updates remain explicit via
  -- devup or the rolling-latest CI job.
  {
    "WhoIsSethDaniel/mason-tool-installer.nvim",
    dependencies = { "mason-org/mason.nvim", "neovim/nvim-lspconfig" },
    cmd = {
      "MasonToolsInstall",
      "MasonToolsInstallSync",
      "MasonToolsUpdate",
      "MasonToolsUpdateSync",
      "MasonToolsClean",
    },
    opts = {
      auto_update = false,
      run_on_start = false,
    },
    config = function(_, opts)
      opts.ensure_installed = mason_policy.required_tools()
      local installer = require("mason-tool-installer")
      installer.setup(opts)

      local function run_after_missing_tools(force_update, sync)
        -- Let startup's active installs finish, but let this command repair
        -- tools whose startup install failed or never began.
        mason_policy.wait_for_idle(opts.ensure_installed)
        installer.check_install(force_update, sync)
        if sync then
          local pending = mason_policy.pending(opts.ensure_installed)
          assert(#pending == 0, "Mason tools unavailable after install: " .. table.concat(pending, ", "))
        end
      end

      vim.api.nvim_create_user_command("MasonToolsInstall", function()
        run_after_missing_tools(false, false)
      end, { force = true })
      vim.api.nvim_create_user_command("MasonToolsInstallSync", function()
        run_after_missing_tools(false, true)
      end, { force = true })
      vim.api.nvim_create_user_command("MasonToolsUpdate", function()
        run_after_missing_tools(true, false)
      end, { force = true })
      vim.api.nvim_create_user_command("MasonToolsUpdateSync", function()
        run_after_missing_tools(true, true)
      end, { force = true })
      vim.api.nvim_create_user_command("MasonToolsClean", function()
        mason_policy.preview_clean(mason_policy.required_tools())
      end, { force = true, desc = "Preview unlisted Mason packages without removing them" })
    end,
  },

  -- Use Clippy for the richest Rust diagnostics while rust-analyzer continues
  -- to provide navigation, completion, runnables and semantic information.
  {
    "mrcjkb/rustaceanvim",
    optional = true,
    init = function()
      -- LazyVim later replaces opts.dap when configuring Mason's adapter.
      -- Its native keep-merge preserves this early global setting.
      vim.g.rustaceanvim = vim.tbl_deep_extend("force", vim.g.rustaceanvim or {}, {
        dap = { autoload_configurations = false },
      })
    end,
    opts = function(_, opts)
      opts.dap = opts.dap or {}
      -- Eagerly compiling every generic runnable can overwrite the artifact
      -- built with a symbol's project features. Compile on explicit debug only.
      opts.dap.autoload_configurations = false
      opts.server = opts.server or {}
      local auto_attach = opts.server.auto_attach
      opts.server = vim.tbl_deep_extend("force", opts.server, {
        cmd = { rust_prefix .. "/bin/rust-analyzer" },
        settings = require("config.rust_context").settings,
        default_settings = {
          ["rust-analyzer"] = {
            cargo = { allFeatures = false },
            check = {
              command = "clippy",
              allTargets = true,
            },
          },
        },
      })
      opts.server.auto_attach = function(buf)
        require("config.rust_clients").setup()
        if type(auto_attach) == "function" then
          return auto_attach(buf)
        end
        return auto_attach ~= false
      end
    end,
  },

  {
    "nvim-neotest/neotest",
    optional = true,
    opts = function(_, opts)
      if opts.adapters["rustaceanvim.neotest"] then
        opts.adapters["rustaceanvim.neotest"] = false
        table.insert(opts.adapters, require("config.rust_neotest").adapter())
      end
    end,
  },

  -- Route configure/build/run output through the same task panel used by
  -- language-agnostic jobs. CMakeTools already supplies codelldb integration.
  {
    "Civitasv/cmake-tools.nvim",
    optional = true,
    dependencies = { "stevearc/overseer.nvim" },
    config = function(_, opts)
      require("cmake-tools").setup(opts)
      require("config.cmake_workflow").setup()
      require("config.cmake_native_workflow").setup()
    end,
    keys = {
      { "<leader>ob", "<cmd>CMakeBuild<cr>", desc = "Build (CMake)" },
      { "<leader>or", "<cmd>CMakeRun<cr>", desc = "Build and Run (CMake)" },
      { "<leader>ot", "<cmd>CMakeBuildTest<cr>", desc = "Build and Test (CMake)" },
      { "<leader>oD", "<cmd>CMakeDebug<cr>", desc = "Build and Debug Target (CMake)" },
      { "<leader>oT", "<cmd>CMakeSelectTestPreset<cr>", desc = "Select Test Preset (CMake)" },
      { "<leader>oW", "<cmd>CMakeWorkflow<cr>", desc = "Native Workflow Preset (CMake)" },
      { "<leader>oc", "<cmd>CMakeGenerate<cr>", desc = "Configure (CMake)" },
      { "<leader>os", "<cmd>CMakeSelectLaunchTarget<cr>", desc = "Select Run Target (CMake)" },
      { "<leader>oa", "<cmd>CMakeLaunchArgs<cr>", desc = "Run Arguments (CMake)" },
      {
        "<leader>od",
        function()
          require("config.cmake_output").select_run_directory()
        end,
        desc = "Run Directory (CMake)",
      },
    },
    opts = {
      -- CMakeTools appends these after --preset. An explicit empty list also
      -- clears its default EXPORT_COMPILE_COMMANDS override, leaving cache
      -- variables (including compiler launchers) under project ownership.
      cmake_generate_options = {},
      -- Projects select the database through .clangd (build/dev for cxx).
      -- Avoid an extra root entry that follows the editor's selected preset.
      cmake_compile_commands_options = { action = "none" },
      -- Overseer emits one completion summary; avoid duplicate spinner/exit notifications.
      cmake_notifications = { runner = { enabled = false }, executor = { enabled = false } },
      cmake_executor = {
        name = "overseer",
        opts = {
          -- Terminal hard-wrapping can split diagnostic file paths before
          -- quickfix parses them. Build logs need intact logical lines.
          new_task_opts = { strategy = { "jobstart", use_terminal = false } },
          on_new_task = require("config.cmake_output").on_new_task("executor"),
        },
      },
      cmake_runner = {
        name = "overseer",
        opts = { on_new_task = require("config.cmake_output").on_new_task("runner") },
      },
      cmake_dap_configuration = {
        name = "CMake target",
        type = "codelldb",
        request = "launch",
        stopOnEntry = false,
        runInTerminal = true,
        console = "integratedTerminal",
      },
    },
  },

  {
    "stevearc/overseer.nvim",
    optional = true,
    opts = {
      task_list = {
        direction = "bottom",
        min_height = 8,
        max_height = { 18, 0.3 },
        render = require("config.cmake_output").render,
      },
    },
  },

  -- Keep test runs deterministic and make Go tests directly debuggable.
  {
    "nvim-neotest/neotest",
    optional = true,
    opts = {
      adapters = {
        ["neotest-golang"] = {
          go_test_args = { "-v", "-count=1", "-timeout=60s" },
          dap_go_enabled = true,
        },
      },
    },
  },

  -- LazyVim configures codelldb for C/C++ and Rust. Reuse that adapter for
  -- Zig executables so every native language shares one debugger UX.
  {
    "mfussenegger/nvim-dap",
    optional = true,
    opts = function()
      local dap = require("dap")
      dap.configurations.zig = {
        require("config.zig_debug").launch(),
        {
          type = "codelldb",
          request = "attach",
          name = "Attach to process",
          pid = require("dap.utils").pick_process,
          cwd = "${workspaceFolder}",
        },
      }
    end,
  },

  -- Ty owns interactive Python language intelligence. Keep an explicit
  -- whole-project check for cases where an editor session is not the caller.
  {
    "folke/snacks.nvim",
    keys = {
      {
        "<leader>cT",
        function()
          require("config.python_context").ty_check()
        end,
        desc = "Ty Check Project",
        ft = "python",
      },
    },
  },
}
