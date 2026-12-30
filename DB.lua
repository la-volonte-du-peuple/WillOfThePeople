local _, addon = ...
local pureRequire = assert(
    addon and addon.Pure and addon.Pure.Require,
    "DB.lua: addon.Pure.Require is required"
)
local pure = pureRequire(addon, "DB.lua")

local strtrim = strtrim or function(value)
    local text = tostring(value or "")
    return (text:gsub("^%s+", ""):gsub("%s+$", ""))
end

local strlower = strlower or string.lower

local CATEGORY_ORDER_FALLBACK = { "botter", "mafia", "ninja", "service", "potty", "foul" }
local CATEGORY_BIT_BY_KEY = {}
for i = 1, #CATEGORY_ORDER_FALLBACK do
    CATEGORY_BIT_BY_KEY[CATEGORY_ORDER_FALLBACK[i]] = 2 ^ (i - 1)
end

local function getCategoryOrder(owner)
    if owner and type(owner.categoryOrder) == "table" and #owner.categoryOrder > 0 then
        return owner.categoryOrder
    end
    return CATEGORY_ORDER_FALLBACK
end

local function normalizeCategoryKey(owner, rawCategory)
    if rawCategory == nil then
        return nil
    end

    if owner and owner.NormalizeReportCategory then
        local ok, normalized = pcall(owner.NormalizeReportCategory, owner, rawCategory)
        if ok and normalized and CATEGORY_BIT_BY_KEY[normalized] then
            return normalized
        end
    end

    local text = strlower(strtrim(tostring(rawCategory)))
    if text == "" then
        return nil
    end

    if CATEGORY_BIT_BY_KEY[text] then
        return text
    end

    return nil
end

local function normalizeMaskNumber(value)
    local n = math.floor(tonumber(value or 0) or 0)
    if n < 0 then
        n = 0
    end
    return n
end

local function maskHasBit(mask, bitValue)
    local m = normalizeMaskNumber(mask)
    local b = normalizeMaskNumber(bitValue)
    if m <= 0 or b <= 0 then
        return false
    end

    return (math.floor(m / b) % 2) >= 1
end

local function maskOr(a, b)
    local aa = normalizeMaskNumber(a)
    local bb = normalizeMaskNumber(b)

    local out = 0
    local bitValue = 1

    while aa > 0 or bb > 0 do
        local aBit = aa % 2
        local bBit = bb % 2
        if aBit == 1 or bBit == 1 then
            out = out + bitValue
        end

        aa = math.floor(aa / 2)
        bb = math.floor(bb / 2)
        bitValue = bitValue * 2
    end

    return out
end

local function categoryMaskFromInput(owner, value)
    local valueType = type(value)

    if valueType == "number" then
        return normalizeMaskNumber(value)
    end

    if valueType == "string" then
        local asNumber = normalizeMaskNumber(value)
        if asNumber > 0 then
            return asNumber
        end

        local normalized = normalizeCategoryKey(owner, value)
        if normalized then
            return CATEGORY_BIT_BY_KEY[normalized] or 0
        end

        return 0
    end

    if valueType == "table" then
        local mask = 0
        for _, entry in pairs(value) do
            mask = maskOr(mask, categoryMaskFromInput(owner, entry))
        end
        return mask
    end

    return 0
end

local function ensureCategoryMask(owner, value, fallbackCategory)
    local mask = categoryMaskFromInput(owner, value)
    if mask > 0 then
        return mask
    end

    local fallback = normalizeCategoryKey(owner, fallbackCategory)
        or normalizeCategoryKey(owner, "botter")
        or CATEGORY_ORDER_FALLBACK[1]
        or "botter"

    return CATEGORY_BIT_BY_KEY[fallback] or 1
end

function addon:GetCategoryBit(rawCategory)
    local category = normalizeCategoryKey(self, rawCategory)
    if not category then
        return nil
    end
    return CATEGORY_BIT_BY_KEY[category]
end

function addon:GetCategoryMaskFromInput(raw)
    return categoryMaskFromInput(self, raw)
end

function addon:NormalizeCategoryMask(raw, fallbackCategory)
    return ensureCategoryMask(self, raw, fallbackCategory)
end

function addon:GetCategoriesFromMask(rawMask, fallbackCategory)
    local order = getCategoryOrder(self)
    local mask = categoryMaskFromInput(self, rawMask)
    local out = {}

    for i = 1, #order do
        local category = order[i]
        local bitValue = CATEGORY_BIT_BY_KEY[category]
        if bitValue and maskHasBit(mask, bitValue) then
            out[#out + 1] = category
        end
    end

    if #out == 0 then
        local fallback = normalizeCategoryKey(self, fallbackCategory)
        if fallback then
            out[#out + 1] = fallback
        end
    end

    return out
end

function addon:GetPrimaryCategoryFromMask(rawMask, fallbackCategory)
    local categories = self:GetCategoriesFromMask(rawMask, fallbackCategory)
    if #categories > 0 then
        return categories[1]
    end

    return normalizeCategoryKey(self, fallbackCategory)
        or normalizeCategoryKey(self, "botter")
        or "botter"
end

function addon:CategoryMaskContains(rawMask, rawCategory)
    local bitValue = self:GetCategoryBit(rawCategory)
    if not bitValue then
        return false
    end

    local mask = categoryMaskFromInput(self, rawMask)
    return maskHasBit(mask, bitValue)
end

function addon:GetEntryCategories(index, watchOverride)
    local watch = watchOverride or self:GetWatch()
    if type(index) ~= "number" or index < 1 then
        return { "botter" }
    end

    local rawMask = watch and watch.categoryMaskByIndex and watch.categoryMaskByIndex[index] or nil
    local fallbackCategory = watch and watch.categoryByIndex and watch.categoryByIndex[index] or nil

    local categories = self:GetCategoriesFromMask(rawMask, fallbackCategory)
    if type(categories) == "table" and #categories > 0 then
        return categories
    end

    local single = normalizeCategoryKey(self, fallbackCategory)
        or normalizeCategoryKey(self, "botter")
        or "botter"

    return { single }
end

function addon:GetEntryPrimaryCategory(index, watchOverride)
    local watch = watchOverride or self:GetWatch()
    local rawMask = watch and watch.categoryMaskByIndex and watch.categoryMaskByIndex[index] or nil
    local fallbackCategory = watch and watch.categoryByIndex and watch.categoryByIndex[index] or nil
    return self:GetPrimaryCategoryFromMask(rawMask, fallbackCategory)
end

local function deepCopy(src)
    if type(src) ~= "table" then
        return src
    end

    local out = {}
    for k, v in pairs(src) do
        out[k] = deepCopy(v)
    end
    return out
end

local defaults = {
    version = 1,
    settings = {
        shareGuild = true,
        shareParty = true,
        shareRaid = true,
        shareTrusted = true,
        visibleWarnings = true,
        loudWarnings = false,
        minimap = {
            hide = false,
            angle = 220,
        },
        templates = {
            botter = "botting",
            mafia = "market manipulation / coercive pricing behavior",
            ninja = "ninja-looting.",
            service = "service-selling / spamming",
            potty = "inappropriate language",
            foul = "inappropriate character name",
        },
        trustedByKey = {},
        trustedDisplayByKey = {},
        peerWatchVersionByKey = {},
    },
    watch = {
        version = 0,
        count = 0,
        nameByIndex = {},
        keyByIndex = {},
        categoryByIndex = {},
        categoryMaskByIndex = {},
        noteByIndex = {},
        sourceByIndex = {},
        createdAtByIndex = {},
        updatedAtByIndex = {},
        lastSeenAtByIndex = {},
        seenCountByIndex = {},
        reportedByLocalIndex = {},
        reportedAtByIndex = {},
        reportCountByIndex = {},
        indexByKey = {},
        sortedIndices = {},
        sortDirty = true,
    },
}

local function ensureDefaults(dst, src)
    for k, v in pairs(src) do
        if dst[k] == nil then
            dst[k] = deepCopy(v)
        elseif type(v) == "table" and type(dst[k]) == "table" then
            ensureDefaults(dst[k], v)
        end
    end
end

function addon:InitDB()
    if not WillOfThePeopleDB then
        WillOfThePeopleDB = deepCopy(defaults)
    else
        ensureDefaults(WillOfThePeopleDB, defaults)
    end

    local watch = WillOfThePeopleDB.watch
    if watch and watch.sharedByIndex then
        watch.sharedByIndex = nil
    end

    if watch then
        local maxVersion = normalizeMaskNumber(watch.version)

        for index = 1, (watch.count or 0) do
            local category = watch.categoryByIndex and watch.categoryByIndex[index] or nil
            local rawMask = watch.categoryMaskByIndex and watch.categoryMaskByIndex[index] or nil
            local mask = ensureCategoryMask(self, rawMask, category)
            local primary = self:GetPrimaryCategoryFromMask(mask, category)

            watch.categoryMaskByIndex[index] = mask
            watch.categoryByIndex[index] = primary

            local updatedAt = normalizeMaskNumber(watch.updatedAtByIndex and watch.updatedAtByIndex[index])
            local createdAt = normalizeMaskNumber(watch.createdAtByIndex and watch.createdAtByIndex[index])
            if updatedAt > maxVersion then
                maxVersion = updatedAt
            end
            if createdAt > maxVersion then
                maxVersion = createdAt
            end
        end

        watch.version = maxVersion
    end

    local settings = WillOfThePeopleDB.settings
    settings.peerWatchVersionByKey = settings.peerWatchVersionByKey or {}

    self.db = WillOfThePeopleDB
end

function addon:GetDB()
    return self.db
end

function addon:GetSettings()
    return self.db.settings
end

function addon:GetWatch()
    return self.db.watch
end

function addon:GetWatchVersion()
    local watch = self:GetWatch()
    if not watch then
        return 0
    end

    local version = math.floor(tonumber(watch.version or 0) or 0)
    if version < 0 then
        version = 0
    end

    return version
end

function addon:TouchWatchVersion()
    local watch = self:GetWatch()
    if not watch then
        return 0
    end

    local now = math.floor(tonumber(self:Now() or 0) or 0)
    if now < 0 then
        now = 0
    end

    local current = self:GetWatchVersion()
    if now <= current then
        watch.version = current + 1
    else
        watch.version = now
    end

    return watch.version
end

function addon:GetRememberedPeerWatchVersion(rawName)
    local _, key = self:NormalizeName(rawName)
    if not key then
        return 0
    end

    local settings = self:GetSettings()
    settings.peerWatchVersionByKey = settings.peerWatchVersionByKey or {}

    local n = math.floor(tonumber(settings.peerWatchVersionByKey[key] or 0) or 0)
    if n < 0 then
        n = 0
    end

    return n
end

function addon:RememberPeerWatchVersion(rawName, rawVersion)
    local _, key = self:NormalizeName(rawName)
    if not key then
        return false, 0
    end

    local incoming = math.floor(tonumber(rawVersion or 0) or 0)
    if incoming < 0 then
        incoming = 0
    end

    local settings = self:GetSettings()
    settings.peerWatchVersionByKey = settings.peerWatchVersionByKey or {}

    local current = math.floor(tonumber(settings.peerWatchVersionByKey[key] or 0) or 0)
    if current < 0 then
        current = 0
    end

    if incoming ~= current then
        settings.peerWatchVersionByKey[key] = incoming
        return true, incoming
    end

    return false, current
end

function addon:GetIndexByKey(key)
    if not key then
        return nil
    end
    return self.db.watch.indexByKey[key]
end

function addon:IsReportedByIndex(index)
    return self.db.watch.reportedByLocalIndex[index] == true
end

function addon:MarkSeenByIndex(index)
    local watch = self.db.watch

    watch.lastSeenAtByIndex[index] = self:Now()
    watch.seenCountByIndex[index] = (watch.seenCountByIndex[index] or 0) + 1
    watch.updatedAtByIndex[index] = self:Now()
    watch.sortDirty = true

    if self.RefreshUI then
        self:RefreshUI()
    end
end

local function normalizeReportAt(value)
    local n = math.floor(tonumber(value or 0) or 0)
    if n < 0 then
        n = 0
    end
    return n
end

local function normalizeReportCount(value)
    local n = math.floor(tonumber(value or 0) or 0)
    if n < 0 then
        n = 0
    end
    return n
end

function addon:MarkReportedByIndex(index)
    local watch = self.db.watch

    local now = self:Now()
    local currentAt = normalizeReportAt(watch.reportedAtByIndex[index])
    local currentCount = normalizeReportCount(watch.reportCountByIndex[index])

    watch.reportedByLocalIndex[index] = true

    if currentAt <= 0 then
        watch.reportedAtByIndex[index] = now
        watch.reportCountByIndex[index] = 1
    elseif now > currentAt then
        watch.reportedAtByIndex[index] = now
        watch.reportCountByIndex[index] = currentCount + 1
    elseif now == currentAt then
        watch.reportCountByIndex[index] = currentCount + 1
    else
        watch.reportCountByIndex[index] = math.max(1, currentCount)
    end

    watch.updatedAtByIndex[index] = now
    watch.sortDirty = true
    self:TouchWatchVersion()

    local key = watch.keyByIndex[index]
    if key then
        self.runtime.pendingAlertsByKey[key] = nil
    end

    self:RefreshAlertState()
end

function addon:MergeSharedReportByIndex(index, incomingReportedAt, incomingReportCount, opts)
    local watch = self.db.watch

    local reportAt = normalizeReportAt(incomingReportedAt)
    local reportCount = normalizeReportCount(incomingReportCount)
    if reportAt <= 0 then
        return false
    end

    if reportCount <= 0 then
        reportCount = 1
    end

    local currentAt = normalizeReportAt(watch.reportedAtByIndex[index])
    local currentCount = normalizeReportCount(watch.reportCountByIndex[index])

    local changed = false

    if currentAt <= 0 then
        watch.reportedAtByIndex[index] = reportAt
        watch.reportCountByIndex[index] = reportCount
        changed = true
    elseif reportAt > currentAt then
        watch.reportedAtByIndex[index] = reportAt
        watch.reportCountByIndex[index] = currentCount + reportCount
        changed = true
    elseif reportAt == currentAt and reportCount > currentCount then
        watch.reportCountByIndex[index] = reportCount
        changed = true
    end

    if changed then
        watch.updatedAtByIndex[index] = self:Now()
        watch.sortDirty = true

        local suppressVersionTouch = type(opts) == "table" and opts.suppressVersionTouch == true
        if not suppressVersionTouch then
            self:TouchWatchVersion()
        end

        local skipRefresh = type(opts) == "table" and opts.skipRefresh == true
        if (not skipRefresh) and self.RefreshUI then
            self:RefreshUI()
        end
    end

    return changed
end

function addon:SetTrustedPlayer(rawName, isTrusted)
    local pretty, key = self:NormalizeName(rawName)
    if not key then
        return false
    end

    local settings = self:GetSettings()
    if isTrusted then
        settings.trustedByKey[key] = true
        settings.trustedDisplayByKey[key] = pretty
    else
        settings.trustedByKey[key] = nil
        settings.trustedDisplayByKey[key] = nil
    end

    if self.RefreshUI then
        self:RefreshUI()
    end

    return true
end

function addon:IsTrustedPlayer(rawName)
    local _, key = self:NormalizeName(rawName)
    if not key then
        return false
    end

    return self:GetSettings().trustedByKey[key] == true
end

function addon:GetTrustedDisplayNames()
    local settings = self:GetSettings()
    local out = {}

    for key, enabled in pairs(settings.trustedByKey) do
        if enabled then
            out[#out + 1] = settings.trustedDisplayByKey[key] or key
        end
    end

    table.sort(out)
    return out
end

function addon:PromoteSourceToLocalByIndex(index)
    local watch = self.db.watch
    if not watch or type(index) ~= "number" or index < 1 or index > watch.count then
        return false
    end

    if watch.sourceByIndex[index] ~= "shared" then
        return false
    end

    watch.sourceByIndex[index] = "local"
    watch.sortDirty = true
    self:TouchWatchVersion()
    return true
end

function addon:AddOrUpdateWatch(rawName, category, note, source, opts)
    local pretty, key = self:NormalizeName(rawName)
    if not key then
        return nil, false, nil, nil
    end

    local now = self:Now()
    local watch = self.db.watch
    local index = watch.indexByKey[key]
    local isNew = false

    local incomingMask = 0
    if type(opts) == "table" and opts.categoryMask ~= nil then
        incomingMask = categoryMaskFromInput(self, opts.categoryMask)
    end
    if incomingMask <= 0 then
        incomingMask = categoryMaskFromInput(self, category)
    end

    if not index then
        index = watch.count + 1
        watch.count = index
        watch.indexByKey[key] = index

        watch.nameByIndex[index] = pretty
        watch.keyByIndex[index] = key

        local categoryMask = ensureCategoryMask(self, incomingMask, category)
        local primaryCategory = self:GetPrimaryCategoryFromMask(categoryMask, category)

        watch.categoryByIndex[index] = primaryCategory
        watch.categoryMaskByIndex[index] = categoryMask
        watch.noteByIndex[index] = note or ""
        watch.sourceByIndex[index] = source or "local"
        watch.createdAtByIndex[index] = now
        watch.updatedAtByIndex[index] = now
        watch.lastSeenAtByIndex[index] = 0
        watch.seenCountByIndex[index] = 0
        watch.reportedByLocalIndex[index] = false
        watch.reportedAtByIndex[index] = 0
        watch.reportCountByIndex[index] = 0

        isNew = true
    else
        local currentMask = ensureCategoryMask(self, watch.categoryMaskByIndex[index], watch.categoryByIndex[index])

        if incomingMask > 0 then
            local mergedMask = maskOr(currentMask, incomingMask)
            watch.categoryMaskByIndex[index] = mergedMask

            local normalizedCategory = normalizeCategoryKey(self, category)
            if normalizedCategory then
                watch.categoryByIndex[index] = normalizedCategory
            else
                watch.categoryByIndex[index] = self:GetPrimaryCategoryFromMask(mergedMask, watch.categoryByIndex[index])
            end
        else
            watch.categoryMaskByIndex[index] = currentMask
            watch.categoryByIndex[index] = self:GetPrimaryCategoryFromMask(currentMask, watch.categoryByIndex[index])
        end

        if note and note ~= "" then
            local currentSource = watch.sourceByIndex[index]
            local incomingSource = source or ""

            if not (incomingSource == "shared" and currentSource == "local") then
                watch.noteByIndex[index] = note
            end
        end

        if source and source ~= "" then
            local currentSource = watch.sourceByIndex[index]
            if not currentSource or currentSource == "" then
                watch.sourceByIndex[index] = source
            end
        end

        watch.updatedAtByIndex[index] = now
    end

    watch.sortDirty = true

    local suppressVersionTouch = type(opts) == "table" and opts.suppressVersionTouch == true
    if not suppressVersionTouch then
        self:TouchWatchVersion()
    end

    local skipRefresh = type(opts) == "table" and opts.skipRefresh == true
    if (not skipRefresh) and self.RefreshUI then
        self:RefreshUI()
    end

    return index, isNew, pretty, key
end

function addon:GetOrderedIndices()
    local watch = self.db.watch
    if not watch.sortDirty then
        return watch.sortedIndices
    end

    local sorted = pure.SortIndicesByUpdated(watch.count, watch.updatedAtByIndex, watch.createdAtByIndex)

    watch.sortedIndices = sorted
    watch.sortDirty = false

    return sorted
end

local watchIndexFields = {
    "nameByIndex",
    "keyByIndex",
    "categoryByIndex",
    "categoryMaskByIndex",
    "noteByIndex",
    "sourceByIndex",
    "createdAtByIndex",
    "updatedAtByIndex",
    "lastSeenAtByIndex",
    "seenCountByIndex",
    "reportedByLocalIndex",
    "reportedAtByIndex",
    "reportCountByIndex",
}

local function rebuildWatchFromKeepIndices(watch, keepIndices)
    local rebuilt = {}
    for i = 1, #watchIndexFields do
        rebuilt[watchIndexFields[i]] = {}
    end

    local rebuiltIndexByKey = {}

    for newIndex = 1, #keepIndices do
        local oldIndex = keepIndices[newIndex]

        for i = 1, #watchIndexFields do
            local field = watchIndexFields[i]
            rebuilt[field][newIndex] = watch[field][oldIndex]
        end

        local key = rebuilt.keyByIndex[newIndex]
        if key then
            rebuiltIndexByKey[key] = newIndex
        end
    end

    watch.count = #keepIndices
    for i = 1, #watchIndexFields do
        local field = watchIndexFields[i]
        watch[field] = rebuilt[field]
    end

    watch.indexByKey = rebuiltIndexByKey
    watch.sortedIndices = {}
    watch.sortDirty = true
end

local function clearPendingByKeys(runtime, removedByKey)
    if not runtime or not removedByKey then
        return
    end

    if runtime.pendingAlertsByKey then
        for key in pairs(removedByKey) do
            runtime.pendingAlertsByKey[key] = nil
        end
    end

    if runtime.lastAlertAtByKey then
        for key in pairs(removedByKey) do
            runtime.lastAlertAtByKey[key] = nil
        end
    end

    if runtime.nearbyPresenceExpiresAtByKey then
        for key in pairs(removedByKey) do
            runtime.nearbyPresenceExpiresAtByKey[key] = nil
        end
    end
end

function addon:RemoveWatchByIndex(index)
    local watch = self:GetWatch()
    if type(index) ~= "number" or index < 1 or index > watch.count then
        return false
    end

    local removedKey = watch.keyByIndex[index]
    local keepIndices = {}
    for i = 1, watch.count do
        if i ~= index then
            keepIndices[#keepIndices + 1] = i
        end
    end

    rebuildWatchFromKeepIndices(watch, keepIndices)

    if removedKey then
        clearPendingByKeys(self.runtime, { [removedKey] = true })
    end

    self:TouchWatchVersion()
    self:RefreshAlertState()
    return true
end

function addon:ClearWatch()
    local watch = self:GetWatch()
    local removed = watch.count or 0
    if removed <= 0 then
        return 0
    end

    watch.count = 0
    for i = 1, #watchIndexFields do
        local field = watchIndexFields[i]
        watch[field] = {}
    end
    watch.indexByKey = {}
    watch.sortedIndices = {}
    watch.sortDirty = false

    if self.runtime then
        self.runtime.pendingAlertsByKey = {}
        self.runtime.lastAlertAtByKey = {}
        self.runtime.nearbyPresenceExpiresAtByKey = {}
    end

    self:TouchWatchVersion()
    self:RefreshAlertState()
    return removed
end

function addon:ClearWatchOlderThan(ageSeconds)
    local age = tonumber(ageSeconds or 0) or 0
    if age <= 0 then
        return 0
    end

    local watch = self:GetWatch()
    if watch.count <= 0 then
        return 0
    end

    local cutoff = self:Now() - age
    local keepIndices = {}
    local removedByKey = {}

    for index = 1, watch.count do
        local updatedAt = watch.updatedAtByIndex[index] or 0
        local createdAt = watch.createdAtByIndex[index] or 0
        local referenceTs = updatedAt > 0 and updatedAt or createdAt

        if referenceTs >= cutoff then
            keepIndices[#keepIndices + 1] = index
        else
            local key = watch.keyByIndex[index]
            if key then
                removedByKey[key] = true
            end
        end
    end

    local removed = watch.count - #keepIndices
    if removed <= 0 then
        return 0
    end

    rebuildWatchFromKeepIndices(watch, keepIndices)
    clearPendingByKeys(self.runtime, removedByKey)

    self:TouchWatchVersion()
    self:RefreshAlertState()
    return removed
end
