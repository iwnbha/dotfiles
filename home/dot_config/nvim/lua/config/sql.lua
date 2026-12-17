local M = {}
local api = vim.api
local syntax = "dotfiles_clickhouse"
local modes = { "auto", "sql", "clickhouse", "bytehouse" }

-- Inspect only SQLFluff's core dialect. SQLFluff itself still resolves formatting
-- options. A nested config without a dialect inherits the nearest parent.
local configs = { "pyproject.toml", ".sqlfluff", "pep8.ini", "tox.ini", "setup.cfg" }

local function project_dialect(path)
  if path == "" then
    return
  end
  for dir in vim.fs.parents(path) do
    for _, name in ipairs(configs) do
      local file = vim.fs.joinpath(dir, name)
      if vim.fn.filereadable(file) == 1 then
        local section = name == "pyproject.toml" and "tool.sqlfluff.core" or "sqlfluff"
        local ok, lines = pcall(vim.fn.readfile, file, "", 2048)
        local active = false
        for _, line in ipairs(ok and lines or {}) do
          local header = line:match("^%s*%[([^%]]+)%]")
          if header then
            active = vim.trim(header) == section
          elseif active then
            local dialect = line:match([[^%s*dialect%s*[=:]%s*["']?([%w_]+)]])
            if dialect then
              return dialect:lower()
            end
          end
        end
      end
    end
    if vim.uv.fs_stat(dir .. "/.git") or dir == vim.env.HOME then
      break
    end
  end
end

-- Remove quoted text and comments before looking for dialect-specific tokens.
-- This remains usable even when the generic SQL parser is recovering from errors.
local P, S, Cs = vim.lpeg.P, vim.lpeg.S, vim.lpeg.Cs
local function quoted(open, close)
  local escape = open == close and (P("\\") * P(1) + P(open .. open)) or P(false)
  return P(open) * (escape + (1 - P(close))) ^ 0 * P(close) ^ -1
end
local skip = quoted("'", "'")
  + quoted('"', '"')
  + quoted("`", "`")
  + quoted("/*", "*/")
  + (P("--") + P("#")) * (1 - S("\r\n")) ^ 0
local unquoted = Cs((skip / " " + P(1)) ^ 0)

local function detect(buf, project)
  local name = api.nvim_buf_get_name(buf):lower()
  local sample = table.concat(api.nvim_buf_get_lines(buf, 0, 200, false), "\n"):sub(1, 32768):lower()
  local header = sample:match("^%s*%-%-%s*dialect%s*:%s*([%w_]+)")
  local hint = header or name:match("%.([%w_]+)%.sql$")
  if hint == "clickhouse" or hint == "bytehouse" then
    return hint
  end
  if header then
    return "sql"
  end
  if project and project ~= "clickhouse" then
    return project == "bytehouse" and "bytehouse" or "sql"
  end
  -- Avoid interpreting PostgreSQL function bodies or data as a dialect hint.
  if not project and sample:find("%$[%w_]*%$") then
    return "sql"
  end
  local code = unquoted:match(sample)
  local merge_tree = false
  for engine in code:gmatch("%f[%w_]engine%f[^%w_]%s*=%s*([%w_]+)") do
    if engine:match("^cnch") or engine == "hauniquemergetree" then
      return "bytehouse"
    end
    merge_tree = merge_tree or engine:match("mergetree$")
  end
  if project == "clickhouse" or merge_tree or code:find("%f[%w_]prewhere%f[^%w_]") then
    return "clickhouse"
  end
  for _, token in ipairs({ "nullable", "lowcardinality", "datetime64", "todatetime64", "toyyyymm", "arrayjoin" }) do
    if code:find("%f[%w_]" .. token .. "%s*%(") then
      return "clickhouse"
    end
  end
  return "sql"
end

local function resolve(buf, reload)
  local b = vim.b[buf]
  if reload or not b.sql_dialect_tick then
    b.sql_project_dialect = project_dialect(api.nvim_buf_get_name(buf))
  end
  b.sql_dialect = b.sql_dialect_override or detect(buf, b.sql_project_dialect)
  b.sql_dialect_tick = api.nvim_buf_get_changedtick(buf)
end

local function refresh(buf, reload)
  if not api.nvim_buf_is_loaded(buf) or vim.bo[buf].filetype ~= "sql" then
    return
  end
  local b, bo = vim.b[buf], vim.bo[buf]
  resolve(buf, reload)

  if b.sql_dialect ~= "sql" then
    if bo.syntax ~= syntax then
      b.sql_previous_syntax = bo.syntax
      b.sql_previous_ts = b.ts_highlight == true
      vim.treesitter.stop(buf)
      bo.syntax = syntax
    end
  elseif bo.syntax == syntax then
    bo.syntax = b.sql_previous_syntax or "sql"
    if b.sql_previous_ts then
      vim.treesitter.start(buf)
    end
  end
  if not M.sqlfluff(buf) and package.loaded.lint then
    vim.diagnostic.reset(require("lint").get_namespace("sqlfluff"), buf)
  end
end

-- Suppress unsupported ByteHouse rewrites. A filename or syntax hint alone
-- never opts a project into formatting with a different configured dialect.
function M.sqlfluff(buf)
  local b = vim.b[buf]
  if vim.bo[buf].filetype ~= "sql" or vim.bo[buf].buftype ~= "" then
    return true
  end
  -- Save-time formatting may precede InsertLeave (paste, :read, macros).
  if b.sql_dialect_tick ~= api.nvim_buf_get_changedtick(buf) then
    resolve(buf)
  end
  if b.sql_dialect == "bytehouse" then
    return false
  end
  local clickhouse = b.sql_dialect == "clickhouse"
  return not clickhouse or b.sql_project_dialect == "clickhouse", clickhouse
end

local function check(buf)
  if vim.fn.executable("clickhouse") == 0 then
    vim.notify("ClickHouseCheck requires the clickhouse executable", vim.log.levels.WARN)
    return
  end
  local tick = api.nvim_buf_get_changedtick(buf)
  local input = table.concat(api.nvim_buf_get_lines(buf, 0, -1, false), "\n") .. "\n"
  vim.system(
    { "clickhouse", "format", "--quiet", "--multiquery" },
    { stdin = input, text = true, timeout = 10000 },
    vim.schedule_wrap(function(result)
      if not api.nvim_buf_is_loaded(buf) or api.nvim_buf_get_changedtick(buf) ~= tick then
        return
      end
      local title = "ClickHouse syntax · " .. vim.fn.fnamemodify(api.nvim_buf_get_name(buf), ":t")
      if result.code == 0 then
        vim.notify("Parsed locally. Server-specific behavior not checked.", vim.log.levels.INFO, { title = title })
      else
        -- The CLI can include the original SQL and a stack trace in stderr.
        local error = result.stderr or ""
        local position = error:match("line %d+, col %d+") or error:match("position %d+")
        local message = position and ("Parse error at " .. position .. " in the failing statement")
          or ("Local parser exited with code " .. result.code)
        vim.notify(message, vim.log.levels.ERROR, { title = title })
      end
    end)
  )
end

function M.detach()
  api.nvim_clear_autocmds({ group = "dotfiles_sql", buffer = 0 })
  api.nvim_buf_del_user_command(0, "SQLDialect")
  api.nvim_buf_del_user_command(0, "ClickHouseCheck")
  vim.cmd(
    "unlet! b:sql_dialect b:sql_dialect_override b:sql_previous_syntax b:sql_previous_ts b:sql_project_dialect b:sql_dialect_tick"
  )
end

function M.attach(buf)
  local group = api.nvim_create_augroup("dotfiles_sql", { clear = false })
  api.nvim_clear_autocmds({ group = group, buffer = buf })
  api.nvim_buf_create_user_command(buf, "SQLDialect", function(opts)
    if opts.args ~= "" then
      if not vim.tbl_contains(modes, opts.args) then
        error("Expected " .. table.concat(modes, ", "))
      end
      vim.b[buf].sql_dialect_override = opts.args ~= "auto" and opts.args or nil
    end
    refresh(buf, true)
    local b = vim.b[buf]
    local mode = b.sql_dialect_override and "manual" or "auto"
    local policy = not M.sqlfluff(buf) and "off"
      or (b.sql_dialect == "clickhouse" and "layout only" or "project defaults")
    print(("SQL: %s (%s) · SQLFluff formatting: %s"):format(b.sql_dialect, mode, policy))
  end, {
    nargs = "?",
    complete = function()
      return modes
    end,
    desc = "Inspect or select SQL highlighting for this buffer",
  })
  api.nvim_buf_create_user_command(buf, "ClickHouseCheck", function()
    check(buf)
  end, { desc = "Check this buffer with clickhouse format without executing SQL" })
  api.nvim_create_autocmd({ "BufFilePost", "BufWritePost", "InsertLeave" }, {
    group = group,
    buffer = buf,
    callback = function(event)
      refresh(buf, event.event ~= "InsertLeave")
    end,
  })
  -- LazyVim starts the SQL highlighter later in the same FileType event.
  vim.schedule(function()
    refresh(buf, true)
  end)
end

return M
