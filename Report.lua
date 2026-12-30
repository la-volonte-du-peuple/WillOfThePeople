local _, addon = ...
local pureRequire = assert(
    addon and addon.Pure and addon.Pure.Require,
    "Report.lua: addon.Pure.Require is required"
)
local pure = pureRequire(addon, "Report.lua")

local TARGET_HELPER_DIALOG = "WOTP_TARGET_HELPER_DIALOG"
local REPORT_RESULT_REVIEW_FRAME = "WOTP_ReportResultReviewFrame"

local reportUnitTokenByAlias = {
    mouseover = "mouseover",
    target = "target",
    focus = "focus",
}

local reportFrameHooked = false
local pendingBlizzardReport = {
    playerName = nil,
    category = nil,
    reportType = nil,
    playerGuid = nil,
    capturedAt = 0,
}

local strtrim = strtrim or function(value)
    local text = tostring(value or "")
    return (text:gsub("^%s+", ""):gsub("%s+$", ""))
end

local strlower = strlower or string.lower

local function clearPendingBlizzardReport()
    pendingBlizzardReport.playerName = nil
    pendingBlizzardReport.category = nil
    pendingBlizzardReport.reportType = nil
    pendingBlizzardReport.playerGuid = nil
    pendingBlizzardReport.capturedAt = 0
end

local function canAccessValue(value)
    return pure.CanAccessValue(value)
end

local function getEnumKeyByValue(enumTable, targetValue)
    return pure.GetEnumKeyByValue(enumTable, targetValue)
end

local function textContainsIgnoreCase(text, needle)
    return pure.TextContainsIgnoreCase(text, needle)
end

local reportTypeDefaultCategoryByKey = {
    CharacterName = "foul",
    Chat = "potty",
    GroupFinderPosting = "service",
    GroupFinderApplicant = "service",
    CraftingOrder = "service",
    Pet = "foul",
    Mail = "foul",
    GroupMember = "ninja",
    RecentAlly = "ninja",
    InWorld = "botter",
}

local function getReportTypeKey(reportType)
    return getEnumKeyByValue(Enum and Enum.ReportType, reportType)
end

local function getReportTypeDefaultCategory(reportType)
    local reportTypeKey = getReportTypeKey(reportType)
    if not reportTypeKey then
        return nil, nil
    end

    return reportTypeDefaultCategoryByKey[reportTypeKey], reportTypeKey
end

local function classifyGameplaySabotageCategory(minorCategory, reportType)
    local defaultCategory, reportTypeKey = getReportTypeDefaultCategory(reportType)

    if textContainsIgnoreCase(reportTypeKey, "disrupt") then
        return "ninja"
    end

    local minorEnums = {
        Enum and Enum.ReportMinorCategory,
        Enum and Enum.ReportPlayerMinorCategory,
        Enum and Enum.ReportSubcategory,
    }

    for i = 1, #minorEnums do
        local enumTable = minorEnums[i]
        local minorKey = getEnumKeyByValue(enumTable, minorCategory)
        if textContainsIgnoreCase(minorKey, "disrupt") then
            return "ninja"
        end
    end

    return defaultCategory or "mafia"
end

local function classifyCategoryFromMajorCategory(majorCategory, minorCategory, reportType)
    local defaultCategory = getReportTypeDefaultCategory(reportType)

    if type(majorCategory) ~= "number" or not Enum or not Enum.ReportMajorCategory then
        return defaultCategory
    end

    local major = Enum.ReportMajorCategory
    if majorCategory == major.InappropriateCommunication then
        return "potty"
    end
    if major.InappropriateName and majorCategory == major.InappropriateName then
        return "foul"
    end
    if majorCategory == major.GameplaySabotage then
        return classifyGameplaySabotageCategory(minorCategory, reportType)
    end
    if majorCategory == major.Cheating then
        return "botter"
    end

    return defaultCategory
end

local function readReportInfoNumber(reportInfo, methodNames)
    if type(reportInfo) ~= "table" then
        return nil
    end

    for i = 1, #methodNames do
        local methodName = methodNames[i]
        if type(reportInfo[methodName]) == "function" then
            local ok, value = pcall(reportInfo[methodName], reportInfo)
            if ok and type(value) == "number" then
                return value
            end
        end
    end

    return nil
end

local function readReportInfoString(reportInfo, methodNames)
    if type(reportInfo) ~= "table" then
        return nil
    end

    for i = 1, #methodNames do
        local methodName = methodNames[i]
        if type(reportInfo[methodName]) == "function" then
            local ok, value = pcall(reportInfo[methodName], reportInfo)
            if ok and type(value) == "string" and value ~= "" then
                return value
            end
        end
    end

    return nil
end

local function definePopup()
    if not StaticPopupDialogs[TARGET_HELPER_DIALOG] then
        StaticPopupDialogs[TARGET_HELPER_DIALOG] = {
            text = "Target helper for %s\n\nAddOns cannot target securely here. Copy and run this command in chat:",
            button1 = OKAY,
            timeout = 0,
            whileDead = true,
            hideOnEscape = true,
            hasEditBox = 1,
            editBoxWidth = 260,
            maxLetters = 128,
            preferredIndex = STATICPOPUP_NUMDIALOGS,
            OnShow = function(self, data)
                if not self.editBox then
                    return
                end

                local payload = data or self.data
                local command = payload and payload.command or nil

                if (not command or command == "") and addon and addon.runtime then
                    command = addon.runtime.lastTargetHelperCommand
                end

                if (not command or command == "") and payload and payload.playerName and payload.playerName ~= "" then
                    command = "/targetexact " .. tostring(payload.playerName)
                end

                command = tostring(command or "")
                self.editBox:SetText(command)
                self.editBox:HighlightText()
                self.editBox:SetFocus()

                if addon and addon.DebugPrint then
                    addon:DebugPrint("Target helper popup text='" .. command .. "'")
                end
            end,
            EditBoxOnEscapePressed = function(self)
                self:ClearFocus()
                self:GetParent():Hide()
            end,
            EditBoxOnEnterPressed = function(self)
                self:HighlightText()
            end,
        }
    end
end

local getCategoryLabel

local reportCategoryOrder = addon.categoryOrder or { "botter", "mafia", "ninja", "service", "potty", "foul" }
local reportCategoryFallbackLabels = {
    botter = "Botter",
    mafia = "Mafia",
    ninja = "Ninja looter",
    service = "Service",
    potty = "Potty-mouth",
    foul = "Foul name",
}

local reportCategoryBitByKey = {}
for i = 1, #reportCategoryOrder do
    local category = reportCategoryOrder[i]
    local bitValue = addon.GetCategoryBit and addon:GetCategoryBit(category) or (2 ^ (i - 1))
    reportCategoryBitByKey[category] = bitValue
end

local function localNormalizeCategory(owner, rawCategory)
    local key = strlower(strtrim(tostring(rawCategory or "")))

    if owner and owner.NormalizeReportCategory then
        local ok, normalized = pcall(owner.NormalizeReportCategory, owner, key)
        if ok and normalized and reportCategoryBitByKey[normalized] then
            return normalized
        end
    end

    if reportCategoryBitByKey[key] then
        return key
    end

    return nil
end

local function normalizeCategoryMaskValue(owner, rawMask, fallbackCategory)
    if owner and owner.NormalizeCategoryMask then
        local ok, value = pcall(owner.NormalizeCategoryMask, owner, rawMask, fallbackCategory)
        if ok and type(value) == "number" and value > 0 then
            return value
        end
    end

    local fallback = localNormalizeCategory(owner, fallbackCategory) or "botter"
    return reportCategoryBitByKey[fallback] or 1
end

local function getCategoriesFromMask(owner, rawMask, fallbackCategory)
    if owner and owner.GetCategoriesFromMask then
        local ok, categories = pcall(owner.GetCategoriesFromMask, owner, rawMask, fallbackCategory)
        if ok and type(categories) == "table" and #categories > 0 then
            return categories
        end
    end

    local fallback = localNormalizeCategory(owner, fallbackCategory) or "botter"
    return { fallback }
end

local function getPrimaryCategoryFromMask(owner, rawMask, fallbackCategory)
    if owner and owner.GetPrimaryCategoryFromMask then
        local ok, category = pcall(owner.GetPrimaryCategoryFromMask, owner, rawMask, fallbackCategory)
        if ok and type(category) == "string" and category ~= "" then
            return category
        end
    end

    local categories = getCategoriesFromMask(owner, rawMask, fallbackCategory)
    if #categories > 0 then
        return categories[1]
    end

    return localNormalizeCategory(owner, fallbackCategory) or "botter"
end

local function categoryMaskContains(owner, rawMask, category)
    if owner and owner.CategoryMaskContains then
        local ok, contains = pcall(owner.CategoryMaskContains, owner, rawMask, category)
        if ok then
            return contains == true
        end
    end

    return false
end

local function formatCategoryMaskSelection(owner, rawMask)
    local categories = getCategoriesFromMask(owner, rawMask, "botter")
    if #categories == 0 then
        return getCategoryLabel(owner, "botter")
    end

    local labels = {}
    for i = 1, #categories do
        labels[i] = getCategoryLabel(owner, categories[i])
    end

    return table.concat(labels, ",")
end

getCategoryLabel = function(self, category)
    if self and self.categoryLabels and self.categoryLabels[category] then
        return self.categoryLabels[category]
    end
    return reportCategoryFallbackLabels[category] or category
end

local function trimOptionalMessage(raw)
    local text = strtrim(raw or "")
    if text == "" then
        return nil
    end
    return text
end

local function buildTemplateMessage(self, category, playerName)
    if self and self.BuildReportMessage then
        local ok, message = pcall(self.BuildReportMessage, self, category, playerName)
        if ok and type(message) == "string" and message ~= "" then
            return message
        end
    end
    return ""
end

function addon:CreateReportResultReviewFrame()
    if self.reportResultReviewFrame then
        return self.reportResultReviewFrame
    end

    local frame = CreateFrame("Frame", REPORT_RESULT_REVIEW_FRAME, UIParent, "BasicFrameTemplateWithInset")
        or CreateFrame("Frame", REPORT_RESULT_REVIEW_FRAME, UIParent)
    if not frame then
        return nil
    end

    frame:SetSize(460, 220)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    frame:Hide()

    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)

    if frame.title then
        frame.title:SetText("Report Completed")
    else
        local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        title:SetPoint("TOP", frame, "TOP", 0, -8)
        title:SetText("Report Completed")
        frame.title = title
    end

    local subjectText = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    subjectText:SetPoint("TOPLEFT", frame, "TOPLEFT", 16, -34)
    subjectText:SetWidth(428)
    subjectText:SetJustifyH("LEFT")
    subjectText:SetText("")
    frame.subjectText = subjectText

    local categoryLabel = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    categoryLabel:SetPoint("TOPLEFT", subjectText, "BOTTOMLEFT", 0, -14)
    categoryLabel:SetText("Categories")

    local categoryDropdown = CreateFrame("Frame", REPORT_RESULT_REVIEW_FRAME .. "CategoryDropdown", frame, "UIDropDownMenuTemplate")
    categoryDropdown:SetPoint("TOPLEFT", categoryLabel, "BOTTOMLEFT", -16, -2)
    categoryDropdown.selectedMask = normalizeCategoryMaskValue(addon, "botter", "botter")

    local function refreshCategoryDropdownText()
        UIDropDownMenu_SetText(categoryDropdown, formatCategoryMaskSelection(addon, categoryDropdown.selectedMask))
    end

    frame.IsCategorySelected = function(reviewFrame, category)
        if not reviewFrame.categoryDropdown then
            return false
        end
        return categoryMaskContains(addon, reviewFrame.categoryDropdown.selectedMask, category)
    end

    frame.GetSelectedCategoryMask = function(reviewFrame)
        local selected = reviewFrame.categoryDropdown and reviewFrame.categoryDropdown.selectedMask or nil
        return normalizeCategoryMaskValue(addon, selected, "botter")
    end

    frame.GetPrimarySelectedCategory = function(reviewFrame, fallbackCategory)
        return getPrimaryCategoryFromMask(addon, reviewFrame:GetSelectedCategoryMask(), fallbackCategory or "botter")
    end

    frame.SetSelectedCategoryMask = function(reviewFrame, rawMask)
        if not reviewFrame.categoryDropdown then
            return
        end

        reviewFrame.categoryDropdown.selectedMask = normalizeCategoryMaskValue(addon, rawMask, "botter")
        refreshCategoryDropdownText()
    end

    local function setDropdownButtonChecked(button, checked)
        if not button then
            return
        end

        if button.Check then
            if checked then
                button.Check:Show()
            else
                button.Check:Hide()
            end
        end

        if button.UnCheck then
            if checked then
                button.UnCheck:Hide()
            else
                button.UnCheck:Show()
            end
        end
    end

    local function refreshReviewCategoryDropdownVisualState()
        local refreshDropdown = _G and _G.UIDropDownMenu_Refresh
        if type(refreshDropdown) == "function" then
            pcall(refreshDropdown, categoryDropdown)
        end

        local refreshAllDropdown = _G and _G.UIDropDownMenu_RefreshAll
        if type(refreshAllDropdown) == "function" then
            pcall(refreshAllDropdown, categoryDropdown)
        end

        local maxButtons = (_G and _G.UIDROPDOWNMENU_MAXBUTTONS) or 32
        for buttonIndex = 1, maxButtons do
            local button = _G and _G["DropDownList1Button" .. buttonIndex]
            if button and button.IsShown and button:IsShown() then
                local value = button.value
                if type(value) == "string" and reportCategoryBitByKey[value] then
                    setDropdownButtonChecked(button, frame:IsCategorySelected(value))
                end
            end
        end
    end

    local function syncReviewCategoryDropdownVisualStateDeferred()
        local function apply()
            frame:SetSelectedCategoryMask(frame:GetSelectedCategoryMask())
            refreshReviewCategoryDropdownVisualState()
        end

        local timerAfter = _G and _G.C_Timer and _G.C_Timer.After
        if type(timerAfter) == "function" then
            timerAfter(0, apply)
        else
            apply()
        end
    end

    UIDropDownMenu_SetWidth(categoryDropdown, 190)
    UIDropDownMenu_Initialize(categoryDropdown, function(_, level)
        if level ~= 1 then
            return
        end

        for i = 1, #reportCategoryOrder do
            local category = reportCategoryOrder[i]
            local info = UIDropDownMenu_CreateInfo()
            info.text = getCategoryLabel(addon, category)
            info.value = category
            info.isNotRadio = true
            info.keepShownOnClick = true
            info.checked = frame:IsCategorySelected(category)
            info.func = function(btn)
                local selectedMask = frame:GetSelectedCategoryMask()
                local toggledCategory = btn and btn.value or category

                local nextMask = 0
                local selectedCount = 0

                for orderIndex = 1, #reportCategoryOrder do
                    local orderCategory = reportCategoryOrder[orderIndex]
                    local bitValue = reportCategoryBitByKey[orderCategory] or 0
                    local isSelected = categoryMaskContains(addon, selectedMask, orderCategory)

                    if orderCategory == toggledCategory then
                        isSelected = not isSelected
                    end

                    if isSelected and bitValue > 0 then
                        selectedCount = selectedCount + 1
                        nextMask = nextMask + bitValue
                    end
                end

                if selectedCount <= 0 then
                    nextMask = selectedMask
                end

                frame:SetSelectedCategoryMask(nextMask)

                if frame.ApplyTemplateMessageForSelected then
                    frame:ApplyTemplateMessageForSelected(true)
                end

                syncReviewCategoryDropdownVisualStateDeferred()
            end

            local tooltipTitle = getCategoryLabel(addon, category)
            local tooltipText = nil
            if addon and addon.GetMainQuickAddCategoryTooltip then
                local _, detail = addon:GetMainQuickAddCategoryTooltip(category)
                tooltipText = detail
            end
            info.tooltipTitle = tooltipTitle
            info.tooltipText = tooltipText
            info.tooltipOnButton = true

            UIDropDownMenu_AddButton(info, level)
        end
    end)
    frame.categoryDropdown = categoryDropdown
    frame:SetSelectedCategoryMask(categoryDropdown.selectedMask)

    local messageLabel = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    messageLabel:SetPoint("TOPLEFT", categoryDropdown, "BOTTOMLEFT", 16, -10)
    messageLabel:SetText("Report message")

    local messageBox = CreateFrame("EditBox", nil, frame, "InputBoxTemplate")
    messageBox:SetAutoFocus(false)
    messageBox:SetSize(390, 22)
    messageBox:SetPoint("TOPLEFT", messageLabel, "BOTTOMLEFT", 0, -4)
    messageBox:SetMaxLetters(200)
    messageBox:SetScript("OnEscapePressed", messageBox.ClearFocus)
    messageBox:SetScript("OnTextChanged", function(_, userInput)
        if userInput then
            frame.messageTouched = true
        end
    end)
    frame.messageBox = messageBox

    frame.ApplyTemplateMessageForSelected = function(reviewFrame, force)
        local payload = reviewFrame.payload
        if not payload then
            return
        end

        local category = reviewFrame:GetPrimarySelectedCategory(payload.defaultCategory)
        local templateMessage = buildTemplateMessage(addon, category, payload.playerName)
        local current = trimOptionalMessage(reviewFrame.messageBox and reviewFrame.messageBox:GetText() or nil) or ""

        local shouldApply = force == true
            or (reviewFrame.messageTouched ~= true)
            or current == ""
            or current == (reviewFrame.lastAutoMessage or "")

        if shouldApply and reviewFrame.messageBox then
            reviewFrame.messageTouched = false
            reviewFrame.messageBox:SetText(templateMessage)
            reviewFrame.messageBox:SetCursorPosition(0)
        end

        reviewFrame.lastAutoMessage = templateMessage
    end

    local okButton = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    okButton:SetSize(88, 22)
    okButton:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -16, 16)
    okButton:SetText("OK")

    local function finalizeFromFrame()
        local payload = frame.payload
        if not payload then
            frame:Hide()
            return
        end

        local selectedCategory = frame:GetPrimarySelectedCategory(payload.defaultCategory)
        local selectedCategoryMask = frame:GetSelectedCategoryMask()
        local message = trimOptionalMessage(frame.messageBox and frame.messageBox:GetText() or nil)

        frame.payload = nil
        frame:Hide()

        addon:FinalizeReportedResultChoice(payload, selectedCategory, message, frame.messageTouched == true, selectedCategoryMask)
    end

    okButton:SetScript("OnClick", function()
        finalizeFromFrame()
    end)

    if frame.CloseButton then
        frame.CloseButton:SetScript("OnClick", function()
            finalizeFromFrame()
        end)
    end

    messageBox:SetScript("OnEnterPressed", function()
        finalizeFromFrame()
    end)

    self.reportResultReviewFrame = frame
    return frame
end

function addon:TryHookReportFrame()
    if reportFrameHooked then
        return true
    end

    local secureHook = _G and _G.hooksecurefunc
    if type(secureHook) ~= "function" then
        self:DebugPrint("hooksecurefunc unavailable; cannot passively capture report context")
        return false
    end

    if not ReportFrame or type(ReportFrame.InitiateReport) ~= "function" then
        self:DebugPrint("ReportFrame.InitiateReport unavailable for passive hook")
        return false
    end

    secureHook(ReportFrame, "InitiateReport", function(_, reportInfo, playerName, playerLocation)
        local capturedName = nil
        local capturedGuid = nil

        if playerName and canAccessValue(playerName) then
            capturedName = tostring(playerName)
        elseif reportInfo and canAccessValue(reportInfo) then
            local nameFromInfo = readReportInfoString(reportInfo, {
                "GetReportTarget",
                "GetPlayerName",
                "GetTargetName",
            })
            if nameFromInfo and canAccessValue(nameFromInfo) then
                capturedName = tostring(nameFromInfo)
            end
        end

        if playerLocation and canAccessValue(playerLocation) and type(playerLocation.GetGUID) == "function" then
            local okGuid, guid = pcall(playerLocation.GetGUID, playerLocation)
            if okGuid and type(guid) == "string" and guid ~= "" and canAccessValue(guid) then
                capturedGuid = guid
            end
        end

        local majorCategory = nil
        local minorCategory = nil
        local reportType = nil
        if reportInfo and canAccessValue(reportInfo) then
            majorCategory = readReportInfoNumber(reportInfo, {
                "GetMajorCategory",
                "GetMajorType",
            })
            minorCategory = readReportInfoNumber(reportInfo, {
                "GetMinorCategory",
                "GetMinorType",
                "GetSubCategory",
                "GetSubType",
            })
            reportType = readReportInfoNumber(reportInfo, {
                "GetReportType",
                "GetType",
            })
        end

        pendingBlizzardReport.playerName = capturedName
        pendingBlizzardReport.category = classifyCategoryFromMajorCategory(majorCategory, minorCategory, reportType)
        pendingBlizzardReport.reportType = reportType
        pendingBlizzardReport.playerGuid = capturedGuid
        pendingBlizzardReport.capturedAt = (time and time()) or 0

        addon:DebugPrint("Captured manual report context player=" .. tostring(capturedName) .. " guid=" .. tostring(capturedGuid) .. " major=" .. tostring(majorCategory) .. " minor=" .. tostring(minorCategory) .. " reportType=" .. tostring(reportType))
    end)

    reportFrameHooked = true
    self:DebugPrint("Hooked ReportFrame.InitiateReport (passive)")
    return true
end

function addon:GetFallbackReportedPlayerName()
    local unitOrder = { "target", "mouseover", "focus" }
    for i = 1, #unitOrder do
        local unit = unitOrder[i]
        local name = self:GetPlayerNameFromUnit(unit)
        if name and canAccessValue(name) then
            return name
        end
    end

    return nil
end

local function normalizeCategoryInput(self, raw)
    local text = strtrim(raw or "")
    if text == "" then
        return nil
    end

    local normalized = text:gsub("%s+", "-")

    if self and self.NormalizeReportCategory then
        local ok, category = pcall(self.NormalizeReportCategory, self, normalized)
        if ok and category then
            return category
        end
    end

    return localNormalizeCategory(self, normalized)
end

local function finalizeReportedResult(self, payload, category, reportMessage, categoryMask)
    if type(payload) ~= "table" then
        return
    end

    local playerName = payload.playerName
    local fallbackCategory = payload.defaultCategory or payload.inferredCategory or "botter"
    local safeMask = normalizeCategoryMaskValue(self, categoryMask, fallbackCategory)
    local safeCategory = normalizeCategoryInput(self, category)
        or getPrimaryCategoryFromMask(self, safeMask, fallbackCategory)

    local note = payload.note or ""
    if reportMessage and reportMessage ~= "" then
        note = reportMessage
    end

    local index = self:AddOrUpdateWatch(playerName, safeCategory, note, "local", {
        categoryMask = safeMask,
    })
    if not index then
        return
    end

    if self.PromoteSourceToLocalByIndex then
        self:PromoteSourceToLocalByIndex(index)
    end

    self:MarkReportedByIndex(index)
    self:BroadcastWatchByIndex(index)

    local selectedText = formatCategoryMaskSelection(self, safeMask)
    self:Print(string.format("Recorded reported player: %s (%s).", tostring(playerName), tostring(selectedText)))
end

function addon:FinalizeReportedResultChoice(payload, selectedCategory, reportMessage, messageWasEdited, selectedCategoryMask)
    if type(payload) ~= "table" or not payload.playerName then
        return
    end

    local fallbackCategory = payload.defaultCategory or payload.inferredCategory or "botter"
    local fallbackMask = payload.defaultCategoryMask or payload.inferredCategoryMask or fallbackCategory

    local categoryMask = normalizeCategoryMaskValue(self, selectedCategoryMask, fallbackMask)
    local category = normalizeCategoryInput(self, selectedCategory)
        or getPrimaryCategoryFromMask(self, categoryMask, fallbackCategory)

    local finalMessage = trimOptionalMessage(reportMessage)

    self.runtime = self.runtime or {}
    self.runtime.preferredReportCategoryByType = self.runtime.preferredReportCategoryByType or {}
    self.runtime.preferredReportCategoryMaskByType = self.runtime.preferredReportCategoryMaskByType or {}
    self.runtime.preferredReportMessageByType = self.runtime.preferredReportMessageByType or {}

    local reportTypeLabel = payload.reportTypeLabel or "?"
    self.runtime.preferredReportCategoryByType[reportTypeLabel] = category
    self.runtime.preferredReportCategoryMaskByType[reportTypeLabel] = categoryMask

    if messageWasEdited == true and finalMessage and finalMessage ~= "" then
        self.runtime.preferredReportMessageByType[reportTypeLabel] = finalMessage
    else
        self.runtime.preferredReportMessageByType[reportTypeLabel] = ""
    end

    finalizeReportedResult(self, payload, category, finalMessage, categoryMask)
end

function addon:ShowReportResultReview(payload)
    if type(payload) ~= "table" or not payload.playerName then
        return false
    end

    local frame = self:CreateReportResultReviewFrame()
    if not frame then
        return false
    end

    self.runtime = self.runtime or {}
    self.runtime.preferredReportCategoryByType = self.runtime.preferredReportCategoryByType or {}
    self.runtime.preferredReportCategoryMaskByType = self.runtime.preferredReportCategoryMaskByType or {}
    self.runtime.preferredReportMessageByType = self.runtime.preferredReportMessageByType or {}

    local reportTypeLabel = payload.reportTypeLabel or "?"
    local preferredCategory = self.runtime.preferredReportCategoryByType[reportTypeLabel]
    local preferredMask = self.runtime.preferredReportCategoryMaskByType[reportTypeLabel]
    if (not preferredMask or preferredMask <= 0) and preferredCategory then
        preferredMask = normalizeCategoryMaskValue(self, preferredCategory, payload.inferredCategory)
    end

    local preferredMessage = self.runtime.preferredReportMessageByType[reportTypeLabel]

    local inferredMask = normalizeCategoryMaskValue(self, payload.inferredCategoryMask or payload.inferredCategory, payload.inferredCategory)
    payload.defaultCategoryMask = normalizeCategoryMaskValue(self, preferredMask, inferredMask)
    payload.defaultCategory = getPrimaryCategoryFromMask(self, payload.defaultCategoryMask, preferredCategory or payload.inferredCategory or "botter")

    local templateMessage = buildTemplateMessage(self, payload.defaultCategory, payload.playerName)
    payload.defaultMessage = (preferredMessage and preferredMessage ~= "") and preferredMessage or templateMessage

    frame.payload = payload
    frame.subjectText:SetText(string.format("%s (Blizzard type: %s)", tostring(payload.playerName or "?"), tostring(reportTypeLabel)))

    frame:SetSelectedCategoryMask(payload.defaultCategoryMask)

    frame.messageTouched = false
    frame.lastAutoMessage = payload.defaultMessage or ""
    frame.messageBox:SetText(payload.defaultMessage or "")
    frame.messageBox:SetCursorPosition(0)
    frame.messageBox:HighlightText()
    frame.messageBox:SetFocus()

    frame:Show()
    return true
end

function addon:REPORT_PLAYER_RESULT(result, reportType)
    local successValue = (Enum and Enum.SendReportResult and Enum.SendReportResult.Success ~= nil)
        and Enum.SendReportResult.Success
        or 0
    local success = result == successValue

    self:DebugPrint("REPORT_PLAYER_RESULT result=" .. tostring(result) .. " reportType=" .. tostring(reportType) .. " success=" .. tostring(success))

    if not success then
        clearPendingBlizzardReport()
        return
    end

    local nowTs = (time and time()) or 0
    local capturedAt = pendingBlizzardReport.capturedAt or 0
    if capturedAt <= 0 or (nowTs > 0 and (nowTs - capturedAt) > 30) then
        self:DebugPrint("REPORT_PLAYER_RESULT success ignored: no recent pending report context")
        clearPendingBlizzardReport()
        return
    end

    local playerName = pendingBlizzardReport.playerName
    if not playerName then
        playerName = self:GetFallbackReportedPlayerName()
    end

    if not playerName or not canAccessValue(playerName) then
        self:DebugPrint("REPORT_PLAYER_RESULT success but no accessible player identity")
        clearPendingBlizzardReport()
        return
    end

    local resolvedReportType = reportType
    if resolvedReportType == nil then
        resolvedReportType = pendingBlizzardReport.reportType
    end

    local reportTypeLabel = getEnumKeyByValue(Enum and Enum.ReportType, resolvedReportType)
        or tostring(resolvedReportType or "?")

    local category = pendingBlizzardReport.category
    local defaultByReportType = getReportTypeDefaultCategory(resolvedReportType)

    if category == nil and defaultByReportType then
        category = defaultByReportType
    end

    if category == "mafia" and textContainsIgnoreCase(reportTypeLabel, "disrupt") then
        category = "ninja"
    end

    if not category then
        category = "botter"
    end

    local inferredCategoryMask = normalizeCategoryMaskValue(self, category, "botter")

    local note = string.format("Manual Blizzard report submitted (type=%s).", tostring(reportTypeLabel))
    local payload = {
        playerName = playerName,
        inferredCategory = category,
        inferredCategoryMask = inferredCategoryMask,
        reportTypeLabel = reportTypeLabel,
        note = note,
    }

    clearPendingBlizzardReport()

    local shown = self:ShowReportResultReview(payload)
    if not shown then
        self:FinalizeReportedResultChoice(payload, payload.inferredCategory, nil, false, payload.inferredCategoryMask)
    end
end

function addon:InitReport()
    self.targetHelperDialog = TARGET_HELPER_DIALOG
    definePopup()
    self:TryHookReportFrame()
end

function addon.GetPlayerNameFromUnit(self, unitToken)
    if self and self.GetUnitPlayerName then
        local fullName = self:GetUnitPlayerName(unitToken)
        if fullName and fullName ~= "" then
            return fullName
        end
    end

    if not unitToken or unitToken == "" then
        return nil
    end

    if not UnitExists(unitToken) or not UnitIsPlayer(unitToken) or UnitIsUnit(unitToken, "player") then
        return nil
    end

    local name, realm = UnitName(unitToken)
    if not name or name == "" then
        return nil
    end

    local separator = "-"
    if self and self.GetSecondaryNameSeparator then
        separator = self:GetSecondaryNameSeparator()
    elseif _G and type(_G.GetBuildInfo) == "function" then
        local ok, _, _, _, interfaceNumber = pcall(_G.GetBuildInfo)
        if ok then
            local n = tonumber(interfaceNumber)
            if n and n <= 20000 then
                separator = " "
            end
        end
    end

    if realm and realm ~= "" then
        return name .. separator .. realm
    end

    return name
end

function addon:ResolveReportPlayer(rawSpecifier)
    local spec = strtrim(rawSpecifier or "")

    if spec ~= "" then
        if spec:sub(1, 1) == "@" then
            local aliasOrName = spec:sub(2)
            local aliasKey = strlower(aliasOrName)
            local unitToken = reportUnitTokenByAlias[aliasKey]

            if unitToken then
                local unitName = self:GetPlayerNameFromUnit(unitToken)
                if unitName then
                    return unitName, nil, { unitToken = unitToken }
                end
                return nil, string.format("No valid player at @%s.", aliasKey), nil
            end

            spec = aliasOrName
        end

        spec = strtrim(spec)
        if spec == "" then
            return nil, "Missing player specifier after @", nil
        end

        spec = spec:gsub("%s+", " ")
        spec = spec:gsub("%s*%-%s*", "-")

        local pretty, key = self:NormalizeName(spec)
        if not key then
            return nil, "Invalid player name.", nil
        end

        local base, realm = spec:match("^([^-]+)%-(.+)$")
        if base and realm and realm ~= "" then
            local prettyBase = base:sub(1, 1):upper() .. base:sub(2)
            return prettyBase .. "-" .. realm, nil, { unitToken = nil }
        end

        return pretty, nil, { unitToken = nil }
    end

    local targetName = self:GetPlayerNameFromUnit("target")
    if targetName then
        return targetName, nil, { unitToken = "target" }
    end

    return nil, "No player specified. Use @mouseover/@target/@focus, @Player, Player-Realm, or target a player first.", nil
end

function addon:ShowTargetHelper(playerName)
    local dialogName = self.targetHelperDialog or TARGET_HELPER_DIALOG
    local command = "/targetexact " .. tostring(playerName)
    self:DebugPrint("Opening target helper popup for " .. tostring(playerName) .. " command='" .. tostring(command) .. "'")

    self.runtime = self.runtime or {}
    self.runtime.lastTargetHelperCommand = command
    self.runtime.lastTargetHelperPlayerName = playerName

    local payload = {
        command = command,
        playerName = playerName,
    }

    local dialog = StaticPopup_Show(dialogName, playerName, nil, payload)
    if dialog and dialog.editBox then
        dialog.editBox:SetText(command)
        dialog.editBox:HighlightText()
        dialog.editBox:SetFocus()
    end
end

function addon:AddWatchOnly(rawName, category, note, categoryMask)
    local playerName, resolveErr = self:ResolveReportPlayer(rawName)
    if not playerName then
        self:Print(resolveErr or "No player specified.")
        return nil
    end

    local fallbackCategory = normalizeCategoryInput(self, category) or "botter"
    local safeMask = normalizeCategoryMaskValue(self, categoryMask or category, fallbackCategory)
    local safeCategory = normalizeCategoryInput(self, category)
        or getPrimaryCategoryFromMask(self, safeMask, fallbackCategory)

    local index = self:AddOrUpdateWatch(playerName, safeCategory, note or "", "local", {
        categoryMask = safeMask,
    })
    if not index then
        self:Print("Could not add that player to the watchlist.")
        return nil
    end

    self:BroadcastWatchByIndex(index)
    self:RefreshAlertState()

    self:Print(string.format("Added to watchlist: %s (%s).", tostring(playerName), tostring(formatCategoryMaskSelection(self, safeMask))))
    return index
end

function addon:TargetWatchPlayer(rawName)
    local playerName, resolveErr = self:ResolveReportPlayer(rawName)
    if not playerName then
        self:Print(resolveErr or "No player specified.")
        return false
    end

    if self.ui and self.ui.nameBox and self.ui.nameBox.SetText then
        self.ui.nameBox:SetText(playerName)
        if self.ui.nameBox.HighlightText then
            self.ui.nameBox:HighlightText()
        end
    end

    self:ShowTargetHelper(playerName)
    self:Print("Target command prepared. Copy /target from popup, run it, then right-click -> Report Player.")
    return true
end
