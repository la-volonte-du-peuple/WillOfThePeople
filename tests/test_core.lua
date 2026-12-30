local Pure = assert(loadfile("Pure.lua"))()

local function localTrim(value)
    local text = tostring(value or "")
    return (text:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function buildAddon(category, categoryMask)
    local frame = {
        RegisterEvent = function() end,
        SetScript = function() end,
    }

    _G.CreateFrame = function()
        return frame
    end
    _G.strtrim = localTrim
    _G.strlower = string.lower
    _G.time = function()
        return 0
    end
    _G.DEFAULT_CHAT_FRAME = {
        AddMessage = function() end,
    }

    local addon = {
        Pure = Pure,
        runtime = {
            pendingAlertsByKey = {},
            nearbyPresenceExpiresAtByKey = {},
            nameplateUnitNameByToken = {},
        },
        _now = 100,
    }

    assert(loadfile("Core.lua"))("WillOfThePeople", addon)

    addon._watch = {
        count = 1,
        keyByIndex = { [1] = "alice" },
        categoryByIndex = { [1] = category },
        categoryMaskByIndex = { [1] = categoryMask or 0 },
        reportedByLocalIndex = { [1] = false },
        lastSeenAtByIndex = { [1] = 0 },
    }

    function addon:GetWatch()
        return self._watch
    end

    function addon:GetCategoriesFromMask(mask, fallbackCategory)
        local out = {}
        local n = math.floor(tonumber(mask or 0) or 0)
        if math.floor(n / 1) % 2 >= 1 then
            out[#out + 1] = "botter"
        end
        if math.floor(n / 2) % 2 >= 1 then
            out[#out + 1] = "mafia"
        end
        if math.floor(n / 4) % 2 >= 1 then
            out[#out + 1] = "ninja"
        end
        if math.floor(n / 8) % 2 >= 1 then
            out[#out + 1] = "service"
        end
        if math.floor(n / 16) % 2 >= 1 then
            out[#out + 1] = "potty"
        end
        if math.floor(n / 32) % 2 >= 1 then
            out[#out + 1] = "foul"
        end

        if #out == 0 and fallbackCategory then
            out[1] = fallbackCategory
        end

        return out
    end

    function addon:GetEntryCategories(index, watchOverride)
        local watch = watchOverride or self:GetWatch()
        return self:GetCategoriesFromMask(
            watch.categoryMaskByIndex and watch.categoryMaskByIndex[index] or 0,
            watch.categoryByIndex and watch.categoryByIndex[index] or "botter"
        )
    end

    function addon:GetIndexByKey(key)
        if key == "alice" then
            return 1
        end
        return nil
    end

    function addon:Now()
        return self._now
    end

    function addon:MarkSeenByIndex(index)
        self._markSeenCount = (self._markSeenCount or 0) + 1
        self._watch.lastSeenAtByIndex[index] = self:Now()
    end

    function addon:IsReportedByIndex(index)
        return self._watch.reportedByLocalIndex[index] == true
    end

    function addon:TriggerAlert(key)
        self._alertCount = (self._alertCount or 0) + 1
        self.runtime.pendingAlertsByKey[key] = true
    end

    return addon
end

TestCore = {}

function TestCore:testPottyCategoryIgnoresUnitObservation()
    local addon = buildAddon("potty")

    addon:EvaluateSeenName("Alice", "unit")

    lu.assertEquals(addon._markSeenCount or 0, 0)
    lu.assertEquals(addon._alertCount or 0, 0)
    lu.assertNil(addon.runtime.pendingAlertsByKey.alice)
end

function TestCore:testPottyCategoryAcceptsChatObservation()
    local addon = buildAddon("potty")

    addon:EvaluateSeenName("Alice", "chat")

    lu.assertEquals(addon._markSeenCount, 1)
    lu.assertEquals(addon._alertCount, 1)
    lu.assertTrue(addon.runtime.pendingAlertsByKey.alice)
end

function TestCore:testBotterCategoryIgnoresChatObservation()
    local addon = buildAddon("botter")

    addon:EvaluateSeenName("Alice", "chat")

    lu.assertEquals(addon._markSeenCount or 0, 0)
    lu.assertEquals(addon._alertCount or 0, 0)
    lu.assertNil(addon.runtime.pendingAlertsByKey.alice)
end

function TestCore:testBotterCategoryAcceptsUnitObservation()
    local addon = buildAddon("botter")

    addon:EvaluateSeenName("Alice", "unit")

    lu.assertEquals(addon._markSeenCount, 1)
    lu.assertEquals(addon._alertCount, 1)
    lu.assertTrue(addon.runtime.pendingAlertsByKey.alice)
end

function TestCore:testFoulCategoryAcceptsBothSources()
    local addon = buildAddon("foul")

    addon:EvaluateSeenName("Alice", "chat")
    addon._now = addon._now + 1
    addon:EvaluateSeenName("Alice", "unit")

    lu.assertEquals(addon._markSeenCount, 2)
    lu.assertEquals(addon._alertCount, 2)
    lu.assertTrue(addon.runtime.pendingAlertsByKey.alice)
end

function TestCore:testServiceCategoryIgnoresUnitObservation()
    local addon = buildAddon("service")

    addon:EvaluateSeenName("Alice", "unit")

    lu.assertEquals(addon._markSeenCount or 0, 0)
    lu.assertEquals(addon._alertCount or 0, 0)
    lu.assertNil(addon.runtime.pendingAlertsByKey.alice)
end

function TestCore:testServiceCategoryAcceptsChatObservation()
    local addon = buildAddon("service")

    addon:EvaluateSeenName("Alice", "chat")

    lu.assertEquals(addon._markSeenCount, 1)
    lu.assertEquals(addon._alertCount, 1)
    lu.assertTrue(addon.runtime.pendingAlertsByKey.alice)
end

function TestCore:testNinjaCategoryIgnoresChatObservation()
    local addon = buildAddon("ninja")

    addon:EvaluateSeenName("Alice", "chat")

    lu.assertEquals(addon._markSeenCount or 0, 0)
    lu.assertEquals(addon._alertCount or 0, 0)
    lu.assertNil(addon.runtime.pendingAlertsByKey.alice)
end

function TestCore:testNinjaCategoryAcceptsUnitObservation()
    local addon = buildAddon("ninja")

    addon:EvaluateSeenName("Alice", "unit")

    lu.assertEquals(addon._markSeenCount, 1)
    lu.assertEquals(addon._alertCount, 1)
    lu.assertTrue(addon.runtime.pendingAlertsByKey.alice)
end

function TestCore:testMafiaCategoryIgnoresChatObservation()
    local addon = buildAddon("mafia")

    addon:EvaluateSeenName("Alice", "chat")

    lu.assertEquals(addon._markSeenCount or 0, 0)
    lu.assertEquals(addon._alertCount or 0, 0)
    lu.assertNil(addon.runtime.pendingAlertsByKey.alice)
end

function TestCore:testMafiaCategoryAcceptsUnitObservation()
    local addon = buildAddon("mafia")

    addon:EvaluateSeenName("Alice", "unit")

    lu.assertEquals(addon._markSeenCount, 1)
    lu.assertEquals(addon._alertCount, 1)
    lu.assertTrue(addon.runtime.pendingAlertsByKey.alice)
end

function TestCore:testMixedMaskChatOnlyAndUnitOnlyAcceptsBothSources()
    local addon = buildAddon("botter", 17) -- botter + potty

    addon:EvaluateSeenName("Alice", "chat")
    addon._now = addon._now + 1
    addon:EvaluateSeenName("Alice", "unit")

    lu.assertEquals(addon._markSeenCount, 2)
    lu.assertEquals(addon._alertCount, 2)
    lu.assertTrue(addon.runtime.pendingAlertsByKey.alice)
end

function TestCore:testMixedMaskOnlyChatCategoriesStillRejectsUnit()
    local addon = buildAddon("service", 24) -- service + potty

    addon:EvaluateSeenName("Alice", "unit")

    lu.assertEquals(addon._markSeenCount or 0, 0)
    lu.assertEquals(addon._alertCount or 0, 0)
    lu.assertNil(addon.runtime.pendingAlertsByKey.alice)
end
