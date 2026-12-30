package.path = table.concat({
    "tests/?.lua",
    "?.lua",
    package.path,
}, ";")

local ok, lu = pcall(require, "luaunit")
if not ok then
    lu = require("luaunit_lite")
end

_G.lu = lu

assert(loadfile("tests/test_pure.lua"))()
assert(loadfile("tests/test_db.lua"))()
assert(loadfile("tests/test_comm.lua"))()
assert(loadfile("tests/test_report.lua"))()
assert(loadfile("tests/test_core.lua"))()

local failures = lu.LuaUnit.run()
if failures > 0 then
    os.exit(1)
end
os.exit(0)
