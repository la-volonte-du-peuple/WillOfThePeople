local M = {}

local function deepEqual(a, b, seen)
    if a == b then
        return true
    end

    if type(a) ~= type(b) then
        return false
    end

    if type(a) ~= "table" then
        return false
    end

    seen = seen or {}
    if seen[a] and seen[a] == b then
        return true
    end
    seen[a] = b

    for k, v in pairs(a) do
        if not deepEqual(v, b[k], seen) then
            return false
        end
    end

    for k in pairs(b) do
        if a[k] == nil then
            return false
        end
    end

    return true
end

local function fail(message, level)
    error(message or "assertion failed", (level or 1) + 1)
end

function M.assertTrue(value, message)
    if value ~= true then
        fail(message or ("expected true, got " .. tostring(value)), 2)
    end
end

function M.assertFalse(value, message)
    if value ~= false then
        fail(message or ("expected false, got " .. tostring(value)), 2)
    end
end

function M.assertNil(value, message)
    if value ~= nil then
        fail(message or ("expected nil, got " .. tostring(value)), 2)
    end
end

function M.assertNotNil(value, message)
    if value == nil then
        fail(message or "expected non-nil value", 2)
    end
end

function M.assertEquals(actual, expected, message)
    if not deepEqual(actual, expected) then
        fail(message or ("expected " .. tostring(expected) .. ", got " .. tostring(actual)), 2)
    end
end

function M.assertStrContains(text, needle, message)
    local haystack = tostring(text or "")
    if not string.find(haystack, needle, 1, true) then
        fail(message or ("expected string to contain '" .. tostring(needle) .. "'"), 2)
    end
end

M.LuaUnit = {}

function M.LuaUnit.run()
    local total = 0
    local failed = 0

    local testNames = {}
    for key, value in pairs(_G) do
        if type(key) == "string" and key:match("^Test") and type(value) == "table" then
            testNames[#testNames + 1] = key
        end
    end
    table.sort(testNames)

    for i = 1, #testNames do
        local suiteName = testNames[i]
        local suite = _G[suiteName]

        local methodNames = {}
        for methodName, fn in pairs(suite) do
            if type(methodName) == "string" and methodName:match("^test") and type(fn) == "function" then
                methodNames[#methodNames + 1] = methodName
            end
        end
        table.sort(methodNames)

        for m = 1, #methodNames do
            local methodName = methodNames[m]
            total = total + 1

            if type(suite.setUp) == "function" then
                suite:setUp()
            end

            local ok, err = pcall(suite[methodName], suite)
            if ok then
                io.write("OK   " .. suiteName .. "." .. methodName .. "\n")
            else
                failed = failed + 1
                io.write("FAIL " .. suiteName .. "." .. methodName .. "\n")
                io.write("     " .. tostring(err) .. "\n")
            end

            if type(suite.tearDown) == "function" then
                suite:tearDown()
            end
        end
    end

    io.write(string.format("\nRan %d test(s), %d failure(s).\n", total, failed))
    return failed
end

return M
