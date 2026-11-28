local stm32 = require("config.stm32")
local previous = package.loaded.dap
local native = { name = "Native host", type = "codelldb", request = "launch" }
package.loaded.dap = { configurations = { c = { native }, cpp = { native } }, ABORT = {} }

stm32.setup_debug()
stm32.setup_debug()
local dap = package.loaded.dap
for _, filetype in ipairs({ "c", "cpp" }) do
	assert(#dap.configurations[filetype] == 2, "STM32 setup must append once and keep native debugging")
	assert(dap.configurations[filetype][1] == native)
	local config = dap.configurations[filetype][2]
	assert(config.request == "attach" and config.servertype == "external")
	assert(#config.overrideAttachCommands == 0 and #config.postAttachCommands == 0)
	assert(config.runToEntryPoint == nil and config.loadFiles == nil, "No automatic download/resume")
end

local custom = stm32.configuration({ gdbTarget = "localhost:1234", executable = "custom.elf" })
assert(custom.gdbTarget == "localhost:1234" and custom.executable == "custom.elf")

local old_gdb, old_root = vim.env.STM32_GDB, vim.env.STM32_CUBE_CLT
vim.env.STM32_GDB = "/definitely-missing/arm-none-eabi-gdb"
local valid, message = pcall(stm32.configuration().gdbPath)
assert(not valid and tostring(message):find("STM32 GDB unavailable", 1, true), "Invalid pin must fail")
vim.env.STM32_GDB, vim.env.STM32_CUBE_CLT = old_gdb, old_root
package.loaded.dap = previous
print("STM32 editor configuration: native preservation, idempotence, explicit attach and pin checks passed")
