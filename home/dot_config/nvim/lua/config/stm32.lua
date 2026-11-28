local M = {}

function M.query_driver_argument()
  local drivers = {}
  -- These are trusted vendor installation paths, not a blanket project glob.
  for _, root in ipairs({ "/opt/ST/STM32CubeCLT_*", "/opt/st/stm32cubeclt_*" }) do
    for _, compiler in ipairs({ "gcc", "g++" }) do
      drivers[#drivers + 1] = root .. "/GNU-tools-for-STM32/bin/arm-none-eabi-" .. compiler
    end
  end
  return "--query-driver=" .. table.concat(drivers, ",")
end

local function gdb_path()
  local selected = vim.env.STM32_GDB
  if not selected or selected == "" then
    local root = vim.env.STM32_CUBE_CLT
    selected = root and root ~= "" and (root .. "/GNU-tools-for-STM32/bin/arm-none-eabi-gdb")
      or vim.fn.exepath("arm-none-eabi-gdb")
  end
  assert(selected ~= "" and vim.fn.executable(selected) == 1, "STM32 GDB unavailable; run stm32 doctor")
  return selected
end

function M.configuration(overrides)
  return vim.tbl_deep_extend("force", {
    name = "STM32: attach to existing GDB server",
    type = "cortex-debug",
    request = "attach",
    servertype = "external",
    cwd = "${workspaceFolder}",
    executable = function()
      local file = vim.fn.input("Firmware ELF: ", vim.fn.getcwd() .. "/", "file")
      if file == "" then
        return require("dap").ABORT
      end
      file = vim.fn.fnamemodify(vim.fn.expand(file), ":p")
      assert(vim.fn.filereadable(file) == 1, "Firmware ELF is not readable: " .. file)
      return file
    end,
    gdbTarget = function()
      local target = vim.fn.input("GDB server: ", "127.0.0.1:61234")
      return target ~= "" and target or require("dap").ABORT
    end,
    gdbPath = gdb_path,
    toolchainPath = function()
      return vim.fs.dirname(gdb_path())
    end,
    toolchainPrefix = "arm-none-eabi",
    swoConfig = { enabled = false },
    rttConfig = { enabled = false },
    showDevDebugOutput = false,
    -- Connection is owned by the external server. Do not inject OpenOCD-style
    -- "monitor halt", reset, download or resume commands into ST's server.
    overrideAttachCommands = {},
    postAttachCommands = {},
  }, overrides or {})
end

function M.setup_debug()
  local dap = require("dap")
  for _, filetype in ipairs({ "c", "cpp" }) do
    dap.configurations[filetype] = dap.configurations[filetype] or {}
    local name = "STM32: attach to existing GDB server"
    local present = vim.iter(dap.configurations[filetype]):any(function(config)
      return config.name == name
    end)
    if not present then
      table.insert(dap.configurations[filetype], M.configuration())
    end
  end
end

return M
