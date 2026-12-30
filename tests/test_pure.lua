local Pure = assert(loadfile("Pure.lua"))()

TestPure = {}

function TestPure:testNormalizeName()
    local pretty, key = Pure.NormalizeName("  Foo-Bar  ")
    lu.assertEquals(pretty, "Foo-Bar")
    lu.assertEquals(key, "foobar")
end

function TestPure:testNormalizeNameDropsWhitespace()
    local pretty, key = Pure.NormalizeName("  A l i c e   ")
    lu.assertEquals(pretty, "A l i c e")
    lu.assertEquals(key, "alice")
end

function TestPure:testNormalizeNameRejectsEmpty()
    local pretty, key = Pure.NormalizeName("   ")
    lu.assertNil(pretty)
    lu.assertNil(key)
end

function TestPure:testNormalizeNameForeverStyleTwoPartName()
    local pretty, key = Pure.NormalizeName("  Foo   Bar  ")
    lu.assertEquals(pretty, "Foo Bar")
    lu.assertEquals(key, "foobar")
end

function TestPure:testBuildReportMessage()
    local out = Pure.BuildReportMessage("Player={player}; Kind={category}", "botter", "Alice")
    lu.assertEquals(out, "Player=Alice; Kind=botter")
end

function TestPure:testCleanPayloadField()
    local out = Pure.CleanPayloadField("A|B\nC\031D", 99, "\031")
    lu.assertEquals(out, "A/B C D")
end

function TestPure:testCleanPayloadFieldTruncates()
    local out = Pure.CleanPayloadField("123456", 4, "\031")
    lu.assertEquals(out, "1234")
end

function TestPure:testSplitPayload()
    local out = Pure.SplitPayload("ADD\031Alice\031botter\031note", "\031")
    lu.assertEquals(#out, 4)
    lu.assertEquals(out[1], "ADD")
    lu.assertEquals(out[2], "Alice")
    lu.assertEquals(out[3], "botter")
    lu.assertEquals(out[4], "note")
end

function TestPure:testSortIndicesByUpdated()
    local sorted = Pure.SortIndicesByUpdated(3, { [1] = 15, [2] = 30, [3] = 30 }, { [1] = 5, [2] = 10, [3] = 20 })
    lu.assertEquals(sorted, { 3, 2, 1 })
end

function TestPure:testWireCompressionRoundTripAllSingleBytes()
    for b = 0, 255 do
        local raw = string.char(b)
        local encoded = Pure.CompressWirePayload(raw)
        local ok, decoded = Pure.DecompressWirePayload(encoded)

        lu.assertTrue(ok)
        lu.assertEquals(decoded, raw)
    end
end

function TestPure:testWireCompressionRoundTripExhaustiveShortAlphabetStrings()
    local alphabet = { "a", "A", "0", " ", "-", "/" }

    local function runFor(text)
        local encoded = Pure.CompressWirePayload(text)
        local ok, decoded = Pure.DecompressWirePayload(encoded)

        lu.assertTrue(ok)
        lu.assertEquals(decoded, text)
    end

    runFor("")

    local function walk(prefix, depth, maxDepth)
        if depth > maxDepth then
            runFor(prefix)
            return
        end

        for i = 1, #alphabet do
            walk(prefix .. alphabet[i], depth + 1, maxDepth)
        end
    end

    for maxDepth = 1, 4 do
        walk("", 1, maxDepth)
    end
end

function TestPure:testWireCompressionActuallyCompressesTypicalPayload()
    local raw = ("Alice Botter Ninja Service Potty Foul "):rep(6)
    local encoded = Pure.CompressWirePayload(raw)
    local ok, decoded, wasCompressed = Pure.DecompressWirePayload(encoded)

    lu.assertTrue(ok)
    lu.assertEquals(decoded, raw)
    lu.assertTrue(wasCompressed)
    lu.assertTrue(#encoded < #raw)
end

function TestPure:testWireCompressionDetectsCorruption()
    local raw = ("Alice Botter Ninja Service Potty Foul "):rep(6)
    local encoded = Pure.CompressWirePayload(raw)
    local ok, _, wasCompressed = Pure.DecompressWirePayload(encoded)
    lu.assertTrue(ok)
    lu.assertTrue(wasCompressed)

    local mutateAt = math.min(#encoded, 6)
    local oldByte = string.byte(encoded, mutateAt)
    local newByte = (oldByte + 1) % 256
    local corrupted = string.sub(encoded, 1, mutateAt - 1) .. string.char(newByte) .. string.sub(encoded, mutateAt + 1)

    local okCorrupt, decodedCorrupt = Pure.DecompressWirePayload(corrupted)
    lu.assertFalse(okCorrupt)
    lu.assertNil(decodedCorrupt)
end

function TestPure:testWireCompressionDetectsCorruptionOnRawEscapedPayload()
    local raw = string.char(1) .. "abc"
    local encoded = Pure.CompressWirePayload(raw)

    local ok, decoded, wasCompressed = Pure.DecompressWirePayload(encoded)
    lu.assertTrue(ok)
    lu.assertEquals(decoded, raw)
    lu.assertFalse(wasCompressed)

    local checksumByte = 3
    local oldByte = string.byte(encoded, checksumByte)
    local corrupted = string.sub(encoded, 1, checksumByte - 1) .. string.char((oldByte + 1) % 256) .. string.sub(encoded, checksumByte + 1)

    local okCorrupt, decodedCorrupt = Pure.DecompressWirePayload(corrupted)
    lu.assertFalse(okCorrupt)
    lu.assertNil(decodedCorrupt)
end

function TestPure:testWireCompressionRejectsPackedLengthMismatch()
    local raw = ("Alice Botter Ninja Service Potty Foul "):rep(6)
    local encoded = Pure.CompressWirePayload(raw)
    local ok, _, wasCompressed = Pure.DecompressWirePayload(encoded)
    lu.assertTrue(ok)
    lu.assertTrue(wasCompressed)

    local packedLenByte = 7
    local oldPackedLen = string.byte(encoded, packedLenByte)
    local mutatedPackedLen = (oldPackedLen + 1) % 256
    local corrupted = string.sub(encoded, 1, packedLenByte - 1) .. string.char(mutatedPackedLen) .. string.sub(encoded, packedLenByte + 1)

    local okCorrupt, decodedCorrupt = Pure.DecompressWirePayload(corrupted)
    lu.assertFalse(okCorrupt)
    lu.assertNil(decodedCorrupt)
end

function TestPure:testNormalizeNonNegativeInt()
    lu.assertEquals(Pure.NormalizeNonNegativeInt(nil), 0)
    lu.assertEquals(Pure.NormalizeNonNegativeInt("17.9"), 17)
    lu.assertEquals(Pure.NormalizeNonNegativeInt(-5), 0)
end

function TestPure:testParseWatchFieldsStandard()
    local row = Pure.ParseWatchFields({ "ADD", "Alice", "mafia", "note", "170", "3", "6" }, 2)
    lu.assertEquals(row, {
        targetName = "Alice",
        category = "mafia",
        note = "note",
        reportedAt = 170,
        reportCount = 3,
        categoryMask = 6,
    })
end

function TestPure:testParseWatchFieldsLegacyMaskInCategoryField()
    local row = Pure.ParseWatchFields({ "ADD", "Alice", "3", "note" }, 2)
    lu.assertEquals(row.targetName, "Alice")
    lu.assertEquals(row.category, nil)
    lu.assertEquals(row.categoryMask, 3)
    lu.assertEquals(row.reportedAt, 0)
    lu.assertEquals(row.reportCount, 0)
end

function TestPure:testParseWatchFieldsRejectsMissingName()
    lu.assertNil(Pure.ParseWatchFields({ "ADD", "", "botter" }, 2))
    lu.assertNil(Pure.ParseWatchFields({}, 1))
end

function TestPure:testNormalizeSeenSourceType()
    lu.assertEquals(Pure.NormalizeSeenSourceType(" chat "), "chat")
    lu.assertEquals(Pure.NormalizeSeenSourceType("unit"), "unit")
    lu.assertEquals(Pure.NormalizeSeenSourceType("anything"), "unit")
end

function TestPure:testSourceAllowedForCategory()
    local policy = {
        potty = "chat_only",
        mafia = "unit_only",
    }

    lu.assertTrue(Pure.SourceAllowedForCategory(policy, "potty", "chat"))
    lu.assertFalse(Pure.SourceAllowedForCategory(policy, "potty", "unit"))
    lu.assertTrue(Pure.SourceAllowedForCategory(policy, "mafia", "unit"))
    lu.assertFalse(Pure.SourceAllowedForCategory(policy, "mafia", "chat"))
    lu.assertTrue(Pure.SourceAllowedForCategory(policy, "foul", "chat"))
end

function TestPure:testGetEnumKeyByValue()
    local key = Pure.GetEnumKeyByValue({ A = 10, B = 20 }, 20)
    lu.assertEquals(key, "B")
    lu.assertNil(Pure.GetEnumKeyByValue({ A = 10 }, 99))
end

function TestPure:testTextContainsIgnoreCase()
    lu.assertTrue(Pure.TextContainsIgnoreCase("GameplaySabotage", "sabotage"))
    lu.assertFalse(Pure.TextContainsIgnoreCase("Gameplay", ""))
    lu.assertFalse(Pure.TextContainsIgnoreCase(nil, "play"))
end

function TestPure:testTextSortAndCompareValues()
    lu.assertEquals(Pure.TextSortValue(" AbC "), " abc ")
    lu.assertTrue(Pure.CompareValues("a", "b", true))
    lu.assertTrue(Pure.CompareValues(9, 3, false))
    lu.assertFalse(Pure.CompareValues(5, 5, true))
end

function TestPure:testBuildTargetMacroText()
    local macro = Pure.BuildTargetMacroText("  Alice\n-RP  ")
    lu.assertEquals(macro, "/targetexact Alice -RP")
    lu.assertNil(Pure.BuildTargetMacroText("   "))
end

function TestPure:testBuildWatchTabLayout()
    local layout = Pure.BuildWatchTabLayout(420)

    lu.assertEquals(layout.leftPad, 6)
    lu.assertEquals(layout.rightPad, 6)
    lu.assertEquals(layout.buttonWidth, 12)
    lu.assertEquals(layout.gap, 4)
    lu.assertEquals(layout.nameWidth, 172)
    lu.assertEquals(layout.typeWidth, 117)
    lu.assertEquals(layout.seenWidth, 95)
end

function TestPure:testGetAllTabColumnSpec()
    local compact = Pure.GetAllTabColumnSpec(600)
    lu.assertEquals(#compact, 4)
    lu.assertEquals(compact[1].key, "name")
    lu.assertEquals(compact[4].key, "reportCount")

    local full = Pure.GetAllTabColumnSpec(700)
    lu.assertEquals(#full, 5)
    lu.assertEquals(full[3].key, "src")
end

function TestPure:testBuildAllTabLayoutWidthInvariant()
    local layout = Pure.BuildAllTabLayout(700)
    local total = 0
    for i = 1, #layout.widths do
        total = total + layout.widths[i]
    end

    local spacing = math.max(0, (#layout.columns - 1) * layout.gap)
    local textRoom = math.max(120, 700 - layout.leftPad - layout.rightPad - layout.removeWidth - layout.gap)
    local available = math.max(80, textRoom - spacing)

    lu.assertEquals(total, available)
end
