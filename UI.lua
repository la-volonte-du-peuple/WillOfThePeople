local _, addon = ...

local MAIN_MIN_WIDTH = 560
local MAIN_MIN_HEIGHT = 340
local MAIN_MAX_WIDTH = 980
local MAIN_MAX_HEIGHT = 760

addon.uiCategoryLabels = addon.uiCategoryLabels or {
    botter = "Botter",
    mafia = "Mafia",
    ninja = "Ninja",
    service = "Service",
    potty = "Potty-mouth",
    foul = "Foul",
}

local UI_CATEGORY_LABELS = addon.uiCategoryLabels

local QUICK_ADD_CATEGORY_ORDER = { "botter", "mafia", "ninja", "service", "potty", "foul" }

local QUICK_ADD_CATEGORY_TOOLTIP = {
    botter = "Automation or scripting\nCategory: Cheating > Botting",
    mafia = "Market sabotage / coercive price-fixing\nCategory: Gameplay Sabotage > Disruption",
    ninja = "Ninja-looting\nCategory: Gameplay Sabotage > Disruption",
    service = "Service-selling / advertisement spam\nCategory: Inappropriate Communication > Advertisement",
    potty = "Inappropriate / abusive language\nCategory: Inappropriate Communication > Text-Chat",
    foul = "Inappropriate name\nCategory: Inappropriate Name",
}

local function createCheckbox(parent, label, onClick)
    local box = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")

    local labelText = box.text
    if not labelText then
        local boxName = box:GetName()
        if boxName then
            labelText = _G[boxName .. "Text"]
        end
    end

    if not labelText then
        labelText = box:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
        labelText:SetPoint("LEFT", box, "RIGHT", 2, 1)
        box.text = labelText
    end

    labelText:SetText(label)
    box:SetScript("OnClick", onClick)
    return box
end

local function safeCreateFrame(frameType, name, parent, template)
    if template then
        local ok, frame = pcall(CreateFrame, frameType, name, parent, template)
        if ok and frame then
            return frame
        end
    end

    local ok, frame = pcall(CreateFrame, frameType, name, parent)
    if ok and frame then
        return frame
    end

    return nil
end

addon.SafeCreateFrame = safeCreateFrame

local function tintFrameBorder(frame)
    local br, bg, bb = 0.62, 0.45, 0.22

    if frame and frame.NineSlice then
        local keys = {
            "TopEdge",
            "BottomEdge",
            "LeftEdge",
            "RightEdge",
            "TopLeftCorner",
            "TopRightCorner",
            "BottomLeftCorner",
            "BottomRightCorner",
        }

        for i = 1, #keys do
            local piece = frame.NineSlice[keys[i]]
            if piece and piece.SetVertexColor then
                piece:SetVertexColor(br, bg, bb)
            end
        end
    end

    if not frame.wotpOuterBorder then
        local top = frame:CreateTexture(nil, "OVERLAY")
        top:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -1)
        top:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -1, -1)
        top:SetHeight(1)

        local bottom = frame:CreateTexture(nil, "OVERLAY")
        bottom:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 1, 1)
        bottom:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -1, 1)
        bottom:SetHeight(1)

        local left = frame:CreateTexture(nil, "OVERLAY")
        left:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -1)
        left:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 1, 1)
        left:SetWidth(1)

        local right = frame:CreateTexture(nil, "OVERLAY")
        right:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -1, -1)
        right:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -1, 1)
        right:SetWidth(1)

        frame.wotpOuterBorder = {
            top = top,
            bottom = bottom,
            left = left,
            right = right,
        }
    end

    if frame.wotpOuterBorder then
        frame.wotpOuterBorder.top:SetColorTexture(br, bg, bb, 0.95)
        frame.wotpOuterBorder.bottom:SetColorTexture(br, bg, bb, 0.95)
        frame.wotpOuterBorder.left:SetColorTexture(br, bg, bb, 0.95)
        frame.wotpOuterBorder.right:SetColorTexture(br, bg, bb, 0.95)
    end
end

local function createWindowFrame(name, parent, width, height)
    local frame = safeCreateFrame("Frame", name, parent, "BasicFrameTemplateWithInset")
        or safeCreateFrame("Frame", name, parent, "UIPanelDialogTemplate")
        or safeCreateFrame("Frame", name, parent, nil)

    if not frame then
        return nil
    end

    frame:SetSize(width, height)
    tintFrameBorder(frame)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:Hide()

    if frame.title then
        frame.title:SetText("")
        frame.title:Hide()
    end

    if frame.CloseButton then
        frame.CloseButton:SetScale(0.78)
        frame.CloseButton:ClearAllPoints()
        frame.CloseButton:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -1, 0)
    else
        local close = safeCreateFrame("Button", nil, frame, "UIPanelCloseButton")
        if close then
            close:SetScale(0.78)
            close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -1, 0)
            frame.CloseButton = close
        end
    end

    frame:SetResizable(true)
    if frame.SetMinResize then
        frame:SetMinResize(MAIN_MIN_WIDTH, MAIN_MIN_HEIGHT)
    end
    if frame.SetMaxResize then
        frame:SetMaxResize(MAIN_MAX_WIDTH, MAIN_MAX_HEIGHT)
    end

    local resize = safeCreateFrame("Button", nil, frame, "UIPanelResizeButton")
    if resize then
        resize:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -4, 4)
        resize:SetScript("OnMouseDown", function()
            frame:StartSizing("BOTTOMRIGHT")
        end)
        resize:SetScript("OnMouseUp", function()
            frame:StopMovingOrSizing()
        end)
        frame.resizeButton = resize
    end

    return frame
end

local function setButtonTextColor(button, r, g, b)
    if not button or not button.GetFontString then
        return
    end

    local fs = button:GetFontString()
    if fs then
        fs:SetTextColor(r, g, b)
    end
end

local function forceSingleLine(fs)
    if not fs then
        return
    end

    if fs.SetWordWrap then
        fs:SetWordWrap(false)
    end

    if fs.SetMaxLines then
        fs:SetMaxLines(1)
    end
end

addon.ForceSingleLine = forceSingleLine

local function normalizeTrustedName(owner, rawName)
    if owner and owner.NormalizeName then
        local pretty, key = owner:NormalizeName(rawName)
        if key then
            return pretty, key
        end
    end

    local pretty = tostring(rawName or "")
    pretty = pretty:gsub("^%s+", ""):gsub("%s+$", "")
    if pretty == "" then
        return nil, nil
    end

    return pretty, pretty:lower()
end

addon.NormalizeTrustedName = normalizeTrustedName

local function updateMainTabButtons(self)
    if not self.ui or not self.ui.mainTabButtons then
        return
    end

    local activeTab = self.ui.activeMainTab or "main"
    for key, button in pairs(self.ui.mainTabButtons) do
        local isActive = key == activeTab

        if button.SetAlpha then
            button:SetAlpha(isActive and 1.0 or 0.96)
        end

        if button.wotpTabBG then
            if isActive then
                button.wotpTabBG:SetColorTexture(0.22, 0.18, 0.12, 0.96)
            else
                button.wotpTabBG:SetColorTexture(0.16, 0.14, 0.10, 0.94)
            end
        end

        if button.wotpTabBorderTop then
            local br, bg, bb, ba = 0.52, 0.40, 0.23, 0.95
            button.wotpTabBorderTop:SetColorTexture(br, bg, bb, ba)
            button.wotpTabBorderBottom:SetColorTexture(br, bg, bb, ba)
            button.wotpTabBorderLeft:SetColorTexture(br, bg, bb, ba)
            button.wotpTabBorderRight:SetColorTexture(br, bg, bb, ba)
        end

        if isActive then
            setButtonTextColor(button, 1.0, 0.82, 0.12)
        else
            setButtonTextColor(button, 0.94, 0.92, 0.86)
        end
    end
end

function addon:SetMainTab(tab)
    if not self.ui or not self.ui.mainFrame then
        return
    end

    local target = (tab == "all") and "all" or "main"
    self.ui.activeMainTab = target

    if self.ui.mainPanel then
        if target == "main" then
            self.ui.mainPanel:Show()
        else
            self.ui.mainPanel:Hide()
        end
    end

    if self.ui.allPanel then
        if target == "all" then
            self.ui.allPanel:Show()
        else
            self.ui.allPanel:Hide()
        end
    end

    updateMainTabButtons(self)
    self:RefreshUI()
end

function addon:SetWatchSort(sortKey)
    self.ui = self.ui or {}

    local current = self.ui.watchSortKey or "seen"
    if current == sortKey then
        self.ui.watchSortAsc = self.ui.watchSortAsc ~= true
    else
        self.ui.watchSortKey = sortKey
        if sortKey == "seen" then
            self.ui.watchSortAsc = false
        else
            self.ui.watchSortAsc = true
        end
    end

    self:RefreshUI()
end

function addon:SetAllSort(sortKey)
    self.ui = self.ui or {}

    local current = self.ui.allSortKey or "reportAt"
    if current == sortKey then
        self.ui.allSortAsc = self.ui.allSortAsc == false
    else
        self.ui.allSortKey = sortKey
        if sortKey == "reportAt" or sortKey == "reportCount" then
            self.ui.allSortAsc = false
        else
            self.ui.allSortAsc = true
        end
    end

    self:RefreshUI()
end

local function supportsUIDropdownAPI()
    return UIDropDownMenu_SetWidth
        and UIDropDownMenu_Initialize
        and UIDropDownMenu_CreateInfo
        and UIDropDownMenu_AddButton
        and UIDropDownMenu_SetSelectedValue
        and UIDropDownMenu_SetText
end

function addon:GetMainQuickAddCategoryOrder()
    if type(self.categoryOrder) == "table" and #self.categoryOrder > 0 then
        return self.categoryOrder
    end

    return QUICK_ADD_CATEGORY_ORDER
end

function addon:GetMainQuickAddCategoryLabel(category)
    local labels = self.categoryLabels or {}
    return labels[category] or UI_CATEGORY_LABELS[category] or tostring(category or "botter")
end

local function getMainQuickAddFallbackCategory(owner)
    local order = owner:GetMainQuickAddCategoryOrder()
    return order[1] or "botter"
end

function addon:GetMainQuickAddSelectionLabel(rawMask)
    local fallback = getMainQuickAddFallbackCategory(self)
    local categories = nil

    if self.GetCategoriesFromMask then
        categories = self:GetCategoriesFromMask(rawMask or self:GetMainQuickAddCategoryMask(), fallback)
    end

    categories = categories or { fallback }

    local labels = {}
    for i = 1, #categories do
        labels[#labels + 1] = self:GetMainQuickAddCategoryLabel(categories[i])
    end

    return table.concat(labels, ",")
end

function addon:GetMainQuickAddCategoryTooltip(category)
    local selected = category or self:GetMainQuickAddCategory()
    local title = self:GetMainQuickAddCategoryLabel(selected)
    local detail = QUICK_ADD_CATEGORY_TOOLTIP[selected]

    if not detail then
        detail = "Use this category to label why the player is being added to your watchlist."
    end

    return title, detail
end

function addon:GetMainQuickAddCategoryMask()
    self.ui = self.ui or {}

    local fallback = getMainQuickAddFallbackCategory(self)
    local raw = self.ui.mainQuickAddCategoryMask
    if raw == nil and self.ui.mainQuickAddCategory then
        raw = self.ui.mainQuickAddCategory
    end

    if self.NormalizeCategoryMask then
        return self:NormalizeCategoryMask(raw, fallback)
    end

    return raw or 1
end

function addon:GetMainQuickAddSelectedCategories()
    local fallback = getMainQuickAddFallbackCategory(self)

    if self.GetCategoriesFromMask then
        return self:GetCategoriesFromMask(self:GetMainQuickAddCategoryMask(), fallback)
    end

    return { self:GetMainQuickAddCategory() }
end

function addon:GetMainQuickAddCategory()
    local fallback = getMainQuickAddFallbackCategory(self)

    if self.GetPrimaryCategoryFromMask then
        return self:GetPrimaryCategoryFromMask(self:GetMainQuickAddCategoryMask(), fallback)
    end

    return fallback
end

function addon:IsMainQuickAddCategorySelected(category)
    if self.CategoryMaskContains then
        return self:CategoryMaskContains(self:GetMainQuickAddCategoryMask(), category)
    end

    return self:GetMainQuickAddCategory() == category
end

function addon:ApplyMainQuickAddCategoryToControls(rawMask)
    if not self.ui then
        return
    end

    local fallback = getMainQuickAddFallbackCategory(self)
    local mask = self.NormalizeCategoryMask and self:NormalizeCategoryMask(rawMask, fallback) or rawMask
    if mask == nil then
        mask = self:GetMainQuickAddCategoryMask()
    end

    local primary = self.GetPrimaryCategoryFromMask and self:GetPrimaryCategoryFromMask(mask, fallback) or fallback
    local label = self:GetMainQuickAddSelectionLabel(mask)

    self.ui.mainQuickAddCategoryMask = mask
    self.ui.mainQuickAddCategory = primary

    if self.ui.mainQuickCategoryDropdown and supportsUIDropdownAPI() then
        self.ui.mainQuickCategoryDropdown.selectedMask = mask
        UIDropDownMenu_SetText(self.ui.mainQuickCategoryDropdown, label)
    end

    if self.ui.mainQuickCategoryFallbackButton and self.ui.mainQuickCategoryFallbackButton.SetText then
        self.ui.mainQuickCategoryFallbackButton:SetText(label)
    end
end

function addon:SetMainQuickAddCategoryMask(rawMask)
    self.ui = self.ui or {}

    local fallback = getMainQuickAddFallbackCategory(self)
    local mask = self.NormalizeCategoryMask and self:NormalizeCategoryMask(rawMask, fallback) or rawMask
    self:ApplyMainQuickAddCategoryToControls(mask)
    return self.ui.mainQuickAddCategoryMask
end

function addon:SetMainQuickAddCategory(category)
    self:SetMainQuickAddCategoryMask(category)
    return self:GetMainQuickAddCategory()
end

function addon:ToggleMainQuickAddCategory(category)
    local order = self:GetMainQuickAddCategoryOrder()

    local isValid = false
    for i = 1, #order do
        if order[i] == category then
            isValid = true
            break
        end
    end
    if not isValid then
        return self:GetMainQuickAddCategoryMask()
    end

    local currentMask = self:GetMainQuickAddCategoryMask()
    local nextMask = 0
    local selectedCount = 0

    for i = 1, #order do
        local candidate = order[i]
        local isSelected = self:IsMainQuickAddCategorySelected(candidate)
        if candidate == category then
            isSelected = not isSelected
        end

        if isSelected then
            local bitValue = self.GetCategoryBit and self:GetCategoryBit(candidate) or nil
            if bitValue and bitValue > 0 then
                nextMask = nextMask + bitValue
                selectedCount = selectedCount + 1
            end
        end
    end

    if selectedCount <= 0 then
        nextMask = currentMask
    end

    return self:SetMainQuickAddCategoryMask(nextMask)
end

function addon:CycleMainQuickAddCategory()
    local order = self:GetMainQuickAddCategoryOrder()
    if #order == 0 then
        return "botter"
    end

    local current = self:GetMainQuickAddCategory()
    local currentIndex = 1
    for i = 1, #order do
        if order[i] == current then
            currentIndex = i
            break
        end
    end

    local nextIndex = currentIndex + 1
    if nextIndex > #order then
        nextIndex = 1
    end

    return self:SetMainQuickAddCategory(order[nextIndex])
end

function addon:ToggleMainWindow()
    self.ui = self.ui or {}

    if not self.ui.mainFrame then
        self:CreateMainWindow()
    end

    if not self.ui.mainFrame then
        return
    end

    if self.ui.mainFrame:IsShown() then
        self.ui.mainFrame:Hide()
    else
        self.ui.mainFrame:Show()
        self:SetMainTab(self.ui.activeMainTab or "main")
        self:RefreshUI()
    end
end

function addon:OpenOptionsPanel()
    self.ui = self.ui or {}

    if not self.ui.optionsPanel then
        self:CreateOptionsPanel()
    end

    if Settings and Settings.OpenToCategory and self.ui.optionsCategory then
        local category = self.ui.optionsCategory
        local id = category.GetID and category:GetID() or category

        self:DebugPrint("Trying Settings.OpenToCategory")
        local ok, err = pcall(Settings.OpenToCategory, id)
        if not ok then
            self:DebugPrint("Settings.OpenToCategory(id) failed: " .. tostring(err))
            local ok2, err2 = pcall(Settings.OpenToCategory, category)
            if not ok2 then
                self:DebugPrint("Settings.OpenToCategory(category) failed: " .. tostring(err2))
            end
        end
        return
    end

    if InterfaceOptionsFrame_OpenToCategory and self.ui.optionsPanel then
        self:DebugPrint("Trying InterfaceOptionsFrame_OpenToCategory")
        local ok, err = pcall(InterfaceOptionsFrame_OpenToCategory, self.ui.optionsPanel)
        if not ok then
            self:DebugPrint("InterfaceOptionsFrame_OpenToCategory(1) failed: " .. tostring(err))
            return
        end

        local ok2, err2 = pcall(InterfaceOptionsFrame_OpenToCategory, self.ui.optionsPanel)
        if not ok2 then
            self:DebugPrint("InterfaceOptionsFrame_OpenToCategory(2) failed: " .. tostring(err2))
        end
    end
end

local function createMainHeaderTab(frame, label, tabKey, leftAnchor)
    local button = safeCreateFrame("Button", nil, frame, nil)
    if not button then
        return nil
    end

    button:SetSize(72, 20)
    button:SetText(label)

    if leftAnchor then
        button:SetPoint("LEFT", leftAnchor, "RIGHT", 2, 0)
    else
        button:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -1)
    end

    local bg = button:CreateTexture(nil, "BACKGROUND")
    bg:SetPoint("TOPLEFT", 1, -1)
    bg:SetPoint("BOTTOMRIGHT", -1, 1)
    button.wotpTabBG = bg

    local borderTop = button:CreateTexture(nil, "BORDER")
    borderTop:SetPoint("TOPLEFT")
    borderTop:SetPoint("TOPRIGHT")
    borderTop:SetHeight(1)

    local borderBottom = button:CreateTexture(nil, "BORDER")
    borderBottom:SetPoint("BOTTOMLEFT")
    borderBottom:SetPoint("BOTTOMRIGHT")
    borderBottom:SetHeight(1)

    local borderLeft = button:CreateTexture(nil, "BORDER")
    borderLeft:SetPoint("TOPLEFT")
    borderLeft:SetPoint("BOTTOMLEFT")
    borderLeft:SetWidth(1)

    local borderRight = button:CreateTexture(nil, "BORDER")
    borderRight:SetPoint("TOPRIGHT")
    borderRight:SetPoint("BOTTOMRIGHT")
    borderRight:SetWidth(1)

    button.wotpTabBorderTop = borderTop
    button.wotpTabBorderBottom = borderBottom
    button.wotpTabBorderLeft = borderLeft
    button.wotpTabBorderRight = borderRight

    if button.SetNormalFontObject then
        button:SetNormalFontObject("GameFontNormalSmall")
    end

    local fs = button.GetFontString and button:GetFontString()
    if fs then
        fs:ClearAllPoints()
        fs:SetPoint("CENTER", button, "CENTER", 0, 0)
    end

    button.tabKey = tabKey
    button:SetScript("OnClick", function(selfButton)
        addon:SetMainTab(selfButton.tabKey)
    end)

    return button
end

local function createTemplateEditor(parent, labelText, category, anchorFrame, yOffset)
    local label = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    if anchorFrame then
        label:SetPoint("TOPLEFT", anchorFrame, "BOTTOMLEFT", 0, yOffset or -18)
    else
        label:SetPoint("TOPLEFT", 16, yOffset or -200)
    end
    label:SetText(labelText)

    local box = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    box:SetAutoFocus(false)
    box:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, -2)
    box:SetPoint("RIGHT", parent, "RIGHT", -24, 0)
    box:SetHeight(20)
    box.category = category

    box:SetScript("OnEscapePressed", box.ClearFocus)
    box:SetScript("OnEnterPressed", function(editBox)
        addon:SetTemplate(editBox.category, editBox:GetText())
        editBox:ClearFocus()
    end)
    box:SetScript("OnEditFocusLost", function(editBox)
        addon:SetTemplate(editBox.category, editBox:GetText())
    end)
    box:SetScript("OnTextChanged", function(editBox, userInput)
        if userInput then
            addon:SetTemplate(editBox.category, editBox:GetText())
        end
    end)

    return box
end

function addon:CreateMainWindow()
    if self.ui and self.ui.mainFrame then
        return
    end

    self.ui = self.ui or {}

    local frame = createWindowFrame("WOTP_MainFrame", UIParent, 620, 420)
    if not frame then
        return
    end
    frame:SetPoint("CENTER")
    self.ui.mainFrame = frame

    local headerTint = frame:CreateTexture(nil, "ARTWORK")
    headerTint:SetColorTexture(0.24, 0.17, 0.09, 0.92)
    headerTint:SetPoint("TOPLEFT", frame, "TOPLEFT", 4, -4)
    headerTint:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -4, -4)
    headerTint:SetHeight(22)
    self.ui.headerTint = headerTint

    local tabMain = createMainHeaderTab(frame, "Main", "main", nil)
    local tabAll = createMainHeaderTab(frame, "Watchlist", "all", tabMain)
    self.ui.mainTabButtons = {
        main = tabMain,
        all = tabAll,
    }

    local mainPanel = CreateFrame("Frame", nil, frame)
    mainPanel:SetPoint("TOPLEFT", frame, "TOPLEFT", 10, -34)
    mainPanel:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -10, 10)
    self.ui.mainPanel = mainPanel

    local allPanel = CreateFrame("Frame", nil, frame)
    allPanel:SetPoint("TOPLEFT", frame, "TOPLEFT", 10, -34)
    allPanel:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -10, 10)
    allPanel:Hide()
    self.ui.allPanel = allPanel

    -- Main tab controls
    local nameBox = CreateFrame("EditBox", nil, mainPanel, "InputBoxTemplate")
    nameBox:SetSize(260, 20)
    nameBox:SetPoint("TOPLEFT", mainPanel, "TOPLEFT", 6, -2)
    nameBox:SetAutoFocus(false)
    nameBox:SetScript("OnEscapePressed", nameBox.ClearFocus)
    nameBox:SetScript("OnTextChanged", function(_, userInput)
        if userInput then
            addon:RefreshUI()
        end
    end)
    self.ui.nameBox = nameBox

    local function setButtonTooltip(button, title, detail)
        button:SetScript("OnEnter", function(selfButton)
            if not GameTooltip then
                return
            end

            GameTooltip:SetOwner(selfButton, "ANCHOR_LEFT")
            GameTooltip:SetText(title)
            if detail and detail ~= "" then
                GameTooltip:AddLine(detail, 0.85, 0.85, 0.85, true)
            end
            GameTooltip:Show()
        end)

        button:SetScript("OnLeave", function()
            if GameTooltip then
                GameTooltip:Hide()
            end
        end)
    end

    local function showMainQuickCategoryTooltip(anchorFrame)
        if not GameTooltip then
            return
        end

        local selected = addon:GetMainQuickAddSelectedCategories()
        local summary = addon:GetMainQuickAddSelectionLabel()

        GameTooltip:SetOwner(anchorFrame, "ANCHOR_RIGHT")
        GameTooltip:SetText("Categories")
        GameTooltip:AddLine("Selected: " .. tostring(summary), 0.95, 0.95, 0.90, true)

        if #selected == 1 then
            local _, detail = addon:GetMainQuickAddCategoryTooltip(selected[1])
            if detail and detail ~= "" then
                GameTooltip:AddLine(detail, 0.85, 0.85, 0.85, true)
            end
        else
            GameTooltip:AddLine("Multiple categories selected. Hover dropdown options for details.", 0.85, 0.85, 0.85, true)
        end

        GameTooltip:Show()
    end

    local function hideMainQuickCategoryTooltip()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end

    local addButton = CreateFrame("Button", nil, mainPanel, "UIPanelButtonTemplate")
    addButton:SetSize(48, 20)
    addButton:SetPoint("TOPRIGHT", mainPanel, "TOPRIGHT", -6, -2)
    addButton:SetText("Add")
    addButton:SetScript("OnClick", function()
        addon:AddWatchOnly(nameBox:GetText(), addon:GetMainQuickAddCategory(), nil, addon:GetMainQuickAddCategoryMask())
    end)
    setButtonTooltip(addButton, "Add to watchlist", "Adds the typed name (or current target if blank) to the watchlist using the selected category. This does not mark the player as reported.")
    self.ui.mainQuickAddButton = addButton

    local rightAnchor

    if supportsUIDropdownAPI() then
        local categoryDropdown = CreateFrame("Frame", "WOTP_MainQuickCategoryDropdown", mainPanel, "UIDropDownMenuTemplate")
        categoryDropdown:SetPoint("RIGHT", addButton, "LEFT", 2, -1)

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

        local function refreshMainQuickDropdownVisualState()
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
                    if value then
                        setDropdownButtonChecked(button, addon:IsMainQuickAddCategorySelected(value))
                    end
                end
            end
        end

        local function syncMainQuickDropdownVisualStateDeferred()
            local function apply()
                addon:ApplyMainQuickAddCategoryToControls(addon:GetMainQuickAddCategoryMask())
                refreshMainQuickDropdownVisualState()
            end

            local timerAfter = _G and _G.C_Timer and _G.C_Timer.After
            if type(timerAfter) == "function" then
                timerAfter(0, apply)
            else
                apply()
            end
        end

        UIDropDownMenu_SetWidth(categoryDropdown, 124)
        UIDropDownMenu_Initialize(categoryDropdown, function(_, level)
            if level ~= 1 then
                return
            end

            local order = addon:GetMainQuickAddCategoryOrder()
            for i = 1, #order do
                local category = order[i]
                local info = UIDropDownMenu_CreateInfo()
                info.text = addon:GetMainQuickAddCategoryLabel(category)
                info.value = category
                info.isNotRadio = true
                info.keepShownOnClick = true
                info.checked = addon:IsMainQuickAddCategorySelected(category)
                info.func = function(btn)
                    local value = btn and btn.value or category
                    addon:ToggleMainQuickAddCategory(value)
                    syncMainQuickDropdownVisualStateDeferred()
                end

                local tooltipTitle, tooltipText = addon:GetMainQuickAddCategoryTooltip(category)
                info.tooltipTitle = tooltipTitle
                info.tooltipText = tooltipText
                info.tooltipOnButton = true

                UIDropDownMenu_AddButton(info, level)
            end
        end)

        categoryDropdown:SetScript("OnEnter", function(selfDropdown)
            showMainQuickCategoryTooltip(selfDropdown)
        end)
        categoryDropdown:SetScript("OnLeave", hideMainQuickCategoryTooltip)

        local dropdownButton = _G["WOTP_MainQuickCategoryDropdownButton"]
        if dropdownButton then
            dropdownButton:SetScript("OnEnter", function(selfButton)
                showMainQuickCategoryTooltip(selfButton)
            end)
            dropdownButton:SetScript("OnLeave", hideMainQuickCategoryTooltip)
        end

        self.ui.mainQuickCategoryDropdown = categoryDropdown
        rightAnchor = categoryDropdown
    else
        local fallbackCategoryButton = CreateFrame("Button", nil, mainPanel, "UIPanelButtonTemplate")
        fallbackCategoryButton:SetSize(124, 20)
        fallbackCategoryButton:SetPoint("RIGHT", addButton, "LEFT", -6, 0)
        fallbackCategoryButton:SetScript("OnClick", function()
            addon:CycleMainQuickAddCategory()
        end)
        fallbackCategoryButton:SetScript("OnEnter", function(selfButton)
            showMainQuickCategoryTooltip(selfButton)
            if GameTooltip then
                GameTooltip:AddLine("Click to cycle a single category when dropdown menus are unavailable.", 0.85, 0.85, 0.85, true)
                GameTooltip:Show()
            end
        end)
        fallbackCategoryButton:SetScript("OnLeave", hideMainQuickCategoryTooltip)

        self.ui.mainQuickCategoryFallbackButton = fallbackCategoryButton
        rightAnchor = fallbackCategoryButton
    end

    local function addCurrentNameFromInput()
        addon:AddWatchOnly(nameBox:GetText(), addon:GetMainQuickAddCategory(), nil, addon:GetMainQuickAddCategoryMask())
    end

    nameBox:SetScript("OnEnterPressed", function(editBox)
        addCurrentNameFromInput()
        editBox:ClearFocus()
    end)
    nameBox:SetPoint("RIGHT", rightAnchor, "LEFT", -6, 0)

    addon:SetMainQuickAddCategoryMask(addon:GetMainQuickAddCategoryMask())

    local listHeader = mainPanel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    listHeader:SetPoint("TOPLEFT", 6, -30)
    listHeader:SetText("Nearby")

    local col1 = mainPanel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    col1:SetPoint("TOPLEFT", listHeader, "BOTTOMLEFT", 2, -4)
    col1:SetText("Name")

    local col2 = mainPanel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    col2:SetPoint("LEFT", col1, "LEFT", 206, 0)
    col2:SetText("Type")

    local col3 = mainPanel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    col3:SetPoint("LEFT", col2, "LEFT", 94, 0)
    col3:SetText("Seen")

    col1:SetJustifyH("LEFT")
    col2:SetJustifyH("LEFT")
    col3:SetJustifyH("LEFT")

    forceSingleLine(col1)
    forceSingleLine(col2)
    forceSingleLine(col3)

    local watchHeaderButtons = {
        name = CreateFrame("Button", nil, mainPanel),
        type = CreateFrame("Button", nil, mainPanel),
        seen = CreateFrame("Button", nil, mainPanel),
    }

    watchHeaderButtons.name:SetScript("OnClick", function() addon:SetWatchSort("name") end)
    watchHeaderButtons.type:SetScript("OnClick", function() addon:SetWatchSort("type") end)
    watchHeaderButtons.seen:SetScript("OnClick", function() addon:SetWatchSort("seen") end)

    local scroll = safeCreateFrame("ScrollFrame", "WOTP_WatchScrollFrame", mainPanel, "UIPanelScrollFrameTemplate")
        or safeCreateFrame("ScrollFrame", "WOTP_WatchScrollFrame", mainPanel, nil)
    if not scroll then
        return
    end
    scroll:SetPoint("TOPLEFT", mainPanel, "TOPLEFT", 6, -60)
    scroll:SetPoint("BOTTOMRIGHT", mainPanel, "BOTTOMRIGHT", -24, 4)

    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(1, 1)
    scroll:SetScrollChild(content)

    local emptyText = mainPanel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    emptyText:SetPoint("TOPLEFT", scroll, "TOPLEFT", 6, -8)
    emptyText:SetText("No nearby players to report.")

    self.ui.watchHeaderTitle = listHeader
    self.ui.watchHeaders = {
        name = col1,
        type = col2,
        seen = col3,
    }
    self.ui.watchHeaderButtons = watchHeaderButtons
    self.ui.watchHeaderBaseLabels = {
        name = "Name",
        type = "Type",
        seen = "Seen",
    }
    self.ui.watchSortKey = self.ui.watchSortKey or "seen"
    self.ui.watchSortAsc = self.ui.watchSortAsc == true

    self.ui.watchScroll = scroll
    self.ui.watchContent = content
    self.ui.watchEmptyText = emptyText
    self.ui.rows = {}

    -- All tab controls
    local allHeader = allPanel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    allHeader:SetPoint("TOPLEFT", 6, -4)
    allHeader:SetText("All watched players")

    local clearMonth = CreateFrame("Button", nil, allPanel, "UIPanelButtonTemplate")
    clearMonth:SetSize(52, 20)
    clearMonth:SetPoint("TOPRIGHT", allPanel, "TOPRIGHT", -6, -2)
    clearMonth:SetText(">1m")
    clearMonth:SetScript("OnClick", function()
        local removed = addon:ClearWatchOlderThan(30 * 24 * 60 * 60)
        addon:Print("Removed " .. tostring(removed) .. " entries older than 1 month.")
    end)

    local clearWeek = CreateFrame("Button", nil, allPanel, "UIPanelButtonTemplate")
    clearWeek:SetSize(58, 20)
    clearWeek:SetPoint("RIGHT", clearMonth, "LEFT", -4, 0)
    clearWeek:SetText(">1wk")
    clearWeek:SetScript("OnClick", function()
        local removed = addon:ClearWatchOlderThan(7 * 24 * 60 * 60)
        addon:Print("Removed " .. tostring(removed) .. " entries older than 1 week.")
    end)

    local clearAll = CreateFrame("Button", nil, allPanel, "UIPanelButtonTemplate")
    clearAll:SetSize(56, 20)
    clearAll:SetPoint("RIGHT", clearWeek, "LEFT", -4, 0)
    clearAll:SetText("Clear")
    clearAll:SetScript("OnClick", function()
        local removed = addon:ClearWatch()
        addon:Print("Cleared " .. tostring(removed) .. " entries.")
    end)

    setButtonTooltip(clearAll, "Clear watchlist", "Removes every entry from the watchlist.")
    setButtonTooltip(clearWeek, "Clear older than 1 week", "Removes watchlist entries whose last update is older than 7 days.")
    setButtonTooltip(clearMonth, "Clear older than 1 month", "Removes watchlist entries whose last update is older than 30 days.")

    local allCol1 = allPanel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    allCol1:SetPoint("TOPLEFT", allHeader, "BOTTOMLEFT", 2, -7)
    allCol1:SetText("Name")

    local allCol2 = allPanel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    allCol2:SetPoint("LEFT", allCol1, "LEFT", 130, 0)
    allCol2:SetText("Type")

    local allCol3 = allPanel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    allCol3:SetPoint("LEFT", allCol2, "LEFT", 84, 0)
    allCol3:SetText("Src")

    local allCol4 = allPanel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    allCol4:SetPoint("LEFT", allCol3, "LEFT", 72, 0)
    allCol4:SetText("Report time")

    local allCol5 = allPanel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    allCol5:SetPoint("LEFT", allCol4, "LEFT", 104, 0)
    allCol5:SetText("Reports")

    allCol1:SetJustifyH("LEFT")
    allCol2:SetJustifyH("LEFT")
    allCol3:SetJustifyH("LEFT")
    allCol4:SetJustifyH("LEFT")
    allCol5:SetJustifyH("LEFT")

    forceSingleLine(allCol1)
    forceSingleLine(allCol2)
    forceSingleLine(allCol3)
    forceSingleLine(allCol4)
    forceSingleLine(allCol5)

    local allHeaderButtons = {
        name = CreateFrame("Button", nil, allPanel),
        type = CreateFrame("Button", nil, allPanel),
        src = CreateFrame("Button", nil, allPanel),
        reportAt = CreateFrame("Button", nil, allPanel),
        reportCount = CreateFrame("Button", nil, allPanel),
    }

    allHeaderButtons.name:SetScript("OnClick", function() addon:SetAllSort("name") end)
    allHeaderButtons.type:SetScript("OnClick", function() addon:SetAllSort("type") end)
    allHeaderButtons.src:SetScript("OnClick", function() addon:SetAllSort("src") end)
    allHeaderButtons.reportAt:SetScript("OnClick", function() addon:SetAllSort("reportAt") end)
    allHeaderButtons.reportCount:SetScript("OnClick", function() addon:SetAllSort("reportCount") end)

    local allScroll = safeCreateFrame("ScrollFrame", "WOTP_AllScrollFrame", allPanel, "UIPanelScrollFrameTemplate")
        or safeCreateFrame("ScrollFrame", "WOTP_AllScrollFrame", allPanel, nil)
    if not allScroll then
        return
    end
    allScroll:SetPoint("TOPLEFT", allPanel, "TOPLEFT", 6, -40)
    allScroll:SetPoint("BOTTOMRIGHT", allPanel, "BOTTOMRIGHT", -24, 4)

    local allContent = CreateFrame("Frame", nil, allScroll)
    allContent:SetSize(1, 1)
    allScroll:SetScrollChild(allContent)

    local allEmptyText = allPanel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    allEmptyText:SetPoint("TOPLEFT", allScroll, "TOPLEFT", 6, -8)
    allEmptyText:SetText("Watchlist is empty.")

    self.ui.allHeaderTitle = allHeader
    self.ui.allHeaders = {
        name = allCol1,
        type = allCol2,
        src = allCol3,
        reportAt = allCol4,
        reportCount = allCol5,
    }
    self.ui.allHeaderButtons = allHeaderButtons
    self.ui.allHeaderBaseLabels = {
        name = "Name",
        type = "Type",
        src = "Src",
        reportAt = "Report time",
        reportCount = "Reports",
    }
    self.ui.allSortKey = self.ui.allSortKey or "reportAt"
    self.ui.allSortAsc = self.ui.allSortAsc == true

    self.ui.allScroll = allScroll
    self.ui.allContent = allContent
    self.ui.allEmptyText = allEmptyText
    self.ui.allRows = {}

    frame:SetScript("OnSizeChanged", function()
        addon:RefreshUI()
    end)

    self.ui.activeMainTab = "main"
    updateMainTabButtons(self)
end

-- Layout and row-data rendering functions moved to `UI_Layout.lua` and `UI_Data.lua`.

-- Row factories and row-refresh data flows moved to `UI_Data.lua`.

function addon:TriggerTrustedSync(rawName)
    local ok, _, pretty, errCode = self:SyncTrustedPlayer(rawName)
    if ok then
        if self.Print then
            self:Print("Sync with " .. tostring(pretty) .. ": handshake requested.")
        end
        if self.ui and self.ui.trustedBox then
            self.ui.trustedBox:SetText("")
        end
        self:RefreshTrustedPlayersList()
        return true
    end

    if self.Print then
        if errCode == "invalid" then
            self:Print("Sync failed: select or enter a trusted player name first.")
        elseif errCode == "not_trusted" then
            self:Print("Sync failed: " .. tostring(pretty or rawName) .. " is not in Trusted players.")
        elseif errCode == "self" then
            self:Print("Sync skipped: cannot sync with yourself.")
        else
            self:Print("Sync failed for " .. tostring(pretty or rawName) .. ".")
        end
    end

    return false
end

-- Trusted-list row rendering moved to `UI_Data.lua`.

function addon:BuildTrustedOptionsPanelControls(panel)
    if not panel or (self.ui and self.ui.trustedOptionsControlsBuilt) then
        return
    end

    self.ui = self.ui or {}
    self.ui.trustedOptionsControlsBuilt = true

    local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("Trusted players")
    title:SetTextColor(1.0, 0.82, 0.12)

    local description = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    description:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
    description:SetText("Manage who can send and receive shared watchlist updates via whispers.")

    local trustedBox = CreateFrame("EditBox", nil, panel, "InputBoxTemplate")
    trustedBox:SetSize(268, 20)
    trustedBox:SetPoint("TOPLEFT", description, "BOTTOMLEFT", 0, -10)
    trustedBox:SetAutoFocus(false)
    trustedBox:SetScript("OnEscapePressed", trustedBox.ClearFocus)
    trustedBox:SetScript("OnEnterPressed", function(editBox)
        local input = tostring(editBox:GetText() or "")
        local pretty = normalizeTrustedName(addon, input)
        local ok = addon:SetTrustedPlayer(input, true)
        if ok then
            addon.ui.selectedTrustedPlayer = pretty
            editBox:SetText("")
            editBox:ClearFocus()
            addon:RefreshTrustedPlayersList()
        end
    end)
    self.ui.trustedBox = trustedBox

    local function getTrustedInputName()
        local input = tostring(trustedBox:GetText() or "")
        input = input:gsub("^%s+", ""):gsub("%s+$", "")
        if input == "" then
            input = addon.ui.selectedTrustedPlayer or ""
        end
        return input
    end

    local trustedAdd = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    trustedAdd:SetSize(52, 20)
    trustedAdd:SetPoint("LEFT", trustedBox, "RIGHT", 6, 0)
    trustedAdd:SetText("Add")
    trustedAdd:SetScript("OnClick", function()
        local input = tostring(trustedBox:GetText() or "")
        local pretty = normalizeTrustedName(addon, input)
        local ok = addon:SetTrustedPlayer(input, true)
        if ok then
            addon.ui.selectedTrustedPlayer = pretty
            trustedBox:SetText("")
            addon:RefreshTrustedPlayersList()
        end
    end)

    local trustedRemove = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    trustedRemove:SetSize(64, 20)
    trustedRemove:SetPoint("LEFT", trustedAdd, "RIGHT", 6, 0)
    trustedRemove:SetText("Remove")
    trustedRemove:SetScript("OnClick", function()
        local input = getTrustedInputName()

        local _, removedKey = normalizeTrustedName(addon, input)
        local ok = addon:SetTrustedPlayer(input, false)
        if ok then
            local _, selectedKey = normalizeTrustedName(addon, addon.ui.selectedTrustedPlayer)
            if selectedKey and removedKey and selectedKey == removedKey then
                addon.ui.selectedTrustedPlayer = nil
            end
            trustedBox:SetText("")
            addon:RefreshTrustedPlayersList()
        end
    end)

    local trustedSync = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    trustedSync:SetSize(84, 20)
    trustedSync:SetPoint("RIGHT", panel, "RIGHT", -20, 0)
    trustedSync:SetPoint("TOP", trustedBox, "TOP", 0, 0)
    trustedSync:SetText("Sync all")
    trustedSync:SetScript("OnClick", function()
        local sent = addon:AutoSyncTrustedPlayers()
        if addon.Print then
            addon:Print("Trusted sync: handshake requested for " .. tostring(sent) .. " player(s).")
        end
    end)

    local listHeader = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    listHeader:SetPoint("TOPLEFT", trustedBox, "BOTTOMLEFT", 2, -10)
    listHeader:SetText("Trusted list")

    local trustedScroll = safeCreateFrame("ScrollFrame", "WOTP_TrustedScrollFrame", panel, "UIPanelScrollFrameTemplate")
        or safeCreateFrame("ScrollFrame", "WOTP_TrustedScrollFrame", panel, nil)
    if trustedScroll then
        trustedScroll:SetPoint("TOPLEFT", listHeader, "BOTTOMLEFT", -2, -4)
        trustedScroll:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -28, 16)

        local trustedContent = CreateFrame("Frame", nil, trustedScroll)
        trustedContent:SetSize(1, 1)
        trustedScroll:SetScrollChild(trustedContent)

        local trustedEmpty = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        trustedEmpty:SetPoint("TOPLEFT", trustedScroll, "TOPLEFT", 6, -8)
        trustedEmpty:SetText("No trusted players configured.")

        self.ui.trustedScroll = trustedScroll
        self.ui.trustedContent = trustedContent
        self.ui.trustedEmptyText = trustedEmpty
        self.ui.trustedRows = self.ui.trustedRows or {}
    end

    self:RefreshTrustedPlayersList()
end

function addon:EnsureTrustedOptionsPanelBuilt()
    if not self.ui or not self.ui.trustedOptionsPanel then
        return
    end

    self:BuildTrustedOptionsPanelControls(self.ui.trustedOptionsPanel)
end

function addon:CreateTrustedOptionsPanel()
    if self.ui and self.ui.trustedOptionsPanel then
        return
    end

    self.ui = self.ui or {}

    local panel = safeCreateFrame("Frame", "WOTP_TrustedOptionsPanel", UIParent, nil)
    if not panel then
        return
    end

    panel.name = "Trusted players"
    panel:SetScript("OnShow", function()
        addon:EnsureTrustedOptionsPanelBuilt()
        addon:RefreshUI()
    end)

    self.ui.trustedOptionsPanel = panel
end

function addon:RefreshUI()
    if not self.ui then
        return
    end

    updateMainTabButtons(self)

    if self.ui.mainFrame and self.ui.mainFrame:IsShown() then
        self:RefreshWatchRows()
        self:RefreshAllRows()
    end

    local settings = self:GetSettings()

    if self.ui.mainQuickAddButton and self.ui.mainQuickAddButton.Enable then
        self.ui.mainQuickAddButton:Enable()
    end

    self:ApplyMainQuickAddCategoryToControls(self:GetMainQuickAddCategoryMask())

    if self.ui.cfgGuildBox then
        self.ui.cfgGuildBox:SetChecked(settings.shareGuild)
        self.ui.cfgPartyBox:SetChecked(settings.shareParty)
        self.ui.cfgRaidBox:SetChecked(settings.shareRaid)
        self.ui.cfgTrustedShareBox:SetChecked(settings.shareTrusted)
        self.ui.cfgVisibleWarnBox:SetChecked(settings.visibleWarnings)
        self.ui.cfgLoudWarnBox:SetChecked(settings.loudWarnings)
        if self.ui.cfgMinimapHideBox then
            self.ui.cfgMinimapHideBox:SetChecked(settings.minimap and settings.minimap.hide == true)
        end
    end

    if self.ui.templateBot and not self.ui.templateBot:HasFocus() then
        self.ui.templateBot:SetText(self:GetTemplate("botter"))
    end
    if self.ui.templateMafia and not self.ui.templateMafia:HasFocus() then
        self.ui.templateMafia:SetText(self:GetTemplate("mafia"))
    end
    if self.ui.templateNinja and not self.ui.templateNinja:HasFocus() then
        self.ui.templateNinja:SetText(self:GetTemplate("ninja"))
    end
    if self.ui.templateService and not self.ui.templateService:HasFocus() then
        self.ui.templateService:SetText(self:GetTemplate("service"))
    end
    if self.ui.templatePotty and not self.ui.templatePotty:HasFocus() then
        self.ui.templatePotty:SetText(self:GetTemplate("potty"))
    end
    if self.ui.templateFoul and not self.ui.templateFoul:HasFocus() then
        self.ui.templateFoul:SetText(self:GetTemplate("foul"))
    end

    self:RefreshTrustedPlayersList()
end

function addon:BuildOptionsPanelControls(panel)
    if not panel or (self.ui and self.ui.optionsControlsBuilt) then
        return
    end

    self.ui = self.ui or {}
    self.ui.optionsControlsBuilt = true

    local backdrop = panel:CreateTexture(nil, "BACKGROUND")
    backdrop:SetColorTexture(0, 0, 0, 0.18)
    backdrop:SetPoint("TOPLEFT", 8, -8)
    backdrop:SetPoint("BOTTOMRIGHT", -8, 8)

    local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("Will of the People")
    title:SetTextColor(1.0, 0.82, 0.12)

    local openMain = safeCreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    if openMain then
        openMain:SetSize(180, 22)
        openMain:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -20, -14)
        openMain:SetText("Open Main Window")
        openMain:SetScript("OnClick", function()
            addon.ui = addon.ui or {}
            if not addon.ui.mainFrame then
                addon:CreateMainWindow()
            end

            if addon.ui.mainFrame then
                addon.ui.mainFrame:Show()
                addon:SetMainTab("main")
                addon:RefreshUI()
            end
        end)
    end

    local shareLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    shareLabel:SetPoint("TOPLEFT", 16, -44)
    shareLabel:SetText("General")

    local guildBox = createCheckbox(panel, "Guild", function(checkbox)
        addon:GetSettings().shareGuild = checkbox:GetChecked() == true
    end)
    guildBox:SetPoint("TOPLEFT", shareLabel, "BOTTOMLEFT", 0, -6)

    local partyBox = createCheckbox(panel, "Party", function(checkbox)
        addon:GetSettings().shareParty = checkbox:GetChecked() == true
    end)
    partyBox:SetPoint("LEFT", guildBox, "RIGHT", 110, 0)

    local raidBox = createCheckbox(panel, "Raid", function(checkbox)
        addon:GetSettings().shareRaid = checkbox:GetChecked() == true
    end)
    raidBox:SetPoint("LEFT", partyBox, "RIGHT", 110, 0)

    local trustedShareBox = createCheckbox(panel, "Trusted whispers", function(checkbox)
        addon:GetSettings().shareTrusted = checkbox:GetChecked() == true
    end)
    trustedShareBox:SetPoint("LEFT", raidBox, "RIGHT", 110, 0)

    local visibleWarnBox = createCheckbox(panel, "Visible warnings", function(checkbox)
        addon:GetSettings().visibleWarnings = checkbox:GetChecked() == true
    end)
    visibleWarnBox:SetPoint("TOPLEFT", guildBox, "BOTTOMLEFT", 0, -8)

    local loudWarnBox = createCheckbox(panel, "Loud warning", function(checkbox)
        addon:GetSettings().loudWarnings = checkbox:GetChecked() == true
    end)
    loudWarnBox:SetPoint("LEFT", visibleWarnBox, "RIGHT", 170, 0)

    local hideMinimapBox = createCheckbox(panel, "Hide minimap icon", function(checkbox)
        local settings = addon:GetSettings()
        settings.minimap.hide = checkbox:GetChecked() == true

        if addon.minimapButton then
            if settings.minimap.hide then
                addon.minimapButton:Hide()
            else
                addon.minimapButton:Show()
            end
        end
    end)
    hideMinimapBox:SetPoint("LEFT", loudWarnBox, "RIGHT", 170, 0)

    self.ui.cfgGuildBox = guildBox
    self.ui.cfgPartyBox = partyBox
    self.ui.cfgRaidBox = raidBox
    self.ui.cfgTrustedShareBox = trustedShareBox
    self.ui.cfgVisibleWarnBox = visibleWarnBox
    self.ui.cfgLoudWarnBox = loudWarnBox
    self.ui.cfgMinimapHideBox = hideMinimapBox

    local templateHeader = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    templateHeader:SetPoint("TOPLEFT", visibleWarnBox, "BOTTOMLEFT", 0, -18)
    templateHeader:SetText("Message templates")

    self.ui.templateBot = createTemplateEditor(panel, "Botter", "botter", templateHeader, -8)
    self.ui.templateMafia = createTemplateEditor(panel, "Price-fixer", "mafia", self.ui.templateBot, -22)
    self.ui.templateNinja = createTemplateEditor(panel, "Ninja looter", "ninja", self.ui.templateMafia, -22)
    self.ui.templateService = createTemplateEditor(panel, "Service seller", "service", self.ui.templateNinja, -22)
    self.ui.templatePotty = createTemplateEditor(panel, "Potty-mouth", "potty", self.ui.templateService, -22)
    self.ui.templateFoul = createTemplateEditor(panel, "Foul name", "foul", self.ui.templatePotty, -22)
end

function addon:EnsureOptionsPanelBuilt()
    if not self.ui or not self.ui.optionsPanel then
        return
    end

    self:BuildOptionsPanelControls(self.ui.optionsPanel)
end

function addon:CreateOptionsPanel()
    if self.ui and self.ui.optionsPanel then
        return
    end

    self.ui = self.ui or {}

    local panel = safeCreateFrame("Frame", "WOTP_OptionsPanel", UIParent, nil)
    if not panel then
        return
    end

    panel.name = "Will of the People"
    panel:SetScript("OnShow", function()
        addon:EnsureOptionsPanelBuilt()
        addon:EnsureTrustedOptionsPanelBuilt()
        addon:RefreshUI()
    end)

    self.ui.optionsPanel = panel

    self:CreateTrustedOptionsPanel()

    local trustedPanel = self.ui.trustedOptionsPanel

    if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
        local category = Settings.RegisterCanvasLayoutCategory(panel, panel.name, panel.name)
        Settings.RegisterAddOnCategory(category)
        self.ui.optionsCategory = category

        if trustedPanel and Settings.RegisterCanvasLayoutSubcategory then
            local trustedCategory = Settings.RegisterCanvasLayoutSubcategory(category, trustedPanel, trustedPanel.name, trustedPanel.name)
            self.ui.trustedOptionsCategory = trustedCategory
        end
    elseif InterfaceOptions_AddCategory then
        InterfaceOptions_AddCategory(panel)

        if trustedPanel then
            trustedPanel.parent = panel.name
            InterfaceOptions_AddCategory(trustedPanel)
        end
    end
end

function addon:InitUI()
    self.ui = self.ui or {}
    self.ui.activeMainTab = self.ui.activeMainTab or "main"
    self:CreateOptionsPanel()
    self:RefreshUI()
end
