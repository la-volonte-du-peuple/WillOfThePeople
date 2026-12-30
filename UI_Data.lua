local _, addon = ...
local pureRequire = assert(
    addon and addon.Pure and addon.Pure.Require,
    "UI_Data.lua: addon.Pure.Require is required"
)
local pure = pureRequire(addon, "UI_Data.lua")

addon.uiMetrics = addon.uiMetrics or {
    ROW_HEIGHT = 22,
    ALL_ROW_HEIGHT = 20,
    TRUSTED_ROW_HEIGHT = 20,
}

local UI_CATEGORY_LABELS = addon.uiCategoryLabels or {}
local safeCreateFrame = assert(
    addon.SafeCreateFrame,
    "UI_Data.lua: addon.SafeCreateFrame is required"
)

local function formatTime(ts)
    if not ts or ts <= 0 then
        return "-"
    end
    return date("%m-%d %H:%M", ts)
end

local function textSortValue(value)
    return pure.TextSortValue(value)
end

local function compareValues(a, b, asc)
    return pure.CompareValues(a, b, asc)
end

local function isInCombatLocked()
    if not InCombatLockdown then
        return false
    end

    local ok, value = pcall(InCombatLockdown)
    return ok and value == true
end

local function canAccessSecureValue(value)
    return addon:CanAccessValue(value)
end

local function getTrustedNameKey(owner, rawName)
    if owner and owner.NormalizeTrustedName then
        local _, key = owner:NormalizeTrustedName(rawName)
        return key
    end

    return nil
end

local function getEntryCategories(owner, watch, index)
    if owner and owner.GetEntryCategories then
        local ok, categories = pcall(owner.GetEntryCategories, owner, index, watch)
        if ok and type(categories) == "table" and #categories > 0 then
            return categories
        end
    end

    return { "botter" }
end

local function getEntryPrimaryCategory(owner, watch, index)
    if owner and owner.GetEntryPrimaryCategory then
        local ok, category = pcall(owner.GetEntryPrimaryCategory, owner, index, watch)
        if ok and type(category) == "string" and category ~= "" then
            return category
        end
    end

    return "botter"
end

local function getEntryCategoryDisplayText(owner, watch, index)
    local categories = getEntryCategories(owner, watch, index)
    local labels = {}

    for i = 1, #categories do
        local category = categories[i]
        labels[#labels + 1] = UI_CATEGORY_LABELS[category]
            or (owner and owner.categoryLabels and owner.categoryLabels[category])
            or tostring(category)
    end

    return table.concat(labels, ",")
end

local function buildTargetMacroText(playerName)
    return pure.BuildTargetMacroText(playerName)
end

function addon.ConfigureWatchTargetButton(_, button, playerName)
    if not button then
        return false, "missing"
    end

    button.wotpTargetName = playerName
    button.wotpSecureReady = false
    button.wotpSecureReason = "init"
    button.wotpTargetMacro = nil

    local function finish(ready, reason)
        button.wotpSecureReady = ready == true
        button.wotpSecureReason = reason

        local stateKey = tostring(playerName) .. "|" .. tostring(button.wotpSecureReady) .. "|" .. tostring(reason)
        if button.wotpLastDebugState ~= stateKey then
            button.wotpLastDebugState = stateKey
            addon:DebugPrint("! configure name=" .. tostring(playerName) .. " ready=" .. tostring(button.wotpSecureReady) .. " reason=" .. tostring(reason) .. " macro=" .. tostring(button.wotpTargetMacro))
        end

        return button.wotpSecureReady, reason
    end

    if isInCombatLocked() then
        if button.Hide then
            button:Hide()
        end
        return finish(false, "combat")
    end

    if button.Show then
        button:Show()
    end

    if not playerName or playerName == "" or not canAccessSecureValue(playerName) then
        if button.SetAttribute then
            pcall(button.SetAttribute, button, "type", nil)
            pcall(button.SetAttribute, button, "macrotext", nil)
        end
        return finish(false, "name")
    end

    if not button.SetAttribute then
        return finish(false, "no-attr")
    end

    local command = buildTargetMacroText(playerName)
    if not command or command == "" then
        return finish(false, "macro-empty")
    end

    button.wotpTargetMacro = command

    local okType = pcall(button.SetAttribute, button, "type", "macro")
    local okMacro = pcall(button.SetAttribute, button, "macrotext", command)
    if okType and okMacro then
        button.wotpTargetName = playerName
        return finish(true, "secure")
    end

    pcall(button.SetAttribute, button, "type", nil)
    pcall(button.SetAttribute, button, "macrotext", nil)
    return finish(false, "setattr")
end

function addon:GetOrCreateWatchRow(rowIndex)
    local row = self.ui.rows[rowIndex]
    if row then
        return row
    end

    local content = self.ui.watchContent

    row = CreateFrame("Frame", nil, content)
    row:SetSize(420, addon.uiMetrics.ROW_HEIGHT)
    row:SetPoint("TOPLEFT", 0, -((rowIndex - 1) * addon.uiMetrics.ROW_HEIGHT))

    row.bg = row:CreateTexture(nil, "BACKGROUND")
    row.bg:SetAllPoints(true)
    row.bg:SetColorTexture(0, 0, 0, (rowIndex % 2 == 0) and 0.18 or 0.10)

    row.nameText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.nameText:SetPoint("LEFT", 6, 0)
    row.nameText:SetWidth(180)
    row.nameText:SetJustifyH("LEFT")

    row.categoryText = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    row.categoryText:SetPoint("LEFT", row.nameText, "RIGHT", 4, 0)
    row.categoryText:SetWidth(88)
    row.categoryText:SetJustifyH("LEFT")

    row.seenText = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    row.seenText:SetPoint("LEFT", row.categoryText, "RIGHT", 4, 0)
    row.seenText:SetWidth(104)
    row.seenText:SetJustifyH("LEFT")

    row.reportButton = safeCreateFrame("Button", nil, row, "SecureActionButtonTemplate,UIPanelButtonTemplate")
        or safeCreateFrame("Button", nil, row, "SecureActionButtonTemplate")
        or CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    row.reportButton:SetSize(12, 12)
    row.reportButton:SetPoint("RIGHT", -6, 0)

    if row.reportButton.SetText then
        row.reportButton:SetText("!")
    else
        local mark = row.reportButton:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        mark:SetPoint("CENTER", row.reportButton, "CENTER", 0, 0)
        mark:SetText("!")
        row.reportButton.wotpMark = mark
    end

    if row.reportButton.RegisterForClicks then
        row.reportButton:RegisterForClicks("AnyUp", "AnyDown")
    end

    local function handleTargetButtonClick(button)
        local parent = button:GetParent()
        local targetName = (parent and parent.playerName) or button.wotpTargetName

        addon:DebugPrint("! click name=" .. tostring(targetName) .. " ready=" .. tostring(button.wotpSecureReady) .. " reason=" .. tostring(button.wotpSecureReason) .. " macro=" .. tostring(button.wotpTargetMacro))

        if button.wotpSecureReady then
            local _, wantedKey = addon:NormalizeName(targetName)

            local targetExists = UnitExists and UnitExists("target") or false
            local targetIsPlayer = targetExists and UnitIsPlayer and UnitIsPlayer("target") or false
            local targetNameRaw, targetRealmRaw = nil, nil
            if targetExists and UnitName then
                targetNameRaw, targetRealmRaw = UnitName("target")
            end

            local targetedName = addon:GetPlayerNameFromUnit("target")
            local _, targetedKey = addon:NormalizeName(targetedName)
            local matched = wantedKey and targetedKey and wantedKey == targetedKey

            addon:DebugPrint("! secure result exists=" .. tostring(targetExists) .. " isPlayer=" .. tostring(targetIsPlayer) .. " unitName=" .. tostring(targetNameRaw) .. " unitRealm=" .. tostring(targetRealmRaw) .. " full=" .. tostring(targetedName) .. " matched=" .. tostring(matched))

            if matched then
                return
            end
        end

        addon:DebugPrint("! fallback to target helper for " .. tostring(targetName))
        addon:TargetWatchPlayer(targetName)
    end

    if row.reportButton.SetScript then
        local okPost = pcall(row.reportButton.SetScript, row.reportButton, "PostClick", handleTargetButtonClick)
        if not okPost then
            addon:DebugPrint("! PostClick script unavailable; falling back to OnClick")
            row.reportButton:SetScript("OnClick", function(button)
                if C_Timer and C_Timer.After then
                    C_Timer.After(0, function()
                        handleTargetButtonClick(button)
                    end)
                else
                    handleTargetButtonClick(button)
                end
            end)
        end
    end

    local function getRowCategorySourceFlags(button)
        local parent = button and button:GetParent() or nil
        local categories = nil

        if addon.GetCategoriesFromMask and parent and parent.categoryMask ~= nil then
            categories = addon:GetCategoriesFromMask(parent.categoryMask, parent.category)
        end

        if type(categories) ~= "table" or #categories == 0 then
            categories = { (parent and parent.category) or "botter" }
        end

        local hasChatOnly = false
        local hasUnitOnly = false
        local hasDual = false

        for i = 1, #categories do
            local category = categories[i]
            if category == "potty" or category == "service" then
                hasChatOnly = true
            elseif category == "botter" or category == "mafia" or category == "ninja" then
                hasUnitOnly = true
            elseif category == "foul" then
                hasDual = true
            end
        end

        return hasChatOnly, hasUnitOnly, hasDual
    end

    row.reportButton:SetScript("OnEnter", function(button)
        if GameTooltip then
            GameTooltip:SetOwner(button, "ANCHOR_LEFT")

            local hasChatOnly, hasUnitOnly, hasDual = getRowCategorySourceFlags(button)
            local isChatOnlyEntry = hasChatOnly and (not hasUnitOnly) and (not hasDual)

            if isChatOnlyEntry then
                GameTooltip:SetText("Report from chat message")
                GameTooltip:AddLine("For chat-type reports, find an offending message from this player and report directly from that chat line.", 0.85, 0.85, 0.85, true)
                GameTooltip:AddLine("Targeting the character may not offer the matching Blizzard report options.", 0.85, 0.85, 0.85, true)
            elseif isInCombatLocked() then
                GameTooltip:SetText("Target unavailable in combat")
                GameTooltip:AddLine("Secure target attributes cannot be reassigned in combat. Leave combat, then click ! to one-click target.", 0.95, 0.35, 0.35, true)
            elseif button.wotpSecureReady then
                GameTooltip:SetText("Target player")
                GameTooltip:AddLine("Target player for right-click Report Player.", 0.85, 0.85, 0.85, true)
            else
                GameTooltip:SetText("Target assist")
                GameTooltip:AddLine("One-click targeting unavailable for this entry right now. Click to open a copy-ready '/target Name' command, then right-click report.", 0.85, 0.85, 0.85, true)
            end

            if hasChatOnly and (hasUnitOnly or hasDual) then
                GameTooltip:AddLine("This entry also includes chat-based types; reporting from an offending chat message is recommended when applicable.", 0.85, 0.85, 0.85, true)
            end

            if addon:IsDebugEnabled() then
                GameTooltip:AddLine("debug: ready=" .. tostring(button.wotpSecureReady) .. " reason=" .. tostring(button.wotpSecureReason) .. " name=" .. tostring(button.wotpTargetName), 0.6, 0.9, 0.6, true)
            end

            GameTooltip:Show()
        end
    end)
    row.reportButton:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)

    self.ui.rows[rowIndex] = row
    return row
end

function addon:GetOrCreateAllRow(rowIndex)
    local row = self.ui.allRows[rowIndex]
    if row then
        return row
    end

    local content = self.ui.allContent

    row = CreateFrame("Frame", nil, content)
    row:SetSize(760, addon.uiMetrics.ALL_ROW_HEIGHT)
    row:SetPoint("TOPLEFT", 0, -((rowIndex - 1) * addon.uiMetrics.ALL_ROW_HEIGHT))

    row.bg = row:CreateTexture(nil, "BACKGROUND")
    row.bg:SetAllPoints(true)
    row.bg:SetColorTexture(0, 0, 0, (rowIndex % 2 == 0) and 0.16 or 0.08)

    row.nameText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.nameText:SetPoint("LEFT", 6, 0)
    row.nameText:SetWidth(120)
    row.nameText:SetJustifyH("LEFT")

    row.categoryText = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    row.categoryText:SetPoint("LEFT", row.nameText, "RIGHT", 4, 0)
    row.categoryText:SetWidth(72)
    row.categoryText:SetJustifyH("LEFT")

    row.sourceText = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    row.sourceText:SetPoint("LEFT", row.categoryText, "RIGHT", 4, 0)
    row.sourceText:SetWidth(56)
    row.sourceText:SetJustifyH("LEFT")

    row.reportAtText = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    row.reportAtText:SetPoint("LEFT", row.sourceText, "RIGHT", 4, 0)
    row.reportAtText:SetWidth(96)
    row.reportAtText:SetJustifyH("LEFT")

    row.reportCountText = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    row.reportCountText:SetPoint("LEFT", row.reportAtText, "RIGHT", 4, 0)
    row.reportCountText:SetWidth(56)
    row.reportCountText:SetJustifyH("LEFT")

    row.removeButton = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    row.removeButton:SetSize(16, 16)
    row.removeButton:SetPoint("RIGHT", -6, 0)
    row.removeButton:SetText("X")
    row.removeButton:SetScript("OnClick", function(button)
        local parent = button:GetParent()
        if not parent.dataIndex then
            return
        end

        local removedName = parent.playerName or "entry"
        local ok = addon:RemoveWatchByIndex(parent.dataIndex)
        if ok then
            addon:Print("Removed " .. tostring(removedName) .. " from watchlist.")
        end
    end)

    row:SetScript("OnEnter", function(selfRow)
        if not GameTooltip then
            return
        end

        GameTooltip:SetOwner(selfRow, "ANCHOR_RIGHT")
        GameTooltip:SetText(selfRow.playerName or "?")
        if selfRow.note and selfRow.note ~= "" then
            GameTooltip:AddLine(selfRow.note, 0.85, 0.85, 0.85, true)
        end
        GameTooltip:Show()
    end)

    row:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)

    self.ui.allRows[rowIndex] = row
    return row
end

function addon:RefreshWatchRows()
    if not self.ui or not self.ui.watchContent then
        return
    end

    local watch = self:GetWatch()
    local ordered = self:GetOrderedIndices()
    local pending = self.runtime.pendingAlertsByKey
    local now = self:Now()
    local nearbyWindow = self.nearbyWatchWindowSec or 20

    local rowWidth = self:GetWatchRowWidth()
    self:LayoutWatchHeaders(rowWidth)
    local visibleCount = 0

    local sortKey = self.ui.watchSortKey or "seen"
    local sortAsc = self.ui.watchSortAsc == true

    local pivot = {}
    local sortValueByDataIndex = {}
    local nameSortByDataIndex = {}

    for i = 1, #ordered do
        local dataIndex = ordered[i]
        local key = watch.keyByIndex[dataIndex]
        local isReported = watch.reportedByLocalIndex[dataIndex] == true
        local hasAlert = key and pending[key]
        local lastSeenAt = watch.lastSeenAtByIndex[dataIndex] or 0
        local isNearby = lastSeenAt > 0 and (now - lastSeenAt) <= nearbyWindow

        if (not isReported) and hasAlert and isNearby then
            local playerName = watch.nameByIndex[dataIndex] or "?"
            local categoryLabel = getEntryCategoryDisplayText(self, watch, dataIndex)

            pivot[#pivot + 1] = dataIndex
            nameSortByDataIndex[dataIndex] = textSortValue(playerName)

            if sortKey == "name" then
                sortValueByDataIndex[dataIndex] = textSortValue(playerName)
            elseif sortKey == "type" then
                sortValueByDataIndex[dataIndex] = textSortValue(categoryLabel)
            else
                sortValueByDataIndex[dataIndex] = lastSeenAt or 0
            end
        end
    end

    table.sort(pivot, function(a, b)
        local av = sortValueByDataIndex[a]
        local bv = sortValueByDataIndex[b]

        if av == bv then
            return (nameSortByDataIndex[a] or "") < (nameSortByDataIndex[b] or "")
        end

        return compareValues(av, bv, sortAsc)
    end)

    for i = 1, #pivot do
        local dataIndex = pivot[i]
        local playerName = watch.nameByIndex[dataIndex] or "?"
        local category = getEntryPrimaryCategory(self, watch, dataIndex)
        local categoryLabel = getEntryCategoryDisplayText(self, watch, dataIndex)
        local lastSeenAt = watch.lastSeenAtByIndex[dataIndex] or 0

        visibleCount = visibleCount + 1

        local row = self:GetOrCreateWatchRow(visibleCount)
        row.playerName = playerName
        row.category = category
        row.categoryMask = watch.categoryMaskByIndex and watch.categoryMaskByIndex[dataIndex] or nil

        self:LayoutWatchRow(row, rowWidth)
        self:ConfigureWatchTargetButton(row.reportButton, playerName)
        row.nameText:SetText(playerName)
        row.categoryText:SetText(categoryLabel)
        row.seenText:SetText(formatTime(lastSeenAt))
        row:Show()
    end

    for i = (visibleCount + 1), #self.ui.rows do
        self.ui.rows[i]:Hide()
    end

    self.ui.watchContent:SetWidth(rowWidth)
    self.ui.watchContent:SetHeight(math.max(1, visibleCount * addon.uiMetrics.ROW_HEIGHT))

    if self.ui.watchEmptyText then
        if visibleCount == 0 then
            self.ui.watchEmptyText:Show()
        else
            self.ui.watchEmptyText:Hide()
        end
    end
end

function addon:RefreshAllRows()
    if not self.ui or not self.ui.allContent then
        return
    end

    local watch = self:GetWatch()
    local ordered = self:GetOrderedIndices()

    local nameByIndex = watch.nameByIndex or {}
    local sourceByIndex = watch.sourceByIndex or {}
    local reportedAtByIndex = watch.reportedAtByIndex or {}
    local reportCountByIndex = watch.reportCountByIndex or {}
    local noteByIndex = watch.noteByIndex or {}

    local rowWidth = self:GetAllRowWidth()
    self:LayoutAllHeaders(rowWidth)
    local visibleCount = 0

    local sortKey = self.ui.allSortKey or "reportAt"
    local sortAsc = self.ui.allSortAsc == true

    local pivot = {}
    local sortValueByDataIndex = {}
    local nameSortByDataIndex = {}

    for i = 1, #ordered do
        local dataIndex = ordered[i]

        local name = nameByIndex[dataIndex] or "?"
        local source = sourceByIndex[dataIndex] or "-"
        local reportedAt = tonumber(reportedAtByIndex[dataIndex] or 0) or 0
        local reportCount = tonumber(reportCountByIndex[dataIndex] or 0) or 0
        local categoryLabel = getEntryCategoryDisplayText(self, watch, dataIndex)

        pivot[#pivot + 1] = dataIndex
        nameSortByDataIndex[dataIndex] = textSortValue(name)

        if sortKey == "type" then
            sortValueByDataIndex[dataIndex] = textSortValue(categoryLabel)
        elseif sortKey == "src" then
            sortValueByDataIndex[dataIndex] = textSortValue(source)
        elseif sortKey == "reportCount" then
            sortValueByDataIndex[dataIndex] = reportCount
        elseif sortKey == "reportAt" then
            sortValueByDataIndex[dataIndex] = reportedAt
        else
            sortValueByDataIndex[dataIndex] = textSortValue(name)
        end
    end

    table.sort(pivot, function(a, b)
        local av = sortValueByDataIndex[a]
        local bv = sortValueByDataIndex[b]

        if av == bv then
            return (nameSortByDataIndex[a] or "") < (nameSortByDataIndex[b] or "")
        end

        return compareValues(av, bv, sortAsc)
    end)

    for i = 1, #pivot do
        visibleCount = visibleCount + 1
        local dataIndex = pivot[i]
        local row = self:GetOrCreateAllRow(visibleCount)

        local name = nameByIndex[dataIndex] or "?"
        local source = sourceByIndex[dataIndex] or "-"
        local reportedAt = tonumber(reportedAtByIndex[dataIndex] or 0) or 0
        local reportCount = tonumber(reportCountByIndex[dataIndex] or 0) or 0

        row.dataIndex = dataIndex
        row.playerName = name
        row.note = noteByIndex[dataIndex] or ""

        self:LayoutAllRow(row, rowWidth)
        row.nameText:SetText(name)
        row.categoryText:SetText(getEntryCategoryDisplayText(self, watch, dataIndex))
        row.sourceText:SetText(source)
        row.reportAtText:SetText(formatTime(reportedAt))
        row.reportCountText:SetText(tostring(reportCount))
        row:Show()
    end

    for i = (visibleCount + 1), #self.ui.allRows do
        self.ui.allRows[i]:Hide()
    end

    self.ui.allContent:SetWidth(rowWidth)
    self.ui.allContent:SetHeight(math.max(1, visibleCount * addon.uiMetrics.ALL_ROW_HEIGHT))

    if self.ui.allEmptyText then
        if visibleCount == 0 then
            self.ui.allEmptyText:Show()
        else
            self.ui.allEmptyText:Hide()
        end
    end
end

function addon:GetOrCreateTrustedRow(rowIndex)
    if not self.ui then
        return nil
    end

    self.ui.trustedRows = self.ui.trustedRows or {}

    local row = self.ui.trustedRows[rowIndex]
    if row then
        return row
    end

    local content = self.ui.trustedContent
    if not content then
        return nil
    end

    row = CreateFrame("Button", nil, content)
    row:SetSize(320, addon.uiMetrics.TRUSTED_ROW_HEIGHT)
    row:SetPoint("TOPLEFT", 0, -((rowIndex - 1) * addon.uiMetrics.TRUSTED_ROW_HEIGHT))

    row.bg = row:CreateTexture(nil, "BACKGROUND")
    row.bg:SetAllPoints(true)
    row.bg:SetColorTexture(0, 0, 0, (rowIndex % 2 == 0) and 0.14 or 0.08)

    row.selection = row:CreateTexture(nil, "ARTWORK")
    row.selection:SetAllPoints(true)
    row.selection:SetColorTexture(1.0, 0.82, 0.12, 0.20)
    row.selection:Hide()

    row.syncButton = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    row.syncButton:SetSize(44, 16)
    row.syncButton:SetPoint("RIGHT", -4, 0)
    row.syncButton:SetText("Sync")
    row.syncButton:SetScript("OnClick", function(button)
        local parent = button:GetParent()
        if not parent or not parent.playerName then
            return
        end

        addon.ui.selectedTrustedPlayer = parent.playerName
        if addon.ui.trustedBox then
            addon.ui.trustedBox:SetText(parent.playerName)
            addon.ui.trustedBox:ClearFocus()
        end
        addon:RefreshTrustedPlayersList()
        addon:TriggerTrustedSync(parent.playerName)
    end)

    row.nameText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.nameText:SetPoint("LEFT", 6, 0)
    row.nameText:SetPoint("RIGHT", row.syncButton, "LEFT", -6, 0)
    row.nameText:SetJustifyH("LEFT")

    row:SetScript("OnClick", function(selfRow)
        if not selfRow.playerName then
            return
        end

        addon.ui.selectedTrustedPlayer = selfRow.playerName
        if addon.ui.trustedBox then
            addon.ui.trustedBox:SetText(selfRow.playerName)
            addon.ui.trustedBox:ClearFocus()
        end
        addon:RefreshTrustedPlayersList()
    end)

    self.ui.trustedRows[rowIndex] = row
    return row
end

function addon:RefreshTrustedPlayersList()
    if not self.ui or not self.ui.trustedContent then
        return
    end

    local names = self:GetTrustedDisplayNames()
    local selectedName = self.ui.selectedTrustedPlayer
    local selectedKey = nil

    if selectedName then
        selectedKey = getTrustedNameKey(self, selectedName)
    end

    local visibleCount = 0
    local selectedStillExists = false
    local rowWidth = self.ui.trustedScroll and (self.ui.trustedScroll:GetWidth() or 0) or 0
    rowWidth = math.max(220, math.floor(rowWidth - 18))

    for i = 1, #names do
        local name = names[i]
        visibleCount = visibleCount + 1

        local row = self:GetOrCreateTrustedRow(visibleCount)
        if row then
            row:SetWidth(rowWidth)
            row.playerName = name
            row.nameText:SetText(name)

            local rowKey = getTrustedNameKey(self, name)
            local isSelected = selectedKey and rowKey and selectedKey == rowKey
            if isSelected then
                selectedStillExists = true
                row.selection:Show()
            else
                row.selection:Hide()
            end

            row:Show()
        end
    end

    for i = (visibleCount + 1), #(self.ui.trustedRows or {}) do
        local row = self.ui.trustedRows[i]
        if row then
            row:Hide()
        end
    end

    if selectedKey and not selectedStillExists then
        self.ui.selectedTrustedPlayer = nil
    end

    self.ui.trustedContent:SetWidth(rowWidth)
    self.ui.trustedContent:SetHeight(math.max(1, visibleCount * addon.uiMetrics.TRUSTED_ROW_HEIGHT))

    if self.ui.trustedEmptyText then
        if visibleCount == 0 then
            self.ui.trustedEmptyText:Show()
        else
            self.ui.trustedEmptyText:Hide()
        end
    end
end
