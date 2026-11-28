return {
  {
    "mfussenegger/nvim-dap",
    optional = true,
    dependencies = {
      {
        "jedrzejboczar/nvim-dap-cortex-debug",
        main = "dap-cortex-debug",
        opts = { dapui_rtt = false },
      },
    },
    opts = function()
      require("config.stm32").setup_debug()
    end,
  },
}
