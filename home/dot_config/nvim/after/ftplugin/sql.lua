if vim.bo.buftype == "" then
  require("config.sql").attach(vim.api.nvim_get_current_buf())
  vim.b.undo_ftplugin = (vim.b.undo_ftplugin or "") .. " | call v:lua.require'config.sql'.detach()"
end
