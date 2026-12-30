local Pure = assert(loadfile("Pure.lua"))()

local function buildAddon()
    local addon = {
        Pure = Pure,
        runtime = { pendingAlertsByKey = {} },
        _now = 100,
    }

    function addon:Now()
        return self._now
    end

    function addon:NormalizeName(rawName)
        return Pure.NormalizeName(rawName)
    end

    function addon:RefreshUI()
        self._refreshCount = (self._refreshCount or 0) + 1
    end

    function addon:RefreshAlertState()
        self._refreshAlertCount = (self._refreshAlertCount or 0) + 1
    end

    assert(loadfile("DB.lua"))("WillOfThePeople", addon)
    return addon
end

TestDB = {}

function TestDB:setUp()
    _G.WillOfThePeopleDB = nil
    self.addon = buildAddon()
    self.addon:InitDB()
end

function TestDB:tearDown()
    _G.WillOfThePeopleDB = nil
end

function TestDB:testAddOrUpdateWatchCreatesEntry()
    local idx, isNew, pretty, key = self.addon:AddOrUpdateWatch("  FOO-Bar  ", "botter", "first", "local")

    lu.assertEquals(idx, 1)
    lu.assertTrue(isNew)
    lu.assertEquals(pretty, "FOO-Bar")
    lu.assertEquals(key, "foobar")

    local watch = self.addon:GetWatch()
    lu.assertEquals(watch.count, 1)
    lu.assertEquals(watch.nameByIndex[1], "FOO-Bar")
    lu.assertEquals(watch.categoryByIndex[1], "botter")
    lu.assertEquals(watch.categoryMaskByIndex[1], 1)
    lu.assertEquals(watch.noteByIndex[1], "first")
    lu.assertFalse(watch.reportedByLocalIndex[1])
end

function TestDB:testAddOrUpdateWatchUpdatesExisting()
    local idx = self.addon:AddOrUpdateWatch("Alice", "botter", "note1", "local")
    self.addon._now = 200
    self.addon:AddOrUpdateWatch("Alice", "mafia", "note2", "shared")

    local watch = self.addon:GetWatch()
    lu.assertEquals(idx, 1)
    lu.assertEquals(watch.count, 1)
    lu.assertEquals(watch.categoryByIndex[1], "mafia")
    lu.assertEquals(watch.categoryMaskByIndex[1], 3)
    lu.assertEquals(watch.noteByIndex[1], "note1")
    lu.assertEquals(watch.sourceByIndex[1], "local")
    lu.assertEquals(watch.updatedAtByIndex[1], 200)
end

function TestDB:testLocalNoteOverridesSharedNote()
    local idx = self.addon:AddOrUpdateWatch("Alice", "botter", "shared note", "shared")
    self.addon._now = 150
    self.addon:AddOrUpdateWatch("Alice", "botter", "local note", "local")

    local watch = self.addon:GetWatch()
    lu.assertEquals(idx, 1)
    lu.assertEquals(watch.noteByIndex[1], "local note")
    lu.assertEquals(watch.categoryMaskByIndex[1], 1)
end

function TestDB:testPromoteSourceToLocalByIndexOnlyWhenShared()
    local sharedIdx = self.addon:AddOrUpdateWatch("SharedOne", "botter", "", "shared")
    local localIdx = self.addon:AddOrUpdateWatch("LocalOne", "botter", "", "local")
    local watch = self.addon:GetWatch()

    lu.assertEquals(watch.sourceByIndex[sharedIdx], "shared")
    lu.assertEquals(watch.sourceByIndex[localIdx], "local")

    lu.assertTrue(self.addon:PromoteSourceToLocalByIndex(sharedIdx))
    lu.assertEquals(watch.sourceByIndex[sharedIdx], "local")

    lu.assertFalse(self.addon:PromoteSourceToLocalByIndex(localIdx))
    lu.assertEquals(watch.sourceByIndex[localIdx], "local")
end

function TestDB:testMarkSeenAndMarkReported()
    local idx, _, _, key = self.addon:AddOrUpdateWatch("Alice", "botter", "", "local")

    self.addon._now = 150
    self.addon:MarkSeenByIndex(idx)

    local watch = self.addon:GetWatch()
    lu.assertEquals(watch.seenCountByIndex[idx], 1)
    lu.assertEquals(watch.lastSeenAtByIndex[idx], 150)

    self.addon.runtime.pendingAlertsByKey[key] = true
    self.addon._now = 170
    self.addon:MarkReportedByIndex(idx)

    lu.assertTrue(watch.reportedByLocalIndex[idx])
    lu.assertEquals(watch.reportedAtByIndex[idx], 170)
    lu.assertEquals(watch.reportCountByIndex[idx], 1)
    lu.assertNil(self.addon.runtime.pendingAlertsByKey[key])

    self.addon._now = 200
    self.addon:MarkReportedByIndex(idx)
    lu.assertEquals(watch.reportedAtByIndex[idx], 200)
    lu.assertEquals(watch.reportCountByIndex[idx], 2)

    self.addon:MarkReportedByIndex(idx)
    lu.assertEquals(watch.reportedAtByIndex[idx], 200)
    lu.assertEquals(watch.reportCountByIndex[idx], 3)
end

function TestDB:testMergeSharedReportByIndexAdoptsAndAggregates()
    local idx = self.addon:AddOrUpdateWatch("Alice", "botter", "", "local")
    local watch = self.addon:GetWatch()

    watch.reportedAtByIndex[idx] = 100
    watch.reportCountByIndex[idx] = 2

    local changedNewer = self.addon:MergeSharedReportByIndex(idx, 150, 3)
    lu.assertTrue(changedNewer)
    lu.assertEquals(watch.reportedAtByIndex[idx], 150)
    lu.assertEquals(watch.reportCountByIndex[idx], 5)

    local changedEqualLower = self.addon:MergeSharedReportByIndex(idx, 150, 1)
    lu.assertFalse(changedEqualLower)
    lu.assertEquals(watch.reportCountByIndex[idx], 5)

    local changedEqualHigher = self.addon:MergeSharedReportByIndex(idx, 150, 7)
    lu.assertTrue(changedEqualHigher)
    lu.assertEquals(watch.reportCountByIndex[idx], 7)

    local changedOlder = self.addon:MergeSharedReportByIndex(idx, 120, 99)
    lu.assertFalse(changedOlder)
    lu.assertEquals(watch.reportedAtByIndex[idx], 150)
    lu.assertEquals(watch.reportCountByIndex[idx], 7)
end

function TestDB:testCategoryMaskHelpers()
    lu.assertEquals(self.addon:GetCategoryBit("botter"), 1)
    lu.assertEquals(self.addon:GetCategoryBit("mafia"), 2)

    local mask = self.addon:NormalizeCategoryMask({ "botter", "ninja" }, "botter")
    lu.assertEquals(mask, 5)

    local categories = self.addon:GetCategoriesFromMask(mask)
    lu.assertEquals(categories, { "botter", "ninja" })

    lu.assertEquals(self.addon:GetPrimaryCategoryFromMask(mask), "botter")
    lu.assertTrue(self.addon:CategoryMaskContains(mask, "ninja"))
    lu.assertFalse(self.addon:CategoryMaskContains(mask, "service"))
end

function TestDB:testTrustedPlayersRoundTrip()
    lu.assertTrue(self.addon:SetTrustedPlayer("Alice", true))
    lu.assertTrue(self.addon:IsTrustedPlayer("alice"))

    local names = self.addon:GetTrustedDisplayNames()
    lu.assertEquals(names, { "Alice" })

    lu.assertTrue(self.addon:SetTrustedPlayer("Alice", false))
    lu.assertFalse(self.addon:IsTrustedPlayer("alice"))
end

function TestDB:testOrderedIndicesByUpdatedTimestamp()
    self.addon._now = 100
    self.addon:AddOrUpdateWatch("One", "botter", "", "local")

    self.addon._now = 200
    self.addon:AddOrUpdateWatch("Two", "botter", "", "local")

    self.addon._now = 300
    self.addon:AddOrUpdateWatch("One", "botter", "", "local")

    local ordered = self.addon:GetOrderedIndices()
    lu.assertEquals(ordered, { 1, 2 })
end

function TestDB:testRemoveWatchByIndexRebuildsIndices()
    self.addon:AddOrUpdateWatch("One", "botter", "", "local")
    self.addon:AddOrUpdateWatch("Two", "mafia", "", "local")
    self.addon:AddOrUpdateWatch("Three", "service", "", "local")

    local ok = self.addon:RemoveWatchByIndex(2)
    lu.assertTrue(ok)

    local watch = self.addon:GetWatch()
    lu.assertEquals(watch.count, 2)
    lu.assertEquals(watch.nameByIndex[1], "One")
    lu.assertEquals(watch.nameByIndex[2], "Three")
    lu.assertEquals(watch.indexByKey["one"], 1)
    lu.assertEquals(watch.indexByKey["three"], 2)
    lu.assertNil(watch.indexByKey["two"])
end

function TestDB:testTouchWatchVersionAlwaysMonotonic()
    local watch = self.addon:GetWatch()

    watch.version = 100
    self.addon._now = 100
    lu.assertEquals(self.addon:TouchWatchVersion(), 101)

    self.addon._now = 90
    lu.assertEquals(self.addon:TouchWatchVersion(), 102)
end

function TestDB:testClearWatchOlderThanUsesUpdatedTimestamp()
    self.addon._now = 100
    self.addon:AddOrUpdateWatch("Fresh", "botter", "", "local")

    self.addon._now = 10
    self.addon:AddOrUpdateWatch("Old", "botter", "", "local")

    self.addon._now = 100
    local removed = self.addon:ClearWatchOlderThan(30)
    lu.assertEquals(removed, 1)

    local watch = self.addon:GetWatch()
    lu.assertEquals(watch.count, 1)
    lu.assertEquals(watch.nameByIndex[1], "Fresh")
    lu.assertNil(watch.indexByKey["old"])
end

function TestDB:testClearWatchRemovesEverything()
    self.addon:AddOrUpdateWatch("One", "botter", "", "local")
    self.addon:AddOrUpdateWatch("Two", "mafia", "", "local")

    local removed = self.addon:ClearWatch()
    lu.assertEquals(removed, 2)

    local watch = self.addon:GetWatch()
    lu.assertEquals(watch.count, 0)
    lu.assertEquals(#watch.nameByIndex, 0)
    lu.assertEquals(#watch.keyByIndex, 0)
    lu.assertEquals(#watch.categoryMaskByIndex, 0)
end
