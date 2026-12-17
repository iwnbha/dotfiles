-- Use real SQL buffers. No database server or ClickHouse binary is needed.
require("lazy").load({ plugins = { "conform.nvim", "nvim-lint" } })
local conform = require("conform")
local api = vim.api
local root, original = vim.fn.tempname(), api.nvim_get_current_buf()
local buffers = {}
local function write(name, lines)
	local path = root .. "/" .. name
	vim.fn.mkdir(vim.fs.dirname(path), "p")
	vim.fn.writefile(lines, path)
	return path
end
local function open(name, lines, expected)
	vim.cmd.edit(vim.fn.fnameescape(write(name, lines)))
	local buf = api.nvim_get_current_buf()
	table.insert(buffers, buf)
	assert(
		vim.wait(2000, function()
			return vim.b.sql_dialect == expected
		end),
		name .. ": " .. tostring(vim.b.sql_dialect)
	)
	assert(vim.bo.ft == "sql" and not vim.bo.modified)
	assert((vim.bo.syntax == "dotfiles_clickhouse") == (expected ~= "sql"))
	return buf
end
local function role(row, token, expected)
	local col = assert(vim.fn.getline(row):find(token, 1, true))
	local group = vim.fn.synID(row, col, 1)
	local actual = vim.fn.synIDattr(group, "name")
	assert(
		group > 0 and vim.fn.synIDtrans(group) == vim.fn.synIDtrans(vim.fn.hlID(expected)),
		("%s on line %d: %s instead of %s"):format(token, row, actual, expected)
	)
end
local ok, err = xpcall(function()
	write("ch/.sqlfluff", { "[sqlfluff]", "dialect = clickhouse" })
	local ddl = {
		"CREATE TABLE sample.events (",
		"    event_id UInt64 COMMENT '标识',",
		"    label Nullable(String) COMMENT '名称',",
		"    source Nullable(String) COMMENT '来源',",
		"    payload LowCardinality(Nullable(String)) COMMENT '内容',",
		"    created_at Nullable(DateTime64(0, 'UTC')) COMMENT '时间',",
		"    attrs Map(String, Array(UInt32)) COMMENT '属性',",
		"    final_id Nullable(String) COMMENT 'it''s -- not a comment'",
		") ENGINE = CnchMergeTree()",
		"ORDER BY event_id UNIQUE KEY event_id",
		"SETTINGS index_granularity = 8192;",
		"-- Nullable(String)",
		"SELECT toYYYYMM(created_at) FROM sample.events;",
	}
	local bh = open("ch/a&b.sql", ddl, "bytehouse")
	for r = 2, 8 do
		role(r, vim.fn.getline(r):match("^%s*([%w_]+)"), "@variable.member")
		role(r, "COMMENT", "@keyword")
		role(r, "'", "@string")
	end
	role(5, "LowCardinality", "@type")
	role(6, "DateTime64", "@type")
	role(6, "UTC", "@string")
	role(7, "String", "@type.builtin")
	role(8, "--", "@string")
	role(9, "CnchMergeTree", "@type")
	role(10, "UNIQUE", "@keyword")
	role(11, "8192", "@number")
	role(12, "Nullable", "@comment")
	role(13, "toYYYYMM", "@function.call")
	assert(not conform.get_formatter_info("sqlfluff", bh).available)
	local linter = require("lint").linters.sqlfluff
	assert(not linter.condition({}))
	assert(vim.fn.exists(":ClickHouseCheck") == 2)
	vim.cmd("SQLDialect sql")
	assert(vim.bo.syntax ~= "dotfiles_clickhouse")
	local initial_ts = vim.b.ts_highlight
	vim.cmd("SQLDialect auto")
	assert(vim.b.sql_dialect == "bytehouse" and vim.deep_equal(ddl, api.nvim_buf_get_lines(bh, 0, -1, false)))

	local ch = open("ch/nested/query.sql", { "SELECT  toYYYYMM(eventTime) FROM events;" }, "clickhouse")
	assert(linter.condition({}) and linter.args[4]() == api.nvim_buf_get_name(ch))
	local failure
	conform.format({ bufnr = ch, async = false, timeout_ms = 10000 }, function(message)
		failure = message
	end)
	assert(not failure and vim.fn.getline(1) == "SELECT toYYYYMM(eventTime) FROM events;", tostring(failure))
	assert(not conform.get_formatter_info("sqlfluff", bh).available, "cross-buffer formatting leak")
	open("plain/ddl.sql", ddl, "bytehouse")
	open("plain/engine.sql", { "CREATE TABLE t (id Int32) ENGINE = ReplacingMergeTree ORDER BY id;" }, "clickhouse")
	open("plain/types.sql", { "CREATE TABLE t (val Nullable(String));" }, "clickhouse")
	open("plain/where.sql", { "SELECT * FROM events PREWHERE event_id = 2;" }, "clickhouse")
	open("plain/q.bytehouse.sql", { "SELECT 1;" }, "bytehouse")
	open("plain/q.clickhouse.sql", { "SELECT 1;" }, "clickhouse")
	open("plain/marked.sql", { "-- dialect: bytehouse", "SELECT 1;" }, "bytehouse")
	open("plain/mysql.sql", { "CREATE TABLE t (id INT, UNIQUE KEY (id)) ENGINE=InnoDB;" }, "sql")
	open("plain/pg.sql", { "SELECT $tag$ENGINE = CnchMergeTree()$tag$;" }, "sql")
	open(
		"plain/quotes.sql",
		{ "/* ENGINE = CnchMergeTree() */", "SELECT 'Nullable(String)' AS s; -- DateTime64(3)" },
		"sql"
	)
	write("ch/pg/pyproject.toml", { "[tool.sqlfluff.core]", 'dialect = "postgres"' })
	open("ch/pg/query.sql", { "SELECT nullable(id)::text FROM t;" }, "sql")
	assert(vim.b.ts_highlight == initial_ts)
	vim.cmd("SQLDialect clickhouse")
	assert(not conform.get_formatter_info("sqlfluff", 0).available)
	vim.cmd("SQLDialect auto")
	assert(vim.b.ts_highlight == initial_ts and vim.bo.syntax ~= "dotfiles_clickhouse")
	vim.bo.filetype = "text"
	assert(vim.fn.exists(":SQLDialect") == 0 and not vim.b.sql_dialect)
end, debug.traceback)
api.nvim_set_current_buf(original)
for _, buf in ipairs(buffers) do
	if api.nvim_buf_is_valid(buf) then
		api.nvim_buf_delete(buf, { force = true })
	end
end
vim.fn.delete(root, "rf")
assert(ok, err)
print("SQL dialects passed: ClickHouse, ByteHouse, semantic colors, SQLFluff and buffer isolation")
