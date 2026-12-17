" Buffer-local lexical highlighting for ClickHouse and ByteHouse SQL.
" Keep the same semantic roles as the SQL Tree-sitter captures.
if exists('b:current_syntax')
  finish
endif

syntax case ignore
syntax match chColumn /\<\h\w*\>/
syntax match chFunction /\<\h\w*\>\ze\s*(/
syntax match chOperator /[-+*\/%<>=!|&^~?:]/
syntax match chDelimiter /[.,;]/
syntax match chBracket /[][(){}]/
syntax match chNumber /\<\%(0x\x\+\|\d\+\%(\.\d\+\)\?\%([eE][+-]\?\d\+\)\?\)\>/
syntax keyword chConstant NULL TRUE FALSE NAN INF
syntax keyword chKeyword CREATE ATTACH DETACH ALTER DROP RENAME TRUNCATE EXCHANGE REPLACE OPTIMIZE
syntax keyword chKeyword DATABASE DATABASES TABLES VIEWS DICTIONARY TEMPORARY IF NOT EXISTS ON CLUSTER
syntax keyword chKeyword COLUMN COLUMNS ADD MODIFY REMOVE CLEAR AFTER FIRST UPDATE DELETE
syntax keyword chKeyword DEFAULT ALIAS MATERIALIZED EPHEMERAL COMMENT CONSTRAINT CHECK INDEX TYPE
syntax keyword chKeyword PRIMARY UNIQUE KEY ORDER BY PARTITION SAMPLE TTL SETTINGS CODEC GRANULARITY
syntax keyword chKeyword BUCKETS SPLIT_NUMBER WITH_RANGE RECLUSTER PROJECTION POPULATE DEDUPLICATE
syntax keyword chKeyword INSERT VALUES SELECT DISTINCT WITH RECURSIVE AS UNION ALL INTERSECT EXCEPT
syntax keyword chKeyword FINAL PREWHERE WHERE GROUP HAVING QUALIFY WINDOW LIMIT OFFSET
syntax keyword chKeyword ASC DESC ASCENDING DESCENDING NULLS LAST FILL STEP INTERPOLATE FORMAT
syntax keyword chKeyword INNER OUTER LEFT RIGHT FULL CROSS GLOBAL LOCAL ANY SEMI ANTI ASOF USING
syntax keyword chKeyword AND OR XOR BETWEEN IN IS LIKE ILIKE ESCAPE CASE WHEN THEN ELSE END
syntax keyword chKeyword OVER ROWS RANGE UNBOUNDED PRECEDING FOLLOWING CURRENT ROW TOTALS ROLLUP CUBE
syntax keyword chKeyword SYSTEM SHOW DESCRIBE EXPLAIN USE SET GRANT REVOKE SYNC FREEZE TO DISK VOLUME
syntax keyword chKeyword TABLE VIEW FROM JOIN INTO nextgroup=chRelation skipwhite skipnl
syntax match chRelation /\<\%(IF\>\|SELECT\>\|EXISTS\>\)\@!\h\w*\%(\.\h\w*\)\?\%(\w\|\s*(\)\@!/ contained
syntax keyword chEngine ENGINE
syntax match chEngineName /\<\w*MergeTree\>/
syntax keyword chEngineName Distributed CnchDistributed CnchKafka Buffer KeeperMap
syntax keyword chType Nullable LowCardinality Array Tuple Map Nested AggregateFunction SimpleAggregateFunction
syntax keyword chType Variant Dynamic Object FixedString DateTime64 Decimal Decimal32 Decimal64 Decimal128 Decimal256
syntax keyword chType Enum8 Enum16 IPv4 IPv6 UUID JSON Bool Boolean BFloat16 Point Ring Polygon MultiPolygon
syntax keyword chType UInt8 UInt16 UInt32 UInt64 UInt128 UInt256 Int8 Int16 Int32 Int64 Int128 Int256
syntax keyword chType Float32 Float64 Date Date32 DateTime Time Time64
syntax keyword chBuiltin String Integer BigInt SmallInt TinyInt Varchar Char Double Real
syntax region chQuoted start=/"/ skip=/\\.\|""/ end=/"/
syntax region chQuoted start=/\x60/ skip=/\\.\|\x60\x60/ end=/\x60/
syntax region chString start=/'/ skip=/\\.\|''/ end=/'/
syntax match chComment /--.*$/ contains=@Spell
syntax match chComment /#.*$/ contains=@Spell
syntax region chComment start=+/\*+ end=+\*/+ contains=@Spell
syntax sync minlines=100
syntax case match

highlight default link chColumn @variable.member
highlight default link chQuoted @variable.member
highlight default link chRelation @type
highlight default link chFunction @function.call
highlight default link chKeyword @keyword
highlight default link chEngine @attribute
highlight default link chEngineName @type
highlight default link chType @type
highlight default link chBuiltin @type.builtin
highlight default link chString @string
highlight default link chComment @comment
highlight default link chConstant @constant.builtin
highlight default link chNumber @number
highlight default link chOperator @operator
highlight default link chBracket @punctuation.bracket
highlight default link chDelimiter @punctuation.delimiter

let b:current_syntax = 'dotfiles_clickhouse'
