local _, addon = ...

local M = {}

local WIRE_MAGIC_BYTE = 1
local WIRE_RAW_ESCAPE_LEN = 255
local WIRE_MAX_COMPRESS_INPUT = 254

local TOKEN_ESCAPE = 63
local TOKEN_TO_CHAR = {}
local CHAR_TO_TOKEN = {}
do
    local symbols = {
        "a", "b", "c", "d", "e", "f", "g", "h", "i", "j", "k", "l", "m",
        "n", "o", "p", "q", "r", "s", "t", "u", "v", "w", "x", "y", "z",
        "A", "B", "C", "D", "E", "F", "G", "H", "I", "L", "M", "N", "O", "P", "R", "S", "T", "U", "V", "W", "Y",
        "0", "1", "2", "3", "4", "5", "6", "7", "8", "9",
        " ", "\031", "_", "-", "/", ".",
    }

    for token = 0, #symbols - 1 do
        local ch = symbols[token + 1]
        TOKEN_TO_CHAR[token] = ch
        CHAR_TO_TOKEN[ch] = token
    end
end

local POW2 = {}
for i = 0, 32 do
    POW2[i] = 2 ^ i
end

local function adler32(text)
    local a = 1
    local b = 0
    local mod = 65521

    for i = 1, #text do
        a = (a + string.byte(text, i)) % mod
        b = (b + a) % mod
    end

    return (b * 65536) + a
end

local function packU32BE(value)
    local n = math.floor(tonumber(value or 0) or 0)
    if n < 0 then
        n = 0
    end

    local b1 = math.floor(n / 16777216) % 256
    local b2 = math.floor(n / 65536) % 256
    local b3 = math.floor(n / 256) % 256
    local b4 = n % 256

    return string.char(b1, b2, b3, b4)
end

local function unpackU32BE(text, startPos)
    local p = startPos or 1
    local b1 = string.byte(text, p)
    local b2 = string.byte(text, p + 1)
    local b3 = string.byte(text, p + 2)
    local b4 = string.byte(text, p + 3)

    if not b1 or not b2 or not b3 or not b4 then
        return nil
    end

    return (b1 * 16777216) + (b2 * 65536) + (b3 * 256) + b4
end

local function tokensToBinary(tokens)
    local out = {}
    local bitBuffer = 0
    local bits = 0

    for i = 1, #tokens do
        local token = tokens[i]
        bitBuffer = (bitBuffer * 64) + token
        bits = bits + 6

        while bits >= 8 do
            bits = bits - 8
            local divisor = POW2[bits]
            local byte = math.floor(bitBuffer / divisor)
            out[#out + 1] = string.char(byte)
            bitBuffer = bitBuffer % divisor
        end
    end

    if bits > 0 then
        local byte = bitBuffer * POW2[8 - bits]
        out[#out + 1] = string.char(byte)
    end

    return table.concat(out)
end

local function binaryToTokens(binary)
    local tokens = {}
    local bitBuffer = 0
    local bits = 0

    for i = 1, #binary do
        local byte = string.byte(binary, i)
        bitBuffer = (bitBuffer * 256) + byte
        bits = bits + 8

        while bits >= 6 do
            bits = bits - 6
            local divisor = POW2[bits]
            local token = math.floor(bitBuffer / divisor)
            tokens[#tokens + 1] = token
            bitBuffer = bitBuffer % divisor
        end
    end

    return tokens
end

local function encodeTokenStream(raw)
    local tokens = {}

    for i = 1, #raw do
        local byte = string.byte(raw, i)
        local ch = string.char(byte)
        local token = CHAR_TO_TOKEN[ch]

        if token ~= nil then
            tokens[#tokens + 1] = token
        else
            tokens[#tokens + 1] = TOKEN_ESCAPE
            tokens[#tokens + 1] = math.floor(byte / 16)
            tokens[#tokens + 1] = byte % 16
        end
    end

    return tokens
end

local function decodeTokenStream(tokens, outputLen)
    local out = {}
    local outCount = 0
    local i = 1

    while outCount < outputLen do
        local token = tokens[i]
        if token == nil then
            return nil, "truncated"
        end

        i = i + 1

        if token == TOKEN_ESCAPE then
            local hi = tokens[i]
            local lo = tokens[i + 1]
            if hi == nil or lo == nil then
                return nil, "truncated_escape"
            end

            i = i + 2
            outCount = outCount + 1
            out[outCount] = string.char((hi * 16) + lo)
        else
            local ch = TOKEN_TO_CHAR[token]
            if not ch then
                return nil, "invalid_token"
            end

            outCount = outCount + 1
            out[outCount] = ch
        end
    end

    return table.concat(out)
end

local function localTrim(value)
    local text = tostring(value or "")
    return (text:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function localLower(value)
    return string.lower(value)
end

function M.NormalizeName(rawName)
    if rawName == nil then
        return nil, nil
    end

    local trimFn = strtrim or localTrim
    local lowerFn = strlower or localLower

    local name = trimFn(rawName)
    if name == "" then
        return nil, nil
    end

    name = name:gsub("%s+", " ")
    name = name:gsub("%s*%-%s*", "-")

    local compact = name:gsub("[%s%-]+", "")
    if compact == "" then
        return nil, nil
    end

    local pretty = name:sub(1, 1):upper() .. name:sub(2)
    local key = lowerFn(compact)
    return pretty, key
end

function M.BuildReportMessage(template, category, playerName)
    local text = tostring(template or "")
    text = text:gsub("{player}", playerName or "")
    text = text:gsub("{category}", category or "")
    return text
end

function M.CanAccessValue(value)
    if not canaccessvalue then
        return true
    end

    local ok, allowed = pcall(canaccessvalue, value)
    return ok and allowed == true
end

function M.CleanPayloadField(value, maxLen, sep)
    local text = tostring(value or "")
    local delimiter = sep or "\031"

    text = text:gsub("[\r\n]", " ")
    text = text:gsub(delimiter, " ")
    text = text:gsub("|", "/")

    if maxLen and #text > maxLen then
        text = text:sub(1, maxLen)
    end

    return text
end

function M.SplitPayload(payload, sep)
    local delimiter = sep or "\031"
    local input = tostring(payload or "")
    local out = {}

    local startPos = 1
    while true do
        local nextPos = string.find(input, delimiter, startPos, true)
        if not nextPos then
            out[#out + 1] = string.sub(input, startPos)
            break
        end

        out[#out + 1] = string.sub(input, startPos, nextPos - 1)
        startPos = nextPos + #delimiter
    end

    return out
end

function M.NormalizeNonNegativeInt(value)
    local n = math.floor(tonumber(value or 0) or 0)
    if n < 0 then
        n = 0
    end
    return n
end

function M.ParseWatchFields(fields, offset)
    local base = offset or 1
    local source = type(fields) == "table" and fields or {}

    local targetName = source[base]
    local categoryField = source[base + 1]
    local note = source[base + 2]
    local incomingReportedAt = M.NormalizeNonNegativeInt(source[base + 3])
    local incomingReportCount = M.NormalizeNonNegativeInt(source[base + 4])
    local incomingCategoryMask = M.NormalizeNonNegativeInt(source[base + 5])

    local category = categoryField
    if incomingCategoryMask <= 0 then
        local fromCategoryField = M.NormalizeNonNegativeInt(categoryField)
        if fromCategoryField > 0 then
            incomingCategoryMask = fromCategoryField
            category = nil
        end
    end

    if not targetName or targetName == "" then
        return nil
    end

    return {
        targetName = targetName,
        category = category,
        note = note,
        reportedAt = incomingReportedAt,
        reportCount = incomingReportCount,
        categoryMask = incomingCategoryMask,
    }
end

function M.NormalizeSeenSourceType(sourceType)
    local trimFn = strtrim or localTrim
    local lowerFn = strlower or localLower
    local key = lowerFn(trimFn(tostring(sourceType or "unit")))

    if key == "chat" then
        return "chat"
    end

    return "unit"
end

function M.SourceAllowedForCategory(policyTable, category, sourceType)
    local policyByCategory = type(policyTable) == "table" and policyTable or {}
    local policy = policyByCategory[category]

    if policy == "chat_only" then
        return sourceType == "chat"
    end

    if policy == "unit_only" then
        return sourceType == "unit"
    end

    return true
end

function M.GetEnumKeyByValue(enumTable, targetValue)
    if type(enumTable) ~= "table" then
        return nil
    end

    for key, value in pairs(enumTable) do
        if value == targetValue then
            return key
        end
    end

    return nil
end

function M.TextContainsIgnoreCase(text, needle)
    if type(text) ~= "string" or type(needle) ~= "string" or needle == "" then
        return false
    end

    local lowerFn = strlower or localLower
    return string.find(lowerFn(text), lowerFn(needle), 1, true) ~= nil
end

function M.TextSortValue(value)
    return tostring(value or ""):lower()
end

function M.CompareValues(a, b, asc)
    if a == b then
        return false
    end

    if asc then
        return a < b
    end

    return a > b
end

function M.BuildTargetMacroText(playerName)
    local raw = tostring(playerName or "")
    raw = raw:gsub("[\r\n]", " ")
    raw = raw:gsub("%s+", " ")
    raw = raw:gsub("^%s+", ""):gsub("%s+$", "")

    if raw == "" then
        return nil
    end

    return "/targetexact " .. raw
end

function M.BuildWatchTabLayout(rowWidth)
    local width = math.floor(tonumber(rowWidth or 0) or 0)
    local leftPad = 6
    local rightPad = 6
    local buttonWidth = 12
    local gap = 4
    local textRoom = width - leftPad - rightPad - buttonWidth - gap

    local nameWidth = math.max(100, math.floor(textRoom * 0.44))
    local typeWidth = math.max(86, math.floor(textRoom * 0.30))
    local seenWidth = math.max(72, textRoom - nameWidth - typeWidth - (gap * 2))

    return {
        leftPad = leftPad,
        rightPad = rightPad,
        gap = gap,
        buttonWidth = buttonWidth,
        nameWidth = nameWidth,
        typeWidth = typeWidth,
        seenWidth = seenWidth,
    }
end

function M.GetAllTabColumnSpec(rowWidth)
    local width = math.floor(tonumber(rowWidth or 0) or 0)

    if width < 620 then
        return {
            { key = "name", min = 104, weight = 1.6 },
            { key = "type", min = 92, weight = 1.9 },
            { key = "reportAt", min = 94, weight = 1.5 },
            { key = "reportCount", min = 58, weight = 0.8 },
        }
    end

    return {
        { key = "name", min = 116, weight = 1.9 },
        { key = "type", min = 98, weight = 1.9 },
        { key = "src", min = 50, weight = 0.7 },
        { key = "reportAt", min = 98, weight = 1.5 },
        { key = "reportCount", min = 60, weight = 0.8 },
    }
end

function M.BuildAllTabLayout(rowWidth)
    local width = math.floor(tonumber(rowWidth or 0) or 0)
    local leftPad = 6
    local rightPad = 6
    local removeWidth = 16
    local gap = 4

    local columns = M.GetAllTabColumnSpec(width)
    local spacing = math.max(0, (#columns - 1) * gap)
    local textRoom = math.max(120, width - leftPad - rightPad - removeWidth - gap)
    local available = math.max(80, textRoom - spacing)

    local minsSum = 0
    local weightSum = 0
    for i = 1, #columns do
        minsSum = minsSum + columns[i].min
        weightSum = weightSum + columns[i].weight
    end

    local widths = {}

    if available <= minsSum then
        local scale = available / minsSum
        local used = 0
        for i = 1, #columns do
            local w = math.max(18, math.floor(columns[i].min * scale))
            widths[i] = w
            used = used + w
        end
        widths[#widths] = widths[#widths] + (available - used)
    else
        local extra = available - minsSum
        local used = 0

        for i = 1, #columns do
            local share = 0
            if weightSum > 0 then
                share = math.floor(extra * (columns[i].weight / weightSum))
            end
            local w = columns[i].min + share
            widths[i] = w
            used = used + w
        end

        widths[#widths] = widths[#widths] + (available - used)
    end

    return {
        columns = columns,
        widths = widths,
        leftPad = leftPad,
        rightPad = rightPad,
        gap = gap,
        removeWidth = removeWidth,
    }
end

function M.CompressWirePayload(rawPayload)
    local raw = tostring(rawPayload or "")
    if #raw == 0 then
        return raw
    end

    local rawCandidate = raw
    if string.byte(raw, 1) == WIRE_MAGIC_BYTE then
        rawCandidate = string.char(WIRE_MAGIC_BYTE, WIRE_RAW_ESCAPE_LEN) .. packU32BE(adler32(raw)) .. raw
    end

    local encoded
    if #raw <= WIRE_MAX_COMPRESS_INPUT then
        local checksum = adler32(raw)
        local tokens = encodeTokenStream(raw)
        local packed = tokensToBinary(tokens)

        if #packed <= 255 then
            encoded = string.char(WIRE_MAGIC_BYTE, #raw) .. packU32BE(checksum) .. string.char(#packed) .. packed
        end
    end

    if not encoded or #encoded >= #rawCandidate then
        return rawCandidate
    end

    return encoded
end

function M.DecompressWirePayload(payload)
    local raw = tostring(payload or "")
    if #raw == 0 then
        return true, "", false
    end

    local marker = string.byte(raw, 1)
    if marker ~= WIRE_MAGIC_BYTE then
        return true, raw, false
    end

    if #raw < 2 then
        return false, nil, "frame_short"
    end

    local expectedLen = string.byte(raw, 2)
    if expectedLen == WIRE_RAW_ESCAPE_LEN then
        if #raw < 6 then
            return false, nil, "frame_short"
        end

        local checksum = unpackU32BE(raw, 3)
        if checksum == nil then
            return false, nil, "frame_short"
        end

        local unescaped = string.sub(raw, 7)
        if adler32(unescaped) ~= checksum then
            return false, nil, "checksum"
        end

        return true, unescaped, false
    end

    if #raw < 7 then
        return false, nil, "frame_short"
    end

    if expectedLen > WIRE_MAX_COMPRESS_INPUT then
        return false, nil, "len"
    end

    local checksum = unpackU32BE(raw, 3)
    if checksum == nil then
        return false, nil, "frame_short"
    end

    local packedLen = string.byte(raw, 7)
    local packed = string.sub(raw, 8)

    if #packed ~= packedLen then
        return false, nil, "packed_len"
    end

    local tokens = binaryToTokens(packed)
    local decoded, decodeErr = decodeTokenStream(tokens, expectedLen)
    if not decoded then
        return false, nil, decodeErr or "decode_failed"
    end

    local actualChecksum = adler32(decoded)
    if actualChecksum ~= checksum then
        return false, nil, "checksum"
    end

    return true, decoded, true
end

function M.SortIndicesByUpdated(count, updatedAtByIndex, createdAtByIndex)
    local sorted = {}
    for i = 1, (count or 0) do
        sorted[#sorted + 1] = i
    end

    table.sort(sorted, function(a, b)
        local ua = (updatedAtByIndex and updatedAtByIndex[a]) or 0
        local ub = (updatedAtByIndex and updatedAtByIndex[b]) or 0

        if ua == ub then
            return ((createdAtByIndex and createdAtByIndex[a]) or 0) > ((createdAtByIndex and createdAtByIndex[b]) or 0)
        end

        return ua > ub
    end)

    return sorted
end

function M.Require(owner, moduleName)
    local value = owner and owner.Pure or nil
    assert(type(value) == "table", tostring(moduleName or "module") .. ": addon.Pure is required")
    return value
end

if addon then
    addon.Pure = M
end

return M
