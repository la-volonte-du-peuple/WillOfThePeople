local Pure = assert(loadfile("Pure.lua"))()

local function localTrim(value)
    local text = tostring(value or "")
    return (text:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function buildAddon(units)
    local addon = {
        Pure = Pure,
        runtime = { pendingAlertsByKey = {} },
    }

    function addon:NormalizeName(rawName)
        return Pure.NormalizeName(rawName)
    end

    function addon:Now()
        return 0
    end

    function addon:Print(message)
        self._lastPrint = message
    end

    _G.strtrim = localTrim
    _G.strlower = string.lower

    _G.UnitExists = function(unitToken)
        return units[unitToken] ~= nil
    end

    _G.UnitIsPlayer = function(unitToken)
        return units[unitToken] and units[unitToken].isPlayer == true or false
    end

    _G.UnitIsUnit = function(unitToken, other)
        return unitToken == other
    end

    _G.UnitName = function(unitToken)
        local u = units[unitToken]
        if not u then
            return nil
        end
        return u.name, u.realm
    end

    assert(loadfile("DB.lua"))("WillOfThePeople", addon)
    assert(loadfile("Report.lua"))("WillOfThePeople", addon)
    return addon
end

TestReport = {}

function TestReport:testResolveFromMouseover()
    local addon = buildAddon({
        mouseover = { isPlayer = true, name = "HoverGuy", realm = "RealmX" },
    })

    local prevGetBuildInfo = _G.GetBuildInfo
    _G.GetBuildInfo = function()
        return "", "", "", 16001
    end

    local name, err = addon:ResolveReportPlayer("@mouseover")
    lu.assertEquals(err, nil)
    lu.assertEquals(name, "HoverGuy RealmX")

    _G.GetBuildInfo = prevGetBuildInfo
end

function TestReport:testResolveExplicitAtName()
    local addon = buildAddon({})

    local name = addon:ResolveReportPlayer("@alice")
    lu.assertEquals(name, "Alice")
end

function TestReport:testResolveExplicitCrossRealmNoAt()
    local addon = buildAddon({})

    local name = addon:ResolveReportPlayer("Somebody-OtherRealm")
    lu.assertEquals(name, "Somebody-OtherRealm")
end

function TestReport:testResolveFallsBackToTarget()
    local addon = buildAddon({
        target = { isPlayer = true, name = "Targeted", realm = "" },
    })

    local name, err = addon:ResolveReportPlayer("")
    lu.assertEquals(err, nil)
    lu.assertEquals(name, "Targeted")
end

function TestReport:testResolveBadUnitAliasGivesError()
    local addon = buildAddon({})

    local name, err = addon:ResolveReportPlayer("@mouseover")
    lu.assertNil(name)
    lu.assertStrContains(err, "No valid player")
end

function TestReport:testReportPlayerResultGroupFinderDefaultsToService()
    local addon = buildAddon({})

    local prevEnum = _G.Enum
    local prevReportFrame = _G.ReportFrame
    local prevHooksecurefunc = _G.hooksecurefunc
    local prevTime = _G.time

    _G.Enum = {
        SendReportResult = { Success = 0 },
        ReportType = {
            GroupFinderPosting = 77,
        },
    }

    _G.ReportFrame = {
        InitiateReport = function() end,
    }

    _G.hooksecurefunc = function(frameObj, methodName, hookFn)
        local original = frameObj[methodName]
        frameObj[methodName] = function(frameSelf, ...)
            if original then
                original(frameSelf, ...)
            end
            hookFn(frameSelf, ...)
        end
    end

    _G.time = function()
        return 100
    end

    local finalized

    addon.DebugPrint = function() end
    addon.ShowReportResultReview = function()
        return false
    end

    addon.FinalizeReportedResultChoice = function(_, payload, selectedCategory)
        finalized = {
            payload = payload,
            selectedCategory = selectedCategory,
        }
    end

    addon:TryHookReportFrame()
    _G.ReportFrame:InitiateReport({}, "ListingSeller")
    addon:REPORT_PLAYER_RESULT(0, _G.Enum.ReportType.GroupFinderPosting)

    lu.assertNotNil(finalized)
    lu.assertEquals(finalized.payload.inferredCategory, "service")
    lu.assertEquals(finalized.selectedCategory, "service")

    _G.Enum = prevEnum
    _G.ReportFrame = prevReportFrame
    _G.hooksecurefunc = prevHooksecurefunc
    _G.time = prevTime
end

function TestReport:testReportPlayerResultDefaultsByReportType()
    local addon = buildAddon({})

    local prevEnum = _G.Enum
    local prevReportFrame = _G.ReportFrame
    local prevHooksecurefunc = _G.hooksecurefunc
    local prevTime = _G.time

    _G.Enum = {
        SendReportResult = { Success = 0 },
        ReportType = {
            GroupMember = 1,
            Chat = 2,
            GroupFinderApplicant = 3,
            Pet = 4,
            RecentAlly = 5,
            CraftingOrder = 6,
            Mail = 7,
            InWorld = 8,
            GroupFinderPosting = 9,
        },
    }

    _G.ReportFrame = {
        InitiateReport = function() end,
    }

    _G.hooksecurefunc = function(frameObj, methodName, hookFn)
        local original = frameObj[methodName]
        frameObj[methodName] = function(frameSelf, ...)
            if original then
                original(frameSelf, ...)
            end
            hookFn(frameSelf, ...)
        end
    end

    _G.time = function()
        return 200
    end

    addon.DebugPrint = function() end
    addon.ShowReportResultReview = function()
        return false
    end

    local finalized
    addon.FinalizeReportedResultChoice = function(_, payload, selectedCategory)
        finalized = {
            payload = payload,
            selectedCategory = selectedCategory,
        }
    end

    addon:TryHookReportFrame()

    local expectedByType = {
        GroupMember = "ninja",
        Chat = "potty",
        GroupFinderApplicant = "service",
        Pet = "foul",
        RecentAlly = "ninja",
        CraftingOrder = "service",
        Mail = "foul",
        InWorld = "botter",
        GroupFinderPosting = "service",
    }

    for reportTypeKey, expectedCategory in pairs(expectedByType) do
        finalized = nil

        _G.ReportFrame:InitiateReport({}, reportTypeKey .. "Player")
        addon:REPORT_PLAYER_RESULT(0, _G.Enum.ReportType[reportTypeKey])

        lu.assertNotNil(finalized)
        lu.assertEquals(finalized.payload.inferredCategory, expectedCategory)
        lu.assertEquals(finalized.selectedCategory, expectedCategory)
    end

    _G.Enum = prevEnum
    _G.ReportFrame = prevReportFrame
    _G.hooksecurefunc = prevHooksecurefunc
    _G.time = prevTime
end

function TestReport:testAddWatchOnlyAcceptsMultiCategoryMask()
    local addon = buildAddon({})

    function addon.ResolveReportPlayer()
        return "Alice", nil, { unitToken = nil }
    end

    function addon.AddOrUpdateWatch(addonSelf, name, category, note, source, opts)
        addonSelf._added = {
            name = name,
            category = category,
            note = note,
            source = source,
            categoryMask = opts and opts.categoryMask or nil,
        }
        return 1
    end

    function addon.BroadcastWatchByIndex() end
    function addon.RefreshAlertState() end

    addon.categoryLabels = { botter = "Botter", ninja = "Ninja looter" }

    local index = addon:AddWatchOnly("Alice", "botter", "note", { "botter", "ninja" })
    lu.assertEquals(index, 1)
    lu.assertEquals(addon._added.category, "botter")
    lu.assertEquals(addon._added.categoryMask, 5)
end

function TestReport:testAddWatchOnlyPreservesExistingReportMetrics()
    local addon = buildAddon({})

    local watch = {
        reportedByLocalIndex = { [1] = true },
        reportedAtByIndex = { [1] = 123 },
        reportCountByIndex = { [1] = 4 },
        updatedAtByIndex = { [1] = 456 },
        sortDirty = false,
    }

    function addon.ResolveReportPlayer()
        return "Alice", nil, { unitToken = nil }
    end

    function addon.AddOrUpdateWatch(addonSelf, name, category, note, source, opts)
        addonSelf._added = {
            name = name,
            category = category,
            note = note,
            source = source,
            categoryMask = opts and opts.categoryMask or nil,
        }
        return 1
    end

    function addon.GetWatch()
        return watch
    end

    function addon.BroadcastWatchByIndex(addonSelf, index)
        addonSelf._broadcastIndex = index
    end

    function addon.RefreshAlertState(addonSelf)
        addonSelf._refreshedAlertState = true
    end

    addon.categoryLabels = { botter = "Botter" }

    local index = addon:AddWatchOnly("Alice", "botter", "note")
    lu.assertEquals(index, 1)
    lu.assertEquals(addon._broadcastIndex, 1)
    lu.assertTrue(addon._refreshedAlertState)
    lu.assertEquals(addon._added.categoryMask, 1)

    lu.assertTrue(watch.reportedByLocalIndex[1])
    lu.assertEquals(watch.reportedAtByIndex[1], 123)
    lu.assertEquals(watch.reportCountByIndex[1], 4)
    lu.assertEquals(watch.updatedAtByIndex[1], 456)
    lu.assertFalse(watch.sortDirty)
end
